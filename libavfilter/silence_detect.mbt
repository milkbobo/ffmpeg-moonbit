// Adapted from FFmpeg libavfilter/af_silencedetect.c.
// Copyright (c) 2012 Clément Bœsch <u pkh me>
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// A half-open interval on the input PCM timeline. A channel is present
/// only in per-channel mode and is zero-based.
#derive(Debug, Eq)
pub struct SilenceInterval {
  start_sample : Int64
  end_sample : Int64
  channel : Int32?
}

///|
priv struct SilenceRun {
  mut quiet : Int64
  mut start : Int64?
}

///|
/// Stateful silence detection on sequential chunks of planar PCM at a
/// fixed sample rate. Sample positions are relative to the first chunk.
pub struct SilenceDetector {
  priv channels : Int32
  priv noise : Double
  priv minimum : Int64
  priv notify_after : Int64
  priv per_channel : Bool
  priv runs : Array[SilenceRun]
  priv mut position : Int64
  priv mut finished : Bool
}

///|
/// Samples strictly between -noise and noise are quiet. In combined mode,
/// count in interleaved channel order, as FFmpeg does. A minimum of zero
/// uses one sample as the qualification threshold.
pub fn SilenceDetector::new(
  channels~ : Int32,
  minimum_samples~ : Int64,
  noise~ : Double = 0.001,
  per_channel~ : Bool = false,
) -> Result[SilenceDetector, String] {
  guard channels > 0 else {
    return Err("Silence detection requires at least one channel")
  }
  guard minimum_samples >= 0L && noise >= 0.0 && noise.is_finite() else {
    return Err(
      "Silence duration and noise tolerance must be finite and nonnegative",
    )
  }
  let minimum = minimum_samples.max(1L)
  let samples_per_position = if per_channel { 1L } else { channels.to_int64() }
  guard minimum <= 0x7fffffffffffffffL / samples_per_position else {
    return Err("Silence duration is too large for the channel count")
  }
  Ok({
    channels,
    noise,
    minimum,
    notify_after: minimum * samples_per_position,
    per_channel,
    runs: Array::makei(if per_channel { channels } else { 1 }, _ => {
      quiet: 0L,
      start: None,
    }),
    position: 0L,
    finished: false,
  })
}

///|
fn SilenceDetector::close_run(
  self : SilenceDetector,
  index : Int32,
  end : Int64,
  events : Array[SilenceInterval],
) -> Unit {
  let run = self.runs[index]
  if run.start is Some(start_sample) {
    events.push({
      start_sample,
      end_sample: end,
      channel: if self.per_channel {
        Some(index)
      } else {
        None
      },
    })
  }
  run.quiet = 0L
  run.start = None
}

///|
/// Analyze the next chunk and return intervals that ended in this chunk.
/// A malformed chunk leaves the detector state untouched.
pub fn SilenceDetector::push(
  self : SilenceDetector,
  samples : ArrayView[Array[Double]],
) -> Result[Array[SilenceInterval], String] {
  if self.finished {
    return Err("Silence detector has been finished")
  }
  guard samples.length() == self.channels &&
    samples.get(0) is Some(first) &&
    samples.all(plane => plane.length() == first.length()) else {
    return Err(
      "Silence detection requires equal PCM planes and a fixed channel count",
    )
  }
  let length = first.length()
  guard length.to_int64() <= 0x7fffffffffffffffL - self.position else {
    return Err("Silence detector timeline is too long")
  }
  let events = []
  for i in 0..<length {
    let position = self.position + i.to_int64()
    for channel, plane in samples {
      let index = if self.per_channel { channel } else { 0 }
      let run = self.runs[index]
      let sample = plane[i]
      if sample > -self.noise && sample < self.noise {
        if run.start is None {
          run.quiet += 1L
          if run.quiet == self.notify_after {
            run.start = Some(position + 1L - self.minimum)
          }
        }
      } else {
        self.close_run(index, position, events)
      }
    }
  }
  self.position += length.to_int64()
  Ok(events)
}

///|
/// Close any qualifying trailing intervals at end of input. Repeated calls
/// return an empty array.
pub fn SilenceDetector::finish(
  self : SilenceDetector,
) -> Array[SilenceInterval] {
  let events = []
  if !self.finished {
    for index in 0..<self.runs.length() {
      self.close_run(index, self.position, events)
    }
    self.finished = true
  }
  events
}

///|
/// Find all silence intervals in one buffer, including trailing silence.
///
/// ```mbt check
/// test {
///   let regions = @libavfilter.audio_detect_silence(
///     [[0.0, 0.0, 0.25, 0.0]],
///     minimum_samples=2L,
///   ).unwrap()
///   assert_eq(regions.length(), 1)
///   assert_eq(regions[0].end_sample, 2L)
/// }
/// ```
pub fn audio_detect_silence(
  samples : ArrayView[Array[Double]],
  minimum_samples~ : Int64,
  noise~ : Double = 0.001,
  per_channel~ : Bool = false,
) -> Result[Array[SilenceInterval], String] {
  match
    SilenceDetector::new(
      channels=samples.length(),
      minimum_samples~,
      noise~,
      per_channel~,
    ) {
    Err(error) => Err(error)
    Ok(detector) =>
      match detector.push(samples) {
        Err(error) => Err(error)
        Ok(events) => {
          for event in detector.finish() {
            events.push(event)
          }
          Ok(events)
        }
      }
  }
}
