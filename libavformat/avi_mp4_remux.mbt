///|
/// Stream-copy remux of AVI files into MP4: one H.264 video track with
/// optional one AAC or MP3 audio track, video-only H.264, or audio-only
/// AAC/MP3. AVI H.264 chunks are Annex B access units (some files carry an
/// avcC record in the bitmap header instead); the MP4 writer stores `avcC`
/// plus length-prefixed samples. AVI has no presentation timestamps, so
/// sample order is the AVI chunk order and every video frame uses the
/// stream's fixed `strh` frame period.

///|
/// Validated video track payload for the AVI-to-MP4 writer.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct AviMp4Video {
  width : Int32
  height : Int32
  duration : Int32
  avcc : Bytes
  samples : Array[Bytes]
  keyframes : Array[Bool]
}

///|
/// Validated audio track payload for the AVI-to-MP4 writer.
priv struct AviMp4Audio {
  codec : String
  sample_rate : Int32
  channels : Int32
  asc : Bytes
  frames : Array[Bytes]
  durations : Array[Int32]
}

///|
/// Whether a length-prefixed H.264 access unit contains an IDR slice.
fn avi_mp4_avcc_keyframe(sample : Bytes) -> Bool {
  let mut pos = 0
  while pos + 4 <= sample.length() {
    let len = (sample[pos].to_int() << 24) |
      (sample[pos + 1].to_int() << 16) |
      (sample[pos + 2].to_int() << 8) |
      sample[pos + 3].to_int()
    if len <= 0 || pos + 4 + len > sample.length() {
      break
    }
    if (sample[pos + 4].to_int() & 0x1F) == 5 {
      return true
    }
    pos += 4 + len
  }
  false
}

///|
/// Collect the H.264 avcC record and length-prefixed samples of an AVI
/// video track.
fn avi_mp4_video(
  demux : AviDemux,
  data : Bytes,
  vi : Int32,
) -> Result[AviMp4Video, String] {
  let track = demux.tracks[vi]
  match track.codec {
    "h264" => ()
    other =>
      return Err(
        "remux: MP4 supports only H.264 video from AVI, found \{other}",
      )
  }
  if track.width <= 0 || track.height <= 0 {
    return Err("remux: AVI video track has no dimensions")
  }
  let raw : Array[(Bytes, Bool)] = []
  for pkt in demux.packets {
    if pkt.stream_index == vi {
      let payload = match demux.packet_data(data, pkt) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if payload.length() > 0 {
        raw.push((payload, pkt.is_keyframe))
      }
    }
  }
  if raw.is_empty() {
    return Err("remux: AVI video track has no packets")
  }
  let have_avcc = avi_remux_avcc_config(track.extradata)
  let avcc_mode = have_avcc && !avi_h264_annexb_payload(raw[0].0)
  let avcc : Bytes = if have_avcc {
    track.extradata
  } else {
    let sps : Array[Bytes] = []
    let pps : Array[Bytes] = []
    let scan = fn(payload : Bytes) {
      for nal in ts_mkv_annexb_nals(payload) {
        let t = ts_mkv_nal_type("h264", nal)
        if t == 7 && !sps.contains(nal) {
          sps.push(nal)
        } else if t == 8 && !pps.contains(nal) {
          pps.push(nal)
        }
      }
    }
    for item in raw {
      scan(item.0)
    }
    if (sps.is_empty() || pps.is_empty()) && !track.extradata.is_empty() {
      scan(track.extradata)
    }
    if sps.is_empty() || pps.is_empty() {
      return Err("remux: AVI H.264 track has no parameter sets")
    }
    if sps[0].length() < 4 {
      return Err("remux: invalid AVI H.264 SPS")
    }
    ts_mkv_build_avcc(sps, pps)
  }
  let samples : Array[Bytes] = []
  let keyframes : Array[Bool] = []
  if avcc_mode {
    for item in raw {
      let (payload, key) = item
      samples.push(payload)
      keyframes.push(avi_mp4_avcc_keyframe(payload) || key)
    }
  } else {
    for item in raw {
      let (payload, key) = item
      let body : Array[Byte] = []
      let mut idr = false
      for nal in ts_mkv_annexb_nals(payload) {
        let t = ts_mkv_nal_type("h264", nal)
        if t == 5 {
          idr = true
        }
        if t != 7 && t != 8 {
          let len = nal.length()
          body.push(((len >> 24) & 0xFF).to_byte())
          body.push(((len >> 16) & 0xFF).to_byte())
          body.push(((len >> 8) & 0xFF).to_byte())
          body.push((len & 0xFF).to_byte())
          for b in nal {
            body.push(b)
          }
        }
      }
      if body.length() > 0 {
        samples.push(Bytes::from_array(body))
        keyframes.push(idr || key)
      }
    }
  }
  if samples.is_empty() {
    return Err("remux: AVI video track has no frames")
  }
  let scale = track.scale.reinterpret_as_int()
  let rate = track.rate.reinterpret_as_int()
  let duration : Int32 = if scale > 0 && rate > 0 {
    let d = @libavutil.av_rescale(scale.to_int64(), 90000L, rate.to_int64())
    if d > 0L && d <= 2147483647L {
      d.to_int()
    } else {
      3000
    }
  } else {
    3000
  }
  Ok({
    width: track.width,
    height: track.height,
    duration,
    avcc,
    samples,
    keyframes,
  })
}

