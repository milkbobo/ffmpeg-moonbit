///|
/// Common Sun Rasterfile pieces of the MoonBit port.
/// FFmpeg libavcodec `sunrast.c` and `sunrastenc.c` are
/// LGPL-2.1-or-later; this port keeps the same license, distributed
/// without warranty. See LICENSE.md.
/// Copyright (c) 2007, 2008 Ivo van Poorten
/// Copyright (c) 2012 Aneesh Dogra (lionaneesh) <lionaneesh@gmail.com>
/// Moved to the restricted common package on 2026-12-08.

///|
/// A Sun Rasterfile picture: `width` x `height` pixels in the native packing
/// of `pix_fmt` (an FFmpeg pixel-format name: `monow`, `pal8`, `gray`,
/// `bgr24`, `rgb24`, `0bgr` or `0rgb`), its rows from top to bottom.
/// `palette` holds the entries of a `pal8` picture as BGRA bytes, zeros
/// otherwise.
pub(all) struct SunrastImage {
  width : Int32
  height : Int32
  pix_fmt : String
  palette : Bytes
  data : Bytes
}

///|
pub fn SunrastImage::width(self : SunrastImage) -> Int32 {
  self.width
}

///|
pub fn SunrastImage::height(self : SunrastImage) -> Int32 {
  self.height
}

///|
pub fn SunrastImage::pix_fmt(self : SunrastImage) -> String {
  self.pix_fmt
}

///|
pub fn SunrastImage::palette(self : SunrastImage) -> Bytes {
  self.palette
}

///|
pub fn SunrastImage::data(self : SunrastImage) -> Bytes {
  self.data
}
