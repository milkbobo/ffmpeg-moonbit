// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_extrastereo.c
// and libavfilter/af_stereowiden.c.
// Copyright (c) 2015 The FFmpeg Project (af_extrastereo.c).
// Copyright (c) 2012 VLC authors and VideoLAN (af_stereowiden.c).
// Author: Sukrit Sangwan <sukritsangwan@gmail.com> (af_stereowiden.c).
// MoonBit port by the project contributors, 2026-12-08: process planar PCM
// in single precision and read delay taps directly from the complete input.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Scale the difference between the left and right channels. A multiplier
/// of 0 collapses the separation and -1 swaps channels. Input is planar stereo.
///
/// ```mbt check
/// test {
///   let pcm = [[0.5], [-0.25]]
///   assert_eq(@libavfilter.audio_extra_stereo(pcm, multiplier=-1.0).unwrap(), [
///     [-0.25],
///     [0.5],
///   ])
/// }
/// ```
pub fn audio_extra_stereo(
  samples : Array[Array[Double]],
  multiplier~ : Float = 2.5,
  clip~ : Bool = true,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 && audio_plane_length(samples) is Some(length) else {
    return Err("Extra stereo requires equally sized left and right PCM planes")
  }
  guard multiplier >= -10.0 && multiplier <= 10.0 else {
    return Err("Extra stereo multiplier must be between -10 and 10")
  }
  let left = Array::make(length, 0.0)
  let right = Array::make(length, 0.0)
  for i in 0..<length {
    let l = Float::from_double(samples[0][i])
    let r = Float::from_double(samples[1][i])
    let center = (l + r) / 2.0
    let l = center + multiplier * (l - center)
    let r = center + multiplier * (r - center)
    left[i] = (if clip { l.max(-1.0).min(1.0) } else { l }).to_double()
    right[i] = (if clip { r.max(-1.0).min(1.0) } else { r }).to_double()
  }
  Ok([left, right])
}

///|
/// Widen stereo using direct and delayed crossfeed, retaining input length.
/// `delay` is in milliseconds. The delay starts with silence.
///
/// ```mbt check
/// test {
///   let pcm = [[1.0, 0.0], [0.0, 0.0]]
///   let wide = @libavfilter.audio_stereo_widen(
///     pcm,
///     sample_rate=1000,
///     delay=1.0,
///     feedback=0.5,
///     crossfeed=0.0,
///     drymix=1.0,
///   ).unwrap()
///   assert_eq(wide, [[1.0, 0.0], [0.0, -0.5]])
/// }
/// ```
pub fn audio_stereo_widen(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  delay~ : Float = 20.0,
  feedback~ : Float = 0.3,
  crossfeed~ : Float = 0.3,
  drymix~ : Float = 0.8,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 && audio_plane_length(samples) is Some(length) else {
    return Err(
      "Stereo widening requires equally sized left and right PCM planes",
    )
  }
  guard sample_rate > 0 &&
    delay >= 1.0 &&
    delay <= 100.0 &&
    feedback >= 0.0 &&
    feedback <= 0.9 &&
    crossfeed >= 0.0 &&
    crossfeed <= 0.8 &&
    drymix >= 0.0 &&
    drymix <= 1.0 else {
    return Err("Stereo widening option out of range")
  }
  let sample_delay = (delay *
  Float::from_double(sample_rate.to_double()) /
  1000.0).to_double()
  let rounded = sample_delay.round().to_int()
  // FFmpeg's lrintf rounds exact ties to an even sample count.
  let offset = if rounded % 2 != 0 && sample_delay == rounded.to_double() - 0.5 {
    rounded - 1
  } else {
    rounded
  }
  guard offset > 0 else {
    return Err("Stereo widening delay must round to at least one sample")
  }
  let left = Array::make(length, 0.0)
  let right = Array::make(length, 0.0)
  for i in 0..<length {
    let l = Float::from_double(samples[0][i])
    let r = Float::from_double(samples[1][i])
    let (previous_l, previous_r) = if i >= offset {
      (
        Float::from_double(samples[0][i - offset]),
        Float::from_double(samples[1][i - offset]),
      )
    } else {
      (0.0, 0.0)
    }
    left[i] = (drymix * l - crossfeed * r - feedback * previous_r).to_double()
    right[i] = (drymix * r - crossfeed * l - feedback * previous_l).to_double()
  }
  Ok([left, right])
}
