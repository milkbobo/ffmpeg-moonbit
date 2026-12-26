///|
/// FLV to MP4 stream-copy remux: one H.264/HEVC/VP9/AV1 video track plus one
/// AAC, MP3 or Opus audio track. Coded samples, keyframes, B-frame presentation
/// timestamps, audio priming and onMetaData tags are preserved.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn flv_mp4_be32(data : Bytes) -> UInt32 {
  if data.length() < 4 {
    return 0U
  }
  (data[0].to_uint() << 24) |
  (data[1].to_uint() << 16) |
  (data[2].to_uint() << 8) |
  data[3].to_uint()
}

///|
/// Stream-copy an FLV file (H.264/HEVC/VP9/AV1 + AAC/MP3/Opus,
/// audio-only AAC/MP3/Opus, or video-only H.264/HEVC/VP9/AV1) into MP4.
pub fn av_flv_to_mp4(data : Bytes) -> Result[Bytes, String] {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err("flv: no video track") => return flv_audio_only_to_mp4(data)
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
        "remux: MP4 supports only H.264, HEVC, VP9 and AV1 video, found \{other}",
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
  let video_config = match flv_mp4_video_config(video, video_codec) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let audio = match file.audio {
    Some(v) => v
    None => {
      return flv_video_only_to_mp4(
        file,
        video,
        video_codec,
        width,
        height,
        video_config,
      )
    }
  }
  if audio.sample_rate <= 0 || audio.channels < 1 || audio.channels > 7 {
    return Err("remux: invalid FLV audio parameters")
  }
  let (audio_codec, aac_config) = match audio.codec {
    "aac" => {
      let asc = match audio.extradata {
        Some(v) => v
        None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
      }
      ("aac", Some(asc))
    }
    "mp3" => ("mp3", None)
    "opus" => {
      let head = match audio.extradata {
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
      ("opus", None)
    }
    other =>
      return Err(
        "remux: MP4 supports only AAC, MP3 and Opus audio from FLV, found \{other}",
      )
  }
  let mux = match
    mp4_av_muxer_new(
      width,
      height,
      video_config,
      audio.sample_rate,
      audio.channels,
      aac_priming=audio.priming,
      aac_config~,
      audio_codec~,
      video_codec~,
      video_language="und",
      audio_language="und",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(file.metadata.map(pair => (pair.0.to_lower(), pair.1)))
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
  if audio_packets.length() == 0 {
    return Err("remux: FLV audio track has no packets")
  }
  let fallback_duration = if video.frame_rate_num > 0 &&
    video.frame_rate_den > 0 {
    let d = @libavutil.av_rescale(
      video.frame_rate_den.to_int64(),
      90000L,
      video.frame_rate_num.to_int64(),
    )
    if d > 0L {
      d
    } else {
      3000L
    }
  } else {
    3000L
  }
  let mut last_gap = fallback_duration
  for i, packet in video_packets {
    let duration = if i + 1 < video_packets.length() {
      let gap = (video_packets[i + 1].dts - packet.dts) * 90L
      if gap > 0L {
        gap
      } else {
        fallback_duration
      }
    } else {
      last_gap
    }
    let cts = (packet.pts - packet.dts) * 90L
    if duration > 2147483647L || cts < -2147483648L || cts > 2147483647L {
      return Err("remux: FLV video timestamp exceeds 32-bit range")
    }
    if mux.write_video(
      packet.data,
      duration=duration.to_int(),
      keyframe=packet.keyframe,
      cts=cts.to_int(),
    )
      is Err(e) {
      return Err(e)
    }
    if i + 1 < video_packets.length() {
      last_gap = duration
    }
  }
  for packet in audio_packets {
    let duration = match audio_codec {
      "aac" => 1024
      "opus" => {
        let parsed = match @opus_shared.opus_parse_packet(packet.data) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid Opus packet: \{e}")
        }
        parsed.total_samples()
      }
      _ => {
        let hdr = match
          @libavcodec.avpriv_mpegaudio_decode_header(
            flv_mp4_be32(packet.data),
          ) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid FLV MP3 frame")
        }
        if hdr.layer == 1 {
          384
        } else if hdr.layer == 2 {
          1152
        } else if hdr.lsf != 0 {
          576
        } else {
          1152
        }
      }
    }
    if mux.write_audio(packet.data, duration~) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}
///|
/// Samples per MP3 frame from its header.
fn flv_mp4_mp3_samples(data : Bytes) -> Result[Int32, String] {
  let hdr = match
    @libavcodec.avpriv_mpegaudio_decode_header(flv_mp4_be32(data)) {
    Ok(v) => v
    Err(_) => return Err("remux: invalid FLV MP3 frame")
  }
  Ok(
    if hdr.layer == 1 {
      384
    } else if hdr.layer == 2 {
      1152
    } else if hdr.lsf != 0 {
      576
    } else {
      1152
    },
  )
}

///|
/// Stream-copy an audio-only FLV (AAC/MP3/Opus) into MP4.
fn flv_audio_only_to_mp4(data : Bytes) -> Result[Bytes, String] {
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
  match track.codec {
    "aac" => {
      let asc = match track.extradata {
        Some(v) => v
        None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
      }
      let config = asc
      let entry = mp4_av_aac_entry(track.sample_rate, track.channels, config~)
      let mux = match
        mp4_audio_muxer_new(
          entry,
          track.sample_rate,
          track.channels,
          priming=track.priming,
          language="und",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        if mux.write_packet(payload, duration=1024) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "mp3" => {
      let mux = match
        mp4_mp3_muxer_new(
          track.sample_rate,
          channels=track.channels,
          language="und",
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        let duration = match flv_mp4_mp3_samples(payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if mux.write_packet(payload, duration~) is Err(e) {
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
        mp4_opus_muxer_new(
          channels=parsed.channels,
          pre_skip=pre_skip,
          input_sample_rate=input_rate,
          timescale=48000,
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
        "remux: MP4 supports only AAC, MP3 and Opus audio from FLV, found \{other}",
      )
  }
}

///|
/// Normalize the FLV video codec configuration for the MP4 sample entry.
fn flv_mp4_video_config(
  video : FlvVideoStream,
  video_codec : String,
) -> Result[Bytes, String] {
  if video_codec == "vp9" {
    if video.extradata.length() == 0 {
      Ok(Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0]))
    } else if video.extradata.length() == 4 {
      let e = video.extradata
      Ok(
        Bytes::from_array([
          e[0], 0, 0, 0, e[1], e[2], e[3], 2, 2, 2, 0, 0,
        ]),
      )
    } else if video.extradata.length() >= 8 {
      Ok(video.extradata)
    } else {
      Err("remux: FLV VP9 track has an invalid vpcC")
    }
  } else if video_codec == "av1" {
    if video.extradata.length() < 4 || av1c_parse(video.extradata) is None {
      return Err("remux: FLV AV1 track has an invalid av1C")
    }
    Ok(video.extradata)
  } else {
    Ok(video.extradata)
  }
}

///|
/// Stream-copy a video-only Enhanced FLV (H.264/HEVC/VP9/AV1) into MP4.
/// The single-track writers do not carry FLV onMetaData tags.
fn flv_video_only_to_mp4(
  file : FlvFile,
  video : FlvVideoStream,
  video_codec : String,
  width : Int32,
  height : Int32,
  config : Bytes,
) -> Result[Bytes, String] {
  let video_packets : Array[FlvPacket] = []
  for packet in file.packets {
    if packet.stream == 0 {
      video_packets.push(packet)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: FLV video track has no packets")
  }
  let fallback_duration = if video.frame_rate_num > 0 &&
    video.frame_rate_den > 0 {
    let d = @libavutil.av_rescale(
      video.frame_rate_den.to_int64(),
      90000L,
      video.frame_rate_num.to_int64(),
    )
    if d > 0L {
      d
    } else {
      3000L
    }
  } else {
    3000L
  }
  let durations : Array[Int32] = []
  let keys : Array[Bool] = []
  let cts_values : Array[Int32] = []
  let mut last_gap = fallback_duration
  for i, packet in video_packets {
    let duration = if i + 1 < video_packets.length() {
      let gap = (video_packets[i + 1].dts - packet.dts) * 90L
      if gap > 0L {
        gap
      } else {
        fallback_duration
      }
    } else {
      last_gap
    }
    let cts = (packet.pts - packet.dts) * 90L
    if duration > 2147483647L || cts < -2147483648L || cts > 2147483647L {
      return Err("remux: FLV video timestamp exceeds 32-bit range")
    }
    durations.push(duration.to_int())
    keys.push(packet.keyframe)
    cts_values.push(cts.to_int())
    if i + 1 < video_packets.length() {
      last_gap = duration
    }
  }
  match video_codec {
    "h264" => {
      let mux = match
        mp4_h264_muxer_new(width, height, config, timescale=90000) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, packet in video_packets {
        if mux.write_packet(
          packet.data,
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "hevc" => {
      let mux = match
        mp4_hevc_muxer_new(width, height, config, timescale=90000) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, packet in video_packets {
        if mux.write_packet(
          packet.data,
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "vp9" => {
      let mux = match
        mp4_vp9_muxer_new(width, height, config, timescale=90000) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, packet in video_packets {
        if mux.write_packet(
          packet.data,
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    _ => {
      let mux = match
        mp4_av1_muxer_new(width, height, config, timescale=90000) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, packet in video_packets {
        if mux.write_packet(
          packet.data,
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
  }
}
