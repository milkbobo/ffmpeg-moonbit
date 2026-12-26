// Moved to the restricted shared package on 2026-12-08.
///|
/// ALAC bit helpers shared by both decoder and encoder, ported from FFmpeg
/// 9.0.3 `libavcodec/alac.c` (LGPL-2.1-or-later).
/// Copyright (c) 2005 David Hammerton

///|
/// `sign_extend(x, bits)` for `1 <= bits <= 32`.
pub fn alac_sign_extend(x : Int32, bits : Int32) -> Int32 {
  if bits >= 32 {
    return x
  }
  let mask = (1 << bits) - 1
  let v = x & mask
  if (v & (1 << (bits - 1))) != 0 {
    v - (1 << bits)
  } else {
    v
  }
}

///|
/// `sign_only`.
pub fn alac_sign_only(v : Int32) -> Int32 {
  if v > 0 {
    1
  } else if v < 0 {
    -1
  } else {
    0
  }
}
