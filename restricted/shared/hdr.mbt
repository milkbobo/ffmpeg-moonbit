///|
/// Common Radiance HDR (RGBE) pieces of the MoonBit port.
/// FFmpeg libavcodec `hdrdec.c` and `hdrenc.c` are LGPL-2.1-or-later;
/// this port keeps the same license, distributed without warranty.
/// Upstream libavcodec/hdrdec.c, libavcodec/hdrenc.c carry no copyright line (LGPL-2.1-or-later only).
/// See LICENSE.md.
/// Moved to the restricted common package on 2026-12-08.

///|
/// An HDR picture: `width` x `height` pixels, the planes of `gbrpf32le`.
pub(all) struct HdrImage {
  width : Int32
  height : Int32
  data : Bytes
}

///|
pub fn HdrImage::width(self : HdrImage) -> Int32 {
  self.width
}

///|
pub fn HdrImage::height(self : HdrImage) -> Int32 {
  self.height
}

///|
/// Green, blue and red planes, 32-bit floats little-endian.
pub fn HdrImage::data(self : HdrImage) -> Bytes {
  self.data
}

///|
/// `2 ** n` for `n` between -300 and 300, exact.
pub fn hdr_pow2(n : Int) -> Double {
  let mut v = 1.0
  let mut k = n
  while k > 0 {
    v = v * 2.0
    k = k - 1
  }
  while k < 0 {
    v = v / 2.0
    k = k + 1
  }
  v
}
