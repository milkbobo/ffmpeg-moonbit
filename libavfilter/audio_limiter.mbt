// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_alimiter.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen and others
// Copyright (c) 2015 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-08: maintain the
// lookahead envelope over complete planar PCM and flush compensated tails.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) struct AudioLimiter {
  mut level_in : Double
  mut level_out : Double
  mut limit : Double
  mut attack : Double
  mut release : Double
  mut asc : Bool
  mut asc_level : Double
  mut level : Bool
  mut latency : Bool
}

///|
/// FFmpeg's default lookahead limiter options. Attack and release are in
/// milliseconds. `level` normalizes the limited output to full scale.
/// `latency` compensates the lookahead delay and flushes the final samples.
pub fn AudioLimiter::new() -> AudioLimiter {
  {
    level_in: 1.0,
    level_out: 1.0,
    limit: 1.0,
    attack: 5.0,
    release: 50.0,
    asc: false,
    asc_level: 0.5,
    level: true,
    latency: false,
  }
}

///|
/// Limit sample peaks using the same gain for all channels. Output has the
/// same number of samples as input. The source planes are left intact.
///
/// ```mbt check
/// test {
///   let limiter = @libavfilter.AudioLimiter::new()
///   limiter.attack = 3.0
///   limiter.latency = true
///   assert_eq(limiter.apply([[0.0, 0.5]], sample_rate=1000).unwrap(), [[0.0, 0.5]])
/// }
/// ```
pub fn AudioLimiter::apply(
  self : AudioLimiter,
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Limiter requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    self.level_in >= 0.015625 &&
    self.level_in <= 64.0 &&
    self.level_out >= 0.015625 &&
    self.level_out <= 64.0 &&
    self.limit >= 0.0625 &&
    self.limit <= 1.0 &&
    self.attack >= 0.1 &&
    self.attack <= 80.0 &&
    self.release >= 1.0 &&
    self.release <= 8000.0 &&
    self.asc_level >= 0.0 &&
    self.asc_level <= 1.0 else {
    return Err("Limiter option out of range")
  }
  let channels = samples.length()
  let channel_count = channels.to_double()
  let buffer_size = sample_rate.to_double() *
    (self.attack / 1000.0) *
    channel_count
  guard buffer_size <= 1073741823.0 else {
    return Err("Limiter lookahead exceeds the addressable sample count")
  }
  let slots = buffer_size.to_int() / channels
  guard slots > 0 else {
    return Err("Limiter attack must cover at least one sample")
  }
  let delay = slots - 1
  let padding = if self.latency { delay } else { 0 }
  guard length <= 0x7fffffff - padding else {
    return Err("Limiter padding exceeds the addressable sample count")
  }
  if length == 0 {
    return Ok(samples)
  }
  let capacity = slots * channels
  let peaks = Array::make(slots, 0.0)
  let next_pos = Array::make(capacity, -1)
  let next_delta = Array::make(capacity, 0.0)
  let output = Array::makei(channels, _ => Array::make(length, 0.0))
  let limit = self.limit
  let release_frames = sample_rate.to_double() * (self.release / 1000.0)
  let auto_gain = if self.level { 1.0 / limit } else { 1.0 }
  let asc_coeff = @libavutil.av_pow(0.5, self.asc_level - 0.5) * -2.0
  let mut asc_sum = 0.0
  let mut asc_count = 0
  let mut head = 0
  let mut queued = 0
  let mut gain = 1.0
  let mut delta = 0.0
  for i in 0..<(length + padding) {
    let pos = i % slots
    let mut peak = 0.0
    if i < length {
      for plane in samples {
        peak = peak.max((plane[i] * self.level_in).abs())
      }
    }
    peaks[pos] = peak
    if peak > limit {
      if self.asc {
        asc_sum += peak
        asc_count += 1
      }
      let target = limit / peak
      let release = (1.0 - target) / release_frames
      let attack = (target - gain) / capacity.to_double() * channel_count
      if attack < delta {
        delta = attack
        head = 0
        queued = 1
        next_pos[0] = pos
        next_delta[0] = release
      } else {
        // Retain scheduled peaks up to the one whose release must lead to
        // this new peak. Later entries are replaced by the new target.
        for entry in 0..<queued {
          let index = (head + entry) % capacity
          let prior = next_pos[index]
          let distance = (slots - prior + pos) % slots
          let step = (target - limit / peaks[prior]) / distance.to_double()
          if step < next_delta[index] {
            next_delta[index] = step
            let end = (head + entry + 1) % capacity
            next_pos[end] = pos
            next_delta[end] = release
            queued = entry + 2
            break
          }
        }
      }
    }
    let read_pos = (pos + 1) % slots
    let read_peak = peaks[read_pos]
    if self.asc && read_peak > limit {
      asc_sum -= read_peak
      asc_count -= 1
    }
    gain += delta
    let from = i - delay
    let to = i - padding
    if from >= 0 {
      // Uncompensated output starts with silence and ends before the tail.
      for c in 0..<channels {
        let sample = samples[c][from] * self.level_in * gain
        output[c][to] = sample.max(-limit).min(limit) *
          auto_gain *
          self.level_out
      }
    }
    if queued > 0 && read_pos == next_pos[head] {
      if self.asc {
        delta = (1.0 - gain) / release_frames
        if asc_count > 0 {
          let target = limit / (asc_coeff * asc_sum) * asc_count.to_double()
          if target > gain {
            delta = delta.min(
              ((target - gain) / release_frames).max(delta / 10.0),
            )
          }
        }
        if queued > 1 {
          let next = next_pos[(head + 1) % capacity]
          let distance = (slots + next - read_pos) % slots
          let step = (limit / peaks[next] - gain) / distance.to_double()
          delta = delta.min(step)
        }
      } else {
        delta = next_delta[head]
        gain = limit / read_peak
      }
      queued -= 1
      head = (head + 1) % capacity
    }
    if gain > 1.0 {
      gain = 1.0
      delta = 0.0
      head = 0
      queued = 0
    }
    if gain <= 0.0 {
      gain = 1.0e-13
      delta = (1.0 - gain) / release_frames
    }
    if gain != 1.0 && 1.0 - gain < 1.0e-13 {
      gain = 1.0
    }
    if delta != 0.0 && delta.abs() < 1.0e-14 {
      delta = 0.0
    }
  }
  Ok(output)
}
