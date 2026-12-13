// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_dynaudnorm.c.
// Copyright (c) 2015 LoRd_MuldeR <mulder2@gmx.de>. Some rights reserved.
// Copyright (c) 2020 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-11: process a complete
// planar PCM buffer in double precision, cut into fixed length frames as
// upstream does.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// A bounded queue of gains: `items` with the first `head` entries consumed.
priv struct GainQueue {
  items : Array[Double]
  mut head : Int
}

///|
priv struct DynaudnormChannel {
  original : GainQueue
  minimum : GainQueue
  smoothed : GainQueue
  threshold : GainQueue
  mut prev_amplification : Double
  mut dc_value : Double
  mut compress_threshold : Double
}

///|
priv struct Dynaudnorm {
  frame_len : Int
  sample_advance : Int
  filter_size : Int
  alt_boundary : Bool
  coupled : Bool
  dc_correction : Bool
  peak_value : Double
  max_amplification : Double
  target_rms : Double
  compress_factor : Double
  threshold : Double
  weights : Array[Double]
  channels : Array[DynaudnormChannel]
  window : Array[Array[Double]]
}

const DBL_MAX : Double = 1.7976931348623157e308

const DBL_EPSILON : Double = 2.220446049250313e-16

///|
fn GainQueue::size(self : GainQueue) -> Int {
  self.items.length() - self.head
}

///|
fn GainQueue::peek(self : GainQueue, index : Int) -> Double {
  self.items[self.head + index]
}

///|
fn GainQueue::push(self : GainQueue, value : Double) -> Unit {
  self.items.push(value)
}

///|
fn GainQueue::pop(self : GainQueue) -> Unit {
  self.head += 1
}

///|
fn dynaudnorm_fade(prev : Double, next : Double, pos : Int, length : Int) -> Double {
  let step_size = 1.0 / length.to_double()
  let f0 = 1.0 - (step_size * (pos.to_double() + 1.0))
  let f1 = 1.0 - f0
  f0 * prev + f1 * next
}

const DYN_AUDNORM_SQRT_PI_2 : Double = 0.8862269254527580136490837416705725913987747280611935

///|
fn dynaudnorm_bound(threshold : Double, value : Double) -> Double {
  softclip_erf(DYN_AUDNORM_SQRT_PI_2 * (value / threshold)) * threshold
}

///|
fn dynaudnorm_update_value(
  new : Double,
  old : Double,
  aggressiveness : Double,
) -> Double {
  aggressiveness * new + (1.0 - aggressiveness) * old
}

///|
/// `llrint` of a small value: nearest integer, halfway cases to even.
fn dynaudnorm_llrint(value : Double) -> Int {
  // 1.5 * 2^52: the sum stays in [2^52, 2^53), where a double holds
  // every integer, whichever sign the value has.
  let magic = 6755399441055744.0
  ((value + magic) - magic).to_int()
}

///|
fn dynaudnorm_setup_threshold(threshold : Double) -> Double {
  guard threshold > DBL_EPSILON && threshold < 1.0 - DBL_EPSILON else {
    return threshold
  }
  let mut current = threshold
  let mut step_size = 1.0
  // x * 2^63 is exact, but llrint overflows to INT64_MIN, which is never
  // greater, once the scaled value reaches 2^63 - 512.
  let scale = 9223372036854775808.0
  let limit = 9223372036854774784.0
  while step_size > DBL_EPSILON {
    while (current + step_size) * scale < limit &&
      current * scale < limit &&
      dynaudnorm_bound(current + step_size, 1.0) <= threshold {
      current += step_size
    }
    step_size /= 2.0
  }
  current
}

///|
fn dynaudnorm_planes(
  frame : Array[Array[Double]],
  channel : Int,
) -> Array[Array[Double]] {
  if channel < 0 { frame } else { [frame[channel]] }
}

///|
fn dynaudnorm_peak(frame : Array[Array[Double]], channel : Int) -> Double {
  let mut max = DBL_EPSILON
  for plane in dynaudnorm_planes(frame, channel) {
    for value in plane {
      let magnitude = value.abs()
      if magnitude > max {
        max = magnitude
      }
    }
  }
  max
}

