// Planar PCM operations from FFmpeg libavfilter/trim.c, af_adelay.c and af_apad.c.
// Copyright (c) 2012 Michael Niedermayer
// Copyright (c) 2013 Paul B Mahol
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// Keep the half-open sample range [start, end), relative to the start of
/// the input buffer. Omit end to retain the rest of the input.
///
/// ```mbt check
/// test {
///   let pcm = @libavfilter.audio_trim([[0.25, 0.5, 0.75]], start=1L, end=2L).unwrap()
///   assert_eq(pcm, [[0.5]])
/// }
/// ```
pub fn audio_trim(
  samples : Array[Array[Double]],
  start~ : Int64 = 0L,
  end? : Int64,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Trim requires equally sized PCM planes")
  }
  let end = end.unwrap_or(length.to_int64())
  if start < 0L || end < 0L {
    return Err("Trim bounds must be nonnegative")
  }
  let stop = end.min(length.to_int64()).to_int()
  let first = start.min(stop.to_int64()).to_int()
  Ok(samples.map(plane => plane[first:stop].to_owned()))
}

///|
/// Delay each channel by its specified sample count, filling both edges
/// with zeros to fit the longest delay. Unspecified channels receive zero
/// delay, or the last specified delay when repeat_last is set.
pub fn audio_delay(
  samples : Array[Array[Double]],
  delays : ArrayView[Int64],
  repeat_last~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Delay requires equally sized PCM planes")
  }
  let mut current = 0L
  let mut longest = 0L
  let channel_delays = []
  for channel in 0..<samples.length() {
    current = match delays.get(channel) {
      Some(delay) => delay
      None => if repeat_last { current } else { 0L }
    }
    if current < 0L {
      return Err("Delay must be nonnegative")
    }
    channel_delays.push(current)
    longest = longest.max(current)
  }
  if longest == 0L {
    return Ok(samples)
  }
  let max_length = 0x7fffffffL / samples.length().to_int64()
  if longest > max_length - length.to_int64() {
    return Err("Delayed PCM exceeds the addressable sample count")
  }
  let length_out = length + longest.to_int()
  Ok(
    Array::makei(samples.length(), channel => {
      let delay = channel_delays[channel].to_int()
      let plane = samples[channel]
      Array::makei(length_out, i => {
        let read = i - delay
        if read >= 0 && read < length {
          plane[read]
        } else {
          0.0
        }
      })
    }),
  )
}

///|
pub(all) enum AudioPadding {
  AddSamples(Int64)
  MinimumSamples(Int64)
}

///|
/// Append a finite amount of silence. A minimum length shorter than the
/// input leaves it untouched.
pub fn audio_pad(
  samples : Array[Array[Double]],
  padding : AudioPadding,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Padding requires equally sized PCM planes")
  }
  let (count, minimum) = match padding {
    AddSamples(count) => (count, false)
    MinimumSamples(count) => (count, true)
  }
  if count < 0L {
    return Err("Padding length must be nonnegative")
  }
  let extra = if minimum { (count - length.to_int64()).max(0L) } else { count }
  if extra == 0L {
    return Ok(samples)
  }
  let max_length = 0x7fffffffL / samples.length().to_int64()
  if extra > max_length - length.to_int64() {
    return Err("Padded PCM exceeds the addressable sample count")
  }
  Ok(
    samples.map(plane => {
      Array::makei(length + extra.to_int(), i => {
        if i < length {
          plane[i]
        } else {
          0.0
        }
      })
    }),
  )
}
