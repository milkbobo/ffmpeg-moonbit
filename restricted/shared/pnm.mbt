// Ported from FFmpeg libavcodec/pnm.c, libavcodec/pnmdec.c and libavcodec/pnmenc.c:
// Copyright (c) 2002, 2003 Fabrice Bellard
///|
/// PNM pixel layout shared by the encoder and decoder.
/// FFmpeg n9.0.3 libavcodec/pnm.c, pnmdec.c and pnmenc.c,
/// copyright (c) 2002, 2003 Fabrice Bellard.
///
/// LGPL-2.1-or-later, distributed without warranty, including implied
/// merchantability or fitness for a particular purpose. See LICENSE.md.
/// Moved to the common MoonBit package on 2026-12-08.

///|
pub fn pnm_is_yuv(pix_fmt : String) -> Bool {
  pix_fmt.has_prefix("yuv420p")
}

///|
/// The samples of the pixel format are 16-bit words (two bytes each).
pub fn pnm_is_16(pix_fmt : String) -> Bool {
  match pix_fmt {
    "gray16" | "ya16" | "rgb48" | "rgba64" => true
    _ => pnm_is_yuv(pix_fmt) && pix_fmt != "yuv420p"
  }
}

///|
/// The bytes one row of the luma (or only) plane takes.
pub fn pnm_row_bytes(pix_fmt : String, width : Int32) -> Int32 {
  if pix_fmt == "monowhite" || pix_fmt == "monoblack" {
    (width + 7) >> 3
  } else if pnm_is_yuv(pix_fmt) {
    width * (if pnm_is_16(pix_fmt) { 2 } else { 1 })
  } else {
    width *
    (match pix_fmt {
      "gray8" => 1
      "gray8a" => 2
      "grayf32le" => 4
      "gray16" => 2
      "ya16" => 4
      "rgb24" => 3
      "rgb48" => 6
      "rgba" => 4
      "gbrpf32le" => 12
      _ => 8
    })
  }
}

///|
/// A PNM picture: `width` x `height` pixels in the native packing of `pix_fmt`
/// (an FFmpeg pixel-format name), its planes one after the other. The 16-bit
/// formats (`gray16`, `rgb48`, `ya16`, `rgba64`, `yuv420p9`, `yuv420p10`,
/// `yuv420p16`) hold little-endian words as FFmpeg's frames do; the file has
/// big-endian ones.
pub(all) struct PnmImage {
  width : Int32
  height : Int32
  pix_fmt : String
  /// `av_log2(maxval) + 1`
  bit_depth : Int32
  data : Bytes
}

///|
pub fn PnmImage::width(self : PnmImage) -> Int32 {
  self.width
}

///|
pub fn PnmImage::height(self : PnmImage) -> Int32 {
  self.height
}

///|
pub fn PnmImage::pix_fmt(self : PnmImage) -> String {
  self.pix_fmt
}

///|
pub fn PnmImage::bit_depth(self : PnmImage) -> Int32 {
  self.bit_depth
}

///|
/// The planes one after the other, packed formats as they are stored.
pub fn PnmImage::data(self : PnmImage) -> Bytes {
  self.data
}
