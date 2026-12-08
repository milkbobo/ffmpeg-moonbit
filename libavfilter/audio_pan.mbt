// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_pan.c.
// Copyright (c) 2002 Anders Johansson (original MPlayer implementation).
// Copyright (c) 2011 Clément Bœsch and Nicolas George.
// MoonBit port by the project contributors, 2026-12-08: normalize custom
// channel coefficients and apply them through the shared planar PCM mixer.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Map planar PCM with one gain row per output, in input plane order.
/// A marked row is divided by the sum of its absolute gains, matching `<`
/// in FFmpeg pan expressions. Input planes remain reusable.
///
/// ```mbt check
/// test {
///   let pcm = [[0.5, -0.5], [0.25, 0.25]]
///   assert_eq(@libavfilter.audio_pan(pcm, [[1.0, 1.0]], [true]).unwrap(), [
///     [0.375, -0.125],
///   ])
/// }
/// ```
pub fn audio_pan(
  samples : Array[Array[Double]],
  gains : Array[Array[Double]],
  normalize_rows : ArrayView[Bool],
  domain~ : RematrixDomain = Float,
  in_mask~ : UInt32 = 0U,
  out_mask~ : UInt32 = 0U,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Pan requires equally sized PCM planes")
  }
  let inputs = samples.length()
  guard !gains.is_empty() &&
    gains.length() == normalize_rows.length() &&
    gains.all(row => row.length() == inputs) else {
    return Err("Pan requires one gain per input plane in every output row")
  }
  let matrix = []
  for i in 0..<gains.length() {
    let row = gains[i]
    let mut sum = 0.0
    for gain in row {
      sum += gain.abs()
    }
    guard sum.is_finite() else {
      return Err("Pan requires finite channel gains")
    }
    matrix.push(
      if normalize_rows[i] && sum >= 1.0e-5 {
        row.map(gain => gain / sum)
      } else {
        row
      },
    )
  }
  guard (in_mask == 0U || rematrix_popcount(in_mask) == inputs) &&
    (out_mask == 0U || rematrix_popcount(out_mask) == gains.length()) else {
    return Err("Pan layout must match the number of input and output planes")
  }
  Ok(
    rematrix_mix(
      samples,
      length,
      gains.length(),
      (out, input) => matrix[out][input],
      domain,
      in_mask,
      out_mask,
    ),
  )
}
