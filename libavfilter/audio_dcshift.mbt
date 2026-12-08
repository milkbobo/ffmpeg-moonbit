// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_dcshift.c.
// Copyright (c) 2000 Chris Ausbrooks
// Copyright (c) 2000 Fabien COELHO
// MoonBit port by the project contributors, 2026-12-08: process normalized
// planar PCM through FFmpeg's signed 32-bit arithmetic.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Apply a constant DC offset with optional gain reduction at the shifted
/// peak. Samples use normalized PCM, with the same clipping and truncation
/// as FFmpeg's S32 filter.
///
/// ```mbt check
/// test {
///   assert_eq(@libavfilter.audio_dcshift([[0.25, 0.5]], shift=-0.25).unwrap(), [
///     [0.0, 0.25],
///   ])
/// }
/// ```
pub fn audio_dcshift(
  samples : Array[Array[Double]],
  shift~ : Double = 0.0,
  limiter_gain~ : Double = 0.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("DC shift requires equally sized PCM planes")
  }
  guard shift >= -1.0 &&
    shift <= 1.0 &&
    limiter_gain >= 0.0 &&
    limiter_gain <= 1.0 else {
    return Err("DC shift or limiter gain out of range")
  }
  let scale = 2147483648.0
  let highest = scale - 1.0
  let threshold = highest * (1.0 - (shift.abs() - limiter_gain))
  let offset = shift * (if limiter_gain > 0.0 { highest } else { scale })
  Ok(
    samples.map(plane => {
      plane.map(sample => {
        let scaled = (sample * scale).max(-scale).min(highest)
        let lower = scaled.floor()
        let fraction = scaled - lower
        let input = if fraction > 0.5 ||
          (fraction == 0.5 && lower.to_int64() % 2 != 0L) {
          lower + 1.0
        } else {
          lower
        }
        let value = if limiter_gain > 0.0 && threshold < highest {
          if shift > 0.0 && input > threshold {
            (input - threshold) * limiter_gain / (highest - threshold) +
            threshold +
            shift
          } else if shift < 0.0 && input < -threshold {
            (input + threshold) * limiter_gain / (highest - threshold) -
            threshold +
            shift
          } else {
            input + offset
          }
        } else {
          input + offset
        }
        value.max(-scale).min(highest).to_int64().to_double() / scale
      })
    }),
  )
}