///|
/// Collect the AAC/MP3 audio frames of an AVI audio track.
fn avi_mp4_audio(
  demux : AviDemux,
  data : Bytes,
  ai : Int32,
) -> Result[AviMp4Audio, String] {
  let track = demux.tracks[ai]
  match track.codec {
    "aac" => {
      let wf = match track.audio {
        Some(v) => v
        None => return Err("remux: AVI audio track has no format")
      }
      let mut asc : Bytes = track.extradata
      if asc.is_empty() {
        asc = wf.extradata
      }
      if asc.is_empty() {
        return Err("remux: AVI AAC track has no AudioSpecificConfig")
      }
      let (asc_rate, asc_channels, asc_frame) = match
        avi_remux_aac_info(asc) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let sample_rate = if wf.sample_rate > 0 {
        wf.sample_rate
      } else {
        asc_rate
      }
      let channels = if wf.channels > 0 { wf.channels } else { asc_channels }
      if sample_rate <= 0 || channels < 1 || channels > 7 {
        return Err("remux: invalid AVI audio parameters")
      }
      let frame_samples = if asc_frame > 0 { asc_frame } else { 1024 }
      let frames : Array[Bytes] = []
      let durations : Array[Int32] = []
      for pkt in demux.packets {
        if pkt.stream_index == ai {
          let payload = match demux.packet_data(data, pkt) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if payload.length() > 0 {
            frames.push(payload)
            durations.push(frame_samples)
          }
        }
      }
      if frames.is_empty() {
        return Err("remux: AVI audio track has no packets")
      }
      Ok({
        codec: "aac",
        sample_rate,
        channels,
        asc,
        frames,
        durations,
      })
    }
    "mp3" => {
      let raw_bytes : Array[Byte] = []
      for pkt in demux.packets {
        if pkt.stream_index == ai {
          let payload = match demux.packet_data(data, pkt) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          for b in payload {
            raw_bytes.push(b)
          }
        }
      }
      if raw_bytes.is_empty() {
        return Err("remux: AVI audio track has no packets")
      }
      let bytes = Bytes::from_array(raw_bytes)
      let (mp3_rate, mp3_channels, _) = match avi_remux_mp3_info(bytes) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let frames : Array[Bytes] = []
      let durations : Array[Int32] = []
      let mut pos = 0
      while pos < bytes.length() {
        let word = avi_remux_be32_at(bytes, pos)
        if !@libavcodec.ff_mpa_check_header(word) {
          return Err("remux: invalid AVI MP3 frame")
        }
        let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid AVI MP3 frame")
        }
        if hdr.layer != 3 ||
          hdr.frame_size <= 0 ||
          pos + hdr.frame_size > bytes.length() {
          return Err("remux: invalid AVI MP3 frame")
        }
        frames.push(bytes[pos:pos + hdr.frame_size].to_owned())
        durations.push(if hdr.lsf != 0 { 576 } else { 1152 })
        pos += hdr.frame_size
      }
      let (sample_rate, channels) = match track.audio {
        Some(wf) =>
          (
            if wf.sample_rate > 0 { wf.sample_rate } else { mp3_rate },
            if wf.channels > 0 { wf.channels } else { mp3_channels },
          )
        None => (mp3_rate, mp3_channels)
      }
      if sample_rate <= 0 || channels < 1 || channels > 7 {
        return Err("remux: invalid AVI audio parameters")
      }
      Ok({
        codec: "mp3",
        sample_rate,
        channels,
        asc: b"",
        frames,
        durations,
      })
    }
    other =>
      return Err(
        "remux: MP4 supports only AAC and MP3 audio from AVI, found \{other}",
      )
  }
}

