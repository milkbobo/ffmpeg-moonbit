///|
/// MP4/Matroska to FLV stream-copy remux: one H.264/HEVC/VP9/AV1 video
/// track plus optional one mono/stereo AAC, MP3 or Opus audio track. Coded
/// samples,
/// keyframes, B-frame PTS/DTS (FLV composition time), avcC/hvcC sequence
/// headers, AAC AudioSpecificConfig and OpusHead (Enhanced FLV fourCC
/// "Opus") are preserved; file tags are copied into `onMetaData`. FLV has no
/// edit list, so source AAC/Opus trailing padding remains in the copied
/// samples.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct FlvRemuxEvent {
  time_ms : Int64
  pts_ms : Int64
  duration_ms : Int32
  keyframe : Bool
  data : Bytes
  is_video : Bool
  order : Int32
}

///|
fn flv_remux_ms_from_ts(pts : Int64, time_scale : UInt64) -> Int64 {
  @libavutil.av_rescale(pts, time_scale.reinterpret_as_int64(), 1000000L)
}

///|
fn flv_remux_be32(data : Bytes) -> UInt32 {
  if data.length() < 4 {
    return 0U
  }
  (data[0].to_uint() << 24) |
  (data[1].to_uint() << 16) |
  (data[2].to_uint() << 8) |
  data[3].to_uint()
}

///|
fn flv_remux_opus_head(head : Bytes, pre_skip : Int32) -> Bytes {
  if head.length() < 12 {
    return head
  }
  let out = head.to_array()
  out[10] = (pre_skip & 0xFF).to_byte()
  out[11] = ((pre_skip >> 8) & 0xFF).to_byte()
  Bytes::from_array(out)
}

