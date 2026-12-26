///|
/// FLV to WebM stream-copy remux: Enhanced FLV VP9/AV1 video plus optional
/// Opus audio. Coded samples, keyframes, the AV1 av1C CodecPrivate and the
/// Opus pre-skip are preserved; FLV onMetaData tags are not carried.

///|
/// Stream-copy an Enhanced FLV file (VP9/AV1 + optional Opus, or audio-only
/// Opus) into WebM.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn av_flv_to_webm(data : Bytes) -> Result[Bytes, String] {
  let file = match av_flv_open(data) {
    Ok(v) => v
    Err("flv: no video track") => return flv_audio_only_to_webm(data)
    Err(e) => return Err(e)
  }
  let video = match file.video {
    Some(v) => v
    None => return Err("remux: FLV has no video track")
  }
  let video_codec = match video.codec {
    "vp9" | "av1" => video.codec
    other =>
      return Err(
        "remux: WebM supports only VP9 and AV1 video, found \{other}",
      )
  }
  let width = video.width
  let height = video.height
  if width <= 0 || height <= 0 {
    return Err("remux: FLV video track has no dimensions")
  }
  let av1c = if video_codec == "av1" {
    if video.extradata.length() < 4 || av1c_parse(video.extradata) is None {
      return Err("remux: FLV AV1 track has an invalid av1C")
    }
    video.extradata
  } else {
    b""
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
  let mut channels = 0
  let mut pre_skip = 0
  if audio is Some(track) {
    if track.codec != "opus" {
      return Err("remux: WebM supports only Opus audio, found \{track.codec}")
    }
    if audio_packets.length() == 0 {
      return Err("remux: FLV audio track has no packets")
    }
    let extra = match track.extradata {
      Some(v) => v
      None => return Err("remux: FLV Opus track has no OpusHead")
    }
    let (ch, ps) = match opus_head_parse(extra) {
      Some((c, p, _)) => (c, p)
      None => return Err("remux: FLV Opus track has no valid OpusHead")
    }
    channels = ch
    pre_skip = if ps > 0 { ps } else { track.priming }
    if channels < 1 || channels > 2 {
      return Err("remux: WebM Opus supports only mono or stereo audio")
    }
  }
  let fallback_duration = if video.frame_rate_num > 0 &&
    video.frame_rate_den > 0 {
    let d = @libavutil.av_rescale(
      video.frame_rate_den.to_int64(),
      1000L,
      video.frame_rate_num.to_int64(),
    )
    if d > 0L && d <= 2147483647L {
      d.to_int()
    } else {
      40
    }
  } else {
    40
  }
  let durations : Array[Int32] = []
  let mut last_duration = fallback_duration
  for i in 0..<video_packets.length() {
    let duration = if i + 1 < video_packets.length() {
      let gap = video_packets[i + 1].pts - video_packets[i].pts
      if gap > 0L && gap <= 2147483647L {
        gap.to_int()
      } else {
        fallback_duration
      }
    } else {
      last_duration
    }
    durations.push(duration)
    if i + 1 < video_packets.length() {
      last_duration = duration
    }
  }
  match audio {
    None =>
      if video_codec == "vp9" {
        let mux = match webm_vp9_muxer_new(width, height) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for i, packet in video_packets {
          if mux.write_packet(
            packet.data,
            duration=durations[i],
            keyframe=packet.keyframe,
          )
            is Err(e) {
            return Err(e)
          }
        }
        Ok(mux.finish())
      } else {
        let mux = match webm_av1_muxer_new(width, height, av1c) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for i, packet in video_packets {
          if mux.write_packet(
            packet.data,
            duration=durations[i],
            keyframe=packet.keyframe,
          )
            is Err(e) {
            return Err(e)
          }
        }
        Ok(mux.finish())
      }
    Some(_) => {
      let mux = match
        webm_av_muxer_new(
          width,
          height,
          channels~,
          pre_skip~,
          video_codec~,
          av1c~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, packet in video_packets {
        if packet.pts < 0L {
          return Err("remux: FLV video timestamp is negative")
        }
        if mux.write_video(
          packet.data,
          packet.pts,
          durations[i],
          keyframe=packet.keyframe,
        )
          is Err(e) {
          return Err(e)
        }
      }
      for packet in audio_packets {
        if packet.pts < 0L {
          return Err("remux: FLV audio timestamp is negative")
        }
        let parsed = match @opus_shared.opus_parse_packet(packet.data) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid Opus packet: \{e}")
        }
        let duration_ms = @libavutil.av_rescale(
          parsed.total_samples().to_int64(),
          1000L,
          48000L,
        )
        let duration = if duration_ms > 0L && duration_ms <= 2147483647L {
          duration_ms.to_int()
        } else {
          1
        }
        if mux.write_audio(packet.data, packet.pts, duration) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
  }
}
///|
/// Stream-copy an audio-only Enhanced FLV Opus file into WebM.
fn flv_audio_only_to_webm(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flv_audio_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if track.codec != "opus" {
    return Err(
      "remux: WebM supports only Opus audio, found \{track.codec}",
    )
  }
  if track.packets.length() == 0 {
    return Err("remux: FLV audio track has no packets")
  }
  let extra = match track.extradata {
    Some(v) => v
    None => return Err("remux: FLV Opus track has no OpusHead")
  }
  let head = match @libavcodec.opus_parse_head(extra) {
    Ok(v) => v
    Err(_) => return Err("remux: FLV Opus track has no valid OpusHead")
  }
  if head.channels < 1 || head.channels > 2 {
    return Err("remux: WebM Opus supports only mono or stereo audio")
  }
  let channels = head.channels
  let pre_skip = if head.pre_skip > 0 { head.pre_skip } else { track.priming }
  let input_rate = if head.input_sample_rate > 0U {
    head.input_sample_rate.reinterpret_as_int()
  } else {
    48000
  }
  let mux = match
    webm_opus_muxer_new(
      channels~,
      pre_skip~,
      input_sample_rate=input_rate,
      doctype="webm",
      language="und",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut total = 0L
  for packet in track.packets {
    let payload = data[packet.pos:packet.pos + packet.size].to_owned()
    let parsed = match @opus_shared.opus_parse_packet(payload) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    total += parsed.total_samples().to_int64()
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
