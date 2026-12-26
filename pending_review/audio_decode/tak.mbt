// Moved to pending_review/audio_decode on 2026-12-08.
///|
/// TAK (Tom's lossless Audio Kompressor) common bitstream parsing.
/// Ported from FFmpeg 9.0.3 `tak.c` / `tak.h`.
/// Copyright (c) 2012 Paul B Mahol
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
priv struct TakBits {
  data : BytesView
  mut pos : Int32
  mut failed : Bool
}

///|
fn TakBits::new(data : BytesView) -> TakBits {
  if data.length() > 0x7fffffff / 8 {
    return { data, pos: 0, failed: true, }
  }
  { data, pos: 0, failed: false, }
}

///|
fn TakBits::left(self : TakBits) -> Int32 {
  self.data.length() * 8 - self.pos
}

///|
fn TakBits::read(self : TakBits, n : Int32) -> UInt32 {
  if n < 0 || n > 32 || self.pos < 0 || n > self.left() {
    self.failed = true
    return 0U
  }
  let mut value = 0U
  for i in 0..<n {
    let p = self.pos + i
    value = value | (((self.data[p >> 3].to_uint() >> (p & 7)) & 1U) << i)
  }
  self.pos += n
  value
}

///|
fn TakBits::read1(self : TakBits) -> UInt32 {
  self.read(1)
}

///|
fn TakBits::read64(self : TakBits, n : Int32) -> UInt64 {
  if n <= 32 {
    return self.read(n).to_uint64()
  }
  let lo = self.read(32).to_uint64()
  let hi = self.read(n - 32).to_uint64()
  lo | (hi << 32)
}

///|
fn TakBits::sbits(self : TakBits, n : Int32) -> Int32 {
  let value = self.read(n).reinterpret_as_int()
  if n <= 0 || n >= 32 {
    return value
  }
  let sign = 1 << (n - 1)
  if value >= sign {
    value - (sign << 1)
  } else {
    value
  }
}

///|
fn TakBits::skip(self : TakBits, n : Int32) -> Unit {
  if n < 0 || n > self.left() {
    self.failed = true
    return
  }
  self.pos += n
}

///|
fn TakBits::align(self : TakBits) -> Unit {
  self.pos = (self.pos + 7) & -8
}

///|
fn tak_unary_one(bits : TakBits, limit : Int32) -> Int32 {
  let mut value = 0
  while value < limit && bits.read1() == 0U {
    value += 1
  }
  value
}

///|
fn tak_get_esc4(bits : TakBits) -> Int32 {
  if bits.read1() == 1U {
    bits.read(4).reinterpret_as_int() + 1
  } else {
    0
  }
}

///|
pub struct TakStreamInfo {
  mut flags : Int32
  mut codec : Int32
  mut data_type : Int32
  mut sample_rate : Int32
  mut channels : Int32
  mut bps : Int32
  mut frame_num : Int32
  mut frame_samples : Int32
  mut last_frame_samples : Int32
  mut samples : Int64
}

///|
pub fn TakStreamInfo::copy(self : TakStreamInfo) -> TakStreamInfo {
  {
    flags: self.flags,
    codec: self.codec,
    data_type: self.data_type,
    sample_rate: self.sample_rate,
    channels: self.channels,
    bps: self.bps,
    frame_num: self.frame_num,
    frame_samples: self.frame_samples,
    last_frame_samples: self.last_frame_samples,
    samples: self.samples,
  }
}

///|
pub fn TakStreamInfo::empty() -> TakStreamInfo {
  {
    flags: 0,
    codec: 0,
    data_type: 0,
    sample_rate: 0,
    channels: 0,
    bps: 0,
    frame_num: 0,
    frame_samples: 0,
    last_frame_samples: 0,
    samples: 0L,
  }
}

///|
fn tak_frame_samples(rate : Int32, frame_type : Int32) -> Int32 {
  let quants : FixedArray[Int32] = [
    3, 4, 6, 8, 4096, 8192, 16384, 512, 1024, 2048,
  ]
  if frame_type < 0 || frame_type >= quants.length() {
    return 0
  }
  let samples = if frame_type <= 3 {
    (rate * quants[frame_type]) >> 5
  } else {
    quants[frame_type]
  }
  let maximum = if frame_type <= 3 { 16384 } else { (rate * 8) >> 5 }
  if samples <= 0 || samples > maximum {
    0
  } else {
    samples
  }
}

