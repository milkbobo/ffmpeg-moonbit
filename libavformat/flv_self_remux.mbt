///|
/// FLV in-place stream-copy remux: H.264/HEVC/VP9/AV1 video plus optional
/// mono/stereo AAC/MP3/Opus audio, or audio-only AAC/MP3/Opus. Packets,
/// composition offsets and onMetaData tags are preserved.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn flv_self_audio_duration(
  codec : String,
  payload : Bytes,
  sample_rate : Int32,
) -> Result[Int32, String] {
  let samples = match codec {
    "aac" => 1024
    "opus" =>
      match @opus_shared.opus_parse_packet(payload) {
        Ok(v) => v.total_samples()
        Err(e) => return Err("remux: invalid Opus packet: \{e}")
      }
    _ =>
      match flv_mp4_mp3_samples(payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
  }
  let duration = @libavutil.av_rescale(
    samples.to_int64(),
    1000L,
    sample_rate.to_int64(),
  )
  Ok(if duration > 0L { duration.to_int() } else { 1 })
}

///|
/// Stream-copy an audio-only FLV (AAC/MP3/Opus) into FLV.
fn flv_audio_only_self_remux(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flv_audio_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if track.sample_rate <= 0 || track.channels < 1 || track.channels > 2 {
    return Err("remux: FLV audio supports only mono or stereo audio")
  }
  if track.packets.length() == 0 {
    return Err("remux: FLV audio track has no packets")
  }
  let (audio_codec, aac_asc, opus_head) = match track.codec {
    "aac" => {
      let asc = match track.extradata {
        Some(v) => v
        None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
      }
      ("aac", asc, b"")
    }
    "mp3" => ("mp3", b"", b"")
    "opus" => {
      let head = match track.extradata {
        Some(v) => v
        None => return Err("remux: FLV Opus track has no OpusHead")
      }
      ("opus", b"", head)
    }
    other =>
      return Err(
        "remux: FLV supports only AAC, MP3 and Opus audio, found \{other}",
      )
  }
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  for packet in track.packets {
    if packet.pts < 0L || packet.pts > 0x7fffffffL {
      return Err("remux: FLV audio timestamp out of range")
    }
    let payload = data[packet.pos:packet.pos + packet.size].to_owned()
    let duration = match
      flv_self_audio_duration(audio_codec, payload, track.sample_rate) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    events.push({
      time_ms: packet.pts,
      pts_ms: packet.pts,
      duration_ms: duration,
      keyframe: true,
      data: payload,
      is_video: false,
      order,
    })
    order += 1
  }
  flv_remux_finish_audio_only(
    track.sample_rate,
    track.channels,
    aac_asc,
    audio_codec,
    events,
    opus_head~,
  )
}

///|
/// Stream-copy an FLV file (H.264/HEVC/VP9/AV1 + AAC/MP3/Opus, audio-only
/// AAC/MP3/Opus, or video-only H.264/HEVC/VP9/AV1) into FLV.
pub fn av_flv_remux(data : Bytes) -> Result[Bytes, String] {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err("flv: no video track") => return flv_audio_only_self_remux(data)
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
        "remux: FLV output supports only H.264, HEVC, VP9 and AV1 video, found \{other}",
      )
  }
  let config : Bytes = if video_codec == "vp9" {
    if video.extradata.length() >= 8 {
      video.extradata
    } else if video.extradata.length() == 4 {
      let v = video.extradata
      Bytes::from_array([v[0], 0, 0, 0, v[1], v[2], v[3], 2, 2, 2, 0, 0])
    } else if video.extradata.length() == 0 {
      Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0])
    } else {
      return Err("remux: FLV VP9 track has an invalid vpcC")
    }
  } else if video_codec == "av1" {
    if video.extradata.length() < 4 {
      return Err("remux: FLV AV1 track has an invalid av1C")
    }
    video.extradata
  } else {
    video.extradata
  }
  let video_params = codec_parameters_from_extradata(
    video.codec,
    Some(config),
    video.width,
    video.height,
    0,
    0,
  )
  let width = video_params.width
  let height = video_params.height
  if width <= 0 || height <= 0 {
    return Err("remux: FLV video track has no dimensions")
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
  let mut sample_rate = 0
  let mut channels = 2
  let mut aac_asc : Bytes = b""
  let mut opus_head : Bytes = b""
  let mut audio_codec = "aac"
  if file.audio is Some(track) {
    if audio_packets.length() == 0 {
      return Err("remux: FLV audio track has no packets")
    }
    sample_rate = track.sample_rate
    channels = track.channels
    if sample_rate <= 0 || channels < 1 || channels > 2 {
      return Err("remux: FLV audio supports only mono or stereo audio")
    }
    match track.codec {
      "aac" => {
        let asc = match track.extradata {
          Some(v) => v
          None => return Err("remux: FLV AAC track has no AudioSpecificConfig")
        }
        audio_codec = "aac"
        aac_asc = asc
      }
      "mp3" => audio_codec = "mp3"
      "opus" => {
        let head = match track.extradata {
          Some(v) => v
          None => return Err("remux: FLV Opus track has no OpusHead")
        }
        audio_codec = "opus"
        opus_head = head
      }
      other =>
        return Err(
          "remux: FLV supports only AAC, MP3 and Opus audio, found \{other}",
        )
    }
  }
  let fallback_ms = if video.frame_rate_num > 0 && video.frame_rate_den > 0 {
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
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  let mut last_gap = fallback_ms
  let n = video_packets.length()
  for i in 0..<n {
    let packet = video_packets[i]
    let duration = if i + 1 < n {
      let gap = video_packets[i + 1].dts - packet.dts
      if gap > 0L && gap <= 2147483647L {
        gap.to_int()
      } else {
        fallback_ms
      }
    } else {
      last_gap
    }
    if i + 1 < n {
      last_gap = duration
    }
    if packet.dts < 0L ||
      packet.dts > 0x7fffffffL ||
      packet.pts < 0L ||
      packet.pts > 0x7fffffffL {
      return Err("remux: FLV video timestamp out of range")
    }
    events.push({
      time_ms: packet.dts,
      pts_ms: packet.pts,
      duration_ms: duration,
      keyframe: packet.keyframe,
      data: packet.data,
      is_video: true,
      order,
    })
    order += 1
  }
  for packet in audio_packets {
    if packet.pts < 0L || packet.pts > 0x7fffffffL {
      return Err("remux: FLV audio timestamp out of range")
    }
    let duration = match
      flv_self_audio_duration(audio_codec, packet.data, sample_rate) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    events.push({
      time_ms: packet.pts,
      pts_ms: packet.pts,
      duration_ms: duration,
      keyframe: true,
      data: packet.data,
      is_video: false,
      order,
    })
    order += 1
  }
  let (fps_num, fps_den) = if video.frame_rate_num > 0 &&
    video.frame_rate_den > 0 {
    (video.frame_rate_num, video.frame_rate_den)
  } else {
    (0, 1)
  }
  flv_remux_finish(
    width,
    height,
    config,
    video_codec,
    fps_num,
    fps_den,
    sample_rate,
    channels,
    aac_asc,
    audio_codec,
    file.metadata,
    events,
    opus_head~,
  )
}
