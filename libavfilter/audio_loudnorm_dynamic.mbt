// Dynamic gain control adapted from FFmpeg n9.0.3 libavfilter/af_loudnorm.c.
// Copyright (c) 2016 Kyle Swanson. LGPL-2.1-or-later.
// Distributed WITHOUT ANY WARRANTY.

///|
let loudnorm_weights : Array[Double] = {
  let sigma = 3.5
  let first = 1.0 / (sigma * (2.0 * @math.PI).sqrt())
  let second = 2.0 * @libavutil.av_pow(sigma, 2.0)
  let weights = Array::makei(21, i => {
    first * @libavutil.av_exp(-(@libavutil.av_pow((i - 10).to_double(), 2.0) / second))
  })
  let reciprocal = 1.0 / weights.fold(init=0.0, (sum, weight) => sum + weight)
  weights.map(weight => weight * reciprocal)
}

///|
fn loudnorm_smooth(values : Array[Double], start : Int32) -> Double {
  let mut gain = 0.0
  for i, weight in loudnorm_weights {
    gain += values[(start + i) % 30] * weight
  }
  gain
}

///|
/// Apply FFmpeg's dynamic gain envelope and true peak limiter to mono or
/// stereo planar PCM at 192 kHz. The caller resamples other rates before
/// calling this function. Output has the input sample count and layout.
///
/// ```mbt check
/// test {
///   let output = @libavfilter.audio_loudnorm_dynamic([[0.0, 0.0]]).unwrap()
///   assert_eq(output, [[0.0, 0.0]])
/// }
/// ```
pub fn audio_loudnorm_dynamic(
  samples : Array[Array[Double]],
  target_i~ : Double = -24.0,
  target_tp~ : Double = -2.0,
  target_lra~ : Double = 7.0,
  measured_i~ : Double = 0.0,
  measured_threshold~ : Double = -70.0,
  offset~ : Double = 0.0,
  dual_mono~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) && samples.length() <= 2 else {
    return Err("dynamic loudnorm requires equal-length mono or stereo PCM")
  }
  guard target_i >= -70.0 &&
    target_i <= -5.0 &&
    target_tp >= -9.0 &&
    target_tp <= 0.0 &&
    target_lra >= 1.0 &&
    target_lra <= 50.0 &&
    measured_i >= -99.0 &&
    measured_i <= 0.0 &&
    measured_threshold >= -99.0 &&
    measured_threshold <= 0.0 &&
    offset >= -99.0 &&
    offset <= 99.0 else {
    return Err("loudnorm: measurement or target out of range")
  }
  let in_meter = LoudnormMeter::new(samples.length(), dual_mono)
  let ceiling = @libavutil.av_pow(10.0, target_tp / 20.0)
  if length < LOUDNORM_WINDOW {
    in_meter.add(samples, 0, length)
    let peak = audio_sample_peak(samples)
    // FFmpeg uses constant gain for an input shorter than the first window.
    guard peak > 0.0 else { return Ok(samples.map(plane => plane.copy())) }
    let (integrated, _) = in_meter.integrated_and_threshold()
    let gain = match integrated {
      Some(lufs) =>
        @libavutil.av_pow(10.0, (target_i - lufs) / 20.0).min(ceiling / peak)
      None => ceiling / peak
    }
    return Ok(samples.map(plane => plane.map(sample => sample * gain)))
  }
  let out_meter = LoudnormMeter::new(samples.length(), dual_mono)
  let limiter = LoudnormLimiter::new(samples.length(), ceiling)
  let output = Array::makei(samples.length(), _ => Array::make(length, 0.0))
  let offset_gain = @libavutil.av_pow(10.0, offset / 20.0)
  in_meter.add(samples, 0, LOUDNORM_WINDOW)
  let initial_loudness = in_meter.shortterm_lufs()
  let mut above_threshold = initial_loudness >= measured_threshold
  let initial_db = if initial_loudness <= -70.0 {
    0.0
  } else if above_threshold {
    target_i - initial_loudness
  } else {
    target_i - measured_i
  }
  let initial_gain = @libavutil.av_pow(10.0, initial_db / 20.0)
  let gains = Array::make(30, initial_gain)
  let mut previous_gain = initial_gain
  let mut gain_index = 1
  limiter.write(
    samples,
    0,
    LOUDNORM_PEAK_BUFFER,
    initial_gain,
    initial_gain,
    offset_gain,
  )
  limiter.render(output, 0, LOUDNORM_BLOCK, true)
  out_meter.add(output, 0, LOUDNORM_BLOCK)
  let mut written = LOUDNORM_BLOCK
  let mut feed = LOUDNORM_PEAK_BUFFER
  for start = LOUDNORM_WINDOW; start < length; start = start + LOUDNORM_BLOCK {
    let end = (start + LOUDNORM_BLOCK).min(length)
    let count = end - start
    in_meter.add(samples, start, end)
    let gain = loudnorm_smooth(gains, gain_index)
    let next = loudnorm_smooth(gains, (gain_index + 1) % 30)
    limiter.write(samples, feed, count, gain, next, offset_gain)
    limiter.cursor = (limiter.cursor + LOUDNORM_BLOCK) % LOUDNORM_PEAK_BUFFER
    limiter.render(output, written, count, false)
    out_meter.add(output, written, written + count)
    feed += count
    written += count

    let shortterm = in_meter.shortterm_lufs()
    let (global, threshold) = in_meter.integrated_and_threshold()
    if !above_threshold {
      if shortterm > measured_threshold {
        previous_gain *= 1.0058
      }
      above_threshold = out_meter.shortterm_lufs() >= target_i
    }
    if shortterm >= threshold &&
      shortterm > -70.0 &&
      above_threshold &&
      global is Some(global) {
      let half_range = target_lra / 2.0
      let range_gain = (shortterm - global).clamp(
        min=-half_range,
        max=half_range,
      )
      previous_gain = @libavutil.av_pow(
        10.0,
        (range_gain + (target_i - shortterm)) / 20.0,
      )
    }
    gains[gain_index] = previous_gain
    gain_index = (gain_index + 1) % 30
  }

  // Refill the limiter from the remaining buffered input, keeping its
  // envelope state. The last smoothing coefficient applies to the tail.
  let gain = loudnorm_smooth(gains, gain_index)
  limiter.cursor = 0
  limiter.write(samples, written, LOUDNORM_PEAK_BUFFER, gain, gain, offset_gain)
  feed = written + LOUDNORM_PEAK_BUFFER
  while written < length {
    let count = (length - written).min(LOUDNORM_BLOCK)
    limiter.render(output, written, count, false)
    limiter.write(samples, feed, count, gain, gain, offset_gain)
    limiter.cursor = (limiter.cursor + count) % LOUDNORM_PEAK_BUFFER
    feed += count
    written += count
  }
  Ok(output)
}
