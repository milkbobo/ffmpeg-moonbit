// CAF Opus wrapping, moved from libavformat (caf_opus_mux.mbt and
// caf_cookies.mbt) on 2026-12-09: the packet table with per-channel 48 kHz
// counts and the family-0 OpusHead cookie FFmpeg synthesizes. CAF chunk
// helpers are shared from `restricted/format_encode`; packet durations are
// parsed with the shared Opus packet parser.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// FFmpeg synthesizes a family-0 OpusHead from CAF stream parameters; the
/// CAF reader uses the same cookie when presenting the track to the decoder.
pub fn caf_opus_head(channels : Int32, rate : Int32, priming : Int32) -> Bytes {
  let head = b"OpusHead\x01".to_array()
  head.push(channels.to_byte())
  head.push(priming.to_byte())
  head.push((priming >> 8).to_byte())
  for byte in 0..<4 {
    head.push((rate >> (8 * byte)).to_byte())
  }
  head.append([0, 0, 0]) // output gain and channel mapping family
  Bytes::from_array(head)
}

///|
/// Write mono or stereo Opus packets in CAF. Counts are per channel at 48 kHz.
/// A valid frame count may trim the final packet and omit surplus packets.
pub fn av_caf_mux_opus(
  packets : Array[Bytes],
  channels : Int32,
  priming~ : Int32 = 0,
  valid_frames? : Int64,
) -> Result[Bytes, String] {
  guard (channels == 1 || channels == 2) && priming >= 0 && priming <= 65535 else {
    return Err("caf: invalid Opus channels or priming")
  }
  if valid_frames is Some(valid) && valid <= 0L {
    return Err("caf: invalid Opus presentation length")
  }
  let lengths : Array[Byte] = []
  let mut samples = 0L
  let mut size = 0L
  let mut count = 0
  for packet in packets {
    let parsed = match @shared.opus_parse_packet(packet) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let duration = parsed.total_samples()
    size += packet.length().to_int64()
    guard duration > 0 && packet.length() <= 0xfffffff && size <= 0x7fffffffL else {
      return Err("caf: invalid Opus packet size or duration")
    }
    caf_mux_descr_len(lengths, packet.length())
    caf_mux_descr_len(lengths, duration)
    samples += duration.to_int64()
    count += 1
    if valid_frames is Some(valid) && samples - priming.to_int64() >= valid {
      break
    }
  }
  let available = samples - priming.to_int64()
  let valid = valid_frames.unwrap_or(available)
  guard valid > 0L && valid <= available else {
    return Err("caf: insufficient Opus samples for presentation")
  }
  guard count <= 16777216 &&
    size + lengths.length().to_int64() <= 0x7fffffffL - 135L else {
    return Err("caf: Opus output is too large")
  }
  let desc : Array[Byte] = []
  caf_mux_double(desc, 48000.0)
  caf_mux_tag(desc, "opus")
  caf_mux_u32be(desc, 0U)
  caf_mux_u32be(desc, 0U) // variable bytes per packet
  caf_mux_u32be(desc, 0U) // variable samples per packet
  caf_mux_u32be(desc, channels.reinterpret_as_uint())
  caf_mux_u32be(desc, 0U)
  let table : Array[Byte] = []
  caf_mux_u64be(table, count.to_uint64())
  caf_mux_u64be(table, valid.reinterpret_as_uint64())
  caf_mux_u32be(table, priming.reinterpret_as_uint())
  caf_mux_u32be(table, (available - valid).to_int().reinterpret_as_uint())
  table.append(lengths)
  let out = b"caff\x00\x01\x00\x00".to_array()
  caf_mux_chunk(out, "desc", desc)
  caf_mux_chunk(out, "kuki", caf_opus_head(channels, 48000, priming).to_array())
  caf_mux_chunk(out, "pakt", table)
  caf_mux_tag(out, "data")
  caf_mux_u64be(out, (size + 4L).reinterpret_as_uint64())
  caf_mux_u32be(out, 0U)
  for i in 0..<count {
    for byte in packets[i] {
      out.push(byte)
    }
  }
  Ok(Bytes::from_array(out))
}