///|
fn flv_remux_finish(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  video_codec : String,
  fps_num : Int32,
  fps_den : Int32,
  sample_rate : Int32,
  channels : Int32,
  aac_asc : Bytes,
  audio_codec : String,
  tags : Array[(String, String)],
  events : Array[FlvRemuxEvent],
  opus_head~ : Bytes = b"",
) -> Result[Bytes, String] {
  events.sort_by((a, b) => if a.time_ms != b.time_ms {
    a.time_ms.compare(b.time_ms)
  } else {
    a.order.compare(b.order)
  })
  let mut video_bytes = 0L
  let mut video_end = 0L
  let mut audio_bytes = 0L
  let mut audio_end = 0L
  for e in events {
    let end = e.pts_ms + e.duration_ms.to_int64()
    if e.is_video {
      video_bytes += e.data.length().to_int64()
      if end > video_end {
        video_end = end
      }
    } else {
      audio_bytes += e.data.length().to_int64()
      if end > audio_end {
        audio_end = end
      }
    }
  }
  let video_bit_rate = if video_end > 0L {
    video_bytes * 8000L / video_end
  } else {
    0L
  }
  let audio_bit_rate = if audio_end > 0L {
    audio_bytes * 8000L / audio_end
  } else {
    0L
  }
  let mux = match
    flv_av_muxer_new(
      width,
      height,
      avcc,
      video_bit_rate~,
      hevc=video_codec == "hevc",
      video_codec~,
      frame_rate=(fps_num, fps_den),
      sample_rate~,
      channels~,
      aac_asc~,
      opus_head~,
      audio_codec~,
      audio_bit_rate~,
      tags~,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for e in events {
    let result = if e.is_video {
      mux.write_video(
        e.data,
        e.time_ms,
        pts_ms=e.pts_ms,
        keyframe=e.keyframe,
        duration_ms=e.duration_ms,
      )
    } else {
      mux.write_audio(e.data, e.time_ms, duration_ms=e.duration_ms)
    }
    if result is Err(err) {
      return Err(err)
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy a clear MP4 with one H.264/HEVC video track and optional one
/// mono/stereo AAC, MP3 or Opus audio track into FLV.
pub fn av_mp4_to_flv(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for i, track in movie.tracks {
    if track.cenc_scheme != 0U {
      return Err("remux: encrypted MP4 tracks are not supported")
    }
    match track.media_type {
      Mp4MediaType::Video => {
        if vi >= 0 {
          return Err("remux: FLV supports only one video track")
        }
        vi = i
      }
      Mp4MediaType::Audio => {
        if ai >= 0 {
          return Err("remux: FLV supports only one audio track")
        }
        ai = i
      }
      _ => return Err("remux: MP4 subtitle tracks are not supported")
    }
  }
  if vi < 0 && ai < 0 {
    return Err("remux: MP4 has no audio or video track")
  }
  let mut sample_rate = 0
  let mut channels = 0
  let mut aac_asc : Bytes = b""
  let mut opus_head : Bytes = b""
  let mut audio_codec = "aac"
  let mut audio_samples : Array[Mp4Sample] = []
  let mut audio_timescale = 1U
  if ai >= 0 {
    let track = movie.tracks[ai]
    let codec = mp4_remux_audio_codec(track)
    let codec_name = if codec != "" {
      codec
    } else {
      mov_codec_name(track.codec, track.codec_id)
    }
    if codec != "aac" && codec != "mp3" && codec != "opus" {
      return Err(
        "remux: FLV supports only AAC, MP3 and Opus audio, found \{codec_name}",
      )
    }
    if track.timescale == 0U || track.samples.length() == 0 {
      return Err("remux: MP4 audio track needs a timescale and samples")
    }
    if codec == "aac" {
      let asc = match track.extradata {
        Some(v) => v
        None => return Err("remux: MP4 AAC track has no AudioSpecificConfig")
      }
      let cfg = match @patented_format_decode.aac_container_config(asc) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid MP4 AAC AudioSpecificConfig")
      }
      sample_rate = if cfg.sample_rate > 0 {
        cfg.sample_rate
      } else {
        track.sample_rate.reinterpret_as_int()
      }
      channels = if cfg.channels > 0 {
        cfg.channels
      } else {
        track.channels.reinterpret_as_int()
      }
      aac_asc = asc
    } else if codec == "opus" {
      audio_codec = "opus"
      let head = match track.extradata {
        Some(v) => v
        None => return Err("remux: MP4 Opus track has no OpusHead")
      }
      let parsed = match @libavcodec.opus_parse_head(head) {
        Ok(v) => v
        Err(_) => return Err("remux: MP4 Opus track has no valid OpusHead")
      }
      let pre_skip = if parsed.pre_skip > 0 {
        parsed.pre_skip
      } else {
        track.skip_samples
      }
      sample_rate = 48000
      channels = parsed.channels
      opus_head = flv_remux_opus_head(head, pre_skip)
    } else {
      audio_codec = "mp3"
      sample_rate = track.sample_rate.reinterpret_as_int()
      channels = track.channels.reinterpret_as_int()
    }
    if sample_rate <= 0 || channels < 1 || channels > 2 {
      return Err("remux: FLV audio supports only mono or stereo audio")
    }
    audio_samples = mp4_ts_samples(track)
    if audio_samples.length() == 0 {
      return Err("remux: MP4 audio track has no samples")
    }
    audio_timescale = track.timescale
  }
  if vi < 0 {
    let scale = audio_timescale.to_int64()
    let mut origin = 0L
    for sample in audio_samples {
      let pts_ms = @libavutil.av_rescale(sample.pts, 1000L, scale)
      if pts_ms < origin {
        origin = pts_ms
      }
    }
    let events : Array[FlvRemuxEvent] = []
    let mut order = 0
    for sample in audio_samples {
      let payload = match mp4_remux_sample(data, sample) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let pts_ms = @libavutil.av_rescale(sample.pts, 1000L, scale) - origin
      let duration_ms = @libavutil.av_rescale(
        sample.duration.to_int64(),
        1000L,
        scale,
      )
      let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
      if pts_ms < 0L || pts_ms > 0x7fffffffL || duration_ms > 2147483647L {
        return Err("remux: MP4 audio timestamp exceeds the FLV range")
      }
      events.push({
        time_ms: pts_ms,
        pts_ms,
        duration_ms: duration_ms.to_int(),
        keyframe: true,
        data: payload,
        is_video: false,
        order,
      })
      order += 1
    }
    return flv_remux_finish_audio_only(
      sample_rate,
      channels,
      aac_asc,
      audio_codec,
      events,
      opus_head=opus_head,
    )
  }
  let video = movie.tracks[vi]
  let video_codec = mov_codec_name(video.codec, video.codec_id)
  if video_codec != "h264" &&
    video_codec != "hevc" &&
    video_codec != "vp9" &&
    video_codec != "av1" {
    return Err(
      "remux: FLV supports only H.264, HEVC, VP9 and AV1 video, found \{video_codec}",
    )
  }
  if video.width <= 0 || video.height <= 0 {
    return Err("remux: MP4 video track has no dimensions")
  }
  if video.timescale == 0U || video.samples.length() == 0 {
    return Err("remux: MP4 video track needs a timescale and samples")
  }
  let config : Bytes = if video_codec == "vp9" {
    match video.extradata {
      None => Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0])
      Some(v) if v.length() >= 8 => v
      Some(v) if v.length() == 4 =>
        Bytes::from_array([
          v[0], 0, 0, 0, v[1], v[2], v[3], 2, 2, 2, 0, 0,
        ])
      Some(_) => return Err("remux: MP4 VP9 track has an invalid vpcC")
    }
  } else if video_codec == "av1" {
    match video.extradata {
      Some(v) if v.length() >= 4 => v
      Some(_) => return Err("remux: MP4 AV1 track has an invalid av1C")
      None => return Err("remux: MP4 AV1 track has no av1C")
    }
  } else {
    match video.extradata {
      Some(v) => v
      None => return Err("remux: MP4 video track has no codec configuration")
    }
  }
  let video_samples = mp4_ts_samples(video)
  if video_samples.length() == 0 {
    return Err("remux: MP4 video track has no samples")
  }
  let video_scale = video.timescale.to_int64()
  let mut origin = 0L
  for sample in video_samples {
    let dts_ms = @libavutil.av_rescale(sample.dts, 1000L, video_scale)
    let pts_ms = @libavutil.av_rescale(sample.pts, 1000L, video_scale)
    if dts_ms < origin {
      origin = dts_ms
    }
    if pts_ms < origin {
      origin = pts_ms
    }
  }
  if ai >= 0 {
    let scale = audio_timescale.to_int64()
    for sample in audio_samples {
      let pts_ms = @libavutil.av_rescale(sample.pts, 1000L, scale)
      if pts_ms < origin {
        origin = pts_ms
      }
    }
  }
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  for sample in video_samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let dts_ms = @libavutil.av_rescale(sample.dts, 1000L, video_scale) - origin
    let pts_ms = @libavutil.av_rescale(sample.pts, 1000L, video_scale) - origin
    let duration_ms = @libavutil.av_rescale(
      sample.duration.to_int64(),
      1000L,
      video_scale,
    )
    let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
    let cts = pts_ms - dts_ms
    if dts_ms < 0L ||
      dts_ms > 0x7fffffffL ||
      duration_ms > 2147483647L ||
      cts < -8388608L ||
      cts > 8388607L {
      return Err("remux: MP4 video timestamp exceeds the FLV range")
    }
    events.push({
      time_ms: dts_ms,
      pts_ms,
      duration_ms: duration_ms.to_int(),
      keyframe: sample.keyframe,
      data: payload,
      is_video: true,
      order,
    })
    order += 1
  }
  if ai >= 0 {
    let scale = audio_timescale.to_int64()
    for sample in audio_samples {
      let payload = match mp4_remux_sample(data, sample) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let pts_ms = @libavutil.av_rescale(sample.pts, 1000L, scale) - origin
      let duration_ms = @libavutil.av_rescale(
        sample.duration.to_int64(),
        1000L,
        scale,
      )
      let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
      if pts_ms < 0L || pts_ms > 0x7fffffffL || duration_ms > 2147483647L {
        return Err("remux: MP4 audio timestamp exceeds the FLV range")
      }
      events.push({
        time_ms: pts_ms,
        pts_ms,
        duration_ms: duration_ms.to_int(),
        keyframe: true,
        data: payload,
        is_video: false,
        order,
      })
      order += 1
    }
  }
  let (fps_num, fps_den) = if video_scale > 0L &&
    video_samples[0].duration > 0U &&
    video_scale <= 0x7fffffffL &&
    video_samples[0].duration <= 0x7fffffffU {
    (video_scale.to_int(), video_samples[0].duration.reinterpret_as_int())
  } else {
    (0, 1)
  }
  flv_remux_finish(
    video.width,
    video.height,
    config,
    video_codec,
    fps_num,
    fps_den,
    sample_rate,
    channels,
    aac_asc,
    audio_codec,
    movie.metadata.map(pair => (pair.0.to_lower(), pair.1)),
    events,
    opus_head~,
  )
}

