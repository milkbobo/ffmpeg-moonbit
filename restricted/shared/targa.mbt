///|
/// Common Truevision Targa (TGA) pieces of the MoonBit port.
/// FFmpeg libavcodec `targa.c`, `targaenc.c`, `rle.c` are
/// LGPL-2.1-or-later; this port keeps the same license, distributed
/// without warranty. See LICENSE.md.
/// Copyright (c) 2007 Bobby Bingham
/// Copyright (c) 2006 Konstantin Shishkov
/// Moved to the restricted common package on 2026-12-08.

///|
/// A Targa picture: `width` x `height` pixels in the native packing of
/// `pix_fmt` (an FFmpeg pixel-format name: `gray8`, `pal8`, `rgb555le`,
/// `bgr24` or `bgra`), its rows from top to bottom. `palette` holds the 256
/// entries of a `pal8` picture as BGRA bytes, zeros otherwise.
pub(all) struct TargaImage {
  width : Int32
  height : Int32
  pix_fmt : String
  palette : Bytes
  data : Bytes
}

///|
pub fn TargaImage::width(self : TargaImage) -> Int32 {
  self.width
}

///|
pub fn TargaImage::height(self : TargaImage) -> Int32 {
  self.height
}

///|
pub fn TargaImage::pix_fmt(self : TargaImage) -> String {
  self.pix_fmt
}

///|
pub fn TargaImage::palette(self : TargaImage) -> Bytes {
  self.palette
}

///|
/// The rows one after the other, packed formats as they are stored.
pub fn TargaImage::data(self : TargaImage) -> Bytes {
  self.data
}

///|
/// The bytes of one pixel of a Targa format.
pub fn targa_bytes_per_pixel(pix_fmt : String) -> Int {
  match pix_fmt {
    "gray8" | "pal8" => 1
    "rgb555le" => 2
    "bgr24" => 3
    _ => 4
  }
}

///|
/// `ff_rle_count_pixels` over pixels of `bpp` bytes: the length of the run
/// of equal (or unequal) pixels at `start`, at most 127.
pub fn ff_rle_count_pixels(
  data : Bytes,
  start : Int,
  len : Int,
  bpp : Int,
  same : Bool,
) -> Int {
  let limit = if len < 127 { len } else { 127 }
  let mut count = 1
  let mut pos = start + bpp
  while count < limit {
    let mut equal = true
    for k in 0..<bpp {
      if data[pos - bpp + k] != data[pos + k] {
        equal = false
      }
    }
    if same != equal {
      if !same {
        // with one byte per pixel 0 1 1 0 is shorter as one raw block: go on
        if bpp == 1 && count + 1 < limit && data[pos] != data[pos + 1] {
          pos = pos + bpp
          count = count + 1
          continue
        }
        // leave all the equal pixels to the run that follows
        count = count - 1
      }
      break
    }
    pos = pos + bpp
    count = count + 1
  }
  count
}
