// Ported from FFmpeg libavformat/w64.c:
// Copyright (c) 2009 Daniel Verkamp
// Wave64 GUID and alignment helpers split on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/w64.c, copyright (c) 2009 Daniel Verkamp.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
fn w64_bytes(values : Array[Int32]) -> Bytes {
  let out : Array[Byte] = []
  for v in values {
    out.push(v.to_byte())
  }
  Bytes::from_array(out)
}

///|
pub let w64_guid_riff : Bytes = w64_bytes([
  0x72, 0x69, 0x66, 0x66, 0x2E, 0x91, 0xCF, 0x11, 0xA5, 0xD6, 0x28, 0xDB, 0x04, 0xC1,
  0x00, 0x00,
])

///|
fn w64_guid(cc : String) -> Bytes {
  let out : Array[Byte] = []
  for c in cc {
    out.push(c.to_int().to_byte())
  }
  for
    v in [
      0xF3, 0xAC, 0xD3, 0x11, 0x8C, 0xD1, 0x00, 0xC0, 0x4F, 0x8E, 0xDB, 0x8A,
    ] {
    out.push(v.to_byte())
  }
  Bytes::from_array(out)
}

///|
pub let w64_guid_wave : Bytes = w64_guid("wave")

///|
pub let w64_guid_fmt : Bytes = w64_guid("fmt ")

///|
pub let w64_guid_fact : Bytes = w64_guid("fact")

///|
pub let w64_guid_data : Bytes = w64_guid("data")

///|
pub fn w64_align8(v : Int64) -> Int64 {
  (v + 7L) & -8L
}

///|
/// GUID of the Wave64 summary list (`ff_w64_guid_summarylist`).
pub fn w64_summary_guid() -> Bytes {
  w64_bytes([
    0xBC, 0x94, 0x5F, 0x92, 0x5A, 0x52, 0xD2, 0x11, 0x86, 0xDC, 0x00, 0xC0, 0x4F,
    0x8E, 0xDB, 0x8A,
  ])
}