///|
fn dynaudnorm_rms(frame : Array[Array[Double]], channel : Int) -> Double {
  let planes = dynaudnorm_planes(frame, channel)
  let mut sum = 0.0
  for plane in planes {
    for value in plane {
      sum += value * value
    }
  }
  let count = frame[0].length().to_double() * planes.length().to_double()
  (sum / count).sqrt().max(DBL_EPSILON)
}

///|
fn dynaudnorm_std_dev(frame : Array[Array[Double]], channel : Int) -> Double {
  let planes = dynaudnorm_planes(frame, channel)
  let mut variance = 0.0
  for plane in planes {
    for value in plane {
      variance += value * value
    }
  }
  let count = frame[0].length().to_double() * planes.length().to_double()
  (variance / (count - 1.0)).sqrt().max(DBL_EPSILON)
}

///|
fn Dynaudnorm::local_gain(
  self : Dynaudnorm,
  frame : Array[Array[Double]],
  channel : Int,
) -> (Double, Double) {
  let peak = dynaudnorm_peak(frame, channel)
  let maximum_gain = self.peak_value / peak
  let rms_gain = if self.target_rms > DBL_EPSILON {
    self.target_rms / dynaudnorm_rms(frame, channel)
  } else {
    DBL_MAX
  }
  let gain = dynaudnorm_bound(
    self.max_amplification,
    fmin(DBL_MAX, fmin(maximum_gain, rms_gain)),
  )
  (gain, if peak > self.threshold { 1.0 } else { 0.0 })
}

///|
fn Dynaudnorm::update_gain_history(
  self : Dynaudnorm,
  cc : DynaudnormChannel,
  max_gain : Double,
  threshold : Double,
) -> Unit {
  let size = self.filter_size
  let pre_fill_size = size / 2
  if cc.original.size() == 0 {
    let initial_value = if self.alt_boundary {
      max_gain
    } else {
      fmin(1.0, max_gain)
    }
    cc.prev_amplification = initial_value
    while cc.original.size() < pre_fill_size {
      cc.original.push(initial_value)
      cc.threshold.push(threshold)
    }
  }
  cc.original.push(max_gain)
  while cc.original.size() >= size {
    if cc.minimum.size() == 0 {
      let mut initial_value = if self.alt_boundary {
        cc.original.peek(0)
      } else {
        1.0
      }
      let mut input = pre_fill_size
      while cc.minimum.size() < pre_fill_size {
        input += 1
        initial_value = fmin(initial_value, cc.original.peek(input))
        cc.minimum.push(initial_value)
      }
    }
    let mut minimum = DBL_MAX
    for i in 0..<cc.original.size() {
      minimum = fmin(minimum, cc.original.peek(i))
    }
    cc.minimum.push(minimum)
    cc.threshold.push(threshold)
    cc.original.pop()
  }
  while cc.minimum.size() >= size {
    // Only the threshold entries that are set contribute, and the result is
    // not divided by their weight.
    let mut result = 0.0
    let mut tsum = 0.0
    for i in 0..<cc.minimum.size() {
      let weight = cc.threshold.peek(i) * self.weights[i]
      tsum += weight
      result += weight * cc.minimum.peek(i)
    }
    if tsum == 0.0 {
      result = 1.0
    }
    cc.smoothed.push(fmin(result, cc.original.peek(0)))
    cc.minimum.pop()
    cc.threshold.pop()
  }
}

///|
fn dynaudnorm_frame_size(sample_rate : Int32, frame_length : Int) -> Int {
  let size = dynaudnorm_llrint(
    sample_rate.to_double() * (frame_length.to_double() / 1000.0),
  )
  size + (size % 2)
}

///|
fn dynaudnorm_correct_dc(state : Dynaudnorm, frame : Array[Array[Double]]) -> Unit {
  let count = frame[0].length()
  let diff = 1.0 / count.to_double()
  let is_first_frame = state.channels[0].original.size() == 0
  for c in 0..<state.channels.length() {
    let cc = state.channels[c]
    let mut average = 0.0
    for value in frame[c] {
      average += value * diff
    }
    let prev_value = if is_first_frame { average } else { cc.dc_value }
    cc.dc_value = if is_first_frame {
      average
    } else {
      dynaudnorm_update_value(average, cc.dc_value, 0.1)
    }
    for i in 0..<count {
      frame[c][i] -= dynaudnorm_fade(prev_value, cc.dc_value, i, count)
    }
  }
}

