///|
/// Audio-only Matroska/WebM remux into Matroska: one supported audio track
/// (AAC, AC-3, E-AC-3, MP3, Opus, Vorbis or FLAC). Coded packets, Opus
/// pre-skip/discard, AAC CodecDelay/DiscardPadding, Vorbis Xiph headers,
/// FLAC STREAMINFO and track language are preserved.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn matroska_audio_only_remux(
  source : MatroskaHeader,
) -> Result[Bytes, String] {
  let track = source.tracks[0]
  let packets : Array[(Int, MkvPacket)] = []
  let mut last_discard_ns = 0L
  for i, packet in source.packets {
    if packet.stream_index == 0 {
      packets.push((i, packet))
      last_discard_ns = packet.discard_padding
    }
  }
  if packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  if track.codec_id is Some("A_OPUS") {
    let info = match matroska_webm_audio_info(track) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let raws : Array[Bytes] = []
    let mut total_samples = 0L
    for pair in packets {
      let parsed = match @opus_shared.opus_parse_packet(pair.1.data) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid Opus packet: \{e}")
      }
      total_samples += parsed.total_samples().to_int64()
      raws.push(pair.1.data)
    }
    let discard = matroska_webm_discard_samples(last_discard_ns)
    let valid = total_samples - info.pre_skip.to_int64() - discard.to_int64()
    if valid <= 0L {
      return Err("remux: Matroska Opus track has no presentation samples")
    }
    let mux = match
      webm_opus_muxer_new(
        channels=info.channels,
        pre_skip=info.pre_skip,
        input_sample_rate=info.input_rate,
        doctype="matroska",
        language=track.language,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for raw in raws {
      if mux.write_packet(raw) is Err(e) {
        return Err(e)
      }
    }
    return mux.finish_trimmed(valid)
  }
  let nopts = -9223372036854775807L - 1L
  let mut origin = 0L
  let mut have = false
  for pair in packets {
    if pair.1.pts != nopts {
      if !have || pair.1.pts < origin {
        origin = pair.1.pts
        have = true
      }
    }
  }
  if track.codec_id is Some("A_VORBIS") {
    let info = match matroska_webm_audio_info(track) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if last_discard_ns > 0L {
      return Err("remux: Matroska Vorbis audio cannot preserve DiscardPadding")
    }
    let mux = match
      mkv_vorbis_muxer_new(
        info.codec_private,
        language=track.language,
        doctype="matroska",
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let fallback_ms = @libavutil.av_rescale(
      1024L,
      1000L,
      info.sample_rate.to_int64(),
    ).max(1L)
    for pair in packets {
      let (index, packet) = pair
      let pts_ms = if packet.pts != nopts {
        matroska_webm_ms(packet.pts - origin, source.time_scale)
      } else {
        0L
      }
      let duration = remux_mkv_duration(
        source.packets,
        index,
        source.time_scale,
        fallback_ms,
      )
      let duration = if duration > 0L { duration } else { fallback_ms }
      if pts_ms < 0L || duration > 2147483647L {
        return Err("remux: Matroska audio timestamp exceeds the Matroska range")
      }
      if mux.write_packet(packet.data, pts_ms, duration.to_int()) is Err(e) {
        return Err(e)
      }
    }
    return Ok(mux.finish())
  }
  let sample_rate = track.audio.samplerate.to_int()
  let channels = track.audio.channels.to_int()
  if sample_rate <= 0 || channels < 1 || channels > 7 {
    return Err("remux: invalid Matroska audio parameters")
  }
  let fallback_samples = match track.codec_id {
    Some("A_AAC") =>
      if track.default_duration > 0UL {
        let samples = @libavutil.av_rescale(
          track.default_duration.reinterpret_as_int64(),
          sample_rate.to_int64(),
          1000000000L,
        )
        if samples > 0L {
          samples.to_int()
        } else {
          1024
        }
      } else {
        1024
      }
    Some("A_MPEG/L3") => 1152
    Some("A_AC3") | Some("A_EAC3") => 1536
    Some("A_FLAC") => 4096
    _ => 1024
  }
  let fallback_ms = @libavutil.av_rescale(
    fallback_samples.to_int64(),
    1000L,
    sample_rate.to_int64(),
  ).max(1L)
  let times : Array[(Int64, Int32)] = []
  for pair in packets {
    let (index, packet) = pair
    let pts_ms = if packet.pts != nopts {
      matroska_webm_ms(packet.pts - origin, source.time_scale)
    } else {
      0L
    }
    let duration = remux_mkv_duration(
      source.packets,
      index,
      source.time_scale,
      fallback_ms,
    )
    let duration = if duration > 0L { duration } else { fallback_ms }
    if pts_ms < 0L || duration > 2147483647L {
      return Err("remux: Matroska audio timestamp exceeds the Matroska range")
    }
    times.push((pts_ms, duration.to_int()))
  }
  match track.codec_id {
    Some("A_AAC") => {
      let asc = match track.codec_priv {
        Some(v) => v
        None =>
          return Err("remux: Matroska AAC track has no AudioSpecificConfig")
      }
      let mux = match
        mkv_aac_muxer_new(
          sample_rate,
          channels=channels,
          asc=Some(asc),
          codec_delay_ns=track.codec_delay,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, pair in packets {
        let (pts_ms, duration_ms) = times[i]
        if mux.write_packet(pair.1.data, pts_ms, duration_ms) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.serialize(None, last_discard_ns))
    }
    Some("A_MPEG/L3") | Some("A_AC3") | Some("A_EAC3") => {
      let mux = match track.codec_id {
        Some("A_MPEG/L3") =>
          mkv_mp3_muxer_new(sample_rate, channels, language=track.language)
        Some("A_AC3") =>
          mkv_ac3_muxer_new(sample_rate, channels, language=track.language)
        _ => mkv_eac3_muxer_new(sample_rate, channels, language=track.language)
      }
      let mux = match mux {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, pair in packets {
        let (pts_ms, duration_ms) = times[i]
        if mux.write_packet(pair.1.data, pts_ms, duration_ms) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    Some("A_FLAC") => {
      let raw = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska FLAC track has no CodecPrivate")
      }
      let streaminfo = if raw.length() == 34 {
        raw
      } else if raw.length() >= 42 && raw[0:4].to_owned() == b"fLaC" {
        raw[8:42].to_owned()
      } else {
        return Err("remux: invalid Matroska FLAC CodecPrivate")
      }
      let mux = match mkv_flac_muxer_new(streaminfo, language=track.language) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, pair in packets {
        let (pts_ms, duration_ms) = times[i]
        if mux.write_packet(pair.1.data, pts_ms, duration_ms) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    _ =>
      return Err(
        "remux: Matroska supports only AAC, AC-3, E-AC-3, MP3, Opus, FLAC and Vorbis audio",
      )
  }
}
