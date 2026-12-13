// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_virtualbass.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: synthesize a virtual
// bass LFE channel from stereo PCM in double precision, the only precision
// the upstream filter negotiates. The two state variables carry across
// frames, as upstream's do.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Audio virtual bass: pass the left and right channels through unchanged
/// and compute an LFE channel from their center. The input is stereo; the
/// output carries three planes.
///
/// ```mbt check
/// test {
///   assert_eq(
///     @libavfilter.audio_virtualbass([[0.0, 0.0], [0.0, 0.0]]).unwrap().length(),
///     3,
///   )
/// }
/// ```
pub fn audio_virtualbass(
  samples : Array[Array[Double]],
  cutoff~ : Double = 250.0,
  strength~ : Double = 3.0,
  sample_rate~ : Int32 = 44100,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 else {
    return Err("virtualbass requires stereo PCM")
  }
  guard audio_plane_length(samples) is Some(_) else {
    return Err("virtualbass requires equally sized PCM planes")
  }
  let q = 0.707
  let g = @libavutil.av_tan(@math.PI * cutoff / sample_rate.to_double())
  let k = 1.0 / q
  let a0 = 1.0 / (1.0 + g * (g + k))
  let a1 = g * a0
  let a2 = g * a1
  let st = @math.PI / strength
  let length = samples[0].length()
  let left = samples[0].copy()
  let right = samples[1].copy()
  let lfe = Array::make(length, 0.0)
  let mut b0 = 0.0
  let mut b1 = 0.0
  for n in 0..<length {
    let center = (samples[0][n] + samples[1][n]) * 0.5
    let v0 = center
    let v3 = v0 - b1
    let v1 = a0 * b0 + a1 * v3
    let v2 = b1 + a1 * b0 + a2 * v3
    b0 = 2.0 * v1 - b0
    b1 = 2.0 * v2 - b1
    // The mixer weights are m0 = m1 = 0 and m2 = 1, so the band output is
    // v2 alone.
    let b = v2
    let shaped = virtualbass_fun(b)
    lfe[n] = @libavutil.av_sin(shaped * st)
  }
  Ok([left, right, lfe])
}

///|
/// The upstream saturation curve. Outside the ±1.111 range the square root
/// turns negative and the reference produces NaN; this matches it instead
/// of guarding.
fn virtualbass_fun(x : Double) -> Double {
  let scaled = 0.9 * x
  let y = 2.5 * @libavutil.av_atan(scaled) + 2.5 * (1.0 - scaled * scaled).sqrt() - 2.5
  if y < 0.0 {
    @libavutil.av_sin(y)
  } else {
    y
  }
}
