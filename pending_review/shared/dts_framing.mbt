// DTS core framing helpers split from pending_review/format_decode on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/dtsdec.c, copyright (c) 2008 Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn dts_has_extension(src : BytesView) -> Bool {
  src is [0x64, 0x58, 0x20, 0x25, ..]
}

///|
pub fn dts_next_boundary(data : BytesView, end : Int32) -> Int32 {
  // A packet may have up to three zero bytes of alignment padding.
  let limit = (data.length() - end).min(3)
  for i in 0..<limit {
    if data[end + i] != 0 {
      return end + i
    }
  }
  end + limit
}
