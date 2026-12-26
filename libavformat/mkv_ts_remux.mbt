///|
/// Matroska/WebM to MPEG-TS stream-copy remux: one H.264/HEVC video track
/// plus optional one AAC, AC-3, E-AC-3, MP3 or Opus audio track. Video
/// samples are converted from the length-prefixed layout to Annex B with
/// parameter sets, AAC access units are wrapped in ADTS, Opus uses DVB
/// access units with start/end trims, and B-frame PTS/DTS with the 1.4 s
/// MPEG-TS lead-in are preserved. AAC priming and trailing padding cannot be
/// represented in ADTS and stay in the copied frames.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct MkvTsEvent {
  /// DTS for video, PTS for audio (90 kHz, including the lead-in offset).
  time : Int64
  pts : Int64
  is_video : Bool
  data : Bytes
  order : Int32
}

///|
priv struct MkvTsAudioPlan {
  codec : String
  stream_type : Int32
  registration : Bytes
  opus_channels : Int32
  adts_rate : Int32
  adts_channels : Int32
  adts_object_type : Int32
  opus_pre_skip : Int32
  opus_discard : Int32
  opus_total : Int64
  opus_samples : Array[Int32]
}

///|
fn mkv_ts_select(source : MatroskaHeader) -> Result[(Int32, Int32), String] {
  let mut video = -1
  let mut audio = -1
  for i, track in source.tracks {
    if track.track_type == 1UL {
      if video >= 0 {
        return Err("remux: MPEG-TS supports only one video track")
      }
      video = i
    } else if track.track_type == 2UL {
      if audio >= 0 {
        return Err("remux: MPEG-TS supports only one audio track")
      }
      audio = i
    } else {
      return Err("remux: MPEG-TS supports only video and audio tracks")
    }
  }
  if video < 0 {
    return Err("remux: Matroska has no video track")
  }
  Ok((video, audio))
}

///|
fn mkv_ts_video_config(track : MkvTrack) -> Result[(String, Bytes), String] {
  match track.codec_id {
    Some("V_MPEG4/ISO/AVC") =>
      match track.codec_priv {
        Some(v) => Ok(("h264", v))
        None => Err("remux: Matroska H.264 track has no avcC")
      }
    Some("V_MPEGH/ISO/HEVC") =>
      match track.codec_priv {
        Some(v) => Ok(("hevc", v))
        None => Err("remux: Matroska HEVC track has no hvcC")
      }
    Some(other) =>
      Err(
        "remux: MPEG-TS supports only H.264 and HEVC video, found \{other}",
      )
    None => Err("remux: Matroska video track has no codec id")
  }
}

