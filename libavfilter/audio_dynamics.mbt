// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_sidechaincompress.c,
// libavfilter/af_agate.c and libavfilter/hermite.h.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen,
// Damien Zammit (af_agate.c), and others (af_sidechaincompress.c).
// Copyright (c) 2015 Paul B Mahol (af_sidechaincompress.c).
// MoonBit port by the project contributors: process complete planar PCM
// using either the main signal or a separate detector input.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
pub(all) enum AudioDynamicsKind {
  Compressor
  Gate
}

///|
pub(all) struct AudioDynamics {
  kind : AudioDynamicsKind
  mut level_in : Double
  mut upward : Bool
  mut threshold : Double
  mut ratio : Double
  mut attack : Double
  mut release : Double
  mut makeup : Double
  mut knee : Double
  mut rms : Bool
  mut maximum : Bool
  mut mix : Double
  mut range : Double
}

///|
/// FFmpeg defaults. Attack and release are in milliseconds. Threshold,
/// input gain, makeup gain, and the gate's minimum gain are linear factors.
pub fn AudioDynamics::new(kind : AudioDynamicsKind) -> AudioDynamics {
  {
    kind,
    level_in: 1.0,
    upward: false,
    threshold: 0.125,
    ratio: 2.0,
    attack: 20.0,
    release: 250.0,
    makeup: 1.0,
    knee: if kind is Compressor {
      2.82843
    } else {
      2.828427125
    },
    rms: true,
    maximum: false,
    mix: 1.0,
    range: 0.06125,
  }
}

///|
fn dynamics_hermite(
  x : Double,
  left : Double,
  right : Double,
  y0 : Double,
  y1 : Double,
  slope0 : Double,
  slope1 : Double,
) -> Double {
  let width = right - left
  let t = (x - left) / width
  let t2 = t * t
  let s0 = slope0 * width
  let s1 = slope1 * width
  let c2 = -3.0 * y0 - 2.0 * s0 + 3.0 * y1 - s1
  let c3 = 2.0 * y0 + s0 - 2.0 * y1 + s1
  c3 * (t2 * t) + c2 * t2 + s0 * t + y0
}

///|
/// Apply linked compression or gating without changing the input buffer.
/// A single gain envelope is shared across the channels.
///
/// ```mbt check
/// test {
///   let gate = @libavfilter.AudioDynamics::new(Gate)
///   gate.rms = false
///   gate.attack = 0.01
///   gate.knee = 1.0
///   let pcm = gate.apply([[0.5, 0.5]], sample_rate=8000).unwrap()
///   assert_eq(pcm, [[0.5, 0.5]])
/// }
/// ```
pub fn AudioDynamics::apply(
  self : AudioDynamics,
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  self.apply_sidechain(
    samples,
    samples,
    sample_rate~,
    detector_gain=self.level_in,
  )
}

