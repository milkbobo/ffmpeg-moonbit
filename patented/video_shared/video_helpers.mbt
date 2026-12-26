// Moved to patented/video_shared on 2026-12-08.
///|
/// `2^(k/6) * 1024` for k = 0..5: shared rate-control QP jump helper used by
/// both H.264 and HEVC encoders.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub let h264_rc_pow2_sixth : FixedArray[Int32] = [
  1024, 1149, 1290, 1448, 1625, 1825,
]

///|
pub fn h264_rc_qp_jump(size : Int32, target : Int32) -> Int32 {
  if size == target || size <= 0 || target <= 0 {
    return 0
  }
  let over = size > target
  let hi = (if over { size } else { target }).to_int64()
  let lo = (if over { target } else { size }).to_int64()
  let mut j = 0
  while j < 30 {
    let k = j + 1
    let scaled = (lo * h264_rc_pow2_sixth[k % 6].to_int64()) << (k / 6)
    if hi * 1024L >= scaled {
      j = k
    } else {
      break
    }
  }
  if over {
    j
  } else {
    -j
  }
}

///|
/// `ff_ctz`: number of trailing zero bits of a non-zero byte.
pub fn ctz8(v : Int32) -> Int32 {
  let mut n = 0
  while ((v >> n) & 1) == 0 {
    n = n + 1
  }
  n
}

///|
/// Byte cursor standing in for `GetByteContext` over a SEI payload.
pub(all) struct SeiByteCursor {
  data : Bytes
  mut pos : Int32
}

///|
pub fn sei_cur_new(data : Bytes) -> SeiByteCursor {
  { data, pos: 0, }
}

///|
pub fn SeiByteCursor::left(self : SeiByteCursor) -> Int32 {
  self.data.length() - self.pos
}

///|
pub fn SeiByteCursor::skip(self : SeiByteCursor, n : Int32) -> Unit {
  self.pos = (self.pos + n).min(self.data.length())
}

///|
pub fn SeiByteCursor::peek(self : SeiByteCursor) -> Int32 {
  if self.pos >= self.data.length() {
    return 0
  }
  self.data[self.pos].to_int()
}

///|
pub fn SeiByteCursor::get(self : SeiByteCursor) -> Int32 {
  if self.pos >= self.data.length() {
    return 0
  }
  let b = self.data[self.pos].to_int()
  self.pos = self.pos + 1
  b
}

///|
pub fn SeiByteCursor::peek_le16(self : SeiByteCursor) -> Int32 {
  if self.pos + 1 >= self.data.length() {
    return 0
  }
  self.data[self.pos].to_int() | (self.data[self.pos + 1].to_int() << 8)
}

///|
pub fn SeiByteCursor::get_be16(self : SeiByteCursor) -> Int32 {
  if self.pos + 1 >= self.data.length() {
    self.pos = self.data.length()
    return 0
  }
  let v = (self.data[self.pos].to_int() << 8) | self.data[self.pos + 1].to_int()
  self.pos = self.pos + 2
  v
}

///|
pub fn SeiByteCursor::get_be32(self : SeiByteCursor) -> UInt32 {
  let mut v : UInt32 = 0
  for _i = 0; _i < 4; _i = _i + 1 {
    v = (v << 8) | self.get().reinterpret_as_uint()
  }
  v
}

///|
pub fn SeiByteCursor::get_buffer(self : SeiByteCursor, size : Int32) -> Bytes {
  let b = self.data.clamped_view(start=self.pos, end=self.pos + size).to_owned()
  self.pos = self.pos + size
  b
}

///|
/// Concatenate byte chunks (shared by H.264 / HEVC / AV1 whitebox tests).
pub fn bcat(parts : Array[Bytes]) -> Bytes {
  let out : Array[Byte] = []
  for p in parts {
    for b in p {
      out.push(b)
    }
  }
  Bytes::from_array(out[:])
}

///|
/// Format the first `n` bytes of a digest as lowercase hex (shared by H.264 /
/// HEVC / AV1 whitebox tests).
pub fn h264_hex(bytes : FixedArray[Byte], n : Int32) -> String {
  let digits : Bytes = b"0123456789abcdef"
  let chars : Array[Char] = []
  for i = 0; i < n; i = i + 1 {
    let v = bytes[i].to_uint().reinterpret_as_int()
    chars.push(digits[(v >> 4) & 0xF].to_char())
    chars.push(digits[v & 0xF].to_char())
  }
  String::from_array(chars[:])
}
