///|
/// Common Silicon Graphics SGI pieces of the MoonBit port.
/// FFmpeg libavcodec `sgidec.c` and `sgienc.c` are LGPL-2.1-or-later;
/// this port keeps the same license, distributed without warranty.
/// Upstream author credit: Todd Kirby <doubleshot@pacbell.net>; libavcodec/sgidec.c, libavcodec/sgienc.c carry no copyright line (LGPL-2.1-or-later).
/// See LICENSE.md.
/// Moved to the restricted common package on 2026-12-08.

///|
/// An SGI picture. Decoding gives `width` x `height` pixels in the native
/// packing of `pix_fmt` (an FFmpeg pixel-format name: `gray`, `gray16be`,
/// `gbrp`, `gbrp16be`, `gbrap` or `gbrap16be`: one plane after the other, G,
/// B, R and A). Encoding takes the packed formats of FFmpeg's encoder instead
/// (`gray8`, `gray16le`, `gray16be`, `rgb24`, `rgba`, `rgb48le`, `rgb48be`,
/// `rgba64le`, `rgba64be`), `palette` is unused.
pub(all) struct SgiImage {
  width : Int32
  height : Int32
  pix_fmt : String
  palette : Bytes
  data : Bytes
}

///|
pub fn SgiImage::width(self : SgiImage) -> Int32 {
  self.width
}

///|
pub fn SgiImage::height(self : SgiImage) -> Int32 {
  self.height
}

///|
pub fn SgiImage::pix_fmt(self : SgiImage) -> String {
  self.pix_fmt
}

///|
pub fn SgiImage::palette(self : SgiImage) -> Bytes {
  self.palette
}

///|
pub fn SgiImage::data(self : SgiImage) -> Bytes {
  self.data
}
