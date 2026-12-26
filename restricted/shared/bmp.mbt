///|
/// Common BMP (Windows and OS/2 bitmap) pieces of the MoonBit port.
/// FFmpeg libavcodec `bmp.c`, `bmpenc.c` and the run-length part
/// `msrledec.c` are LGPL-2.1-or-later; this port keeps the same license,
/// distributed without warranty. See LICENSE.md.
/// Copyright (c) 2005 Mans Rullgard
/// Copyright (c) 2006, 2007 Michel Bardiaux
/// Copyright (c) 2009 Daniel Verkamp <daniel at drv.nu>
/// Copyright (C) 2008 Konstantin Shishkov
/// Moved to the restricted common package on 2026-12-08.

///|
/// A decoded BMP: the rows from top to bottom, each `width` pixels in the
/// native packing of `pix_fmt` (an FFmpeg pixel-format name: `bgra`, `bgr0`,
/// `bgr24`, `rgb565le`, `rgb555le`, `rgb444le`, `pal8`, `gray8`, and the
/// bit-field orders `abgr`, `argb`, `rgba`, `0bgr`, `0rgb`, `rgb0`). The
/// palette of a `pal8` picture holds 256 R, G, B, A quadruples.
pub(all) struct BmpImage {
  width : Int32
  height : Int32
  pix_fmt : String
  bytes_per_row : Int32
  pixels : Bytes
  palette : Bytes
}

///|
pub fn BmpImage::width(self : BmpImage) -> Int32 {
  self.width
}

///|
pub fn BmpImage::height(self : BmpImage) -> Int32 {
  self.height
}

///|
pub fn BmpImage::pix_fmt(self : BmpImage) -> String {
  self.pix_fmt
}

///|
/// The FFmpeg bit depth of the pixel format (16 for the 16-bit orders).
pub fn BmpImage::bit_depth(self : BmpImage) -> Int32 {
  if self.pix_fmt.has_suffix("le") {
    16
  } else if self.pix_fmt == "monob" {
    1
  } else {
    8
  }
}

///|
pub fn BmpImage::stride(self : BmpImage) -> Int32 {
  self.bytes_per_row
}

///|
/// The rows from top to bottom, each `stride` bytes.
pub fn BmpImage::pixels(self : BmpImage) -> Bytes {
  self.pixels
}

///|
/// 1024 bytes of R, G, B, A for `pal8`, empty otherwise.
pub fn BmpImage::palette(self : BmpImage) -> Bytes {
  self.palette
}

///|
pub const BMP_RGB : Int64 = 0L

///|
pub const BMP_RLE8 : Int64 = 1L

///|
pub const BMP_RLE4 : Int64 = 2L

///|
pub const BMP_BITFIELDS : Int64 = 3L