///|
fn mkv_ts_audio_plan(
  track : MkvTrack,
  audio_packets : Array[MkvPacket],
  last_discard_ns : Int64,
) -> Result[MkvTsAudioPlan, String] {
  let empty : Array[Int32] = []
  match track.codec_id {
    Some("A_AAC") => {
      let asc = match track.codec_priv {
        Some(v) => v
        None =>
          return Err("remux: Matroska AAC track has no AudioSpecificConfig")
      }
      let cfg = match @patented_format_decode.aac_container_config(asc) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid Matroska AAC AudioSpecificConfig")
      }
      let rate = if cfg.sample_rate > 0 {
        cfg.sample_rate
      } else {
        track.audio.samplerate.to_int()
      }
      let channels = if cfg.channels > 0 {
        cfg.channels
      } else {
        track.audio.channels.to_int()
      }
      if rate <= 0 || channels < 1 || channels > 7 {
        return Err("remux: invalid Matroska AAC parameters")
      }
      Ok({
        codec: "aac",
        stream_type: 0x0F,
        registration: b"",
        opus_channels: 0,
        adts_rate: rate,
        adts_channels: channels,
        adts_object_type: cfg.object_type,
        opus_pre_skip: 0,
        opus_discard: 0,
        opus_total: 0L,
        opus_samples: empty,
      })
    }
    Some("A_AC3") =>
      Ok({
        codec: "ac3",
        stream_type: 0x81,
        registration: b"",
        opus_channels: 0,
        adts_rate: 0,
        adts_channels: 0,
        adts_object_type: 2,
        opus_pre_skip: 0,
        opus_discard: 0,
        opus_total: 0L,
        opus_samples: empty,
      })
    Some("A_EAC3") =>
      Ok({
        codec: "eac3",
        stream_type: 0x87,
        registration: b"",
        opus_channels: 0,
        adts_rate: 0,
        adts_channels: 0,
        adts_object_type: 2,
        opus_pre_skip: 0,
        opus_discard: 0,
        opus_total: 0L,
        opus_samples: empty,
      })
    Some("A_MPEG/L3") => {
      if audio_packets.length() == 0 {
        return Err("remux: Matroska audio track has no packets")
      }
      let word = mkv_mp4_be32(audio_packets[0].data)
      if !@libavcodec.ff_mpa_check_header(word) {
        return Err("remux: invalid Matroska MP3 frame")
      }
      let info = match @libavcodec.ff_mpa_decode_header(word) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid Matroska MP3 frame")
      }
      if info.codec != "mp3" {
        return Err("remux: MPEG-TS Matroska MPEG-audio track is not Layer III")
      }
      let stream_type = if info.sample_rate < 32000 { 0x04 } else { 0x03 }
      Ok({
        codec: "mp3",
        stream_type,
        registration: b"",
        opus_channels: 0,
        adts_rate: 0,
        adts_channels: 0,
        adts_object_type: 2,
        opus_pre_skip: 0,
        opus_discard: 0,
        opus_total: 0L,
        opus_samples: empty,
      })
    }
    Some("A_OPUS") => {
      let extra = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska Opus track has no OpusHead")
      }
      let head = match @libavcodec.opus_parse_head(extra) {
        Ok(v) => v
        Err(_) => return Err("remux: Matroska Opus track has no valid OpusHead")
      }
      if head.channels < 1 || head.channels > 2 {
        return Err("remux: MPEG-TS Opus supports only mono or stereo audio")
      }
      if audio_packets.length() == 0 {
        return Err("remux: Matroska audio track has no packets")
      }
      let samples : Array[Int32] = []
      let mut total = 0L
      for packet in audio_packets {
        let parsed = match @opus_shared.opus_parse_packet(packet.data) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid Opus packet: \{e}")
        }
        let n = parsed.total_samples()
        samples.push(n)
        total += n.to_int64()
      }
      let pre_skip = mkv_mp4_ns_to_samples(
        track.codec_delay.reinterpret_as_int64(),
        48000,
      )
      let discard = mkv_mp4_ns_to_samples(last_discard_ns, 48000)
      if total <= pre_skip.to_int64() + discard.to_int64() {
        return Err("remux: Matroska Opus track has no presentation samples")
      }
      Ok({
        codec: "opus",
        stream_type: 0x06,
        registration: b"Opus",
        opus_channels: head.channels,
        adts_rate: 0,
        adts_channels: 0,
        adts_object_type: 2,
        opus_pre_skip: pre_skip,
        opus_discard: discard,
        opus_total: total,
        opus_samples: samples,
      })
    }
    Some(other) =>
      Err(
        "remux: MPEG-TS supports only AAC, AC-3, E-AC-3, MP3 and Opus audio, found \{other}",
      )
    None => Err("remux: Matroska audio track has no codec id")
  }
}