///|
/// Compress or gate the main signal using a separate, time-aligned detector
/// at the same sample rate. The detector can have a different channel count,
/// and output ends when either input runs out.
///
/// ```mbt check
/// test {
///   let compressor = @libavfilter.AudioDynamics::new(Compressor)
///   compressor.rms = false
///   compressor.attack = 0.01
///   compressor.knee = 1.0
///   compressor.ratio = 2.0
///   compressor.threshold = 0.25
///   let pcm = compressor
///     .apply_sidechain([[0.5, 0.5]], [[1.0]], sample_rate=8000)
///     .unwrap()
///   assert_eq(pcm, [[0.25]])
/// }
/// ```
pub fn AudioDynamics::apply_sidechain(
  self : AudioDynamics,
  samples : Array[Array[Double]],
  detector : Array[Array[Double]],
  sample_rate~ : Int32,
  detector_gain~ : Double = 1.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(main_length) &&
    audio_plane_length(detector) is Some(detector_length) else {
    return Err("Dynamics require equally sized PCM planes")
  }
  let length = main_length.min(detector_length)
  let compressor = self.kind is Compressor
  let min_threshold = if compressor { 0.000976563 } else { 0.0 }
  let max_ratio = if compressor { 20.0 } else { 9000.0 }
  let max_attack = if compressor { 2000.0 } else { 9000.0 }
  guard sample_rate > 0 &&
    self.level_in >= 0.015625 &&
    self.level_in <= 64.0 &&
    detector_gain >= 0.015625 &&
    detector_gain <= 64.0 &&
    self.threshold >= min_threshold &&
    self.threshold <= 1.0 &&
    self.ratio >= 1.0 &&
    self.ratio <= max_ratio &&
    self.attack >= 0.01 &&
    self.attack <= max_attack &&
    self.release >= 0.01 &&
    self.release <= 9000.0 &&
    self.makeup >= 1.0 &&
    self.makeup <= 64.0 &&
    self.knee >= 1.0 &&
    self.knee <= 8.0 &&
    self.mix >= 0.0 &&
    self.mix <= 1.0 &&
    self.range >= 0.0 &&
    self.range <= 1.0 else {
    return Err("Dynamics option out of range")
  }
  if !compressor && self.upward && self.threshold == 0.0 {
    return Err("An upward gate requires a positive threshold")
  }
  let attack = (1.0 / (self.attack * sample_rate.to_double() / 4000.0)).min(1.0)
  let release = (1.0 / (self.release * sample_rate.to_double() / 4000.0)).min(
    1.0,
  )
  let knee = self.knee.sqrt()
  let threshold = if !compressor && self.rms {
    self.threshold * self.threshold
  } else {
    self.threshold
  }
  let low = threshold / knee
  let high = threshold * knee
  let log_threshold = @libavutil.av_log(threshold)
  let log_low = @libavutil.av_log(low)
  let log_high = @libavutil.av_log(high)
  let above = if compressor { !self.upward } else { self.upward }
  let edge = if above { low } else { high }
  let detector_edge = if compressor && self.rms { edge * edge } else { edge }
  let slope = if compressor { 1.0 / self.ratio } else { self.ratio }
  let channels = samples.length()
  let detector_channels = detector.length()
  let output = Array::makei(channels, _ => Array::make(length, 0.0))
  let mut envelope = 0.0
  for i in 0..<length {
    let mut peak = (detector[0][i] * detector_gain).abs()
    for c in 1..<detector_channels {
      let level = (detector[c][i] * detector_gain).abs()
      peak = if self.maximum { peak.max(level) } else { peak + level }
    }
    if !self.maximum {
      peak /= detector_channels.to_double()
    }
    if self.rms {
      peak *= peak
    }
    let speed = if peak > envelope { attack } else { release }
    envelope += (peak - envelope) * speed
    let triggered = if above {
      envelope > detector_edge
    } else {
      envelope < detector_edge
    }
    let mut gain = 1.0
    if envelope > 0.0 && triggered {
      let value = @libavutil.av_log(envelope) *
        (if compressor && self.rms { 0.5 } else { 1.0 })
      let adjusted = if self.knee > 1.0 && above && value < log_high {
        dynamics_hermite(
          value,
          log_low,
          log_high,
          log_low,
          (log_high - log_threshold) * slope + log_threshold,
          1.0,
          slope,
        )
      } else if self.knee > 1.0 && !above && value > log_low {
        dynamics_hermite(
          value,
          log_low,
          log_high,
          (log_low - log_threshold) * slope + log_threshold,
          log_high,
          slope,
          1.0,
        )
      } else {
        (value - log_threshold) * slope + log_threshold
      }
      gain = @libavutil.av_exp(adjusted - value)
    }
    if compressor {
      let factor = gain * self.makeup * self.mix + (1.0 - self.mix)
      for c in 0..<channels {
        output[c][i] = samples[c][i] * self.level_in * factor
      }
    } else {
      let factor = self.level_in * gain.max(self.range) * self.makeup
      for c in 0..<channels {
        output[c][i] = samples[c][i] * factor
      }
    }
  }
  Ok(output)
}
