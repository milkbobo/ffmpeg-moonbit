// Ported from FFmpeg libavcodec/pngdec.c and libavcodec/pngenc.c:
// Copyright (c) 2003 Fabrice Bellard
///|
/// Common PNG chunk operations from the MoonBit PNG/APNG port.
/// FFmpeg n9.0.3 libavcodec/pngdec.c copyright (c) 2003 Fabrice Bellard.
/// LGPL-2.1-or-later, distributed without warranty, including implied
/// merchantability or fitness for a particular purpose. See LICENSE.md.
/// Moved to the common MoonBit package on 2026-12-08.

///|
/// CRC-32 computed over a complete PNG chunk type-and-data range, i.e. the
/// value stored in the chunk's trailing CRC field. FFmpeg uses
/// `~av_crc(AV_CRC_32_IEEE_LE, UINT32_MAX, ...)`.
pub fn png_crc32(data : Bytes) -> Int32 {
  let table = av_crc_init(true, 32, 0xEDB88320).unwrap()
  av_crc(table, 0xFFFFFFFFU, data).reinterpret_as_int() ^ -1
}

///|
pub fn png_channels(color_type : Int32) -> Int32 {
  match color_type {
    0 => 1
    2 => 3
    3 => 1
    4 => 2
    6 => 4
    _ => 0
  }
}

///|
pub fn apng_put_u32(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 24) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
pub fn apng_put_chunk(
  out : Array[Byte],
  kind : Bytes,
  body : Array[Byte],
) -> Unit {
  apng_put_u32(out, body.length())
  let typed : Array[Byte] = []
  for b in kind {
    typed.push(b)
  }
  for b in body {
    typed.push(b)
  }
  for b in typed {
    out.push(b)
  }
  apng_put_u32(out, png_crc32(Bytes::from_array(typed[:])))
}
