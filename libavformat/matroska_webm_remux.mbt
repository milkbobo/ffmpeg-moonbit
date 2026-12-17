///|
/// Matroska/WebM to WebM stream-copy remux: one VP9 or AV1 video track plus
/// optional one Opus or Vorbis audio track, or an Opus/Vorbis-only audio
/// track. Coded samples, keyframes, av1C, Opus pre-skip/discard padding,
/// Vorbis CodecPrivate and track languages are preserved; the timeline starts
/// at the earliest presentation timestamp and must fit the single Cluster
/// (16-bit block timecodes) for video files.

///|
fn matroska_webm_ms(pts : Int64, time_scale : UInt64) -> Int64 {
  @libavutil.av_rescale(pts, time_scale.reinterpret_as_int64(), 1000000L)
}

///|
fn matroska_webm_select(
  source : MatroskaHeader,
) -> Result[(Int32, Int32), String] {
  let mut video = -1
  let mut audio = -1
  for i, track in source.tracks {
    if track.track_type == 1UL {
      if video >= 0 {
        return Err("remux: Matroska supports only one video track")
      }
      video = i
    } else if track.track_type == 2UL {
      if audio >= 0 {
        return Err("remux: Matroska supports only one audio track")
      }
      audio = i
    } else {
      return Err("remux: WebM supports only video and audio tracks")
    }
  }
  if video < 0 && audio < 0 {
    return Err("remux: Matroska has no audio or video tracks")
  }
  Ok((video, audio))
}

///|
fn matroska_webm_video_codec(track : MkvTrack) -> Result[String, String] {
  match track.codec_id {
    Some("V_VP9") => Ok("vp9")
    Some("V_AV1") => Ok("av1")
    Some(other) =>
      Err("remux: WebM supports only VP9 and AV1 video, found \{other}")
    None => Err("remux: Matroska video track has no codec id")
  }
}

///|
priv struct MatroskaWebmAudioInfo {
  is_opus : Bool
  channels : Int32
  pre_skip : Int32
  input_rate : Int32
  sample_rate : Int32
  codec_private : Bytes
}

///|
fn matroska_webm_audio_info(
  track : MkvTrack,
) -> Result[MatroskaWebmAudioInfo, String] {
  match track.codec_id {
    Some("A_OPUS") => {
      let extra = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska Opus track has no OpusHead")
      }
      let (channels, pre_skip, input_rate) = match opus_head_parse(extra) {
        Some(v) => v
        None => return Err("remux: Matroska Opus track has no valid OpusHead")
      }
      if channels < 1 || channels > 2 {
        return Err("remux: WebM supports only mono or stereo Opus audio")
      }
      let input_rate = if input_rate > 0 { input_rate } else { 48000 }
      Ok({
        is_opus: true,
        channels,
        pre_skip,
        input_rate,
        sample_rate: 48000,
        codec_private: b"",
      })
    }
    Some("A_VORBIS") => {
      let extra = match track.codec_priv {
        Some(v) => v
        None =>
          return Err("remux: Matroska Vorbis track has no CodecPrivate")
      }
      let channels = track.audio.channels.to_int()
      let sample_rate = track.audio.samplerate.to_int()
      if channels < 1 || channels > 2 {
        return Err("remux: WebM supports only mono or stereo Vorbis audio")
      }
      if sample_rate <= 0 {
        return Err("remux: Matroska Vorbis track has no sample rate")
      }
      Ok({
        is_opus: false,
        channels,
        pre_skip: 0,
        input_rate: sample_rate,
        sample_rate,
        codec_private: extra,
      })
    }
    Some(other) =>
      Err("remux: WebM supports only Opus and Vorbis audio, found \{other}")
    None => Err("remux: Matroska audio track has no codec id")
  }
}

///|
fn matroska_webm_discard_samples(ns : Int64) -> Int32 {
  if ns <= 0L {
    0
  } else {
    @libavutil.av_rescale(ns, 48000L, 1000000000L).to_int()
  }
}

