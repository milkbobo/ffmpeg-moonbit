// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_asdr.c.
// Copyright (c) 2021 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The comparison a two-input measurement makes between the signals.
pub(all) enum AudioSdrMeasure {
  Sdr
  SiSdr
  Psnr
}

///|
priv struct AudioSdr {
  mut u : Double
  mut v : Double
  mut uv : Double
}

///|
/// Measure `u` against `v` over their common frames and channels, in dB
/// per channel. Float links compute every product in float.
pub fn audio_sdr(
  u : Array[Array[Double]],
  v : Array[Array[Double]],
  measure~ : AudioSdrMeasure,
  single_precision~ : Bool,
) -> Array[Double] {
  let channels = if u.length() < v.length() { u.length() } else { v.length() }
  let stats = Array::makei(channels, fn(_) { AudioSdr::{ u: 0.0, v: 0.0, uv: 0.0 } })
  let mut nb_samples = 0L
  for ch in 0..<channels {
    let us = u[ch]
    let vs = v[ch]
    let count = if us.length() < vs.length() { us.length() } else { vs.length() }
    if ch == 0 {
      nb_samples = count.to_int64()
    }
    let mut sum_u = 0.0
    let mut sum_v = 0.0
    let mut sum_uv = 0.0
    for n in 0..<count {
      let a = us[n]
      let b = vs[n]
      if single_precision {
        let fa = Float::from_double(a)
        let fb = Float::from_double(b)
        let (du, dv, duv) = match measure {
          Sdr =>
            (fa * fa, Float::from_double(0.0), {
              let d = fa - fb
              d * d
            })
          SiSdr => (fa * fa, fb * fb, fa * fb)
          Psnr => {
            let d = fa - fb
            (Float::from_double(0.0), Float::from_double(0.0), d * d)
          }
        }
        sum_u += du.to_double()
        sum_v += dv.to_double()
        sum_uv += duv.to_double()
      } else {
        let (du, dv, duv) = match measure {
          Sdr =>
            (a * a, 0.0, {
              let d = a - b
              d * d
            })
          SiSdr => (a * a, b * b, a * b)
          Psnr => {
            let d = a - b
            (0.0, 0.0, d * d)
          }
        }
        sum_u += du
        sum_v += dv
        sum_uv += duv
      }
    }
    stats[ch].u += sum_u
    stats[ch].v += sum_v
    stats[ch].uv += sum_uv
  }
  // FLT_MAX is (2 - 2^-23) 2^127, DBL_MAX (2 - 2^-52) 2^1023.
  let mut top = 1.0
  let steps = if single_precision { 127 } else { 1023 }
  for _ in 0..<steps {
    top = top * 2.0
  }
  let ulp = if single_precision { 8388608.0 } else { 4503599627370496.0 }
  let max = (2.0 - 1.0 / ulp) * top
  Array::makei(channels, ch => {
    let s = stats[ch]
    match measure {
      Sdr => 10.0 * @libavutil.av_log10(s.u / s.uv)
      SiSdr => {
        let scale = s.uv / s.v
        let denom = s.u + scale * scale * s.v - 2.0 * scale * s.uv
        let denom = if denom > 0.0 { denom } else { 0.0 }
        10.0 * @libavutil.av_log10(scale * scale * s.v / denom)
      }
      Psnr =>
        if s.uv > 0.0 {
          2.0 * @libavutil.av_log(max) - @libavutil.av_log(nb_samples.to_double() / s.uv)
        } else {
          1.0 / 0.0
        }
    }
  })
}

///|
test "asdr measures a clean and a distorted signal" {
  let clean = [Array::make(1000, 0.5)]
  let same = audio_sdr(clean, [Array::make(1000, 0.5)], measure=Sdr, single_precision=false)
  // No distortion: the ratio is infinite.
  assert_true(same[0] > 1000.0)
  let noisy = [Array::makei(1000, n => if n < 500 { 0.5 } else { 0.25 })]
  let sdr = audio_sdr(clean, noisy, measure=Sdr, single_precision=false)
  // u = 250, the error 500 * 0.25^2 = 31.25: 9.03 dB.
  assert_eq((sdr[0] * 100.0).round().to_int(), 903)
  let psnr = audio_sdr(clean, noisy, measure=Psnr, single_precision=false)
  assert_eq((psnr[0] * 100.0).round().to_int(), 141610)
  let sisdr = audio_sdr(clean, noisy, measure=SiSdr, single_precision=false)
  assert_eq((sisdr[0] * 100.0).round().to_int(), 954)
}