///|
/// Stream-copy an audio-only AVI AAC/MP3 track into MP4.
fn avi_mp4_write_audio_only(audio : AviMp4Audio) -> Result[Bytes, String] {
  let entry = if audio.codec == "aac" {
    mp4_av_aac_entry(audio.sample_rate, audio.channels, config=audio.asc)
  } else {
    let object_type = if audio.sample_rate > 24000 { 0x6B } else { 0x69 }
    mp4_mp3_entry(audio.sample_rate, audio.channels, object_type)
  }
  let mux = match
    mp4_audio_muxer_new(entry, audio.sample_rate, audio.channels) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for i, frame in audio.frames {
    if mux.write_packet(frame, duration=audio.durations[i]) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy a video-only AVI H.264 track into MP4.
fn avi_mp4_write_video_only(video : AviMp4Video) -> Result[Bytes, String] {
  let mux = match
    mp4_h264_muxer_new(video.width, video.height, video.avcc, timescale=90000) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for i, sample in video.samples {
    if mux.write_packet(
      sample,
      duration=video.duration,
      keyframe=video.keyframes[i],
      cts=0,
    )
      is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an AVI H.264 video track plus AAC/MP3 audio track into MP4.
fn avi_mp4_write_av(
  video : AviMp4Video,
  audio : AviMp4Audio,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  let aac_config : Bytes? = if audio.codec == "aac" {
    Some(audio.asc)
  } else {
    None
  }
  let mux = match
    mp4_av_muxer_new(
      video.width,
      video.height,
      video.avcc,
      audio.sample_rate,
      audio.channels,
      aac_config~,
      audio_codec=audio.codec,
      video_codec="h264",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for i, sample in video.samples {
    if mux.write_video(
      sample,
      duration=video.duration,
      keyframe=video.keyframes[i],
      cts=0,
    )
      is Err(e) {
      return Err(e)
    }
  }
  for i, frame in audio.frames {
    if mux.write_audio(frame, duration=audio.durations[i]) is Err(e) {
      return Err(e)
    }
  }
  mux.set_tags(tags)
  Ok(mux.finish())
}

///|
/// Stream-copy an AVI file (H.264 video with optional AAC/MP3 audio,
/// video-only H.264, or audio-only AAC/MP3) into MP4.
pub fn av_avi_to_mp4(data : Bytes) -> Result[Bytes, String] {
  let demux = match av_avi_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for track in demux.tracks {
    match track.stream_type {
      Video =>
        if vi >= 0 {
          return Err("remux: AVI supports only one video track")
        } else {
          vi = track.index
        }
      Audio =>
        if ai >= 0 {
          return Err("remux: AVI supports only one audio track")
        } else {
          ai = track.index
        }
      _ => return Err("remux: AVI supports only video and audio tracks")
    }
  }
  if vi < 0 && ai < 0 {
    return Err("remux: AVI has no video or audio track")
  }
  let video : AviMp4Video? = if vi >= 0 {
    Some(
      match avi_mp4_video(demux, data, vi) {
        Ok(v) => v
        Err(e) => return Err(e)
      },
    )
  } else {
    None
  }
  let audio : AviMp4Audio? = if ai >= 0 {
    Some(
      match avi_mp4_audio(demux, data, ai) {
        Ok(v) => v
        Err(e) => return Err(e)
      },
    )
  } else {
    None
  }
  match (video, audio) {
    (Some(v), None) => avi_mp4_write_video_only(v)
    (None, Some(a)) => avi_mp4_write_audio_only(a)
    (Some(v), Some(a)) => avi_mp4_write_av(v, a, demux.tags)
    (None, None) => Err("remux: AVI has no video or audio track")
  }
}
