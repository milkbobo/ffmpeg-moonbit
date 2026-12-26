///|
/// FLV to Matroska stream-copy remux: one H.264/HEVC/VP9/AV1 video track
/// plus optional one AAC, MP3 or Opus audio track. Coded samples, keyframes,
/// B-frame presentation timestamps, AAC/Opus priming, onMetaData tags and
/// long timelines (multiple Clusters) are preserved.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn flv_mkv_be32(data : Bytes) -> UInt32 {
  if data.length() < 4 {
    return 0U
  }
  (data[0].to_uint() << 24) |
  (data[1].to_uint() << 16) |
  (data[2].to_uint() << 8) |
  data[3].to_uint()
}

///|
/// Stream-copy an FLV file (H.264/HEVC/VP9/AV1 + optional AAC/MP3/Opus, or
/// audio-only AAC/MP3/Opus) into Matroska.
pub fn av_flv_to_matroska(data : Bytes) -> Result[Bytes, String] {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err("flv: no video track") => return flv_audio_only_to_matroska(data)
    Err(e) => return Err(e)
  }
  let video = match file.video {
    Some(v) => v
    None => return Err("remux: FLV has no video track")
  }
  let video_codec = match video.codec {
    "h264" | "hevc" | "vp9" | "av1" => video.codec
    other =>
      return Err(
        "remux: Matroska supports only H.264, HEVC, VP9 and AV1 video, found \{other}",
      )
  }
  let params = codec_parameters_from_extradata(
    video.codec,
    Some(video.extradata),
    video.width,
    video.height,
    0,
    0,
  )
  let width = params.width
  let height = params.height
  if width <= 0 || height <= 0 {
    return Err("remux: FLV video track has no dimensions")
  }
  let audio = file.audio
  let video_packets : Array[FlvPacket] = []
  let audio_packets : Array[FlvPacket] = []
  for packet in file.packets {
    if packet.stream == 0 {
      video_packets.push(packet)
    } else if packet.stream == 1 {
      audio_packets.push(packet)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: FLV video track has no packets")
  }
  let mut sample_rate = 0
  let mut channels = 0
  let mut audio_priming = 0
  let mut audio_codec_id = ""
  let mut audio_private : Bytes = b""
  if audio is Some(track) {
    if audio_packets.length() == 0 {
      return Err("remux: FLV audio track has no packets")
    }
    if track.sample_rate <= 0 || track.channels < 1 || track.channels > 7 {
      return Err("remux: invalid FLV audio parameters")
    }
    sample_rate = track.sample_rate
    channels = track.channels
    audio_priming = track.priming
    match track.codec {
      "aac" => {
        let asc = match track.extradata {
          Some(v) => v
          None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
        }
        audio_codec_id = "A_AAC"
        audio_private = asc
      }
      "mp3" => audio_codec_id = "A_MPEG/L3"
      "opus" => {
        let head = match track.extradata {
          Some(v) => v
          None => return Err("remux: FLV Opus track has no OpusHead")
        }
        let parsed = match @libavcodec.opus_parse_head(head) {
          Ok(v) => v
          Err(_) => return Err("remux: FLV Opus track has no valid OpusHead")
        }
        if parsed.channels < 1 || parsed.channels > 2 {
          return Err("remux: FLV Opus supports only mono or stereo audio")
        }
        audio_codec_id = "A_OPUS"
        audio_private = head
      }
      other =>
        return Err(
          "remux: Matroska supports only AAC, MP3 and Opus audio from FLV, found \{other}",
        )
    }
  }
  // Shift only when a negative presentation timestamp would be rejected:
  // FLV ms timestamps normally start at zero and B-frame composition offsets
  // can put the first video frame after the first audio packet.
  let mut origin = 0L
  for packet in file.packets {
    if packet.pts < origin {
      origin = packet.pts
    }
  }
  let mux_result = match audio {
    Some(_) =>
      mkv_av_muxer_new(
        width,
        height,
        video.extradata,
        sample_rate,
        channels~,
        audio_codec=audio_codec_id,
        audio_private~,
        audio_priming~,
        video_codec~,
      )
    None =>
      mkv_video_muxer_new(width, height, video.extradata, video_codec~)
  }
  let mux = match mux_result {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(file.metadata)
  let fallback_duration = if video.frame_rate_num > 0 &&
    video.frame_rate_den > 0 {
    let d = @libavutil.av_rescale(
      video.frame_rate_den.to_int64(),
      1000L,
      video.frame_rate_num.to_int64(),
    )
    if d > 0L {
      d.to_int()
    } else {
      40
    }
  } else {
    40
  }
  let mut last_gap = fallback_duration
  for i, packet in video_packets {
    let mut duration = if i + 1 < video_packets.length() {
      let gap = video_packets[i + 1].dts - packet.dts
      if gap > 0L { gap.to_int() } else { fallback_duration }
    } else {
      last_gap
    }
    if duration <= 0 {
      duration = 1
    }
    let pts_ms = packet.pts - origin
    if pts_ms < 0L {
      return Err("remux: FLV video timestamp is negative")
    }
    if mux.write_video(
      packet.data,
      pts_ms,
      duration,
      keyframe=packet.keyframe,
    ) is Err(e) {
      return Err(e)
    }
    if i + 1 < video_packets.length() {
      last_gap = duration
    }
  }
  for packet in audio_packets {
    let samples = match audio_codec_id {
      "A_AAC" => 1024
      "A_OPUS" => {
        let parsed = match @opus_shared.opus_parse_packet(packet.data) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid Opus packet: \{e}")
        }
        parsed.total_samples()
      }
      _ => {
        let header = match
          @libavcodec.avpriv_mpegaudio_decode_header(
            flv_mkv_be32(packet.data),
          ) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid FLV MP3 frame")
        }
        if header.layer == 1 {
          384
        } else if header.layer == 2 {
          1152
        } else if header.lsf != 0 {
          576
        } else {
          1152
        }
      }
    }
    let duration = @libavutil.av_rescale(
      samples.to_int64(),
      1000L,
      sample_rate.to_int64(),
    )
    let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
    let pts_ms = packet.pts - origin
    if pts_ms < 0L {
      return Err("remux: FLV audio timestamp is negative")
    }
    if mux.write_audio(packet.data, pts_ms, duration_ms) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}
