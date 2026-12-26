// Moved to pending_review/shared on 2026-12-08.
///|
/// CRI ADX filter coefficients shared by both decoder and encoder, ported
/// from FFmpeg 9.0.3 `libavcodec/adx.c` (LGPL-2.1-or-later).
/// Copyright (c) 2011 Justin Ruggles

///|
fn adx_lrintf(x : Double) -> Int32 {
  let f = @math.floor(x)
  let diff = x - f
  if diff > 0.5 {
    (f + 1.0).to_int()
  } else if diff < 0.5 {
    f.to_int()
  } else {
    let fi = f.to_int()
    if fi % 2 == 0 {
      fi
    } else {
      fi + 1
    }
  }
}

///|
pub fn adx_coefficients(cutoff : Int32, sample_rate : Int32) -> (Int32, Int32) {
  let root2 = 2.0.sqrt()
  let b = root2 - 1.0
  let angle = 2.0 * @math.PI * cutoff.to_double() / sample_rate.to_double()
  let a = root2 - @math.cos(angle)
  let c = (a - ((a + b) * (a - b)).sqrt()) / b
  let coeff1 = adx_lrintf(Float::from_double(c * 2.0 * 4096.0).to_double())
  let coeff2 = adx_lrintf(Float::from_double(-(c * c) * 4096.0).to_double())
  (coeff1, coeff2)
}
