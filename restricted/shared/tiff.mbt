///|
/// Common TIFF pieces of the MoonBit port.
/// FFmpeg libavcodec `tiff.c`, `tiffenc.c` and `lzw.c` are
/// LGPL-2.1-or-later; this port keeps the same license, distributed
/// without warranty. See LICENSE.md.
/// Copyright (c) 2003 Fabrice Bellard
/// Copyright (c) 2006 Konstantin Shishkov
/// Copyright (c) 2007 Bartlomiej Wolowiec
/// Moved to the restricted common package on 2026-12-08.

///|
/// A TIFF picture: `width` x `height` pixels in the native packing of `pix_fmt`
/// (an FFmpeg pixel-format name), its planes one after the other. `palette`
/// holds the 256 entries of a `pal8` picture as BGRA bytes, zeros otherwise.
pub(all) struct TiffImage {
  width : Int32
  height : Int32
  pix_fmt : String
  /// bits per sample
  bit_depth : Int32
  palette : Bytes
  data : Bytes
}

///|
pub fn TiffImage::width(self : TiffImage) -> Int32 {
  self.width
}

///|
pub fn TiffImage::height(self : TiffImage) -> Int32 {
  self.height
}

///|
pub fn TiffImage::pix_fmt(self : TiffImage) -> String {
  self.pix_fmt
}

///|
pub fn TiffImage::bit_depth(self : TiffImage) -> Int32 {
  self.bit_depth
}

///|
pub fn TiffImage::palette(self : TiffImage) -> Bytes {
  self.palette
}

///|
/// The planes one after the other, packed formats as they are stored.
pub fn TiffImage::data(self : TiffImage) -> Bytes {
  self.data
}

///|
pub fn tiff_clamp(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}
