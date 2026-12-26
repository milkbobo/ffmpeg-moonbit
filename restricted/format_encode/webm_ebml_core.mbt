// Moved to the restricted format_encode package on 2026-12-08.
///|
/// Pure EBML / Matroska / WebM element-writing primitives.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn webm_id(dst : Array[Byte], id : UInt32, len : Int32) -> Unit {
  for i in 0..<len {
    dst.push(((id >> (8 * (len - 1 - i))) & 0xFFU).to_byte())
  }
}


///|
pub fn webm_size(dst : Array[Byte], size : Int32) -> Unit {
  let v = size.to_int64()
  let mut len = 1
  while len < 8 && v >= (1L << (7 * len)) - 1L {
    len = len + 1
  }
  let payload_bits = 8 - len
  let first = (1 << (8 - len)) |
    ((v >> (8 * (len - 1))) & ((1L << payload_bits) - 1L)).to_int()
  dst.push(first.to_byte())
  for i in 1..<len {
    dst.push(((v >> (8 * (len - 1 - i))) & 0xFFL).to_int().to_byte())
  }
}


///|
pub fn webm_elem(
  dst : Array[Byte],
  id : UInt32,
  id_len : Int32,
  body : Array[Byte],
) -> Unit {
  webm_id(dst, id, id_len)
  webm_size(dst, body.length())
  dst.append(body)
}


///|
pub fn webm_uint_body(value : UInt64) -> Array[Byte] {
  let body : Array[Byte] = []
  let mut started = false
  for i in 0..<8 {
    let b = ((value >> (8 * (7 - i))) & 0xFFUL).to_int()
    if b != 0 || started || i == 7 {
      body.push(b.to_byte())
      started = true
    }
  }
  body
}


///|
pub fn webm_uint_elem(
  dst : Array[Byte],
  id : UInt32,
  id_len : Int32,
  value : UInt64,
) -> Unit {
  webm_elem(dst, id, id_len, webm_uint_body(value))
}


///|
pub fn webm_string_elem(
  dst : Array[Byte],
  id : UInt32,
  id_len : Int32,
  text : String,
) -> Unit {
  let body : Array[Byte] = []
  for c in text {
    body.push(c.to_int().to_byte())
  }
  webm_elem(dst, id, id_len, body)
}


///|
pub fn webm_float_elem(
  dst : Array[Byte],
  id : UInt32,
  id_len : Int32,
  value : Double,
) -> Unit {
  let bits = value.reinterpret_as_int64()
  let body : Array[Byte] = []
  for i in 0..<8 {
    body.push(((bits >> (8 * (7 - i))) & 0xFFL).to_int().to_byte())
  }
  webm_elem(dst, id, id_len, body)
}


///|
/// Minimal-width two's-complement EBML signed integer.
pub fn mkv_sint_elem(
  dst : Array[Byte],
  id : UInt32,
  id_len : Int32,
  value : Int64,
) -> Unit {
  let mut width = 1
  while width < 8 {
    let min = -(1L << (8 * width - 1))
    let max = (1L << (8 * width - 1)) - 1L
    if value >= min && value <= max {
      break
    }
    width = width + 1
  }
  let body : Array[Byte] = []
  for i in 0..<width {
    body.push(((value >> (8 * (width - 1 - i))) & 0xFFL).to_int().to_byte())
  }
  webm_elem(dst, id, id_len, body)
}

