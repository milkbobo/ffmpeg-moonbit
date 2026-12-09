// DTS Type IV burst writing moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/spdifenc.c and libavcodec/dca_parser.c.
// Copyright (c) 2009 Bartlomiej Wolowiec, (c) 2010 and 2020 Anssi Hannula,
// and (c) 2010 Carl Eugen Hoyos.
// Copyright (c) 2004 Gildas Bazin, (c) 2004 Benjamin Zores,
// (c) 2006 Benjamin Larsson, and (c) 2007 Konstantin Shishkov.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn spdif_dtshd_length_code(size : Int32) -> Int32 {
  // Align the preamble plus the Type IV payload to 16 bytes.
  ((size + 8 + 15) & -16) - 8
}

///|
fn spdif_dtshd_exss_size(data : BytesView) -> Int32? {
  guard data.length() >= 10 else { return None }
  let bits = @shared.BitReader::new(data[:10].to_owned())
  bits.skip(42)
  let wide = bits.read1() != 0U
  let header_size = bits.read(if wide { 12 } else { 8 }).reinterpret_as_int() +
    1
  let size = bits.read(if wide { 20 } else { 16 }).reinterpret_as_int() + 1
  if header_size >= 10 && size >= header_size && size <= data.length() {
    Some(size)
  } else {
    None
  }
}

///|
fn spdif_dtshd_subtype(
  rate : Int32,
  core : @patented_format_shared.SpdifDtsCore,
) -> Int32? {
  let carrier_samples = rate.to_int64() * core.samples.to_int64()
  let core_rate = core.sample_rate.to_int64()
  guard carrier_samples % core_rate == 0L else { return None }
  match carrier_samples / core_rate {
    512L => Some(0)
    1024L => Some(1)
    2048L => Some(2)
    4096L => Some(3)
    8192L => Some(4)
    16384L => Some(5)
    _ => None
  }
}

///|
pub fn spdif_mux_dtshd(
  data : BytesView,
  rate : Int32,
  parse_core : (BytesView) -> @patented_format_shared.SpdifDtsCore?,
  emit : (BytesView, Int32) -> Result[Unit, String],
) -> Result[Unit, String] {
  guard !data.is_empty() else { return Err("spdif: no DTS core frames") }
  let mut start = 0
  let mut format = None
  while start < data.length() {
    let view = data[start:]
    guard view is [0x7f, 0xfe, 0x80, 0x01, ..] &&
      parse_core(view) is Some(core) &&
      core.frame_size <= view.length() else {
      return Err("spdif: expected a complete 16-bit big-endian DTS core")
    }
    let config = (core.sample_rate, core.channels)
    if format is Some(first) && config != first {
      return Err("spdif: changing DTS stream format")
    }
    format = Some(config)
    guard spdif_dtshd_subtype(rate, core) is Some(subtype) else {
      return Err(
        "spdif: DTS carrier rate does not yield a supported burst period",
      )
    }
    let core_end = start + core.frame_size
    let mut end = @pending_shared.dts_next_boundary(data, core_end)
    while @pending_shared.dts_has_extension(data[end:]) {
      guard spdif_dtshd_exss_size(data[end:]) is Some(size) else {
        return Err("spdif: invalid or truncated DTS-HD extension")
      }
      end = @pending_shared.dts_next_boundary(data, end + size)
    }
    let period = 2048 << subtype
    let packet_capacity = period - 8 - 12
    let packet_end = if end - start <= packet_capacity { end } else { core_end }
    guard packet_end - start <= packet_capacity else {
      return Err("spdif: DTS core exceeds type IV burst capacity")
    }
    let payload = @patented_format_shared.spdif_dtshd_start_code.to_array()
    @format_shared.aiff_mux_u16be(payload, packet_end - start)
    for byte in data[start:packet_end] {
      payload.push(byte)
    }
    if emit(Bytes::from_array(payload)[:], 0x11 | (subtype << 8)) is Err(error) {
      return Err(error)
    }
    start = end
  }
  Ok(())
}
