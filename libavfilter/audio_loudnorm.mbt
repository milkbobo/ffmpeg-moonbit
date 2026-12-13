// Linear gain and EBU R128 histograms adapted from FFmpeg n9.0.3.
// libavfilter/af_loudnorm.c: Copyright (c) 2016 Kyle Swanson.
// libavfilter/ebur128.c: Copyright (c) 2011 Jan Kokemüller.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.
//
// The libebur128-derived portions of ebur128.c also carry this notice:
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

///|
pub struct AudioLoudness {
  integrated_lufs : Double?
  range_lu : Double
  threshold_lufs : Double
}

///|
let loudness_bins : Array[Double] = Array::makei(1000, i => {
  @libavutil.av_pow(10.0, (i.to_double() / 10.0 - 69.95 + 0.691) / 10.0)
})

///|
let loudness_bounds : Array[Double] = Array::makei(1000, i => {
  @libavutil.av_pow(10.0, (i.to_double() / 10.0 - 70.0 + 0.691) / 10.0)
})

///|
fn loudness_bin(energy : Double) -> Int32 {
  let mut low = 0
  let mut high = loudness_bounds.length()
  while high - low > 1 {
    let mid = (low + high) / 2
    if energy >= loudness_bounds[mid] {
      low = mid
    } else {
      high = mid
    }
  }
  low
}

///|
fn loudness_histogram(
  blocks : Array[Double],
  step : Int32,
  window : Int32,
  stride : Int32,
  channel_weight : Double,
) -> Array[Int32] {
  let histogram : Array[Int32] = Array::make(1000, 0)
  for end = window; end <= blocks.length(); end = end + stride {
    let mut energy = 0.0
    for block in (end - window)..<end {
      energy += blocks[block]
    }
    energy = energy * channel_weight / (step.to_double() * window.to_double())
    if energy >= loudness_bounds[0] {
      histogram[loudness_bin(energy)] += 1
    }
  }
  histogram
}

///|
fn loudness_histogram_average(
  histogram : Array[Int32],
  start : Int32,
) -> Double? {
  let mut count = 0
  let mut energy = 0.0
  for i in start..<histogram.length() {
    let entries = histogram[i]
    count += entries
    energy += entries.to_double() * loudness_bins[i]
  }
  if count == 0 {
    None
  } else {
    Some(energy / count.to_double())
  }
}

///|
fn loudness_gate_bin(gate : Double) -> Int32 {
  let bin = loudness_bin(gate)
  if gate > loudness_bins[bin] {
    bin + 1
  } else {
    bin
  }
}

///|
fn loudness_histogram_range(histogram : Array[Int32]) -> Double {
  guard loudness_histogram_average(histogram, 0) is Some(average) else {
    return 0.0
  }
  let start = loudness_gate_bin(average * 0.01)
  let mut count = 0
  for i in start..<histogram.length() {
    count += histogram[i]
  }
  guard count > 0 else { return 0.0 }
  let low_rank = ((count - 1).to_double() * 0.1 + 0.5).to_int()
  let high_rank = ((count - 1).to_double() * 0.95 + 0.5).to_int()
  let mut rank = 0
  let mut low_bin = start
  for i in start..<histogram.length() {
    rank += histogram[i]
    if rank <= low_rank {
      low_bin = i + 1
    }
    if rank > high_rank {
      return (i - low_bin).to_double() / 10.0
    }
  }
  0.0
}

///|
/// Measure integrated loudness, relative threshold and loudness range for
/// mono or stereo PCM. A silent or sub-gate input has no integrated value.
/// For mono playback across two loudspeakers, use `dual_mono=true`.
pub fn audio_loudness_stats(
  samples : Array[Array[Double]],
  rate : Int32,
  dual_mono~ : Bool = false,
) -> Result[AudioLoudness, String] {
  guard loudness_blocks(samples, rate) is Some((step, blocks)) else {
    return Err(
      "loudness requires equal-length mono or stereo PCM at 8000 Hz or higher",
    )
  }
  let weight = if dual_mono && samples.length() == 1 { 2.0 } else { 1.0 }
  let integrated = loudness_histogram(blocks, step, 4, 1, weight)
  guard loudness_histogram_average(integrated, 0) is Some(average) else {
    return Ok({ integrated_lufs: None, range_lu: 0.0, threshold_lufs: -70.0, })
  }
  let gate = average * 0.1
  let gated = loudness_histogram_average(integrated, loudness_gate_bin(gate))
  let shortterm = loudness_histogram(blocks, step, 30, 10, weight)
  Ok({
    integrated_lufs: gated.map(energy_lufs),
    range_lu: loudness_histogram_range(shortterm),
    threshold_lufs: energy_lufs(gate),
  })
}

///|
/// Apply the FFmpeg loudnorm linear gain at the input rate. The peak
/// and range constraints determine whether these measurements qualify
/// for constant-gain normalization.
///
/// ```mbt check
/// test {
///   let output = @libavfilter.audio_loudnorm_linear(
///     [[0.125]],
///     measured_i=-24.0,
///     measured_tp=-18.0,
///     measured_lra=2.0,
///   ).unwrap()
///   assert_eq(output, [[0.125]])
/// }
/// ```
pub fn audio_loudnorm_linear(
  samples : Array[Array[Double]],
  measured_i~ : Double,
  measured_tp~ : Double,
  measured_lra~ : Double,
  target_i~ : Double = -24.0,
  target_tp~ : Double = -2.0,
  target_lra~ : Double = 7.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("loudnorm needs equally sized PCM planes")
  }
  guard measured_i.is_finite() &&
    measured_tp.is_finite() &&
    measured_lra >= 0.0 &&
    measured_lra <= 99.0 &&
    target_i >= -70.0 &&
    target_i <= -5.0 &&
    target_tp >= -9.0 &&
    target_tp <= 0.0 &&
    target_lra >= 1.0 &&
    target_lra <= 50.0 else {
    return Err("loudnorm: measurement or target out of range")
  }
  let gain_db = target_i - measured_i
  guard measured_lra <= target_lra && measured_tp + gain_db <= target_tp else {
    return Err(
      "loudnorm: target needs dynamic processing because it exceeds the peak or range limit",
    )
  }
  let gain = @libavutil.av_pow(10.0, gain_db / 20.0)
  Ok(samples.map(plane => plane.map(sample => sample * gain)))
}
