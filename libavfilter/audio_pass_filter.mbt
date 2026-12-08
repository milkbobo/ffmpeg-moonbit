// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_biquads.c.
// Copyright (c) 2013 Paul B Mahol
// Copyright (c) 2006-2008 Rob Sykes
// Two-pole filter design by Robert Bristow-Johnson.
// One-pole filters based on code copyright (c) 2000 Chris Bagwell.
// MoonBit port by the project contributors, 2026-12-08: apply a direct-form I
// filter with independent channel state to a complete double PCM buffer.
// Added band-pass and all-pass coefficients in the MoonBit port, 2026-12-09.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum AudioPassKind {
  LowPass
  HighPass
}

///|
pub(all) enum AudioPassWidth {
  Hertz
  Kilohertz
  QFactor
  Octave
  Slope
}

///|
pub(all) enum AudioBiquadKind {
  LowPass(Int32)
  HighPass(Int32)
  Peaking(Double)
  BandReject
  BandPass(constant_skirt_gain~ : Bool)
  AllPass(Int32)
  Bass(Int32, Double)
  Treble(Int32, Double)
}

///|
/// Apply a one- or two-pole low- or high-pass filter to each channel. The
/// output has the original length and the input planes remain reusable.
/// FFmpeg bypasses the filter when the cutoff is zero, above Nyquist, or
/// the width is zero.
///
/// ```mbt check
/// test {
///   let pcm = [[1.0, 0.0, 0.0]]
///   let filtered = @libavfilter.audio_pass_filter(
///     pcm,
///     LowPass,
///     sample_rate=8000,
///     frequency=500.0,
///     poles=1,
///   ).unwrap()
///   assert_true(filtered[0][0] > filtered[0][1])
///   assert_eq(pcm[0], [1.0, 0.0, 0.0])
/// }
/// ```
pub fn audio_pass_filter(
  samples : Array[Array[Double]],
  kind : AudioPassKind,
  sample_rate~ : Int32,
  frequency~ : Double,
  poles~ : Int32 = 2,
  width~ : Double = 0.707,
  width_type~ : AudioPassWidth = QFactor,
  mix~ : Double = 1.0,
  normalize~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  let kind : AudioBiquadKind = match kind {
    LowPass => LowPass(poles)
    HighPass => HighPass(poles)
  }
  audio_biquad_filter(
    samples,
    kind,
    sample_rate~,
    frequency~,
    width~,
    width_type~,
    mix~,
    normalize~,
  )
}

