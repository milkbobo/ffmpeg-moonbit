// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aderivative.c.
// Upstream libavfilter/af_aderivative.c carries no copyright line (LGPL-2.1-or-later only).
// MoonBit port by the project contributors, 2026-12-12: differentiate or
// integrate a complete planar PCM buffer, carrying the one previous sample
// per channel the upstream keeps across frames.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The arithmetic `aderivative` runs in: upstream picks s16, float, s32 or
/// double through the format negotiation, in that order of preference.
pub(all) enum AudioDerivativePrecision {
  DerivativeInt16
  DerivativeFloat
  DerivativeInt32
  DerivativeDouble
}

///|
/// Compute the first difference of the input. The integer paths work on raw
/// s16 or s32 sample values with clipping or saturation; the float paths on
/// normalized values.
pub fn audio_aderivative(
  samples : Array[Array[Double]],
  precision~ : AudioDerivativePrecision = DerivativeInt16,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("aderivative requires equally sized PCM planes")
  }
  match precision {
    DerivativeInt16 => {
      let low = -32768.0
      let high = 32767.0
      Ok(
        samples.map(plane => {
          let mut prev = 0.0
          plane.map(sample => {
            let current = sample * 32768.0
            let difference = (current - prev).max(low).min(high)
            prev = current
            difference / 32768.0
          })
        }),
      )
    }
    DerivativeInt32 => {
      let low = -2147483648.0
      let high = 2147483647.0
      Ok(
        samples.map(plane => {
          let mut prev = 0.0
          plane.map(sample => {
            let current = sample * 2147483648.0
            let difference = (current - prev).max(low).min(high)
            prev = current
            difference / 2147483648.0
          })
        }),
      )
    }
    DerivativeFloat =>
      Ok(
        samples.map(plane => {
          let mut prev = Float::from_double(0.0)
          plane.map(sample => {
            let current = Float::from_double(sample)
            let difference = current - prev
            prev = current
            difference.to_double()
          })
        }),
      )
    DerivativeDouble =>
      Ok(
        samples.map(plane => {
          let mut prev = 0.0
          plane.map(sample => {
            let current = sample
            let difference = current - prev
            prev = current
            difference
          })
        }),
      )
  }
}

///|
/// Compute the running sum of the input, in single or double precision; the
/// accumulator carries across frames, as upstream's does.
pub fn audio_aintegral(
  samples : Array[Array[Double]],
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("aintegral requires equally sized PCM planes")
  }
  if double_precision {
    Ok(
      samples.map(plane => {
        let mut prev = 0.0
        plane.map(sample => {
          let value = sample + prev
          prev = value
          value
        })
      }),
    )
  } else {
    Ok(
      samples.map(plane => {
        let mut prev = Float::from_double(0.0)
        plane.map(sample => {
          let value = Float::from_double(sample) + prev
          prev = value
          value.to_double()
        })
      }),
    )
  }
}