///|
fn tak_parse_streaminfo_into(bits : TakBits, info : TakStreamInfo) -> Bool {
  info.codec = bits.read(6).reinterpret_as_int()
  bits.skip(4)
  let frame_type = bits.read(4).reinterpret_as_int()
  info.samples = bits.read64(35).reinterpret_as_int64()
  info.data_type = bits.read(3).reinterpret_as_int()
  info.sample_rate = bits.read(18).reinterpret_as_int() + 6000
  info.bps = bits.read(5).reinterpret_as_int() + 8
  info.channels = bits.read(4).reinterpret_as_int() + 1
  if bits.read1() == 1U {
    bits.skip(5)
    if bits.read1() == 1U {
      bits.skip(6 * info.channels)
    }
  }
  info.frame_samples = tak_frame_samples(info.sample_rate, frame_type)
  !bits.failed && info.frame_samples > 0
}

///|
/// Parse a STREAMINFO metadata payload.
///
/// # Example
/// ```mbt check
/// test {
///   assert_true(@audio_decode.tak_parse_streaminfo(b"") is Err(_))
/// }
/// ```
pub fn tak_parse_streaminfo(data : BytesView) -> Result[TakStreamInfo, String] {
  let bits = TakBits::new(data)
  let info : TakStreamInfo = {
    flags: 0,
    codec: 0,
    data_type: 0,
    sample_rate: 0,
    channels: 0,
    bps: 0,
    frame_num: 0,
    frame_samples: 0,
    last_frame_samples: 0,
    samples: 0L,
  }
  if !tak_parse_streaminfo_into(bits, info) {
    return Err("tak: invalid stream info")
  }
  Ok(info)
}

///|
fn tak_parse_frame_header_bits(
  bits : TakBits,
  info : TakStreamInfo,
) -> Result[Int32, String] {
  if bits.read(16) != 0xA0FFU {
    return Err("tak: missing sync id")
  }
  info.flags = bits.read(3).reinterpret_as_int()
  info.frame_num = bits.read(21).reinterpret_as_int()
  if (info.flags & 1) != 0 {
    info.last_frame_samples = bits.read(14).reinterpret_as_int() + 1
    bits.skip(2)
  } else {
    info.last_frame_samples = 0
  }
  if (info.flags & 2) != 0 {
    if !tak_parse_streaminfo_into(bits, info) {
      return Err("tak: invalid frame stream info")
    }
    if bits.read(6) != 0U {
      bits.skip(25)
    }
    bits.align()
  }
  if (info.flags & 4) != 0 {
    return Err("tak: frame metadata is not supported")
  }
  if bits.left() < 24 {
    return Err("tak: truncated frame header")
  }
  bits.skip(24)
  if bits.failed {
    return Err("tak: truncated frame header")
  }
  Ok(bits.pos / 8)
}

///|
/// Parse one frame header and update stream information in place. Returns
/// the header size in bytes, including its trailing CRC-24.
pub fn tak_parse_frame_header(
  data : BytesView,
  info : TakStreamInfo,
) -> Result[Int32, String] {
  tak_parse_frame_header_bits(TakBits::new(data), info)
}

///|
let tak_crc_table : FixedArray[UInt32] = @shared.av_crc_init(
  false, 24, 0x864CFBU,
).unwrap()

///|
fn tak_rb24(data : BytesView, off : Int32) -> UInt32 {
  (data[off].to_uint() << 16) |
  (data[off + 1].to_uint() << 8) |
  data[off + 2].to_uint()
}

///|
/// Validate a TAK section ending with its big-endian CRC-24.
pub fn tak_crc_valid(data : BytesView) -> Bool {
  if data.length() < 4 {
    return false
  }
  let end = data.length() - 3
  let crc = @shared.av_crc(tak_crc_table, 0xCE04B7U, data[:end].to_owned())
  crc == tak_rb24(data, end)
}