///|
/// Filter planar PCM in double precision with independent channel state.
/// `Peaking` takes a gain in dB. `BandReject` attenuates the region around
/// `frequency`. Both are two-pole filters. `Bass` and `Treble` take a pole
/// count and a gain in dB for the lower and upper frequencies, respectively.
/// `BandPass` passes frequencies around the center. Disable constant skirt
/// gain for unity peak gain. `AllPass` takes an order of 1 or 2 and shifts phase.
///
/// ```mbt check
/// test {
///   let pcm = [[1.0, 0.0, 0.0]]
///   let filtered = @libavfilter.audio_biquad_filter(
///     pcm,
///     BandReject,
///     sample_rate=8000,
///     frequency=2000.0,
///     width=0.5,
///   ).unwrap()
///   assert_true((filtered[0][0] - 0.5).abs() < 1.0e-12)
/// }
/// ```
pub fn audio_biquad_filter(
  samples : Array[Array[Double]],
  kind : AudioBiquadKind,
  sample_rate~ : Int32,
  frequency~ : Double,
  width? : Double,
  width_type~ : AudioPassWidth = QFactor,
  mix~ : Double = 1.0,
  normalize~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Biquad filter requires equally sized PCM planes")
  }
  let width = width.unwrap_or(
    match kind {
      Peaking(_) => 1.0
      BandReject | BandPass(..) | Bass(_, _) | Treble(_, _) => 0.5
      _ => 0.707
    },
  )
  let (poles, db) = match kind {
    LowPass(poles) | HighPass(poles) | AllPass(poles) => (poles, 0.0)
    Peaking(db) => (2, db)
    Bass(poles, db) | Treble(poles, db) => (poles, db)
    BandReject | BandPass(..) => (2, 0.0)
  }
  guard poles == 1 || poles == 2 else {
    return Err("Biquad filter poles must be 1 or 2")
  }
  guard db >= -900.0 && db <= 900.0 else {
    return Err("Biquad filter gain must be from -900 to 900 dB")
  }
  guard sample_rate > 0 &&
    frequency >= 0.0 &&
    frequency <= 999999.0 &&
    width >= 0.0 &&
    width <= 99999.0 &&
    mix >= 0.0 &&
    mix <= 1.0 else {
    return Err("Invalid biquad filter sample rate, frequency, width or mix")
  }
  let w = 2.0 * @math.PI * frequency / sample_rate.to_double()
  if w <= 0.0 || w > @math.PI || width == 0.0 || mix == 0.0 {
    return Ok(samples)
  }
  let gain = @math.pow(10.0, db / 40.0)
  let (a1, a2, b0, b1, b2) = if kind is Bass(1, _) || kind is Treble(1, _) {
    let sign = if kind is Bass(_, _) { 1.0 } else { -1.0 }
    let ro = -sign *
      @math.sin(w / 2.0 - @math.PI / 4.0) /
      @math.sin(w / 2.0 + @math.PI / 4.0)
    // Reduced form of n - sign(n) * sqrt(n*n - 1), stable near zero gain.
    let alpha = (gain - 1.0) / (gain + 1.0)
    let shelf = gain * gain
    let beta0 = (1.0 + shelf + (1.0 - shelf) * alpha) * 0.5
    let beta1 = (1.0 - shelf + (1.0 + shelf) * alpha) * 0.5
    let a0 = 1.0 + ro * alpha
    (
      -sign * (ro + alpha) / a0,
      0.0,
      (beta0 + ro * beta1) / a0,
      -sign * (beta1 + ro * beta0) / a0,
      0.0,
    )
  } else if kind is AllPass(1) {
    let k = @math.tan(w / 2.0)
    let a1 = -(1.0 - k) / (1.0 + k)
    (a1, 0.0, a1, 1.0, 0.0)
  } else if poles == 1 {
    let a1 = -@math.exp(-w)
    if kind is LowPass(_) {
      (a1, 0.0, 1.0 + a1, 0.0, 0.0)
    } else {
      let b0 = (1.0 - a1) / 2.0
      (a1, 0.0, b0, -b0, 0.0)
    }
  } else {
    let sine = @math.sin(w)
    let cosine = @math.cos(w)
    let alpha = match width_type {
      Hertz => sine / (2.0 * frequency / width)
      Kilohertz => sine / (2.0 * frequency / (width * 1000.0))
      QFactor => sine / (2.0 * width)
      Octave => sine * @math.sinh(@math.ln(2.0) / 2.0 * width * w / sine)
      Slope =>
        sine / 2.0 * ((gain + 1.0 / gain) * (1.0 / width - 1.0) + 2.0).sqrt()
    }
    let feedback = alpha / gain
    let boost = alpha * gain
    guard feedback.is_finite() && boost.is_finite() else {
      return Err("Biquad filter coefficients are not finite")
    }
    let a0 = 1.0 + feedback
    let a1 = -2.0 * cosine
    let a2 = 1.0 - feedback
    let (a0, a1, a2, b0, b1, b2) = match kind {
      LowPass(_) => {
        let edge = 1.0 - cosine
        (a0, a1, a2, edge / 2.0, edge, edge / 2.0)
      }
      HighPass(_) => {
        let edge = 1.0 + cosine
        (a0, a1, a2, edge / 2.0, -edge, edge / 2.0)
      }
      Peaking(_) => (a0, a1, a2, 1.0 + boost, a1, 1.0 - boost)
      BandReject => (a0, a1, a2, 1.0, a1, 1.0)
      BandPass(constant_skirt_gain~) => {
        let edge = if constant_skirt_gain { sine / 2.0 } else { alpha }
        (a0, a1, a2, edge, 0.0, -edge)
      }
      AllPass(_) => (a0, a1, a2, a2, a1, a0)
      Bass(_, _) | Treble(_, _) => {
        let sign = if kind is Bass(_, _) { 1.0 } else { -1.0 }
        let sum = gain + 1.0
        let diff = gain - 1.0
        let edge = sign * diff * cosine
        let damping = (2.0 * gain).sqrt() * alpha
        (
          sum + edge + damping,
          -2.0 * (sign * diff + sum * cosine),
          sum + edge - damping,
          gain * (sum - edge + damping),
          2.0 * gain * (sign * diff - sum * cosine),
          gain * (sum - edge - damping),
        )
      }
    }
    (a1 / a0, a2 / a0, b0 / a0, b1 / a0, b2 / a0)
  }
  guard a1.is_finite() &&
    a2.is_finite() &&
    b0.is_finite() &&
    b1.is_finite() &&
    b2.is_finite() else {
    return Err("Biquad filter coefficients are not finite")
  }
  let sum = b0 + b1 + b2
  let scale = if normalize && sum.abs() > 1.0e-6 {
    (1.0 + a1 + a2) / sum
  } else {
    1.0
  }
  let b0 = b0 * scale
  let b1 = b1 * scale
  let b2 = b2 * scale
  let dry = 1.0 - mix
  Ok(
    samples.map(plane => {
      let mut x1 = 0.0
      let mut x2 = 0.0
      let mut y1 = 0.0
      let mut y2 = 0.0
      Array::makei(length, i => {
        let x = plane[i]
        let y = x2 * b2 + x1 * b1 + x * b0 - y2 * a2 - y1 * a1
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
        y * mix + x * dry
      })
    }),
  )
}