///|
/// Stream-copy a Matroska/WebM file with one H.264/HEVC video track and
/// optional one AAC/AC-3/E-AC-3/MP3/Opus audio track, or a single audio-only
/// AAC/AC-3/E-AC-3/MP3/Opus track, into MPEG-TS.
pub fn av_matroska_to_mpegts(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.tracks.length() == 1 && source.tracks[0].track_type == 2UL {
    return mkv_audio_only_to_mpegts(source, 0)
  }
  let (vi, ai) = match mkv_ts_select(source) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video = source.tracks[vi]
  let (video_codec, config) = match mkv_ts_video_config(video) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video_packets : Array[MkvPacket] = []
  let audio_packets : Array[MkvPacket] = []
  let mut last_discard_ns = 0L
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if ai >= 0 && packet.stream_index == ai {
      audio_packets.push(packet)
      last_discard_ns = packet.discard_padding
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: Matroska video track has no packets")
  }
  let mut audio_plan : MkvTsAudioPlan? = None
  if ai >= 0 {
    if audio_packets.length() == 0 {
      return Err("remux: Matroska audio track has no packets")
    }
    audio_plan = Some(
      match
        mkv_ts_audio_plan(source.tracks[ai], audio_packets, last_discard_ns) {
        Ok(v) => v
        Err(e) => return Err(e)
      },
    )
  }
  let video_stream_type = if video_codec == "hevc" { 0x24 } else { 0x1B }
  let mut audio_stream_type = 0
  let mut registration : Bytes = b""
  let mut audio_language = ""
  let mut opus_channels : Int32? = None
  match audio_plan {
    Some(plan) => {
      audio_stream_type = plan.stream_type
      registration = plan.registration
      if plan.codec == "opus" {
        opus_channels = Some(plan.opus_channels)
      } else {
        let lang = source.tracks[ai].language
        if lang != "und" {
          audio_language = lang
        }
      }
    }
    None => ()
  }
  let has_audio = match audio_plan {
    Some(_) => true
    None => false
  }
  let base = ts_muxer_new(
    video_stream_type~,
    audio_stream_type~,
    audio=has_audio,
    audio_registration=registration,
    audio_language~,
  )
  let mux = { ..base, audio_opus_config: opus_channels }
  match audio_plan {
    Some(plan) =>
      if plan.codec == "aac" &&
        mux.enable_adts(
          plan.adts_rate,
          plan.adts_channels,
          object_type=plan.adts_object_type,
        )
        is Err(e) {
        return Err(e)
      }
    None => ()
  }
  let fallback_duration = if video.default_duration > 0UL {
    let d = @libavutil.av_rescale(
      video.default_duration.reinterpret_as_int64(),
      90000L,
      1000000000L,
    )
    if d > 0L {
      d
    } else {
      3000L
    }
  } else if video.video.frame_rate > 0.0 {
    let d = (90000.0 / video.video.frame_rate).round().to_int64()
    if d > 0L {
      d
    } else {
      3000L
    }
  } else {
    3000L
  }
  let durations = mkv_mp4_video_pts_durations(
    video_packets,
    source.time_scale,
    fallback_duration,
  )
  let mut earliest = 0L
  if ai >= 0 && audio_packets.length() > 0 && audio_packets[0].pts >= 0L {
    let astart = mkv_mp4_90k(audio_packets[0].pts, source.time_scale)
    if astart < earliest {
      earliest = astart
    }
  }
  let offset = 126000L - earliest
  let events : Array[MkvTsEvent] = []
  let mut order = 0
  let mut dts90 = 0L
  for packet in video_packets {
    let converted = match video_codec {
      "hevc" => hls_hevc_annexb(config, packet.data)
      _ => hls_h264_annexb(config, packet.data)
    }
    let unit = match converted {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let pts90 = if packet.pts >= 0L {
      mkv_mp4_90k(packet.pts, source.time_scale)
    } else {
      dts90
    }
    let duration = match durations.get(packet.pts) {
      Some(d) => d
      None => fallback_duration
    }
    let duration = if duration > 0L { duration } else { fallback_duration }
    events.push({
      time: dts90 + offset,
      pts: pts90 + offset,
      is_video: true,
      data: unit,
      order,
    })
    order += 1
    dts90 = dts90 + duration
  }
  match audio_plan {
    Some(plan) => {
      let mut skip = plan.opus_pre_skip
      let valid_end = plan.opus_total - plan.opus_discard.to_int64()
      let mut sample_offset = 0L
      for i, packet in audio_packets {
        let pts = if packet.pts >= 0L {
          mkv_mp4_90k(packet.pts, source.time_scale) + offset
        } else {
          offset
        }
        let payload = if plan.codec == "opus" {
          let samples = plan.opus_samples[i]
          let start_trim = skip.min(samples)
          let stop = sample_offset + samples.to_int64()
          let end_trim = (stop - valid_end).max(0L).to_int()
          skip -= start_trim
          sample_offset = stop
          ts_opus_access_unit(packet.data, start_trim, end_trim)
        } else {
          packet.data
        }
        events.push({
          time: pts,
          pts,
          is_video: false,
          data: payload,
          order,
        })
        order += 1
      }
    }
    None => ()
  }
  events.sort_by((a, b) => if a.time != b.time {
    a.time.compare(b.time)
  } else {
    a.order.compare(b.order)
  })
  let mut last_tables = if events.length() > 0 { events[0].time } else { 0L }
  for e in events {
    if e.time - last_tables >= 9000L && mux.wrote_tables {
      mux.pat()
      mux.pmt()
      last_tables = e.time
    }
    if e.is_video {
      mux.write_video(e.pts, e.data, dts=e.time)
    } else {
      mux.write_audio(e.pts, e.data)
    }
  }
  Ok(mux.finish())
}
///|
/// Stream-copy a single audio-only Matroska/WebM audio track
/// (AAC/AC-3/E-AC-3/MP3/Opus) into MPEG-TS with timestamps starting at zero.
fn mkv_audio_only_to_mpegts(
  source : MatroskaHeader,
  ai : Int32,
) -> Result[Bytes, String] {
  let track = source.tracks[ai]
  let audio_packets : Array[MkvPacket] = []
  let mut last_discard_ns = 0L
  for packet in source.packets {
    if packet.stream_index == ai {
      audio_packets.push(packet)
      last_discard_ns = packet.discard_padding
    }
  }
  if audio_packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  let plan = match mkv_ts_audio_plan(track, audio_packets, last_discard_ns) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut audio_language = ""
  let mut opus_channels : Int32? = None
  if plan.codec == "opus" {
    opus_channels = Some(plan.opus_channels)
  } else if track.language != "und" {
    audio_language = track.language
  }
  let base = ts_muxer_new(
    video=false,
    audio_stream_type=plan.stream_type,
    audio_registration=plan.registration,
    audio_language~,
  )
  let mux = { ..base, audio_opus_config: opus_channels }
  if plan.codec == "aac" &&
    mux.enable_adts(
      plan.adts_rate,
      plan.adts_channels,
      object_type=plan.adts_object_type,
    )
    is Err(e) {
    return Err(e)
  }
  let nopts = -9223372036854775807L - 1L
  let mut earliest = 0L
  let mut have = false
  for packet in audio_packets {
    if packet.pts != nopts {
      let p = mkv_mp4_90k(packet.pts, source.time_scale)
      if !have || p < earliest {
        earliest = p
        have = true
      }
    }
  }
  let offset = -earliest
  let events : Array[MkvTsEvent] = []
  let mut order = 0
  let mut skip = plan.opus_pre_skip
  let valid_end = plan.opus_total - plan.opus_discard.to_int64()
  let mut sample_offset = 0L
  for i, packet in audio_packets {
    let pts = if packet.pts != nopts {
      mkv_mp4_90k(packet.pts, source.time_scale) + offset
    } else {
      0L
    }
    let payload = if plan.codec == "opus" {
      let samples = plan.opus_samples[i]
      let start_trim = skip.min(samples)
      let stop = sample_offset + samples.to_int64()
      let end_trim = (stop - valid_end).max(0L).to_int()
      skip -= start_trim
      sample_offset = stop
      ts_opus_access_unit(packet.data, start_trim, end_trim)
    } else {
      packet.data
    }
    events.push({
      time: pts,
      pts,
      is_video: false,
      data: payload,
      order,
    })
    order += 1
  }
  events.sort_by((a, b) => if a.time != b.time {
    a.time.compare(b.time)
  } else {
    a.order.compare(b.order)
  })
  let mut last_tables = if events.length() > 0 { events[0].time } else { 0L }
  for e in events {
    if e.time - last_tables >= 9000L && mux.wrote_tables {
      mux.pat()
      mux.pmt()
      last_tables = e.time
    }
    mux.write_audio(e.pts, e.data)
  }
  Ok(mux.finish_with_probe_padding())
}
