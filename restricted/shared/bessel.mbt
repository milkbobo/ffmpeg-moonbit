// Moved to the restricted shared package on 2026-12-08 (libavutil copy for
// the Opus resampler). This is now the single source of the Blair/Edwards
// tables: the root `libavutil/mathematics.mbt` and the restricted media
// filter kernels bind it to their glibc-ported `av_exp` through
// `av_bessel_i0_with_exp` to stay bit-exact.

///|
/// `av_bessel_i0` (`libavutil/mathematics.c`): 0th-order modified Bessel
/// function of the first kind, Blair/Edwards minimax rational
/// approximations (via the Boost project). Coefficients batch-extracted
/// from the C source.
/// Copyright (c) 2005-2012 Michael Niedermayer <michaelni@gmx.at>
let bessel_p1 : Array[Double] = [
  -2.2335582639474375249e+15, -5.5050369673018427753e+14, -3.2940087627407749166e+13,
  -8.4925101247114157499e+11, -1.1912746104985237192e+10, -1.0313066708737980747e+08,
  -5.9545626019847898221e+05, -2.4125195876041896775e+03, -7.0935347449210549190e+00,
  -1.5453977791786851041e-02, -2.5172644670688975051e-05, -3.0517226450451067446e-08,
  -2.6843448573468483278e-11, -1.5982226675653184646e-14, -5.2487866627945699800e-18,
]

///|
let bessel_q1 : Array[Double] = [
  -2.2335582639474375245e+15, 7.8858692566751002988e+12, -1.2207067397808979846e+10,
  1.0377081058062166144e+07, -4.8527560179962773045e+03, 1.0,
]

///|
let bessel_p2 : Array[Double] = [
  -2.2210262233306573296e-04, 1.3067392038106924055e-02, -4.4700805721174453923e-01,
  5.5674518371240761397e+00, -2.3517945679239481621e+01, 3.1611322818701131207e+01,
  -9.6090021968656180000e+00,
]

///|
let bessel_q2 : Array[Double] = [
  -5.5194330231005480228e-04, 3.2547697594819615062e-02, -1.1151759188741312645e+00,
  1.3982595353892851542e+01, -6.0228002066743340583e+01, 8.5539563258012929600e+01,
  -3.1446690275135491500e+01, 1.0,
]

///|
/// `eval_poly`: Horner evaluation highest degree first. */
fn aac_bessel_eval(coeff : Array[Double], x : Double) -> Double {
  let mut sum = coeff[coeff.length() - 1]
  for i = coeff.length() - 2; i >= 0; i = i - 1 {
    sum = sum * x + coeff[i]
  }
  sum
}

///|
pub fn av_bessel_i0_with_exp(x : Double, exp_fn : (Double) -> Double) -> Double {
  if x == 0.0 {
    return 1.0
  }
  let ax = if x < 0.0 { -x } else { x }
  if ax <= 15.0 {
    let y = ax * ax
    aac_bessel_eval(bessel_p1, y) / aac_bessel_eval(bessel_q1, y)
  } else {
    let y = 1.0 / ax - 1.0 / 15.0
    let r = aac_bessel_eval(bessel_p2, y) / aac_bessel_eval(bessel_q2, y)
    let factor = exp_fn(ax) / ax.sqrt()
    factor * r
  }
}

///|
/// `av_bessel_i0`: the asymptotic branch uses the platform exponential.
/// Callers that must match FFmpeg's glibc `exp` bit-for-bit should use
/// `av_bessel_i0_with_exp` with their ported `av_exp` instead.
pub fn av_bessel_i0(x : Double) -> Double {
  av_bessel_i0_with_exp(x, v => @math.exp(v))
}