///|
/// Samples per MP3 frame from its header.
fn flv_mkv_mp3_samples(data : Bytes) -> Result[Int32, String] {
  let header = match
    @libavcodec.avpriv_mpegaudio_decode_header(flv_mkv_be32(data)) {
    Ok(v) => v
    Err(_) => return Err("remux: invalid FLV MP3 frame")
  }
  Ok(
    if header.layer == 1 {
      384
    } else if header.layer == 2 {
      1152
    } else if header.lsf != 0 {
      576
    } else {
      1152
    },
  )
}

///|
/// Stream-copy an audio-only FLV (AAC/MP3/Opus) into Matroska.
fn flv_audio_only_to_matroska(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flv_audio_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if track.sample_rate <= 0 || track.channels < 1 || track.channels > 7 {
    return Err("remux: invalid FLV audio parameters")
  }
  if track.packets.length() == 0 {
    return Err("remux: FLV audio track has no packets")
  }
  let mut origin = 0L
  for packet in track.packets {
    if packet.pts < origin {
      origin = packet.pts
    }
  }
  match track.codec {
    "aac" => {
      let asc = match track.extradata {
        Some(v) => v
        None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
      }
      let delay_ns = @libavutil.av_rescale(
        track.priming.to_int64(),
        1000000000L,
        track.sample_rate.to_int64(),
      ).reinterpret_as_uint64()
      let mux = match
        mkv_aac_muxer_new(
          track.sample_rate,
          channels=track.channels,
          asc=Some(asc),
          codec_delay_ns=delay_ns,
          language="und",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let duration = @libavutil.av_rescale(
        1024L,
        1000L,
        track.sample_rate.to_int64(),
      )
      let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        let pts_ms = packet.pts - origin
        if pts_ms < 0L {
          return Err("remux: FLV audio timestamp is negative")
        }
        if mux.write_packet(payload, pts_ms, duration_ms) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "mp3" => {
      let mux = match
        mkv_mp3_muxer_new(track.sample_rate, track.channels, language="und") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        let samples = match flv_mkv_mp3_samples(payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let duration = @libavutil.av_rescale(
          samples.to_int64(),
          1000L,
          track.sample_rate.to_int64(),
        )
        let duration_ms = if duration > 0L {
          duration.to_int()
        } else {
          1
        }
        let pts_ms = packet.pts - origin
        if pts_ms < 0L {
          return Err("remux: FLV audio timestamp is negative")
        }
        if mux.write_packet(payload, pts_ms, duration_ms) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "opus" => {
      let head = match track.extradata {
        Some(v) => v
        None => return Err("remux: FLV Opus track has no OpusHead")
      }
      let parsed = match @libavcodec.opus_parse_head(head) {
        Ok(v) => v
        Err(_) => return Err("remux: FLV Opus track has no valid OpusHead")
      }
      if parsed.channels < 1 || parsed.channels > 2 {
        return Err("remux: FLV Opus supports only mono or stereo audio")
      }
      let pre_skip = if parsed.pre_skip > 0 {
        parsed.pre_skip
      } else {
        track.priming
      }
      let input_rate = if parsed.input_sample_rate > 0U {
        parsed.input_sample_rate.reinterpret_as_int()
      } else {
        48000
      }
      let mux = match
        webm_opus_muxer_new(
          channels=parsed.channels,
          pre_skip=pre_skip,
          input_sample_rate=input_rate,
          doctype="matroska",
          language="und",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let mut total = 0L
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        let parsed_packet = match @opus_shared.opus_parse_packet(payload) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid Opus packet: \{e}")
        }
        total += parsed_packet.total_samples().to_int64()
        if mux.write_packet(payload) is Err(e) {
          return Err(e)
        }
      }
      let valid = total - pre_skip.to_int64()
      if valid <= 0L {
        return Err("remux: FLV Opus stream has no presentation samples")
      }
      mux.finish_trimmed(valid)
    }
    other =>
      return Err(
        "remux: Matroska supports only AAC, MP3 and Opus audio from FLV, found \{other}",
      )
  }
}
