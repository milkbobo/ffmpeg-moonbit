// Generic FLV audio tag serialization, moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/flvenc.c. LGPL-2.1-or-later.
// Copyright (c) 2003 The FFmpeg Project.
// Distributed WITHOUT ANY WARRANTY.

///|
pub let flv_audio_header : Bytes = b"FLV\x01\x04\x00\x00\x00\x09\x00\x00\x00\x00"

///|
pub fn flv_write_audio_tag(
  out : Array[Byte],
  pts : Int64,
  prefix : Bytes,
  payload : BytesView,
) -> Result[Unit, String] {
  guard pts >= 0L && pts <= 0x7fffffffL else {
    return Err("flv: audio timestamp out of range")
  }
  guard payload.length() <= 0xffffff - prefix.length() &&
    out.length().to_int64() +
    prefix.length().to_int64() +
    payload.length().to_int64() +
    15L <=
    0x7fffffffL else {
    return Err("flv: audio tag or file too large")
  }
  let size = prefix.length() + payload.length()
  let ms = pts.to_int()
  out.push(8)
  out.push((size >> 16).to_byte())
  out.push((size >> 8).to_byte())
  out.push(size.to_byte())
  out.push((ms >> 16).to_byte())
  out.push((ms >> 8).to_byte())
  out.push(ms.to_byte())
  out.push((ms >> 24).to_byte())
  for _ in 0..<3 {
    out.push(0)
  }
  for byte in prefix {
    out.push(byte)
  }
  for byte in payload {
    out.push(byte)
  }
  @format_shared.aiff_mux_u32be(out, (size + 11).reinterpret_as_uint())
  Ok(())
}
