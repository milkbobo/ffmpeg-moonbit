// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aecho.c.
// Copyright (c) 2013 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-08: apply the finite
// echo and its tail to a complete planar PCM buffer in double precision.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Apply an echo to each PCM plane and append the delayed tail. Each tap
/// pairs a delay in milliseconds with a decay. Input planes remain reusable.
///
/// ```mbt check
/// test {
///   let wet = @libavfilter.audio_echo(
///     [[0.5, 0.0]],
///     [(1.0, 0.5)],
///     sample_rate=1000,
///     in_gain=1.0,
///     out_gain=1.0,
///   ).unwrap()
///   assert_eq(wet, [[0.5, 0.25, 0.0]])
/// }
/// ```
pub fn audio_echo(
  samples : Array[Array[Double]],
  taps : ArrayView[(Float, Float)],
  sample_rate~ : Int32,
  in_gain~ : Float = 0.6,
  out_gain~ : Float = 0.3,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Echo requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    in_gain >= 0.0 &&
    in_gain <= 1.0 &&
    out_gain >= 0.0 &&
    out_gain <= 1.0 else {
    return Err("Echo requires a positive sample rate and gains from 0 to 1")
  }
  let max_tail = 0x7fffffff / samples.length() - length
  let delays = []
  let mut tail = 0
  for tap in taps {
    let (ms, decay) = tap
    guard ms > 0.0 && ms <= 90000.0 && decay > 0.0 && decay <= 1.0 else {
      return Err("Echo delay must be in (0, 90000] ms and decay in (0, 1]")
    }
    let delay = (ms * Float::from_double(sample_rate.to_double())).to_double() /
      1000.0
    guard delay < max_tail.to_double() + 1.0 else {
      return Err("Echoed PCM exceeds the addressable sample count")
    }
    let delay = delay.to_int()
    delays.push((delay, decay.to_double()))
    tail = tail.max(delay)
  }
  guard tail > 0 else {
    return Err("Echo requires a delay of at least one sample")
  }
  let input_gain = in_gain.to_double()
  let output_gain = out_gain.to_double()
  Ok(
    samples.map(plane => {
      Array::makei(length + tail, i => {
        let mut value = if i < length { plane[i] * input_gain } else { 0.0 }
        for tap in delays {
          let (delay, decay) = tap
          // A sub-sample tap reads the previous value in the ring slot.
          let offset = if delay == 0 { tail } else { delay }
          let from = i - offset
          if from >= 0 && from < length {
            value += plane[from] * decay
          }
        }
        (value * output_gain).max(-1.0).min(1.0)
      })
    }),
  )
}