///|
fn dynaudnorm_compress(state : Dynaudnorm, frame : Array[Array[Double]]) -> Unit {
  let count = frame[0].length()
  let is_first_frame = state.channels[0].original.size() == 0
  let compress_factor = state.compress_factor
  // Coupled channels share one threshold, smoothed once per frame.
  let coupled_thresholds : (Double, Double) = if state.coupled {
    let current = 1.0.min(compress_factor * dynaudnorm_std_dev(frame, -1))
    let shared = state.channels[0]
    let previous = if is_first_frame {
      current
    } else {
      shared.compress_threshold
    }
    shared.compress_threshold = if is_first_frame {
      current
    } else {
      dynaudnorm_update_value(current, shared.compress_threshold, 1.0 / 3.0)
    }
    (
      dynaudnorm_setup_threshold(previous),
      dynaudnorm_setup_threshold(shared.compress_threshold),
    )
  } else {
    (0.0, 0.0)
  }
  for c in 0..<state.channels.length() {
    let (prev_actual, curr_actual) = if state.coupled {
      coupled_thresholds
    } else {
      let cc = state.channels[c]
      let current = dynaudnorm_setup_threshold(
        1.0.min(compress_factor * dynaudnorm_std_dev(frame, c)),
      )
      let previous = if is_first_frame {
        current
      } else {
        cc.compress_threshold
      }
      cc.compress_threshold = if is_first_frame {
        current
      } else {
        dynaudnorm_update_value(current, cc.compress_threshold, 1.0 / 3.0)
      }
      (
        dynaudnorm_setup_threshold(previous),
        dynaudnorm_setup_threshold(cc.compress_threshold),
      )
    }
    for i in 0..<count {
      let value = frame[c][i]
      let local_threshold = dynaudnorm_fade(prev_actual, curr_actual, i, count)
      let bounded = dynaudnorm_bound(local_threshold, value.abs())
      frame[c][i] = if value < 0.0 { -bounded } else { bounded }
    }
  }
}

///|
fn dynaudnorm_analyze(state : Dynaudnorm, frame : Array[Array[Double]]) -> Unit {
  let count = frame[0].length()
  if state.dc_correction {
    dynaudnorm_correct_dc(state, frame)
  }
  if state.compress_factor > DBL_EPSILON {
    dynaudnorm_compress(state, frame)
  }
  let analyze_frame = if state.frame_len != state.sample_advance {
    // Slide the window and zero whatever the short last frame leaves open.
    let shift = state.sample_advance
    let offset = state.frame_len - shift
    for c in 0..<state.channels.length() {
      let window = state.window[c]
      for i in 0..<offset {
        window[i] = window[shift + i]
      }
      for i in 0..<count {
        window[offset + i] = frame[c][i]
      }
      for i in (offset + count)..<state.frame_len {
        window[i] = 0.0
      }
    }
    state.window
  } else {
    frame
  }
  if state.coupled {
    let (max_gain, threshold) = state.local_gain(analyze_frame, -1)
    for cc in state.channels {
      state.update_gain_history(cc, max_gain, threshold)
    }
  } else {
    for c in 0..<state.channels.length() {
      let (max_gain, threshold) = state.local_gain(analyze_frame, c)
      state.update_gain_history(state.channels[c], max_gain, threshold)
    }
  }
}

