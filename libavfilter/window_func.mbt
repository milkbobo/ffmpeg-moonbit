// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/window_func.h.
// Copyright (c) 2015 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: `generate_window_func`
// and the `win_func` option order.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The window functions of the `win_func` option, in its order.
#derive(Eq, Debug)
pub(all) enum WindowFunc {
  WFUNC_RECT
  WFUNC_HANNING
  WFUNC_HAMMING
  WFUNC_BLACKMAN
  WFUNC_BARTLETT
  WFUNC_WELCH
  WFUNC_FLATTOP
  WFUNC_BHARRIS
  WFUNC_BNUTTALL
  WFUNC_SINE
  WFUNC_NUTTALL
  WFUNC_BHANN
  WFUNC_LANCZOS
  WFUNC_GAUSS
  WFUNC_TUKEY
  WFUNC_DOLPH
  WFUNC_CAUCHY
  WFUNC_PARZEN
  WFUNC_POISSON
  WFUNC_BOHMAN
  WFUNC_KAISER
}

///|
/// The name of the `win_func` option constant.
pub fn WindowFunc::name(self : WindowFunc) -> String {
  match self {
    WFUNC_RECT => "rect"
    WFUNC_HANNING => "hann"
    WFUNC_HAMMING => "hamming"
    WFUNC_BLACKMAN => "blackman"
    WFUNC_BARTLETT => "bartlett"
    WFUNC_WELCH => "welch"
    WFUNC_FLATTOP => "flattop"
    WFUNC_BHARRIS => "bharris"
    WFUNC_BNUTTALL => "bnuttall"
    WFUNC_SINE => "sine"
    WFUNC_NUTTALL => "nuttall"
    WFUNC_BHANN => "bhann"
    WFUNC_LANCZOS => "lanczos"
    WFUNC_GAUSS => "gauss"
    WFUNC_TUKEY => "tukey"
    WFUNC_DOLPH => "dolph"
    WFUNC_CAUCHY => "cauchy"
    WFUNC_PARZEN => "parzen"
    WFUNC_POISSON => "poisson"
    WFUNC_BOHMAN => "bohman"
    WFUNC_KAISER => "kaiser"
  }
}

///|
/// `cosh` of the reference platform's C library.
fn window_cosh(x : Double) -> Double {
  if x == 0.0 {
    return 1.0
  }
  let e = @libavutil.av_exp(x)
  0.5 * (e + 1.0 / e)
}

