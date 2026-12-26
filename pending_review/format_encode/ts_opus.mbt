// DVB Opus MPEG-TS access-unit header generation, moved from libavformat
// (ts_opus_mux.mbt) on 2026-12-09, following FFmpeg 9.0.3
// `libavformat/mpegtsenc.c`. The generic MPEG-TS writer lives in
// `patented/format_encode`; the facade keeps the `DecodedAudio` entry.
// Copyright (c) 2003 Fabrice Bellard
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Build one DVB Opus access unit: control header with Xiph lacing plus
/// optional start/end trims, followed by the Opus packet.
pub fn ts_opus_access_unit(packet : Bytes, start : Int32, end : Int32) -> Bytes {
  let flags = 0xe0 |
    (if start > 0 { 0x10 } else { 0 }) |
    (if end > 0 { 0x08 } else { 0 })
  let out : Array[Byte] = [b'\x7f', flags.to_byte()]
  for _ in 0..<(packet.length() / 255) {
    out.push(b'\xff')
  }
  out.push((packet.length() % 255).to_byte())
  if start > 0 {
    @patented_format_encode.ts_mux_u16(out, start)
  }
  if end > 0 {
    @patented_format_encode.ts_mux_u16(out, end)
  }
  for byte in packet {
    out.push(byte)
  }
  Bytes::from_array(out)
}

///|
/// Write mono or stereo Opus packets to MPEG-TS with sample-accurate trims.
pub fn av_ts_mux_opus(
  packets : Array[Bytes],
  channels : Int32,
  priming : Int32,
  valid_frames : Int64,
) -> Result[Bytes, String] {
  guard (channels == 1 || channels == 2) && priming >= 0 &&
    valid_frames > 0L && valid_frames <= 0x7fffffffffffffffL - priming.to_int64() else {
    return Err("mpegts: invalid Opus presentation")
  }
  let mux = {
    ..@patented_format_encode.ts_muxer_new(
      video=false,
      service_type=0x02,
      audio_stream_type=0x06,
      audio_registration=b"Opus",
    ),
    audio_opus_config: Some(channels),
  }
  let valid_end = valid_frames + priming.to_int64()
  let mut offset = 0L
  let mut skip = priming
  for packet in packets {
    let samples = match @opus_shared.opus_parse_packet(packet) {
      Ok(parsed) => parsed.total_samples()
      Err(error) => return Err(error)
    }
    let stop = offset + samples.to_int64()
    let start_trim = skip.min(samples)
    let end_trim = (stop - valid_end).max(0L).to_int()
    let pts = @libavutil.av_rescale(offset, 90000L, 48000L)
    mux.write_audio(pts, ts_opus_access_unit(packet, start_trim, end_trim))
    skip -= start_trim
    offset = stop
    if offset >= valid_end {
      break
    }
  }
  guard offset >= valid_end else {
    return Err("mpegts: insufficient Opus samples for presentation")
  }
  Ok(mux.finish())
}
