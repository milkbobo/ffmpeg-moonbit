///|
/// Audio-only MPEG-TS in-place remux: AAC, AC-3, E-AC-3, MP3 and Opus.
/// Timestamps are rebased to the earliest valid PTS and AAC is re-wrapped
/// in ADTS; Opus trims are written back to the DVB Opus access units.

///|
/// Stream-copy an audio-only MPEG-TS file into MPEG-TS.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mpegts_audio_only_remux(source : TsDemux) -> Result[Bytes, String] {
  if source.streams.length() != 1 ||
    source.streams[0].codec_type != "audio" {
    return Err(
      "remux: MPEG-TS supports exactly one video and one supported audio stream",
    )
  }
  let stream = source.streams[0]
  let codec = stream.codec
  if codec != "aac" &&
    codec != "ac3" &&
    codec != "eac3" &&
    codec != "mp3" &&
    codec != "opus" {
    return Err(
      "remux: MPEG-TS supports only AAC, AC-3, E-AC-3, MP3 and Opus audio",
    )
  }
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == 0 {
      audio_packets.push(packet)
    }
  }
  if audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let mut origin = 9223372036854775807L
  for packet in audio_packets {
    if packet.pts != ts_nopts && packet.pts < origin {
      origin = packet.pts
    }
  }
  if origin == 9223372036854775807L {
    origin = 0L
  }
  let audio_language = if stream.language == "und" {
    ""
  } else {
    stream.language
  }
  if codec == "opus" {
    let plan = match ts_opus_remux_plan(stream, audio_packets) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let base = ts_muxer_new(
      video=false,
      audio_stream_type=0x06,
      audio_registration=b"Opus",
      audio_language~,
    )
    let mux = { ..base, audio_opus_config: Some(plan.channels) }
    let valid_end = plan.total_samples - plan.discard.to_int64()
    let mut skip = plan.pre_skip
    let mut sample_offset = 0L
    for i, packet in audio_packets {
      let samples = plan.samples[i]
      let start_trim = skip.min(samples)
      let stop = sample_offset + samples.to_int64()
      let end_trim = (stop - valid_end).max(0L).to_int()
      skip -= start_trim
      sample_offset = stop
      let payload = ts_opus_access_unit(plan.packets[i], start_trim, end_trim)
      let pts = if packet.pts != ts_nopts { packet.pts - origin } else { 0L }
      mux.write_audio(pts, payload)
    }
    return Ok(mux.finish_with_probe_padding())
  }
  let info = match ts_mkv_audio_info(stream, audio_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if info.sample_rate <= 0 || info.channels < 1 || info.channels > 7 {
    return Err("remux: invalid MPEG-TS audio parameters")
  }
  let stream_type = match codec {
    "aac" => 0x0F
    "ac3" => 0x81
    "eac3" => 0x87
    _ => if info.sample_rate >= 32000 { 0x03 } else { 0x04 }
  }
  let mux = ts_muxer_new(
    video=false,
    audio_stream_type=stream_type,
    audio_language~,
  )
  if codec == "aac" {
    let payload = audio_packets[0].payload
    if payload.length() < 7 ||
      payload[0].to_int() != 0xFF ||
      (payload[1].to_int() & 0xF6) != 0xF0 {
      return Err("remux: MPEG-TS AAC payload is not ADTS")
    }
    let object_type = ((payload[2].to_int() >> 6) & 3) + 1
    if mux.enable_adts(info.sample_rate, info.channels, object_type~) is Err(e) {
      return Err(e)
    }
  }
  if codec == "aac" {
    let frame_samples = if info.frame_samples > 0 {
      info.frame_samples
    } else {
      1024
    }
    for packet in audio_packets {
      let base_pts = if packet.pts != ts_nopts {
        packet.pts - origin
      } else {
        0L
      }
      let units = match remux_ts_aac_units(packet.payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, unit in units {
        let pts = base_pts +
          @libavutil.av_rescale(
            i.to_int64() * frame_samples.to_int64(),
            90000L,
            info.sample_rate.to_int64(),
          )
        mux.write_audio(pts, unit)
      }
    }
  } else if codec == "mp3" {
    for packet in audio_packets {
      let payload = packet.payload
      let base_pts = if packet.pts != ts_nopts {
        packet.pts - origin
      } else {
        0L
      }
      let mut pos = 0
      let mut frame_offset = 0L
      while pos < payload.length() {
        let word = ts_flv_be32_at(payload, pos)
        if !@libavcodec.ff_mpa_check_header(word) {
          return Err("remux: invalid MPEG-TS MP3 frame")
        }
        let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
        }
        if hdr.layer != 3 ||
          hdr.frame_size <= 0 ||
          pos + hdr.frame_size > payload.length() {
          return Err("remux: invalid MPEG-TS MP3 frame")
        }
        let samples = if hdr.lsf != 0 { 576 } else { 1152 }
        let pts = base_pts +
          @libavutil.av_rescale(
            frame_offset,
            90000L,
            info.sample_rate.to_int64(),
          )
        mux.write_audio(
          pts,
          payload[pos:pos + hdr.frame_size].to_owned(),
        )
        frame_offset += samples.to_int64()
        pos += hdr.frame_size
      }
    }
  } else {
    let eac3 = codec == "eac3"
    for packet in audio_packets {
      let payload = packet.payload
      let base_pts = if packet.pts != ts_nopts {
        packet.pts - origin
      } else {
        0L
      }
      let mut pos = 0
      let mut frame_offset = 0L
      while pos < payload.length() {
        let hdr = match @libavcodec.ac3_parse_header(payload[pos:].to_owned()) {
          Ok(v) => v
          Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
        }
        if eac3 {
          if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
            return Err("remux: frame is not an independent E-AC-3 frame")
          }
        } else if hdr.bitstream_id > 10 {
          return Err("remux: E-AC-3 frame in an AC-3 track")
        }
        if hdr.frame_size <= 0 ||
          pos + hdr.frame_size > payload.length() {
          return Err("remux: invalid AC-3/E-AC-3 frame size")
        }
        let samples = hdr.num_blocks * 256
        let pts = base_pts +
          @libavutil.av_rescale(
            frame_offset,
            90000L,
            info.sample_rate.to_int64(),
          )
        mux.write_audio(
          pts,
          payload[pos:pos + hdr.frame_size].to_owned(),
        )
        frame_offset += samples.to_int64()
        pos += hdr.frame_size
      }
    }
  }
  Ok(mux.finish_with_probe_padding())
}
