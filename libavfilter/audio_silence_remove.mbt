// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_silenceremove.c
// and libavfilter/silenceremove_template.c.
// Copyright (c) 2001 Heikki Leinonen
// Copyright (c) 2001 Chris Bagwell
// Copyright (c) 2003 Donnie Smith
// Copyright (c) 2014 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-08: process planar PCM
// with RMS, mean absolute value and sliding peak detectors.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum SilenceRemovalDetection {
  Rms
  Average
  Peak
}

///|
pub(all) struct SilenceRemoval {
  mut start_periods : Int32
  mut start_duration : Int32
  mut start_threshold : Double
  mut start_silence : Int32
  mut start_all : Bool
  mut stop_periods : Int32
  mut stop_duration : Int32
  mut stop_threshold : Double
  mut stop_silence : Int32
  mut stop_all : Bool
  mut detection : SilenceRemovalDetection
  mut window : Int32
}

///|
/// Create a silence-removal configuration with window and durations in
/// samples and thresholds in linear amplitude. Negative `stop_periods`
/// resume detection after each qualifying silence, allowing interior cuts.
pub fn SilenceRemoval::new(window~ : Int32 = 1) -> SilenceRemoval {
  {
    start_periods: 0,
    start_duration: 0,
    start_threshold: 0.0,
    start_silence: 0,
    start_all: false,
    stop_periods: 0,
    stop_duration: 0,
    stop_threshold: 0.0,
    stop_silence: 0,
    stop_all: true,
    detection: Rms,
    window,
  }
}

///|
priv struct SilenceRemovalWindow {
  mut sum : Double
  peaks : Array[Int32]
  mut head : Int32
  mut count : Int32
}

///|
fn SilenceRemovalWindow::measure(
  self : SilenceRemovalWindow,
  plane : Array[Double],
  i : Int32,
  window : Int32,
  detection : SilenceRemovalDetection,
) -> Double {
  let value = plane[i].abs()
  let prev = if i >= window { plane[i - window].abs() } else { 0.0 }
  let duration = window.min(i + 1)
  match detection {
    Rms => {
      self.sum = (self.sum + value * value - prev * prev).max(0.0)
      (self.sum / duration.to_double()).sqrt()
    }
    Average => {
      self.sum = (self.sum + value - prev).max(0.0)
      self.sum / duration.to_double()
    }
    Peak => {
      if self.count > 0 && self.peaks[self.head] <= i - window {
        self.head = (self.head + 1) % window
        self.count -= 1
      }
      while self.count > 0 {
        let last = (self.head + self.count - 1) % window
        guard plane[self.peaks[last]].abs() <= value else { break }
        self.count -= 1
      }
      self.peaks[(self.head + self.count) % window] = i
      self.count += 1
      plane[self.peaks[self.head]].abs()
    }
  }
}

///|
fn silence_removal_windows(
  channels : Int32,
  window : Int32,
  detection : SilenceRemovalDetection,
) -> Array[SilenceRemovalWindow] {
  Array::makei(channels, _ => {
    sum: 0.0,
    peaks: Array::make(if detection is Peak { window } else { 0 }, 0),
    head: 0,
    count: 0,
  })
}

///|
fn SilenceRemoval::matches(
  self : SilenceRemoval,
  samples : Array[Array[Double]],
  state : Array[SilenceRemovalWindow],
  i : Int32,
  window : Int32,
  start : Bool,
) -> Bool {
  let require_all = if start { self.start_all } else { self.stop_all }
  let threshold = if start { self.start_threshold } else { self.stop_threshold }
  let mut matches = require_all
  for ch in 0..<samples.length() {
    let level = state[ch].measure(samples[ch], i, window, self.detection)
    let detected = if start { level > threshold } else { level <= threshold }
    matches = if require_all {
      matches && detected
    } else {
      matches || detected
    }
  }
  matches
}