///|
/// `dynaudnorm`: dynamic audio normalization.
///
/// ```
/// let out = @avfilter.audio_dynaudnorm(
///   [[0.25, -0.25, 0.5, 0.5], [0.25, -0.25, 0.5, 0.5]],
///   sample_rate=8000,
/// )
/// assert_eq(out.length(), 2)
/// ```
pub fn audio_dynaudnorm(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  frame_length~ : Int = 500,
  gaussian_size~ : Int = 31,
  peak~ : Double = 0.95,
  max_gain~ : Double = 10.0,
  target_rms~ : Double = 0.0,
  coupling~ : Bool = true,
  dc_correction~ : Bool = false,
  alt_boundary~ : Bool = false,
  compress~ : Double = 0.0,
  threshold~ : Double = 0.0,
  overlap~ : Double = 0.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) &&
    length > 0 &&
    sample_rate > 0 &&
    frame_length >= 10 &&
    frame_length <= 8000 &&
    gaussian_size >= 3 &&
    gaussian_size <= 301 &&
    peak >= 0.0 &&
    peak <= 1.0 &&
    max_gain >= 1.0 &&
    max_gain <= 100.0 &&
    target_rms >= 0.0 &&
    target_rms <= 1.0 &&
    compress >= 0.0 &&
    compress <= 30.0 &&
    threshold >= 0.0 &&
    threshold <= 1.0 &&
    overlap >= 0.0 &&
    overlap <= 1.0 else {
    return Err("Dynaudnorm option out of range")
  }
  let frame_len = dynaudnorm_frame_size(sample_rate, frame_length)
  let sample_advance = dynaudnorm_llrint(frame_len.to_double() * (1.0 - overlap))
    .max(1)
  let filter_size = gaussian_size | 1
  let sigma = (filter_size.to_double() / 2.0 - 1.0) / 3.0 + (1.0 / 3.0)
  let c1 = 1.0 / (sigma * (2.0 * @math.PI).sqrt())
  let c2 = 2.0 * sigma * sigma
  let weights = []
  let mut total_weight = 0.0
  for i in 0..<filter_size {
    let x = (i - filter_size / 2).to_double()
    let weight = c1 * @libavutil.av_exp(-x * x / c2)
    weights.push(weight)
    total_weight += weight
  }
  let adjust = 1.0 / total_weight
  for i in 0..<filter_size {
    weights[i] *= adjust
  }
  let channels = []
  let window = []
  let output = []
  for plane in samples {
    channels.push({
      original: { items: [], head: 0 },
      minimum: { items: [], head: 0 },
      smoothed: { items: [], head: 0 },
      threshold: { items: [], head: 0 },
      prev_amplification: 1.0,
      dc_value: 0.0,
      compress_threshold: 0.0,
    })
    // Upstream analyzes the full window, whose upper half stays zero.
    let zeros = Array::make(frame_len * 2, 0.0)
    window.push(zeros)
    output.push(Array::makei(length, i => plane[i]))
  }
  let state : Dynaudnorm = {
    frame_len,
    sample_advance,
    filter_size,
    alt_boundary: alt_boundary,
    coupled: coupling,
    dc_correction,
    peak_value: peak,
    max_amplification: max_gain,
    target_rms,
    compress_factor: compress,
    threshold,
    weights,
    channels,
    window,
  }
  // Every analyzed frame is queued with its position and amplified later.
  let queue : Array[(Array[Array[Double]], Int)] = []
  let mut next_out = 0
  let mut eof = false
  let drain = fn() {
    while (eof || queue.length() - next_out >= filter_size) &&
      next_out < queue.length() &&
      state.channels[0].smoothed.size() > 0 {
      let (frame, start) = queue[next_out]
      let count = frame[0].length()
      for c in 0..<channels.length() {
        let cc = state.channels[c]
        let factor = cc.smoothed.peek(0)
        cc.smoothed.pop()
        for i in 0..<count {
          let amplification = dynaudnorm_fade(
            cc.prev_amplification,
            factor,
            i,
            count,
          )
          output[c][start + i] = frame[c][i] * amplification
        }
        cc.prev_amplification = factor
      }
      next_out += 1
    }
  }
  let mut position = 0
  while position < length {
    let count = if length - position < sample_advance {
      length - position
    } else {
      sample_advance
    }
    let start = position
    let frame = []
    for plane in samples {
      frame.push(Array::makei(count, i => plane[start + i]))
    }
    drain()
    dynaudnorm_analyze(state, frame)
    queue.push((frame, start))
    position += count
  }
  // At the end of input upstream feeds frames of a constant level, which
  // are analyzed but not queued, until every queued frame is amplified.
  eof = true
  while next_out < queue.length() {
    while state.channels[0].smoothed.size() == 0 {
      for cc in state.channels {
        state.update_gain_history(cc, cc.original.peek(0), 1.0)
      }
    }
    let level = if alt_boundary {
      DBL_EPSILON
    } else if target_rms > DBL_EPSILON {
      fmin(peak, target_rms)
    } else {
      peak
    }
    let frame = []
    for c in 0..<channels.length() {
      let dc_value = state.channels[c].dc_value
      frame.push(
        Array::makei(sample_advance, i => {
          let mut value = level
          if dc_correction {
            if i % 2 == 1 {
              value = -value
            }
            value += dc_value
          }
          value
        }),
      )
    }
    drain()
    dynaudnorm_analyze(state, frame)
  }
  Ok(output)
}
