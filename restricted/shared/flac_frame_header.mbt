// FLAC header parsing shared by the decoder and Ogg writer since 2026-12-09.
// Based on FFmpeg n9.0.3 libavcodec/flac.c.
// Copyright (c) 2009 Justin Ruggles.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// `ff_flac_sample_rate_table[16]`.
let flac_sample_rates : FixedArray[Int32] = [
  0, 88200, 176400, 192000, 8000, 16000, 22050, 24000, 32000, 44100, 48000, 96000,
  0, 0, 0, 0,
]

///|
/// `ff_flac_blocksize_table[16]`.
let flac_blocksizes : FixedArray[Int32] = [
  0, 192, 576, 1152, 2304, 4608, 0, 0, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768,
]

///|
/// `sample_size_table[8]`.
let flac_sample_sizes : FixedArray[Int32] = [0, 8, 12, 0, 16, 20, 24, 32]

///|
/// `get_utf8`: FLAC's UTF-8-coded frame/sample number.
fn flac_utf8(gb : BitReader) -> Result[Int64, String] {
  let b0 = gb.read(8).reinterpret_as_int()
  let mut ones = 0
  let mut mask = 0x80
  while ones < 8 && (b0 & mask) != 0 {
    ones = ones + 1
    mask = mask >> 1
  }
  if ones == 0 {
    return Ok((b0 & 0x7F).to_int64())
  }
  if ones == 1 || ones == 8 {
    return Err("flac: invalid UTF-8 number")
  }
  let mut val = (b0 & ((1 << (7 - ones)) - 1)).to_int64()
  for k = 1; k < ones; k = k + 1 {
    let b = gb.read(8).reinterpret_as_int()
    if (b & 0xC0) != 0x80 {
      return Err("flac: invalid UTF-8 continuation")
    }
    val = (val << 6) | (b & 0x3F).to_int64()
  }
  Ok(val)
}

///|
/// One parsed FLAC frame header.
pub struct FlacFrame {
  blocksize : Int32
  channels : Int32
  ch_mode : Int32
  bps : Int32
  sample_rate : Int32
}

///|
/// `ff_flac_decode_frame_header`, minus CRC verification. The reader is left
/// at the start of the first subframe.
pub fn flac_frame_header(
  gb : BitReader,
  stream_bps : Int32,
) -> Result[FlacFrame, String] {
  if (gb.read(15) & 0x7FFF) != 0x7FFC {
    return Err("flac: invalid frame sync")
  }
  let variable_blocksize = gb.read1() != 0
  let bs_code = gb.read(4).reinterpret_as_int()
  let sr_code = gb.read(4).reinterpret_as_int()
  let ch_raw = gb.read(4).reinterpret_as_int()
  let mut channels = 0
  let mut ch_mode = 0
  if ch_raw < 8 {
    channels = ch_raw + 1
  } else if ch_raw < 11 {
    channels = 2
    ch_mode = ch_raw - 7
  } else {
    return Err("flac: invalid channel mode")
  }
  let bps_code = gb.read(3).reinterpret_as_int()
  if bps_code == 3 {
    return Err("flac: invalid sample size code")
  }
  let mut bps = flac_sample_sizes[bps_code]
  if gb.read1() != 0 {
    return Err("flac: invalid header padding")
  }
  let number = match flac_utf8(gb) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let max_number = if variable_blocksize { 0xFFFFFFFFFL } else { 0x7FFFFFFFL }
  if number < 0L || number > max_number {
    return Err("flac: frame number out of range")
  }
  let mut blocksize = 0
  if bs_code == 0 {
    return Err("flac: reserved blocksize code")
  } else if bs_code == 6 {
    blocksize = gb.read(8).reinterpret_as_int() + 1
  } else if bs_code == 7 {
    blocksize = gb.read(16).reinterpret_as_int() + 1
  } else {
    blocksize = flac_blocksizes[bs_code]
  }
  let sample_rate = if sr_code < 12 {
    flac_sample_rates[sr_code]
  } else if sr_code == 12 {
    gb.read(8).reinterpret_as_int() * 1000
  } else if sr_code == 13 {
    gb.read(16).reinterpret_as_int()
  } else if sr_code == 14 {
    gb.read(16).reinterpret_as_int() * 10
  } else {
    return Err("flac: illegal sample rate code")
  }
  gb.skip(8) // header CRC-8
  if bps == 0 {
    bps = stream_bps
  } else if stream_bps != 0 && bps != stream_bps {
    return Err("flac: bit depth changes mid-stream")
  }
  Ok({ blocksize, channels, ch_mode, bps, sample_rate, })
}

///|
/// Read the number of samples per channel from an encoded FLAC frame header.
///
/// ```mbt check
/// test {
///   assert_true(
///     @shared.flac_frame_samples(b"") is Err("flac: truncated frame header"),
///   )
/// }
/// ```
pub fn flac_frame_samples(data : Bytes) -> Result[Int32, String] {
  if data.length() < 6 {
    return Err("flac: truncated frame header")
  }
  let reader = BitReader::new(data)
  let frame = match flac_frame_header(reader, 0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if reader.bits_left() < 0 {
    return Err("flac: truncated frame header")
  }
  Ok(frame.blocksize)
}
