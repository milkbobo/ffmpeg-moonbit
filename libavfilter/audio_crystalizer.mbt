// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_crystalizer.c.
// Copyright (c) 2016 The FFmpeg Project
// MoonBit port by the project contributors, 2026-12-12: sharpen a complete
// planar PCM buffer against the previous sample of each channel, in the
// single precision of the upstream float path or in double precision on
// request. The upstream keeps one previous sample across frame boundaries;
// a whole-buffer run behaves the same.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Simple audio noise sharpening: add the first difference scaled by the
/// intensity, or subtract it for negative intensities, with optional
/// clipping to [-1, 1].
///
/// ```mbt check
/// test {
///   assert_eq(
///     @libavfilter.audio_crystalizer([[0.25, 0.5]], clip=true).unwrap(),
///     [[0.75, 1.0]],
///   )
/// }
/// ```
pub fn audio_crystalizer(
  samples : Array[Array[Double]],
  mult~ : Float = 2.0,
  clip~ : Bool = true,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("crystalizer requires equally sized PCM planes")
  }
  if double_precision {
    // Upstream widens its float option to double here, so the intensity has
    // been through a float before the double math starts.
    let mult = mult.to_double()
    let scale = 1.0 / (-mult + 1.0)
    Ok(
      samples.map(plane => {
        let mut prev = 0.0
        plane.map(sample => {
          let current = sample
          let value = if mult >= 0.0 {
            let widened = current + (current - prev) * mult
            prev = current
            widened
          } else {
            let narrowed = (current - prev * mult) * scale
            prev = narrowed
            narrowed
          }
          if clip {
            value.max(-1.0).min(1.0)
          } else {
            value
          }
        })
      }),
    )
  } else {
    // The float path rounds after every arithmetic step, as the C floats do.
    let one = Float::from_double(1.0)
    let scale = one / (-mult + one)
    Ok(
      samples.map(plane => {
        let mut prev = Float::from_double(0.0)
        plane.map(sample => {
          let current = Float::from_double(sample)
          let value = if mult >= Float::from_double(0.0) {
            let widened = current + (current - prev) * mult
            prev = current
            widened
          } else {
            let narrowed = (current - prev * mult) * scale
            prev = narrowed
            narrowed
          }
          let clipped = if clip {
            value.max(-one).min(one)
          } else {
            value
          }
          clipped.to_double()
        })
      }),
    )
  }
}
