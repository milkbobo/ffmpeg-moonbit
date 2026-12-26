///|
/// Split ADTS-framed AAC bytes from a TS PES payload into access units.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn remux_ts_aac_units(payload : Bytes) -> Result[Array[Bytes], String] {
  let units : Array[Bytes] = []
  let mut pos = 0
  while pos < payload.length() {
    if payload.length() - pos < 7 ||
      payload[pos] != 0xFF ||
      (payload[pos + 1].to_int() & 0xF6) != 0xF0 {
      return Err("remux: TS audio payload is not ADTS")
    }
    let header = @patented_shared.av_aac_adts_header_size +
      (if (payload[pos + 1].to_int() & 1) == 0 { 2 } else { 0 })
    let frame_len = ((payload[pos + 3].to_int() & 3) << 11) |
      (payload[pos + 4].to_int() << 3) |
      (payload[pos + 5].to_int() >> 5)
    if frame_len <= header || frame_len > payload.length() - pos {
      return Err("remux: invalid ADTS frame length")
    }
    units.push(payload[pos + header:pos + frame_len].to_owned())
    pos += frame_len
  }
  if units.length() == 0 {
    return Err("remux: empty TS audio payload")
  }
  Ok(units)
}

///|
/// Strip an in-band ADTS header when the complete header is present.
pub fn aac_strip_adts(data : Bytes) -> Bytes {
  if data.length() >= 7 && data[0] == 0xFF && (data[1].to_int() & 0xF0) == 0xF0 {
    let header = if (data[1].to_int() & 1) != 0 { 7 } else { 9 }
    if header <= data.length() {
      data[header:].to_owned()
    } else {
      data
    }
  } else {
    data
  }
}

///|
/// Build the 2-byte AudioSpecificConfig from an ADTS header's raw fields:
/// 5-bit audio object type, 4-bit sampling frequency index, 4-bit channel
/// configuration, then the three zero GASpecificConfig bits.
pub fn ts_adts_to_asc(
  object_type : Int32,
  sampling_index : Int32,
  chan_config : Int32,
) -> Bytes {
  let v = ((object_type & 0x1F) << 11) |
    ((sampling_index & 0xF) << 7) |
    ((chan_config & 0xF) << 3)
  Bytes::from_array([(v >> 8).to_byte(), (v & 0xFF).to_byte()])
}

///|
/// Read the length table of a RealMedia variable-bitrate AAC packet group.
pub fn rm_aac_subpacket_lengths(
  lengths : FixedArray[Int32],
  read_be16 : () -> Int32,
) -> Int32 {
  let count = (read_be16() & 0xF0) >> 4
  for i in 0..<count {
    lengths[i] = read_be16()
  }
  count
}
