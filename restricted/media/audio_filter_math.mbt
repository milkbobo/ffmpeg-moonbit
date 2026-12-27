// Math helpers used by the restricted audio filter kernels. The double and
// single precision math functions come from audio_glibc_math.mbt and
// audio_glibc_math_f32.mbt; only the integer/scaling helpers remain here.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// `av_log2` (libavutil/mathematics.c): floor of log2, 0 for 0.
/// Copyright (c) 2005-2012 Michael Niedermayer <michaelni@gmx.at>
fn av_log2(v : UInt32) -> Int32 {
  31 - (v | 1U).clz()
}

///|
/// `av_rescale` for non-negative inputs and a positive denominator,
/// rounding to nearest with ties away from zero (`AV_ROUND_NEAR_INF`).
fn av_rescale(a : Int64, b : Int64, c : Int64) -> Int64 {
  if c > 0L && a >= 0L && b >= 0L {
    (a * b + c / 2L) / c
  } else {
    a * b / c
  }
}

///|
/// `av_bessel_i0` (`libavutil/mathematics.c`): the Blair/Edwards tables and
/// Horner evaluation are shared from `restricted/shared/bessel.mbt`; bound
/// to the glibc-ported `av_exp` so the `|x| > 15` branch stays bit-exact.
fn av_bessel_i0(x : Double) -> Double {
  @shared.av_bessel_i0_with_exp(x, av_exp)
}
