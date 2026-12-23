// CAF byte writers from FFmpeg n9.0.3 libavformat/cafenc.c (LGPL-2.1-or-later).
// Copyright (c) 2011 Carl Eugen Hoyos. Distributed WITHOUT ANY WARRANTY.
// Shared between generic CAF and the AAC-specific writer on 2026-12-09.

///|
pub fn caf_mux_u16be(dst : Array[Byte], v : Int32) -> Unit {
  dst.push(((v >> 8) & 0xFF).to_byte())
  dst.push((v & 0xFF).to_byte())
}

///|
pub fn caf_mux_u32be(dst : Array[Byte], v : UInt32) -> Unit {
  dst.push(((v >> 24) & 0xFFU).to_byte())
  dst.push(((v >> 16) & 0xFFU).to_byte())
  dst.push(((v >> 8) & 0xFFU).to_byte())
  dst.push((v & 0xFFU).to_byte())
}

///|
pub fn caf_mux_u64be(dst : Array[Byte], v : UInt64) -> Unit {
  caf_mux_u32be(dst, (v >> 32).to_int().reinterpret_as_uint())
  caf_mux_u32be(dst, (v & 0xFFFFFFFFUL).to_int().reinterpret_as_uint())
}

///|
pub fn caf_mux_double(dst : Array[Byte], v : Double) -> Unit {
  caf_mux_u64be(dst, v.reinterpret_as_uint64())
}

///|
pub fn caf_mux_tag(dst : Array[Byte], tag : String) -> Unit {
  for c in tag {
    dst.push(c.to_int().to_byte())
  }
}

///|
pub fn caf_mux_chunk(
  dst : Array[Byte],
  id : String,
  payload : Array[Byte],
) -> Unit {
  caf_mux_tag(dst, id)
  caf_mux_u64be(dst, payload.length().reinterpret_as_uint().to_uint64())
  dst.append(payload)
}

///|
/// `ff_mp4_write_descr_len`-style size encoding for the ALAC packet table.
pub fn caf_mux_descr_len(dst : Array[Byte], v : Int32) -> Unit {
  if v < 0x80 {
    dst.push(v.to_byte())
    return
  }
  if v < 0x4000 {
    dst.push(((v >> 7) | 0x80).to_byte())
    dst.push((v & 0x7F).to_byte())
    return
  }
  if v < 0x200000 {
    dst.push(((v >> 14) | 0x80).to_byte())
    dst.push((((v >> 7) & 0x7F) | 0x80).to_byte())
    dst.push((v & 0x7F).to_byte())
    return
  }
  dst.push(((v >> 21) | 0x80).to_byte())
  dst.push((((v >> 14) & 0x7F) | 0x80).to_byte())
  dst.push((((v >> 7) & 0x7F) | 0x80).to_byte())
  dst.push((v & 0x7F).to_byte())
}