///|
/// Remove selected silence periods, preserving channel order. Positive
/// `stop_periods` stop output after the specified number of quiet periods.
///
/// ```mbt check
/// test {
///   let filter = @libavfilter.SilenceRemoval::new()
///   filter.start_periods = 1
///   assert_eq(filter.apply([[0.0, 0.0, 0.5]]).unwrap(), [[0.5]])
/// }
/// ```
pub fn SilenceRemoval::apply(
  self : SilenceRemoval,
  samples : Array[Array[Double]],
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Silence removal requires equally sized PCM planes")
  }
  guard self.window >= 0 &&
    self.start_periods >= 0 &&
    self.start_periods <= 9000 &&
    self.stop_periods >= -9000 &&
    self.stop_periods <= 9000 &&
    self.start_duration >= 0 &&
    self.stop_duration >= 0 &&
    self.start_silence >= 0 &&
    self.start_silence < 0x3fffffff &&
    self.stop_silence >= 0 &&
    self.start_threshold >= 0.0 &&
    self.start_threshold.is_finite() &&
    self.stop_threshold >= 0.0 &&
    self.stop_threshold.is_finite() else {
    return Err("Silence removal option out of range")
  }
  if length == 0 {
    return Ok(samples)
  }
  let samples = if self.start_periods > 0 {
    self.trim_start(samples, length)
  } else {
    samples
  }
  if self.stop_periods == 0 || samples[0].is_empty() {
    return Ok(samples)
  }
  Ok(self.trim_stop(samples, samples[0].length()))
}

///|
fn SilenceRemoval::trim_start(
  self : SilenceRemoval,
  samples : Array[Array[Double]],
  length : Int32,
) -> Array[Array[Double]] {
  let window = self.window.max(1).min(length)
  let state = silence_removal_windows(samples.length(), window, self.detection)
  let mut periods = 0
  let mut loud = 0
  for i in 0..<length {
    if self.matches(samples, state, i, window, true) {
      loud += 1
    }
    if loud > self.start_duration {
      periods += 1
      loud = 0
      if periods == self.start_periods {
        let keep = self.start_silence.min(i + 1)
        let ring = self.start_silence + 1
        let next = (i + 1) % ring
        return samples.map(plane => {
          // FFmpeg flushes from the next insertion slot, walking backwards.
          let out = Array::makei(keep, j => {
            let slot = (next + ring - (keep - 1 - j)) % ring
            let ago = (i % ring + ring - slot) % ring
            if ago > i {
              0.0
            } else {
              plane[i - ago]
            }
          })
          for j in i..<length {
            out.push(plane[j])
          }
          out
        })
      }
    }
  }
  samples.map(_ => [])
}

///|
fn SilenceRemoval::trim_stop(
  self : SilenceRemoval,
  samples : Array[Array[Double]],
  length : Int32,
) -> Array[Array[Double]] {
  let window = self.window.max(1).min(length)
  let state = silence_removal_windows(samples.length(), window, self.detection)
  let restart = self.stop_periods < 0
  let limit = self.stop_periods.abs()
  let output = samples.map(_ => [])
  let mut periods = 0
  let mut quiet_count = 0
  let mut tail = 0
  let mut heard_sound = false
  for i in 0..<length {
    let quiet = self.matches(samples, state, i, window, false)
    if !quiet {
      heard_sound = true
      if restart {
        periods = 0
      }
    }
    if periods < 0 {
      if tail > 0 {
        for ch in 0..<samples.length() {
          output[ch].push(samples[ch][i])
        }
        tail -= 1
      }
      if !restart && tail == 0 {
        break
      }
    } else {
      quiet_count = if heard_sound && quiet { quiet_count + 1 } else { 0 }
      if quiet_count > self.stop_duration {
        periods += 1
        quiet_count = 0
        if periods >= limit {
          periods = -1
          tail = self.stop_silence
        }
      }
      if periods >= 0 {
        for ch in 0..<samples.length() {
          output[ch].push(samples[ch][i])
        }
      }
    }
  }
  output
}
