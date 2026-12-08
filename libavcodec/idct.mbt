///|
/// Clip helpers for the codecs that remain in the root package (AAC, AC-3,
/// Cook, G.723.1 and the HEVC motion compensation). They were part of
/// `idct.mbt`; the IDCT itself moved to the restricted common package
/// (`restricted/shared`) on 2026-12-08, and the copies there serve the
/// standalone JPEG/MJPEG package.

///|
/// `av_clip_uint8`: clip a signed value into [0, 255]. */
pub fn clip_uint8(a : Int32) -> Int32 {
  if a < 0 {
    0
  } else if a > 255 {
    255
  } else {
    a
  }
}

///|
/// `av_clip_uintp2`: clip into [0, 2^p - 1] (`av_clip_pixel` for depth > 8). */
pub fn clip_uintp2(a : Int32, p : Int32) -> Int32 {
  let hi = (1 << p) - 1
  if a < 0 {
    0
  } else if a > hi {
    hi
  } else {
    a
  }
}
