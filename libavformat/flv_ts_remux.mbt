///|
/// FLV to MPEG-TS stream-copy remux: one H.264/HEVC video track plus
/// optional AAC, MP3 or Opus audio. Video samples are converted from FLV's
/// length-prefixed layout to Annex B, AAC access units are wrapped in ADTS,
/// Opus packets become DVB Opus access units, and B-frame PTS/DTS and the
/// 1.4 s MPEG-TS lead-in are preserved.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn flv_ts_be32(data : Bytes) -> UInt32 {
  if data.length() < 4 {
    return 0U
  }
  (data[0].to_uint() << 24) |
  (data[1].to_uint() << 16) |
  (data[2].to_uint() << 8) |
  data[3].to_uint()
}

///|
/// Stream-copy an FLV file (H.264/HEVC + optional AAC/MP3/Opus, or
/// audio-only AAC/MP3/Opus) into MPEG-TS.
pub fn av_flv_to_mpegts(data : Bytes) -> Result[Bytes, String] {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err("flv: no video track") => return flv_audio_only_to_mpegts(data)
    Err(e) => return Err(e)
  }
  let video = match file.video {
    Some(v) => v
    None => return Err("remux: FLV has no video track")
  }
  let video_codec = match video.codec {
    "h264" | "hevc" => video.codec
    other =>
      return Err(
        "remux: MPEG-TS supports only H.264 and HEVC video from FLV, found \{other}",
      )
  }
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
  let audio = file.audio
  let mut audio_codec = ""
  let mut audio_stream_type = 0
  let mut aac_rate = 0
  let mut aac_channels = 0
  let mut aac_object_type = 2
  let mut opus_channels = 0
  if audio is Some(track) {
    if audio_packets.length() == 0 {
      return Err("remux: FLV audio track has no packets")
    }
    if track.sample_rate <= 0 || track.channels < 1 || track.channels > 7 {
      return Err("remux: invalid FLV audio parameters")
    }
    match track.codec {
      "aac" => {
        let asc = match track.extradata {
          Some(v) => v
          None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
        }
        let cfg = match @patented_format_decode.aac_container_config(asc) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid FLV AAC AudioSpecificConfig")
        }
        audio_codec = "aac"
        audio_stream_type = 0x0F
        aac_rate = if cfg.sample_rate > 0 {
          cfg.sample_rate
        } else {
          track.sample_rate
        }
        aac_channels = if cfg.channels > 0 {
          cfg.channels
        } else {
          track.channels
        }
        aac_object_type = cfg.object_type
      }
      "mp3" => {
        let word = flv_ts_be32(audio_packets[0].data)
        if !@libavcodec.ff_mpa_check_header(word) {
          return Err("remux: invalid FLV MP3 frame")
        }
        let info = match @libavcodec.ff_mpa_decode_header(word) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid FLV MP3 frame")
        }
        if info.codec != "mp3" {
          return Err("remux: MPEG-TS FLV MPEG-audio track is not Layer III")
        }
        audio_codec = "mp3"
        audio_stream_type = if info.sample_rate < 32000 { 0x04 } else { 0x03 }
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
        audio_codec = "opus"
        audio_stream_type = 0x06
        opus_channels = parsed.channels
      }
      other =>
        return Err(
          "remux: MPEG-TS supports only AAC, MP3 and Opus audio from FLV, found \{other}",
        )
    }
  }
  let video_stream_type = if video_codec == "hevc" { 0x24 } else { 0x1B }
  let has_audio = match audio {
    Some(_) => true
    None => false
  }
  let base = ts_muxer_new(
    video_stream_type~,
    audio_stream_type~,
    audio=has_audio,
    audio_registration=if audio_codec == "opus" { b"Opus" } else { b"" },
  )
  let mux = if audio_codec == "opus" {
    { ..base, audio_opus_config: Some(opus_channels) }
  } else {
    base
  }
  if audio_codec == "aac" &&
    mux.enable_adts(aac_rate, aac_channels, object_type=aac_object_type) is Err(e) {
    return Err(e)
  }
  let opus_units : Array[Bytes] = []
  if audio_codec == "opus" {
    let priming = match audio {
      Some(track) => track.priming
      None => 0
    }
    let mut skip = priming
    let mut total = 0L
    for packet in audio_packets {
      let parsed = match @opus_shared.opus_parse_packet(packet.data) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid Opus packet: \{e}")
      }
      let samples = parsed.total_samples()
      total += samples.to_int64()
      let start_trim = skip.min(samples)
      skip -= start_trim
      opus_units.push(ts_opus_access_unit(packet.data, start_trim, 0))
    }
    if total <= priming.to_int64() {
      return Err("remux: FLV Opus stream has no presentation samples")
    }
  }
  // Use one lead-in shift matching the 1.4 s default TS offset.
  let mut earliest = video_packets[0].dts * 90L
  if audio is Some(_) {
    let astart = audio_packets[0].pts * 90L
    if astart < earliest {
      earliest = astart
    }
  }
  let offset = 126000L - earliest
  let mut audio_index = 0
  for packet in file.packets {
    if packet.stream == 0 {
      let converted = match video_codec {
        "hevc" => hls_hevc_annexb(video.extradata, packet.data)
        _ => hls_h264_annexb(video.extradata, packet.data)
      }
      let unit = match converted {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let pts = packet.pts * 90L + offset
      let dts = packet.dts * 90L + offset
      mux.write_video(pts, unit, dts=dts)
    } else if packet.stream == 1 {
      let payload = if audio_codec == "opus" {
        let unit = opus_units[audio_index]
        audio_index += 1
        unit
      } else {
        packet.data
      }
      mux.write_audio(packet.pts * 90L + offset, payload)
    }
  }
  Ok(mux.finish())
}
///|
/// Stream-copy an audio-only FLV (AAC/MP3/Opus) into MPEG-TS.
fn flv_audio_only_to_mpegts(data : Bytes) -> Result[Bytes, String] {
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
  let mut earliest = track.packets[0].pts
  for packet in track.packets {
    if packet.pts < earliest {
      earliest = packet.pts
    }
  }
  let offset = -earliest * 90L
  match track.codec {
    "aac" => {
      let asc = match track.extradata {
        Some(v) => v
        None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
      }
      let cfg = match @patented_format_decode.aac_container_config(asc) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid FLV AAC AudioSpecificConfig")
      }
      let rate = if cfg.sample_rate > 0 {
        cfg.sample_rate
      } else {
        track.sample_rate
      }
      let channels = if cfg.channels > 0 { cfg.channels } else { track.channels }
      let mux = ts_muxer_new(video=false, audio_stream_type=0x0F)
      if mux.enable_adts(rate, channels, object_type=cfg.object_type) is Err(e) {
        return Err(e)
      }
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        mux.write_audio(packet.pts * 90L + offset, payload)
      }
      Ok(mux.finish_with_probe_padding())
    }
    "mp3" => {
      let first = track.packets[0]
      let word = flv_ts_be32(data[first.pos:first.pos + first.size].to_owned())
      if !@libavcodec.ff_mpa_check_header(word) {
        return Err("remux: invalid FLV MP3 frame")
      }
      let info = match @libavcodec.ff_mpa_decode_header(word) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid FLV MP3 frame")
      }
      if info.codec != "mp3" {
        return Err("remux: MPEG-TS FLV MPEG-audio track is not Layer III")
      }
      let stream_type = if info.sample_rate < 32000 { 0x04 } else { 0x03 }
      let mux = ts_muxer_new(video=false, audio_stream_type=stream_type)
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        mux.write_audio(packet.pts * 90L + offset, payload)
      }
      Ok(mux.finish_with_probe_padding())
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
      let packets : Array[Bytes] = []
      let mut total = 0L
      for packet in track.packets {
        let payload = data[packet.pos:packet.pos + packet.size].to_owned()
        let parsed_packet = match @opus_shared.opus_parse_packet(payload) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid Opus packet: \{e}")
        }
        total += parsed_packet.total_samples().to_int64()
        packets.push(payload)
      }
      let valid = total - pre_skip.to_int64()
      if valid <= 0L {
        return Err("remux: FLV Opus stream has no presentation samples")
      }
      av_ts_mux_opus(packets, parsed.channels, pre_skip, valid)
    }
    other =>
      return Err(
        "remux: MPEG-TS supports only AAC, MP3 and Opus audio from FLV, found \{other}",
      )
  }
}