///|
/// Stream-copy a Matroska/WebM file with one H.264/HEVC video track and
/// optional one mono/stereo AAC, MP3 or Opus audio track into FLV.
pub fn av_matroska_to_flv(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for i, track in source.tracks {
    if track.track_type == 1UL {
      if vi >= 0 {
        return Err("remux: FLV supports only one video track")
      }
      vi = i
    } else if track.track_type == 2UL {
      if ai >= 0 {
        return Err("remux: FLV supports only one audio track")
      }
      ai = i
    } else {
      return Err("remux: FLV supports only video and audio tracks")
    }
  }
  if vi < 0 && ai < 0 {
    return Err("remux: Matroska has no audio or video track")
  }
  let mut has_audio = false
  let mut sample_rate = 0
  let mut channels = 0
  let mut aac_asc : Bytes = b""
  let mut opus_head : Bytes = b""
  let mut audio_codec = "aac"
  let mut aac_frame_samples = 1024
  if ai >= 0 {
    let track = source.tracks[ai]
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
        sample_rate = if cfg.sample_rate > 0 {
          cfg.sample_rate
        } else {
          track.audio.samplerate.to_int()
        }
        channels = if cfg.channels > 0 {
          cfg.channels
        } else {
          track.audio.channels.to_int()
        }
        if cfg.frame_length > 0 {
          aac_frame_samples = cfg.frame_length
        }
        aac_asc = asc
      }
      Some("A_MPEG/L3") => {
        audio_codec = "mp3"
        sample_rate = track.audio.samplerate.to_int()
        channels = track.audio.channels.to_int()
      }
      Some("A_OPUS") => {
        audio_codec = "opus"
        let head = match track.codec_priv {
          Some(v) => v
          None => return Err("remux: Matroska Opus track has no OpusHead")
        }
        let parsed = match @libavcodec.opus_parse_head(head) {
          Ok(v) => v
          Err(_) =>
            return Err("remux: Matroska Opus track has no valid OpusHead")
        }
        let delay_samples = @libavutil.av_rescale(
          track.codec_delay.reinterpret_as_int64(),
          48000L,
          1000000000L,
        ).to_int()
        let pre_skip = if parsed.pre_skip > 0 {
          parsed.pre_skip
        } else {
          delay_samples
        }
        sample_rate = 48000
        channels = parsed.channels
        opus_head = flv_remux_opus_head(head, pre_skip)
      }
      Some(other) =>
        return Err(
          "remux: FLV supports only AAC, MP3 and Opus audio, found \{other}",
        )
      None => return Err("remux: Matroska audio track has no codec id")
    }
    if sample_rate <= 0 || channels < 1 || channels > 2 {
      return Err("remux: FLV audio supports only mono or stereo audio")
    }
    has_audio = true
  }
  if vi < 0 {
    let packets : Array[MkvPacket] = []
    for packet in source.packets {
      if packet.stream_index == ai {
        packets.push(packet)
      }
    }
    if packets.length() == 0 {
      return Err("remux: Matroska audio track has no packets")
    }
    let mut origin = 0L
    for packet in packets {
      if packet.pts >= 0L {
        let ms = flv_remux_ms_from_ts(packet.pts, source.time_scale)
        if ms < origin {
          origin = ms
        }
      }
    }
    let events : Array[FlvRemuxEvent] = []
    let mut order = 0
    for packet in packets {
      let pts_ms = if packet.pts >= 0L {
        flv_remux_ms_from_ts(packet.pts, source.time_scale) - origin
      } else {
        0L
      }
      let frame_samples = match flv_remux_mkv_audio_frame_samples(
        packet,
        audio_codec,
        aac_frame_samples,
      ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let duration_ms = @libavutil.av_rescale(
        frame_samples.to_int64(),
        1000L,
        sample_rate.to_int64(),
      )
      let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
      if pts_ms < 0L || pts_ms > 0x7fffffffL || duration_ms > 2147483647L {
        return Err("remux: Matroska audio timestamp exceeds the FLV range")
      }
      events.push({
        time_ms: pts_ms,
        pts_ms,
        duration_ms: duration_ms.to_int(),
        keyframe: true,
        data: packet.data,
        is_video: false,
        order,
      })
      order += 1
    }
    return flv_remux_finish_audio_only(
      sample_rate,
      channels,
      aac_asc,
      audio_codec,
      events,
      opus_head=opus_head,
    )
  }
  let video = source.tracks[vi]
  let video_codec = match video.codec_id {
    Some("V_MPEG4/ISO/AVC") => "h264"
    Some("V_MPEGH/ISO/HEVC") => "hevc"
    Some("V_VP9") => "vp9"
    Some("V_AV1") => "av1"
    Some(other) =>
      return Err(
        "remux: FLV supports only H.264, HEVC, VP9 and AV1 video, found \{other}",
      )
    None => return Err("remux: Matroska video track has no codec id")
  }
  let config : Bytes = if video_codec == "vp9" {
    match video.codec_priv {
      Some(v) if v.length() >= 8 => v
      Some(v) if v.length() == 4 =>
        Bytes::from_array([
          v[0], 0, 0, 0, v[1], v[2], v[3], 2, 2, 2, 0, 0,
        ])
      Some(_) => return Err("remux: Matroska VP9 track has an invalid vpcC")
      None => Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0])
    }
  } else if video_codec == "av1" {
    match video.codec_priv {
      Some(v) if v.length() >= 4 => v
      Some(_) => return Err("remux: Matroska AV1 track has an invalid av1C")
      None => return Err("remux: Matroska AV1 track has no av1C")
    }
  } else {
    match video.codec_priv {
      Some(v) => v
      None => return Err("remux: Matroska video track has no codec configuration")
    }
  }
  let width = video.video.pixel_width.to_int()
  let height = video.video.pixel_height.to_int()
  if width <= 0 || height <= 0 {
    return Err("remux: Matroska video track has no dimensions")
  }
  let video_packets : Array[MkvPacket] = []
  let audio_packets : Array[MkvPacket] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if has_audio && packet.stream_index == ai {
      audio_packets.push(packet)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: Matroska video track has no packets")
  }
  if has_audio && audio_packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  let fallback_ms = if video.default_duration > 0UL {
    let d = @libavutil.av_rescale(
      video.default_duration.reinterpret_as_int64(),
      1000L,
      1000000000L,
    )
    if d > 0L {
      d
    } else {
      40L
    }
  } else if video.video.frame_rate > 0.0 {
    let d = (1000.0 / video.video.frame_rate).round().to_int64()
    if d > 0L {
      d
    } else {
      40L
    }
  } else {
    40L
  }
  let pts_values : Array[Int64] = []
  for packet in video_packets {
    if packet.pts >= 0L {
      pts_values.push(packet.pts)
    }
  }
  pts_values.sort()
  let unique : Array[Int64] = []
  for p in pts_values {
    if unique.length() == 0 || unique[unique.length() - 1] != p {
      unique.push(p)
    }
  }
  let durations : Map[Int64, Int64] = Map([])
  if unique.length() >= 2 {
    let ms : Array[Int64] = Array::make(unique.length(), 0L)
    for i in 0..<unique.length() {
      ms[i] = flv_remux_ms_from_ts(unique[i], source.time_scale)
    }
    for i in 0..<(unique.length() - 1) {
      let d = ms[i + 1] - ms[i]
      durations[unique[i]] = if d > 0L { d } else { fallback_ms }
    }
    let last = unique.length() - 1
    let d = ms[last] - ms[last - 1]
    durations[unique[last]] = if d > 0L { d } else { fallback_ms }
  }
  let mut origin = 0L
  for packet in video_packets {
    if packet.pts >= 0L {
      let ms = flv_remux_ms_from_ts(packet.pts, source.time_scale)
      if ms < origin {
        origin = ms
      }
    }
  }
  if has_audio {
    for packet in audio_packets {
      if packet.pts >= 0L {
        let ms = flv_remux_ms_from_ts(packet.pts, source.time_scale)
        if ms < origin {
          origin = ms
        }
      }
    }
  }
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  let mut dts_ms = 0L
  for packet in video_packets {
    let duration_ms = match durations.get(packet.pts) {
      Some(d) => d
      None => fallback_ms
    }
    let duration_ms = if duration_ms > 0L { duration_ms } else { fallback_ms }
    let pts_ms = if packet.pts >= 0L {
      flv_remux_ms_from_ts(packet.pts, source.time_scale) - origin
    } else {
      dts_ms
    }
    let cts = pts_ms - dts_ms
    if dts_ms < 0L ||
      dts_ms > 0x7fffffffL ||
      duration_ms > 2147483647L ||
      cts < -8388608L ||
      cts > 8388607L {
      return Err("remux: Matroska video timestamp exceeds the FLV range")
    }
    events.push({
      time_ms: dts_ms,
      pts_ms,
      duration_ms: duration_ms.to_int(),
      keyframe: packet.is_keyframe,
      data: packet.data,
      is_video: true,
      order,
    })
    order += 1
    dts_ms = dts_ms + duration_ms
  }
  if has_audio {
    for packet in audio_packets {
      let pts_ms = if packet.pts >= 0L {
        flv_remux_ms_from_ts(packet.pts, source.time_scale) - origin
      } else {
        0L
      }
      let frame_samples = match flv_remux_mkv_audio_frame_samples(
        packet,
        audio_codec,
        aac_frame_samples,
      ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let duration_ms = @libavutil.av_rescale(
        frame_samples.to_int64(),
        1000L,
        sample_rate.to_int64(),
      )
      let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
      if pts_ms < 0L || pts_ms > 0x7fffffffL || duration_ms > 2147483647L {
        return Err("remux: Matroska audio timestamp exceeds the FLV range")
      }
      events.push({
        time_ms: pts_ms,
        pts_ms,
        duration_ms: duration_ms.to_int(),
        keyframe: true,
        data: packet.data,
        is_video: false,
        order,
      })
      order += 1
    }
  }
  let (fps_num, fps_den) = if video.video.frame_rate > 0.0 {
    let q = @libavutil.av_d2q(video.video.frame_rate, 1000)
    if q.num > 0 && q.den > 0 {
      (q.num, q.den)
    } else {
      (0, 1)
    }
  } else if video.default_duration > 0UL {
    let fps = 1000000000.0 /
      video.default_duration.reinterpret_as_int64().to_double()
    let q = @libavutil.av_d2q(fps, 1000)
    if q.num > 0 && q.den > 0 {
      (q.num, q.den)
    } else {
      (0, 1)
    }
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
    source.metadata.map(pair => (pair.0.to_lower(), pair.1)),
    events,
    opus_head~,
  )
}
///|
/// Write an audio-only FLV file from sorted audio events. Unlike the
/// audio/video writer there is no `onMetaData` tag; AAC writes the
/// AudioSpecificConfig sequence header, Opus writes the Enhanced FLV
/// `Opus` sequence header and native channel configuration, and MP3 frames
/// carry the classic sound-format byte.
fn flv_remux_finish_audio_only(
  sample_rate : Int32,
  channels : Int32,
  aac_asc : Bytes,
  audio_codec : String,
  events : Array[FlvRemuxEvent],
  opus_head~ : Bytes = b"",
) -> Result[Bytes, String] {
  if sample_rate <= 0 || channels < 1 || channels > 2 {
    return Err("remux: FLV audio supports only mono or stereo audio")
  }
  events.sort_by((a, b) => if a.time_ms != b.time_ms {
    a.time_ms.compare(b.time_ms)
  } else {
    a.order.compare(b.order)
  })
  let out = flv_audio_header.to_array()
  if audio_codec == "aac" {
    if aac_asc.is_empty() {
      return Err("remux: FLV AAC track has no AudioSpecificConfig")
    }
    if flv_write_audio_tag(out, 0L, b"\xaf\x00", aac_asc[:]) is Err(e) {
      return Err(e)
    }
  } else if audio_codec == "opus" {
    if opus_head.length() < 19 {
      return Err("remux: FLV Opus track has no OpusHead")
    }
    if flv_write_audio_tag(out, 0L, b"\x90Opus", opus_head[:]) is Err(e) {
      return Err(e)
    }
    let cfg : Array[Byte] = [
      b'\x01', channels.to_byte(), b'\x00', b'\x00', b'\x00',
      (if channels == 2 { 0x3 } else { 0x4 }).to_byte(),
    ]
    if flv_write_audio_tag(out, 0L, b"\x94Opus", Bytes::from_array(cfg)[:])
      is Err(e) {
      return Err(e)
    }
  } else if audio_codec != "mp3" {
    return Err(
      "remux: FLV supports only AAC, MP3 and Opus audio, found \{audio_codec}",
    )
  }
  for e in events {
    if e.is_video {
      return Err("remux: FLV audio-only output received a video packet")
    }
    if audio_codec == "aac" {
      if flv_write_audio_tag(out, e.time_ms, b"\xaf\x01", e.data[:]) is Err(err) {
        return Err(err)
      }
    } else if audio_codec == "opus" {
      if flv_write_audio_tag(out, e.time_ms, b"\x91Opus", e.data[:])
        is Err(err) {
        return Err(err)
      }
    } else {
      let rate_code = if sample_rate >= 44100 {
        3
      } else if sample_rate >= 22050 {
        2
      } else if sample_rate >= 11025 {
        1
      } else {
        0
      }
      let header = (
        0x20 |
        (rate_code << 2) |
        0x02 |
        (if channels == 2 { 1 } else { 0 })
      ).to_byte()
      if flv_write_audio_tag(
          out,
          e.time_ms,
          Bytes::from_array([header]),
          e.data[:],
        )
        is Err(err) {
        return Err(err)
      }
    }
  }
  Ok(Bytes::from_array(out))
}

///|
/// Samples in one Matroska FLV-remux audio packet, derived from the codec
/// frame header or AAC AudioSpecificConfig.
fn flv_remux_mkv_audio_frame_samples(
  packet : MkvPacket,
  audio_codec : String,
  aac_frame_samples : Int32,
) -> Result[Int32, String] {
  if audio_codec == "opus" {
    let parsed = match @opus_shared.opus_parse_packet(packet.data) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    Ok(parsed.total_samples())
  } else if audio_codec == "mp3" {
    let header = match
      @libavcodec.avpriv_mpegaudio_decode_header(flv_remux_be32(packet.data)) {
      Ok(v) => v
      Err(_) => return Err("remux: invalid Matroska MP3 frame")
    }
    if header.layer != 3 {
      return Err("remux: FLV MP3 audio requires Layer III")
    }
    Ok(if header.lsf != 0 { 576 } else { 1152 })
  } else {
    Ok(aac_frame_samples)
  }
}
