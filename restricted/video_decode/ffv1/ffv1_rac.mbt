/// MoonBit port of FFmpeg 9.0.3 `libavcodec/rangecoder.c` / `rangecoder.h`
/// (LGPL-2.1-or-later, Copyright (c) 2004 Michael Niedermayer
/// <michaelni@gmx.at>). This port keeps the same license. Distributed without
/// warranty, including implied merchantability or fitness for a particular
/// purpose. See LICENSE.md.
///
/// The binary range coder shared by the FFV1 decoder and encoder. The C
/// operates on `uint8_t` state tables and a moving `bytestream` pointer; here
/// the stream is a mutable byte array plus `pos`/`end` offsets and the state
/// tables are `Int` arrays holding the same 1..255 values.

///|
pub(all) struct RangeCoder {
  mut low : Int
  mut range : Int
  mut outstanding_count : Int
  mut outstanding_byte : Int
  mut zero_state : FixedArray[Int]
  mut one_state : FixedArray[Int]
  mut buf : Array[Byte]
  /// Position of the first byte of this coder's slice.
  mut base : Int
  /// `bytestream`: next byte the coder reads or writes.
  mut pos : Int
  /// `bytestream_end`.
  mut end : Int
  mut overread : Int
}

///|
/// Fresh coder over an empty stream; call `init_encoder`/`init_decoder`
/// before use.
pub fn RangeCoder::make() -> RangeCoder {
  {
    low: 0,
    range: 0xFF00,
    outstanding_count: 0,
    outstanding_byte: -1,
    zero_state: FixedArray::make(256, 0),
    one_state: FixedArray::make(256, 0),
    buf: Array::make(0, b'\x00'),
    base: 0,
    pos: 0,
    end: 0,
    overread: 0,
  }
}

///|
fn RangeCoder::byte_at(self : RangeCoder, i : Int) -> Int {
  if i >= 0 && i < self.buf.length() {
    self.buf[i].to_int()
  } else {
    0
  }
}

///|
/// `ff_init_range_encoder`.
pub fn RangeCoder::init_encoder(
  self : RangeCoder,
  buf : Array[Byte],
  start : Int,
  end : Int,
) -> Unit {
  self.base = start
  self.pos = start
  self.end = end
  self.low = 0
  self.range = 0xFF00
  self.outstanding_count = 0
  self.outstanding_byte = -1
  self.buf = buf
  self.overread = 0
}

///|
/// `ff_init_range_decoder`.
pub fn RangeCoder::init_decoder(
  self : RangeCoder,
  buf : Array[Byte],
  start : Int,
  end : Int,
) -> Unit {
  self.init_encoder(buf, start, end)
  self.low = self.byte_at(start) * 256 + self.byte_at(start + 1)
  self.pos = start + 2
  self.overread = 0
  if self.low >= 0xFF00 {
    self.low = 0xFF00
    self.end = self.pos
  }
}

///|
/// `ff_build_rac_states` with the FFV1 factor `0.05 * (1LL << 32)` (the call
/// sites pass the truncated integer 214748364) and `max_p = 256 - 8`.
pub fn RangeCoder::build_rac_states(self : RangeCoder, factor : Int, max_p : Int) -> Unit {
  let one : Int64 = 1L << 32
  self.zero_state.fill(0)
  self.one_state.fill(0)
  let mut last_p8 = 0
  let mut p : Int64 = one / 2L
  for i = 0; i < 128; i = i + 1 {
    let mut p8 = ((256L * p + one / 2L) >> 32).to_int()
    if p8 <= last_p8 {
      p8 = last_p8 + 1
    }
    if last_p8 != 0 && last_p8 < 256 && p8 <= max_p {
      self.one_state[last_p8] = p8
    }
    p = p + (((one - p) * factor.to_int64() + one / 2L) >> 32)
    last_p8 = p8
  }
  for i = (256 - max_p); i <= max_p; i = i + 1 {
    if self.one_state[i] != 0 {
      continue
    }
    let mut p : Int64 = (i.to_int64() * one + 128L) >> 8
    p = p + (((one - p) * factor.to_int64() + one / 2L) >> 32)
    let mut p8 = ((256L * p + one / 2L) >> 32).to_int()
    if p8 <= i {
      p8 = i + 1
    }
    if p8 > max_p {
      p8 = max_p
    }
    self.one_state[i] = p8
  }
  for i = 1; i < 255; i = i + 1 {
    self.zero_state[i] = 256 - self.one_state[256 - i]
  }
}

///|
/// `renorm_encoder`. The C's condition compares `(unsigned)(low - 0xFF01)` to
/// `0x10000 - 0xFF01U`, so the flush branch also fires when `low < 0xFF01`
/// (the wrapped case); its `mask` is `-1`/`0`, i.e. output bytes `0xFF`/`0x00`.
fn RangeCoder::renorm_encoder(self : RangeCoder) -> Unit {
  let diff = self.low - 0xFF01
  if diff < 0 || diff >= 0x10000 - 0xFF01 {
    let ones = diff < 0
    if self.outstanding_byte >= 0 {
      let out = if ones {
        self.outstanding_byte
      } else {
        self.outstanding_byte + 1
      }
      if self.pos >= 0 && self.pos < self.buf.length() {
        self.buf[self.pos] = out.to_byte()
      }
      self.pos = self.pos + 1
    }
    while self.outstanding_count > 0 {
      if self.pos >= 0 && self.pos < self.buf.length() {
        self.buf[self.pos] = if ones { b'\xFF' } else { b'\x00' }
      }
      self.pos = self.pos + 1
      self.outstanding_count = self.outstanding_count - 1
    }
    self.outstanding_byte = self.low >> 8
  } else {
    self.outstanding_count = self.outstanding_count + 1
  }
  self.low = (self.low & 0xFF) << 8
  self.range = self.range << 8
}