///|
/// `generate_window_func`: the `n` samples of a window as floats, and the
/// overlap the window is usually run with. Each sample is computed in
/// double and stored as float, as upstream.
pub fn generate_window_func(n : Int, win_func : WindowFunc) -> (Array[Float], Float) {
  let lut : Array[Float] = Array::make(n, Float::from_double(0.0))
  let pi = 3.141592653589793
  let nf = (n - 1).to_double()
  // `(N-1)/2.` of the symmetric windows.
  let mid = nf / 2.0
  for i in 0..<n {
    // A cosine argument `k*M_PI*n/(N-1)`.
    let turn = fn(k : Int) -> Double {
      k.to_double() * pi * i.to_double() / nf
    }
    let value = match win_func {
      WFUNC_RECT => 1.0
      WFUNC_BARTLETT => 1.0 - ((i.to_double() - mid) / mid).abs()
      WFUNC_HANNING => 0.5 * (1.0 - @libavutil.av_cos(turn(2)))
      WFUNC_HAMMING => 0.54 - 0.46 * @libavutil.av_cos(turn(2))
      WFUNC_BLACKMAN =>
        0.42659 - 0.49656 * @libavutil.av_cos(turn(2)) +
        0.076849 * @libavutil.av_cos(turn(4))
      WFUNC_WELCH => {
        let t = (i.to_double() - mid) / mid
        1.0 - t * t
      }
      WFUNC_FLATTOP =>
        1.0 -
        1.985844164102 * @libavutil.av_cos(turn(2)) +
        1.791176438506 * @libavutil.av_cos(turn(4)) -
        1.282075284005 * @libavutil.av_cos(turn(6)) +
        0.667777530266 * @libavutil.av_cos(turn(8)) -
        0.240160796576 * @libavutil.av_cos(turn(10)) +
        0.056656381764 * @libavutil.av_cos(turn(12)) -
        0.008134974479 * @libavutil.av_cos(turn(14)) +
        0.00062454465 * @libavutil.av_cos(turn(16)) -
        1.9808998e-05 * @libavutil.av_cos(turn(18)) +
        1.32974e-07 * @libavutil.av_cos(turn(20))
      WFUNC_BHARRIS =>
        0.35875 -
        0.48829 * @libavutil.av_cos(turn(2)) +
        0.14128 * @libavutil.av_cos(turn(4)) -
        0.01168 * @libavutil.av_cos(turn(6))
      WFUNC_BNUTTALL =>
        0.3635819 -
        0.4891775 * @libavutil.av_cos(turn(2)) +
        0.1365995 * @libavutil.av_cos(turn(4)) -
        0.0106411 * @libavutil.av_cos(turn(6))
      WFUNC_BHANN =>
        0.62 -
        0.48 * (i.to_double() / nf - 0.5).abs() -
        0.38 * @libavutil.av_cos(turn(2))
      WFUNC_SINE => @libavutil.av_sin(pi * i.to_double() / nf)
      WFUNC_NUTTALL =>
        0.355768 -
        0.487396 * @libavutil.av_cos(turn(2)) +
        0.144232 * @libavutil.av_cos(turn(4)) -
        0.012604 * @libavutil.av_cos(turn(6))
      WFUNC_LANCZOS => {
        let x = 2.0 * i.to_double() / nf - 1.0
        if x == 0.0 {
          1.0
        } else {
          @libavutil.av_sin(pi * x) / (pi * x)
        }
      }
      WFUNC_GAUSS => {
        // `(N-1)/2` of the numerator is an integer division.
        let t = (i.to_double() - ((n - 1) / 2).to_double()) / (0.4 * nf / 2.0)
        @libavutil.av_exp(-0.5 * (t * t))
      }
      WFUNC_TUKEY => {
        // `float M`: the distance runs in float.
        let m = Float::from_double(nf / 2.0)
        let d = Float::from_int(i) - m
        let ad = if d >= Float::from_double(0.0) { d } else { -d }
        if ad.to_double() >= 0.3 * m.to_double() {
          0.5 *
          (1.0 +
          @libavutil.av_cos(
            pi * (ad.to_double() - 0.3 * m.to_double()) / ((1.0 - 0.3) * m.to_double()),
          ))
        } else {
          1.0
        }
      }
      WFUNC_DOLPH =>
        // Filled below, from the middle outwards.
        0.0
      WFUNC_CAUCHY => {
        let x = 2.0 * (i.to_double() / nf - 0.5)
        if x <= -0.5 || x >= 0.5 {
          0.0
        } else {
          let v = (1.0 / (1.0 + 4.0 * 16.0 * x * x)).abs()
          if v < 1.0 {
            v
          } else {
            1.0
          }
        }
      }
      WFUNC_PARZEN => {
        let x = 2.0 * (i.to_double() / nf - 0.5)
        if x > 0.25 && x <= 0.5 {
          -2.0 *
          @libavutil
          .av_powf(Float::from_double(-1.0 + 2.0 * x), Float::from_double(3.0))
          .to_double()
        } else if x >= -0.5 && x < -0.25 {
          2.0 *
          @libavutil
          .av_powf(Float::from_double(1.0 + 2.0 * x), Float::from_double(3.0))
          .to_double()
        } else if x >= -0.25 && x < 0.0 {
          1.0 - 24.0 * x * x - 48.0 * x * x * x
        } else if x >= 0.0 && x <= 0.25 {
          1.0 - 24.0 * x * x + 48.0 * x * x * x
        } else {
          0.0
        }
      }
      WFUNC_POISSON => {
        let x = 2.0 * (i.to_double() / nf - 0.5)
        if x >= 0.0 && x <= 0.5 {
          @libavutil.av_exp(-6.0 * x)
        } else if x < 0.0 && x >= -0.5 {
          @libavutil.av_exp(6.0 * x)
        } else {
          0.0
        }
      }
      WFUNC_BOHMAN => {
        let x = 2.0 * i.to_double() / nf - 1.0
        (1.0 - x.abs()) * @libavutil.av_cos(pi * x.abs()) +
        1.0 / pi * @libavutil.av_sin(pi * x.abs())
      }
      WFUNC_KAISER => {
        let t = i.to_double() * (2.0 / nf) - 1.0
        @libavutil.av_bessel_i0(12.0 * (1.0 - t * t).sqrt()) /
        @libavutil.av_bessel_i0(12.0)
      }
    }
    lut[i] = Float::from_double(value)
  }
  if win_func is WFUNC_DOLPH {
    let b = window_cosh(7.6009022095419887 / nf)
    let c = 1.0 - 1.0 / (b * b)
    let mut norm = 0.0
    let mut k = (n - 1) / 2
    while k >= 0 {
      let mut sum = if k == 0 { 1.0 } else { 0.0 }
      let mut t = 1.0
      let mut product = 1.0
      let mut j = 1
      while j <= k && sum != t {
        t = sum
        product *= c * (n - k - j).to_double() * (1.0 / j.to_double())
        sum += product
        product *= (k - j).to_double() * (1.0 / j.to_double())
        j += 1
      }
      sum /= (n - 1 - k).to_double()
      if norm == 0.0 {
        norm = sum
      }
      sum /= norm
      lut[k] = Float::from_double(sum)
      lut[n - 1 - k] = Float::from_double(sum)
      k -= 1
    }
  }
  let overlap = match win_func {
    WFUNC_RECT => 0.0
    WFUNC_BARTLETT => 0.5
    WFUNC_HANNING => 0.5
    WFUNC_HAMMING => 0.5
    WFUNC_BLACKMAN => 0.661
    WFUNC_WELCH => 0.293
    WFUNC_FLATTOP => 0.841
    WFUNC_BHARRIS => 0.661
    WFUNC_BNUTTALL => 0.661
    WFUNC_BHANN => 0.5
    WFUNC_SINE => 0.75
    WFUNC_NUTTALL => 0.663
    WFUNC_LANCZOS => 0.75
    WFUNC_GAUSS => 0.75
    WFUNC_TUKEY => 0.33
    WFUNC_DOLPH => 0.5
    WFUNC_CAUCHY => 0.75
    WFUNC_PARZEN => 0.75
    WFUNC_POISSON => 0.75
    WFUNC_BOHMAN => 0.75
    WFUNC_KAISER => 0.75
  }
  (lut, Float::from_double(overlap))
}