///|
/// Audio-only Vorbis track: the Xiph CodecPrivate and millisecond packet
/// timestamps are preserved; source DiscardPadding is rejected like the A/V
/// path. New clusters start whenever a block leaves the signed 16-bit range.
fn matroska_webm_audio_only_vorbis(
  source : MatroskaHeader,
  ai : Int32,
  track : MkvTrack,
  info : MatroskaWebmAudioInfo,
) -> Result[Bytes, String] {
  let packets : Array[(Int, MkvPacket)] = []
  let mut last_discard_ns = 0L
  for i, packet in source.packets {
    if packet.stream_index == ai {
      packets.push((i, packet))
      last_discard_ns = packet.discard_padding
    }
  }
  if packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  if last_discard_ns > 0L {
    return Err("remux: WebM Vorbis audio cannot preserve DiscardPadding")
  }
  let mux = match
    mkv_vorbis_muxer_new(
      info.codec_private,
      language=track.language,
      doctype="webm",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut origin = packets[0].1.pts
  for pair in packets {
    if pair.1.pts < origin {
      origin = pair.1.pts
    }
  }
  let fallback_ms = @libavutil.av_rescale(
    1024L,
    1000L,
    info.sample_rate.to_int64(),
  ).max(1L)
  for pair in packets {
    let (index, packet) = pair
    let pts_ms = matroska_webm_ms(packet.pts - origin, source.time_scale)
    let duration_ms = remux_mkv_duration(
      source.packets,
      index,
      source.time_scale,
      fallback_ms,
    )
    let duration_ms = if duration_ms > 0L { duration_ms } else { fallback_ms }
    if pts_ms < 0L || duration_ms > 2147483647L {
      return Err("remux: Matroska audio timestamp exceeds the WebM range")
    }
    if mux.write_packet(packet.data, pts_ms, duration_ms.to_int()) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
fn matroska_webm_audio_only(
  source : MatroskaHeader,
  ai : Int32,
  track : MkvTrack,
) -> Result[Bytes, String] {
  let info = match matroska_webm_audio_info(track) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !info.is_opus {
    return matroska_webm_audio_only_vorbis(source, ai, track, info)
  }
  let channels = info.channels
  let pre_skip = info.pre_skip
  let input_rate = info.input_rate
  let packets : Array[Bytes] = []
  let mut total_samples = 0L
  let mut last_discard_ns = 0L
  for packet in source.packets {
    if packet.stream_index != ai {
      continue
    }
    let parsed = match @opus_shared.opus_parse_packet(packet.data) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    total_samples += parsed.total_samples().to_int64()
    last_discard_ns = packet.discard_padding
    packets.push(packet.data)
  }
  if packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  let discard = matroska_webm_discard_samples(last_discard_ns)
  let valid_frames = total_samples - pre_skip.to_int64() - discard.to_int64()
  if valid_frames <= 0L {
    return Err("remux: Matroska Opus track has no presentation samples")
  }
  let mux = match
    webm_opus_muxer_new(
      channels~,
      pre_skip~,
      input_sample_rate=input_rate,
      doctype="webm",
      language=track.language,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for packet in packets {
    if mux.write_packet(packet) is Err(e) {
      return Err(e)
    }
  }
  mux.finish_trimmed(valid_frames)
}

///|
/// Stream-copy a Matroska or WebM file into WebM: one VP9 or AV1 video
/// track with optional one Opus or Vorbis audio track, or one Opus/Vorbis
/// audio track.
pub fn av_matroska_to_webm(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (vi, ai) = match matroska_webm_select(source) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if vi < 0 {
    let track = source.tracks[ai]
    return matroska_webm_audio_only(source, ai, track)
  }
  let video = source.tracks[vi]
  let video_codec = match matroska_webm_video_codec(video) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let width = video.video.pixel_width.to_int()
  let height = video.video.pixel_height.to_int()
  if width <= 0 || height <= 0 {
    return Err("remux: Matroska video track has no dimensions")
  }
  let av1c = if video_codec == "av1" {
    match video.codec_priv {
      Some(v) =>
        if v.length() >= 4 {
          v
        } else {
          return Err("remux: Matroska AV1 track has an invalid av1C")
        }
      None => return Err("remux: Matroska AV1 track has no av1C")
    }
  } else {
    b""
  }
  let video_packets : Array[(Int, MkvPacket)] = []
  for i, packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push((i, packet))
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: Matroska video track has no packets")
  }
  let audio : MkvTrack? = if ai >= 0 {
    Some(source.tracks[ai])
  } else {
    None
  }
  match audio {
    None => {
      let mut total_ms = 0L
      if video_codec == "vp9" {
        let mux = match
          webm_vp9_muxer_new(
            width,
            height,
            language=video.language,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for pair in video_packets {
          let (index, packet) = pair
          let duration_ms = remux_mkv_duration(
            source.packets,
            index,
            source.time_scale,
            40L,
          )
          let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
          if total_ms + duration_ms > 32767L {
            return Err("remux: Matroska exceeds the single-Cluster WebM range")
          }
          if mux.write_packet(
            packet.data,
            duration=duration_ms.to_int(),
            keyframe=packet.is_keyframe,
          )
            is Err(e) {
            return Err(e)
          }
          total_ms = total_ms + duration_ms
        }
        Ok(mux.finish())
      } else {
        let mux = match
          webm_av1_muxer_new(
            width,
            height,
            av1c,
            language=video.language,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for pair in video_packets {
          let (index, packet) = pair
          let duration_ms = remux_mkv_duration(
            source.packets,
            index,
            source.time_scale,
            40L,
          )
          let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
          if total_ms + duration_ms > 32767L {
            return Err("remux: Matroska exceeds the single-Cluster WebM range")
          }
          if mux.write_packet(
            packet.data,
            duration=duration_ms.to_int(),
            keyframe=packet.is_keyframe,
          )
            is Err(e) {
            return Err(e)
          }
          total_ms = total_ms + duration_ms
        }
        Ok(mux.finish())
      }
    }
    Some(track) => {
      let info = match matroska_webm_audio_info(track) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let audio_packets : Array[(Int, MkvPacket)] = []
      let mut last_discard_ns = 0L
      for i, packet in source.packets {
        if packet.stream_index == ai {
          audio_packets.push((i, packet))
          last_discard_ns = packet.discard_padding
        }
      }
      if audio_packets.length() == 0 {
        return Err("remux: Matroska audio track has no packets")
      }
      if !info.is_opus && last_discard_ns > 0L {
        return Err("remux: WebM Vorbis audio cannot preserve DiscardPadding")
      }
      let discard = if info.is_opus {
        matroska_webm_discard_samples(last_discard_ns)
      } else {
        0
      }
      let mut origin = 0L
      let mut have_origin = false
      for pair in video_packets {
        let ms = matroska_webm_ms(pair.1.pts, source.time_scale)
        if !have_origin || ms < origin {
          origin = ms
          have_origin = true
        }
      }
      for pair in audio_packets {
        let ms = matroska_webm_ms(pair.1.pts, source.time_scale)
        if !have_origin || ms < origin {
          origin = ms
          have_origin = true
        }
      }
      let mux = match
        webm_av_muxer_new(
          width,
          height,
          channels=info.channels,
          pre_skip=info.pre_skip,
          audio_discard_padding=discard,
          video_language=video.language,
          audio_language=track.language,
          video_codec~,
          av1c~,
          audio_codec=if info.is_opus { "opus" } else { "vorbis" },
          sample_rate=info.sample_rate,
          audio_private=info.codec_private,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for pair in video_packets {
        let (index, packet) = pair
        let pts_ms = matroska_webm_ms(packet.pts, source.time_scale) - origin
        let duration_ms = remux_mkv_duration(
          source.packets,
          index,
          source.time_scale,
          40L,
        )
        let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
        if pts_ms < 0L || pts_ms > 32767L || duration_ms > 2147483647L {
          return Err("remux: Matroska video timestamp exceeds the WebM range")
        }
        if mux.write_video(
          packet.data,
          pts_ms,
          duration_ms.to_int(),
          keyframe=packet.is_keyframe,
        )
          is Err(e) {
          return Err(e)
        }
      }
      for pair in audio_packets {
        let (index, packet) = pair
        let pts_ms = matroska_webm_ms(packet.pts, source.time_scale) - origin
        let duration_ms = remux_mkv_duration(
          source.packets,
          index,
          source.time_scale,
          20L,
        )
        let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
        if pts_ms < 0L || pts_ms > 32767L || duration_ms > 2147483647L {
          return Err("remux: Matroska audio timestamp exceeds the WebM range")
        }
        if mux.write_audio(packet.data, pts_ms, duration_ms.to_int()) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
  }
}
