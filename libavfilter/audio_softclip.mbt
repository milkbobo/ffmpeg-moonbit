// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_asoftclip.c.
// Copyright (c) 2019 The FFmpeg Project.
// MoonBit port by the project contributors, 2026-12-08: apply clipping and
// optional oversampling to planar PCM in double precision.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum SoftClipCurve {
  Hard
  Tanh
  Atan
  Cubic
  Exponential
  Algebraic
  Quintic
  Sine
  Erf
}

///|
priv struct SoftClipLowpass {
  b0 : Double
  b1 : Double
  b2 : Double
  a1 : Double
  a2 : Double
}

///|
priv struct SoftClipHistory {
  mut first : Double
  mut second : Double
}

///|
fn SoftClipLowpass::step(
  self : SoftClipLowpass,
  history : SoftClipHistory,
  sample : Double,
) -> Double {
  let dst = sample * self.b0 + history.first
  history.first = self.b1 * sample + history.second - self.a1 * dst
  history.second = self.b2 * sample - self.a2 * dst
  dst
}

///|
fn softclip_erf(value : Double) -> Double {
  let x = value.abs()
  let sign = if value < 0.0 { -1.0 } else { 1.0 }
  if x >= 6.0 {
    return sign
  }
  // Sum the nonnegative terms of exp(x*x) * erf(x) * sqrt(pi) / 2.
  let square = x * x
  let mut term = x
  let mut sum = x
  for n in 1..<160 {
    term *= 2.0 * square / (2 * n + 1).to_double()
    sum += term
    if term <= sum * 1.0e-16 {
      break
    }
  }
  sign * (sum * @libavutil.av_exp(-square) * (2.0 / @math.PI.sqrt())).min(1.0)
}

///|
fn SoftClipCurve::shape(
  self : SoftClipCurve,
  sample : Double,
  factor : Double,
  param : Double,
) -> Double {
  let x = sample * factor
  let sign = if x < 0.0 { -1.0 } else { 1.0 }
  match self {
    Hard => x.max(-1.0).min(1.0)
    Tanh => @libavutil.av_tanh(x * param)
    Atan => 2.0 / @math.PI * @libavutil.av_atan(x * param)
    Cubic => if x.abs() >= 1.5 { sign } else { x - 0.1481 * @libavutil.av_pow(x, 3.0) }
    Exponential => 2.0 / (1.0 + @libavutil.av_exp(-2.0 * sample * factor)) - 1.0
    Algebraic => x / (param + x * x).sqrt()
    Quintic =>
      if x.abs() >= 1.25 {
        sign
      } else {
        x - 0.08192 * @libavutil.av_pow(x, 5.0)
      }
    Sine => if x.abs() >= @math.PI / 2.0 { sign } else { @libavutil.av_sin(x) }
    Erf => softclip_erf(x)
  }
}

///|
/// Shape peaks with a hard or soft clipping curve without changing the
/// input length. Oversampling filters both before and after clipping.
///
/// ```mbt check
/// test {
///   assert_eq(
///     @libavfilter.audio_softclip(
///       [[0.25, -0.75]],
///       Hard,
///       sample_rate=8000,
///       threshold=0.5,
///     ).unwrap(),
///     [[0.25, -0.5]],
///   )
/// }
/// ```
pub fn audio_softclip(
  samples : Array[Array[Double]],
  curve : SoftClipCurve,
  sample_rate~ : Int32,
  threshold~ : Double = 1.0,
  output~ : Double = 1.0,
  param~ : Double = 1.0,
  oversample~ : Int32 = 1,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Soft clipping requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    threshold >= 0.000001 &&
    threshold <= 1.0 &&
    output >= 0.000001 &&
    output <= 16.0 &&
    param >= 0.01 &&
    param <= 3.0 &&
    oversample >= 1 &&
    oversample <= 64 else {
    return Err("Soft clipping option out of range")
  }
  let factor = 1.0 / threshold
  let gain = output * threshold
  if oversample == 1 {
    return Ok(
      samples.map(plane => {
        plane.map(sample => curve.shape(sample, factor, param) * gain)
      }),
    )
  }
  guard sample_rate >= 2 else {
    return Err("Oversampling requires a positive Nyquist frequency")
  }
  let scale = oversample.to_double() * 0.5
  let w = 2.0 *
    @math.PI *
    (sample_rate / 2).to_double() /
    (sample_rate.to_double() * oversample.to_double())
  let alpha = @libavutil.av_sin(w) / (2.0 * 0.8)
  let cosine = @libavutil.av_cos(w)
  let a0 = 1.0 + alpha
  let a1 = -2.0 * cosine / a0
  let a2 = (1.0 - alpha) / a0
  let b0 = (1.0 - cosine) / 2.0 / a0
  let b1 = (1.0 - cosine) / a0
  let normalize = (1.0 + a1 + a2) / (b0 + b1 + b0)
  let filter = {
    b0: b0 * normalize,
    b1: b1 * normalize,
    b2: b0 * normalize,
    a1,
    a2,
  }
  Ok(
    samples.map(plane => {
      let before = { first: 0.0, second: 0.0, }
      let after = { first: 0.0, second: 0.0, }
      Array::makei(length, i => {
        let input = filter.step(before, plane[i])
        let first = filter.step(after, curve.shape(input, factor, param) * gain)
        for _ in 1..<oversample {
          let input = filter.step(before, 0.0)
          ignore(filter.step(after, curve.shape(input, factor, param) * gain))
        }
        first * scale
      })
    }),
  )
}