///|
/// `refill`.
fn RangeCoder::refill(self : RangeCoder) -> Unit {
  self.range = self.range << 8
  self.low = self.low << 8
  if self.pos < self.end {
    self.low = self.low + self.byte_at(self.pos)
    self.pos = self.pos + 1
  } else {
    self.overread = self.overread + 1
  }
}

///|
/// `get_rac`: decode one bit with the state byte at `states[idx]`.
pub fn RangeCoder::get_rac(
  self : RangeCoder,
  states : FixedArray[Int],
  idx : Int,
) -> Int {
  let range1 = (self.range * states[idx]) >> 8
  self.range = self.range - range1
  if self.low < self.range {
    states[idx] = self.zero_state[states[idx]]
    if self.range < 0x100 {
      self.refill()
    }
    0
  } else {
    self.low = self.low - self.range
    states[idx] = self.one_state[states[idx]]
    self.range = range1
    if self.range < 0x100 {
      self.refill()
    }
    1
  }
}

///|
/// `put_rac`: encode one bit with the state byte at `states[idx]`.
pub fn RangeCoder::put_rac(
  self : RangeCoder,
  states : FixedArray[Int],
  idx : Int,
  bit : Int,
) -> Unit {
  let range1 = (self.range * states[idx]) >> 8
  if bit == 0 {
    self.range = self.range - range1
    states[idx] = self.zero_state[states[idx]]
  } else {
    self.low = self.low + self.range - range1
    self.range = range1
    states[idx] = self.one_state[states[idx]]
  }
  if self.range < 0x100 {
    self.renorm_encoder()
  }
}

///|
/// `get_rac_count`.
pub fn RangeCoder::rac_count(self : RangeCoder) -> Int {
  let mut x = self.pos - self.base + self.outstanding_count
  if self.outstanding_byte >= 0 {
    x = x + 1
  }
  8 * x - log2_u32(self.range.reinterpret_as_uint())
}

///|
/// `ff_rac_terminate`: returns the number of bytes written.
pub fn RangeCoder::rac_terminate(self : RangeCoder, version : Int) -> Int {
  if version == 1 {
    let end_state : FixedArray[Int] = FixedArray::make(1, 129)
    self.put_rac(end_state, 0, 0)
  }
  self.range = 0xFF
  self.low = self.low + 0xFF
  self.renorm_encoder()
  self.range = 0xFF
  self.renorm_encoder()
  self.pos - self.base
}

///|
/// `av_log2` for the values the range coder sees (its `range` stays below
/// 2^24).
pub fn log2_u32(v : UInt32) -> Int {
  let mut n = 0
  let mut x = v
  if x >= 0x10000U {
    n = n + 16
    x = x >> 16
  }
  if x >= 0x100U {
    n = n + 8
    x = x >> 8
  }
  if x >= 0x10U {
    n = n + 4
    x = x >> 4
  }
  if x >= 0x4U {
    n = n + 2
    x = x >> 2
  }
  if x >= 0x2U {
    n = n + 1
  }
  n
}

///|
/// `av_ceil_log2`: smallest `n` with `1 << n >= v`.
pub fn ceil_log2_u32(v : UInt32) -> Int {
  if v <= 1U {
    0
  } else {
    log2_u32(v - 1U) + 1
  }
}

///|
/// Copy a `Bytes` packet into a mutable byte array for the range coder.
pub fn bytes_to_byte_array(b : Bytes) -> Array[Byte] {
  let out : Array[Byte] = Array::make(b.length(), b'\x00')
  for i = 0; i < b.length(); i = i + 1 {
    out[i] = b[i]
  }
  out
}

///|
pub fn rb24(data : Array[Byte], pos : Int) -> Int {
  let b0 = if pos >= 0 && pos < data.length() { data[pos].to_int() } else { 0 }
  let b1 = if pos + 1 >= 0 && pos + 1 < data.length() {
    data[pos + 1].to_int()
  } else {
    0
  }
  let b2 = if pos + 2 >= 0 && pos + 2 < data.length() {
    data[pos + 2].to_int()
  } else {
    0
  }
  (b0 << 16) | (b1 << 8) | b2
}

///|
/// CRC over `data[begin..end)` seeded with `crc`.
pub fn crc32_range(
  table : FixedArray[UInt32],
  data : Array[Byte],
  begin : Int,
  end : Int,
  crc : UInt32,
) -> UInt32 {
  let mut crc = crc
  for i = begin; i < end; i = i + 1 {
    let byte = if i >= 0 && i < data.length() {
      data[i].to_int().reinterpret_as_uint()
    } else {
      0U
    }
    let idx = ((crc ^ byte) & 0xFFU).reinterpret_as_int()
    crc = table[idx] ^ (crc >> 8)
  }
  crc
}
