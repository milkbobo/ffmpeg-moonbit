// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_tremolo.c,
// libavfilter/af_vibrato.c and libavfilter/generate_wave_table.c.
// Copyright (c) 2015 Kyle Swanson (af_tremolo.c and af_vibrato.c).
// MoonBit port by the project contributors, 2026-12-09: process planar PCM,
// derive delay taps from the input, and initialize the history to silence.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
fn audio_modulation_round(value : Double) -> Int32 {
  let rounded = value.round()
  let n = rounded.to_int()
  if n % 2 != 0 && value == rounded - 0.5 {
    n - 1
  } else {
    n
  }
}

///|
fn audio_modulation_period(
  sample_rate : Int32,
  frequency : Double,
  depth : Double,
) -> Result[Int32, String] {
  guard sample_rate > 0 &&
    frequency >= 0.1 &&
    frequency <= 20000.0 &&
    depth >= 0.0 &&
    depth <= 1.0 else {
    return Err(
      "Modulation requires a positive sample rate, frequency from 0.1 to 20000 Hz and depth from 0 to 1",
    )
  }
  let unrounded = sample_rate.to_double() / frequency + 0.5
  guard unrounded < 2147483647.5 else {
    return Err("Modulation period exceeds the addressable sample count")
  }
  Ok(audio_modulation_round(unrounded))
}

///|
/// Apply periodic amplitude modulation. The gain starts at 1 and reaches
/// `1 - depth` halfway through the cycle. All channels share the waveform.
///
/// ```mbt check
/// test {
///   let pcm = @libavfilter.audio_tremolo(
///     [[0.5, 0.5, 0.5]],
///     sample_rate=8,
///     frequency=2.0,
///     depth=1.0,
///   ).unwrap()
///   assert_eq(pcm[0][2], 0.0)
/// }
/// ```
pub fn audio_tremolo(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  frequency~ : Double = 5.0,
  depth~ : Double = 0.5,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Tremolo requires equally sized PCM planes")
  }
  let period = match audio_modulation_period(sample_rate, frequency, depth) {
    Ok(period) => period
    Err(error) => return Err(error)
  }
  let center = 1.0 - depth / 2.0
  let table = Array::makei(period.min(length), i => {
    let phase = frequency * i.to_double() / sample_rate.to_double() + 0.25
    @libavutil.av_sin(2.0 * @math.PI * (phase - phase.floor())) * (1.0 - center) +
    center
  })
  Ok(
    samples.map(plane => Array::makei(length, i => plane[i] * table[i % period])),
  )
}

///|
/// Modulate pitch with a fractional delay and linear interpolation. Samples
/// before the start of the input are silence. Output retains input length.
///
/// ```mbt check
/// test {
///   let pcm = @libavfilter.audio_vibrato(
///     [[1.0, 0.0, 0.0]],
///     sample_rate=400,
///     depth=0.0,
///   ).unwrap()
///   assert_eq(pcm, [[0.0, 0.0, 1.0]])
/// }
/// ```
pub fn audio_vibrato(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  frequency~ : Double = 5.0,
  depth~ : Double = 0.5,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Vibrato requires equally sized PCM planes")
  }
  let period = match audio_modulation_period(sample_rate, frequency, depth) {
    Ok(period) => period
    Err(error) => return Err(error)
  }
  let buffer = audio_modulation_round(sample_rate.to_double() * 0.005 + 0.5)
  let phase = (period.to_double() * 0.75 + 0.5).to_int64()
  let offsets = Array::makei(period.min(length), i => {
    let position = (i.to_int64() + phase) % period.to_int64()
    let angle = position.to_double() / period.to_double() * 2.0 * @math.PI
    let delay = depth *
      ((@libavutil.av_sin(angle) + 1.0) / 2.0 * (buffer - 1).to_double())
    let whole = delay.to_int()
    (whole, delay - whole.to_double())
  })
  Ok(
    samples.map(plane => {
      Array::makei(length, i => {
        let (whole, fraction) = offsets[i % period]
        let left = i - buffer + whole
        let right = if whole + 1 < buffer { left + 1 } else { i - buffer }
        let a = if left >= 0 { plane[left] } else { 0.0 }
        let b = if right >= 0 { plane[right] } else { 0.0 }
        a + fraction * (b - a)
      })
    }),
  )
}
