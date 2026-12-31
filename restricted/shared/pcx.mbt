// Ported from FFmpeg libavcodec/pcx.c:
// Copyright (c) 2007, 2008 Ivo van Poorten
///|
/// Common PC Paintbrush pieces of the MoonBit port.
/// FFmpeg libavcodec `pcx.c` copyright (c) 2007, 2008 Ivo van Poorten,
/// licensed under LGPL-2.1-or-later; this port keeps the same license,
/// distributed without warranty. See LICENSE.md.
/// Moved to the restricted common package on 2026-12-08.

///|
/// Packed RGB24 or PAL8. For PAL8, data contains the tightly packed index
/// rows followed by 256 BGRA entries, matching FFmpeg's rawvideo layout.
pub(all) struct PcxImage {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
}
