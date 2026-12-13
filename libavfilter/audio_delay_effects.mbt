// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_chorus.c,
// af_flanger.c, af_aphaser.c, af_haas.c and generate_wave_table.c.
// Copyright (c) 2013 Paul B Mahol (af_chorus.c).
// Copyright (c) 2012 Christopher Montgomery (af_flanger.c).
// Copyright (c) 2015 Paul B Mahol (af_aphaser.c).
// Copyright (c) 2017 Paul B Mahol (af_haas.c).
// MoonBit port by the project contributors, 2026-12-11: process a complete
// planar PCM buffer with the state FFmpeg keeps between frames.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR ANY PURPOSE.

///|
/// The LFO waveform of a sweeping delay.
pub(all) enum AudioWaveShape {
  Triangular
  Sinusoidal
}

///|
/// The interpolation between two delay-line taps.
pub(all) enum AudioDelayInterp {
  Linear
  Quadratic
}

///|
/// One chorus voice: delay, decay, speed and depth.
pub(all) struct AudioChorusTap {
  delay : Float
  decay : Float
  speed : Float
  depth : Float
}

///|
/// Where `haas` takes the middle signal from.
pub(all) enum AudioHaasSource {
  Left
  Right
  Mid
  Side
}

///|
fn audio_wave_table(
  shape : AudioWaveShape,
  size : Int32,
  min~ : Double,
  max~ : Double,
  phase~ : Double,
) -> Array[Double] {
  let offset = (phase / @math.PI / 2.0 * size.to_double() + 0.5).to_int()
  Array::makei(size, i => {
    let point = (i + offset) % size
    let shape_value = match shape {
      Sinusoidal =>
        (@libavutil.av_sin(point.to_double() / size.to_double() * 2.0 * @math.PI) + 1.0) /
        2.0
      Triangular => {
        let value = point.to_double() * 2.0 / size.to_double()
        match 4 * point / size {
          0 => value + 0.5
          1 | 2 => 1.5 - value
          _ => value - 1.5
        }
      }
    }
    shape_value * (max - min) + min
  })
}

///|
/// Round the way `ff_generate_wave_table` stores an `int32_t`.
fn audio_wave_round(value : Double) -> Int32 {
  (value + (if value < 0.0 { -0.5 } else { 0.5 })).to_int()
}

///|
/// Add modulated echoes with a decaying tail of the longest sweep. Each tap
/// pairs a delay in milliseconds, a decay, a sweep speed in Hz and a sweep
/// depth in milliseconds. The arithmetic is single precision.
///
/// ```mbt check
/// test {
///   let wet = @libavfilter.audio_chorus(
///     [[1.0, 0.0, 0.0]],
///     [{ delay: 1.0, decay: 0.5, speed: 10.0, depth: 0.0, }],
///     sample_rate=1000,
///     in_gain=1.0,
///     out_gain=1.0,
///   ).unwrap()
///   assert_eq(wet, [[1.0, 0.5, 0.0, 0.0]])
/// }
/// ```
pub fn audio_chorus(
  samples : Array[Array[Double]],
  taps : ArrayView[AudioChorusTap],
  sample_rate~ : Int32,
  in_gain~ : Float = 0.4,
  out_gain~ : Float = 0.4,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Chorus requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    in_gain >= 0.0 &&
    in_gain <= 1.0 &&
    out_gain >= 0.0 &&
    out_gain <= 1.0 else {
    return Err("Chorus requires a positive sample rate and gains from 0 to 1")
  }
  guard !taps.is_empty() else {
    return Err("Chorus requires at least one delay, decay, speed and depth")
  }
  let rate = Float::from_double(sample_rate.to_double())
  let voices = []
  let mut max_samples = 0
  for tap in taps {
    guard tap.speed > 0.0 else { return Err("Chorus speeds must be positive") }
    let sweep = (tap.delay + tap.depth) * rate
    let depth = (tap.depth * rate / 1000.0).to_int()
    // FFmpeg divides an int by a float, so the quotient is single precision.
    let table_size = (rate / tap.speed).to_double().to_int()
    guard table_size >= 1 else {
      return Err("Chorus speed \{tap.speed} is above the sample rate")
    }
    let table = audio_wave_table(
      Sinusoidal,
      table_size,
      min=0.0,
      max=depth.to_double(),
      phase=0.0,
    ).map(audio_wave_round)
    let size = (sweep / 1000.0).to_int()
    max_samples = max_samples.max(size)
    voices.push((tap.decay, size, table_size, table))
  }
  guard max_samples >= 1 else {
    return Err("Chorus requires a sweep of at least one sample")
  }
  Ok(
    samples.map(plane => {
      let ring : Array[Float] = Array::make(max_samples, 0.0)
      let phases = Array::make(voices.length(), 0)
      let mut counter = 0
      Array::makei(length + max_samples, i => {
        let input = if i < length { Float::from_double(plane[i]) } else { 0.0 }
        let mut output = input * in_gain
        for n, voice in voices {
          let (decay, _, table_size, table) = voice
          let index = counter + max_samples - table[phases[n]]
          let index = if index >= max_samples {
            index - max_samples
          } else {
            index
          }
          output = output + ring[index] * decay
          phases[n] = if phases[n] + 1 >= table_size {
            0
          } else {
            phases[n] + 1
          }
        }
        ring[counter] = input
        counter = if counter + 1 >= max_samples { 0 } else { counter + 1 }
        (output * out_gain).to_double()
      })
    }),
  )
}

///|
/// Sweep a regenerating delay across the stereo field. `delay` is the base
/// delay in milliseconds, `depth` the swept range, `regen` and `width`
/// percentages, `speed` sweeps per second and `channel_phase` the phase
/// shift between channels in percent.
///
/// ```mbt check
/// test {
///   let wet = @libavfilter.audio_flanger(
///     [[1.0, 0.0, 0.0, 0.0]],
///     sample_rate=1000,
///     depth=0.0,
///     regen=50.0,
///     width=100.0,
///     speed=10.0,
///   ).unwrap()
///   assert_eq(wet, [[0.75, 0.125, 0.0625, 0.03125]])
/// }
/// ```
pub fn audio_flanger(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  delay~ : Double = 0.0,
  depth~ : Double = 2.0,
  regen~ : Double = 0.0,
  width~ : Double = 71.0,
  speed~ : Double = 0.5,
  shape~ : AudioWaveShape = Sinusoidal,
  channel_phase~ : Double = 25.0,
  interpolation~ : AudioDelayInterp = Linear,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Flanger requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    delay >= 0.0 &&
    delay <= 30.0 &&
    depth >= 0.0 &&
    depth <= 10.0 &&
    regen >= -95.0 &&
    regen <= 95.0 &&
    width >= 0.0 &&
    width <= 100.0 &&
    speed >= 0.1 &&
    speed <= 10.0 &&
    channel_phase >= 0.0 &&
    channel_phase <= 100.0 else {
    return Err("Flanger option out of range")
  }
  let feedback = regen / 100.0
  let mut delay_gain = width / 100.0
  let channel_phase = channel_phase / 100.0
  let delay_min = delay / 1000.0
  let delay_depth = depth / 1000.0
  let input_gain = 1.0 / (1.0 + delay_gain)
  delay_gain = delay_gain / (1.0 + delay_gain)
  delay_gain = delay_gain * (1.0 - feedback.abs())
  let max_samples = ((delay_min + delay_depth) * sample_rate.to_double() + 2.5).to_int()
  let lfo_length = (sample_rate.to_double() / speed).to_int()
  guard max_samples >= 1 && lfo_length >= 1 else {
    return Err("Flanger requires a positive sweep length")
  }
  let lfo = audio_wave_table(
    shape,
    lfo_length,
    min=audio_modulation_round(delay_min * sample_rate.to_double()).to_double(),
    max=max_samples.to_double() - 2.0,
    phase=3.0 * @math.PI / 2.0,
  ).map(Float::from_double)
  Ok(
    samples.mapi((channel, plane) => {
      let buffer = Array::make(max_samples, 0.0)
      let mut position = 0
      let mut last = 0.0
      let phase = (channel.to_int64() * lfo_length.to_int64()).to_double() *
        channel_phase +
        0.5
      let phase = phase.to_int()
      Array::makei(length, i => {
        position = (position + max_samples - 1) % max_samples
        let swept = lfo[(i + phase) % lfo_length].to_double()
        let whole = swept.to_int()
        let fraction = swept - whole.to_double()
        let input = plane[i]
        buffer[position] = input + last * feedback
        let tap = position + whole
        let first = buffer[tap % max_samples]
        let delayed = match interpolation {
          Linear => {
            let second = buffer[(tap + 1) % max_samples]
            first + (second - first) * fraction
          }
          Quadratic => {
            let second = buffer[(tap + 1) % max_samples]
            let third = buffer[(tap + 2) % max_samples]
            let d1 = second - first
            let d2 = third - first
            let a = d2 * 0.5 - d1
            let b = d1 * 2.0 - d2 * 0.5
            first + (a * fraction + b) * fraction
          }
        }
        last = delayed
        input * input_gain + delayed * delay_gain
      })
    }),
  )
}

///|
/// Move notches through the spectrum with a modulated all-pass delay.
/// `delay` is in milliseconds, `speed` the modulation rate in Hz. FFmpeg
/// stores each output sample in the input sample format: with
/// `integer_scale` (32768 or 2147483648) the sample is truncated in integer
/// units and wraps at the format's range, otherwise it is rounded to single
/// precision.
///
/// ```mbt check
/// test {
///   let wet = @libavfilter.audio_phaser(
///     [[1.0, 0.0]],
///     sample_rate=1000,
///     in_gain=1.0,
///     out_gain=1.0,
///     decay=0.5,
///     delay=1.0,
///     speed=1.0,
///   ).unwrap()
///   assert_eq(wet, [[1.0, 0.5]])
/// }
/// ```
pub fn audio_phaser(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  in_gain~ : Double = 0.4,
  out_gain~ : Double = 0.74,
  delay~ : Double = 3.0,
  decay~ : Double = 0.4,
  speed~ : Double = 0.5,
  shape~ : AudioWaveShape = Triangular,
  integer_scale~ : Double = 0.0,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Phaser requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    in_gain >= 0.0 &&
    in_gain <= 1.0 &&
    out_gain >= 0.0 &&
    out_gain <= 1.0e9 &&
    delay >= 0.0 &&
    delay <= 5.0 &&
    decay >= 0.0 &&
    decay <= 0.99 &&
    speed >= 0.1 &&
    speed <= 2.0 else {
    return Err("Phaser option out of range")
  }
  let buffer_length = (delay * 0.001 * sample_rate.to_double() + 0.5).to_int()
  let modulation_length = (sample_rate.to_double() / speed + 0.5).to_int()
  guard buffer_length >= 1 && modulation_length >= 1 else {
    return Err("Phaser delay is too small")
  }
  let modulation = audio_wave_table(
    shape,
    modulation_length,
    min=1.0,
    max=buffer_length.to_double(),
    phase=@math.PI / 2.0,
  ).map(audio_wave_round)
  Ok(
    samples.map(plane => {
      let buffer = Array::make(buffer_length, 0.0)
      let mut delay_position = 0
      let mut modulation_position = 0
      Array::makei(length, i => {
        let index = delay_position + modulation[modulation_position]
        let index = if index >= buffer_length {
          index - buffer_length
        } else {
          index
        }
        let value = plane[i] * in_gain + buffer[index] * decay
        // Integer PCM is truncated toward zero and, as x86's converting
        // cast does, wraps when the feedback runs away; float PCM is rounded
        // to float.
        let output = value * out_gain
        let output = if integer_scale > 0.0 {
          let scaled = (output * integer_scale).trunc()
          let half = integer_scale.to_int64()
          let sample = if scaled.abs() < 9.2e18 {
            scaled.to_int64()
          } else {
            0L
          }
          let sample = (sample + half) % (2 * half)
          let sample = if sample < 0 { sample + 2 * half } else { sample }
          (sample - half).to_double() / integer_scale
        } else {
          Float::from_double(output).to_double()
        }
        modulation_position = if modulation_position + 1 >= modulation_length {
          0
        } else {
          modulation_position + 1
        }
        delay_position = if delay_position + 1 >= buffer_length {
          0
        } else {
          delay_position + 1
        }
        buffer[delay_position] = value
        output
      })
    }),
  )
}

///|
/// The delays, gains and polarities of the two `haas` sides.
pub(all) struct AudioHaasSide {
  delay : Double
  balance : Double
  gain : Double
  inverted : Bool
}

///|
/// Widen stereo by delaying the side signals. Input is planar stereo.
/// Delays are in milliseconds; `left_balance` of -1 and `right_balance` of
/// 1 send each delayed side to its own channel.
///
/// ```mbt check
/// test {
///   let wide = @libavfilter.audio_haas(
///     [[1.0, 0.0], [0.0, 0.0]],
///     sample_rate=1000,
///     left={ delay: 1.0, balance: -1.0, gain: 1.0, inverted: false, },
///     right={ delay: 2.0, balance: 1.0, gain: 1.0, inverted: true, },
///   ).unwrap()
///   assert_eq(wide, [[0.5, 0.0], [0.5, 0.5]])
/// }
/// ```
pub fn audio_haas(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  side_gain~ : Double = 1.0,
  middle_source~ : AudioHaasSource = Mid,
  middle_phase~ : Bool = false,
  left~ : AudioHaasSide = {
    delay: 2.05,
    balance: -1.0,
    gain: 1.0,
    inverted: false,
  },
  right~ : AudioHaasSide = {
    delay: 2.12,
    balance: 1.0,
    gain: 1.0,
    inverted: true,
  },
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 && audio_plane_length(samples) is Some(length) else {
    return Err("Haas requires equally sized left and right PCM planes")
  }
  guard sample_rate > 0 &&
    level_in >= 0.015625 &&
    level_in <= 64.0 &&
    level_out >= 0.015625 &&
    level_out <= 64.0 &&
    side_gain >= 0.015625 &&
    side_gain <= 64.0 else {
    return Err("Haas level and side gain must be between 0.015625 and 64")
  }
  let sides = [left, right]
  let delays = []
  let balance_left = []
  let balance_right = []
  for side in sides {
    guard side.delay >= 0.0 &&
      side.delay <= 40.0 &&
      side.balance >= -1.0 &&
      side.balance <= 1.0 &&
      side.gain >= 0.015625 &&
      side.gain <= 64.0 else {
      return Err("Haas side option out of range")
    }
    delays.push((side.delay * 0.001 * sample_rate.to_double()).to_int())
    let sign = if side.inverted { 1.0 } else { -1.0 }
    balance_left.push((side.balance + 1.0) / 2.0 * side.gain * sign)
    balance_right.push((1.0 - (side.balance + 1.0) / 2.0) * side.gain * sign)
  }
  let mut buffer_size = 1
  let minimum = (sample_rate.to_double() * 40.0 * 0.001).to_int()
  while buffer_size < minimum {
    buffer_size = buffer_size * 2
  }
  let mask = buffer_size - 1
  let buffer = Array::make(buffer_size, 0.0)
  let output = [Array::make(length, 0.0), Array::make(length, 0.0)]
  for i in 0..<length {
    let mut middle = match middle_source {
      Left => samples[0][i]
      Right => samples[1][i]
      Mid => (samples[0][i] + samples[1][i]) * 0.5
      Side => (samples[0][i] - samples[1][i]) * 0.5
    }
    let write = i & mask
    middle = middle * level_in
    buffer[write] = middle
    if middle_phase {
      middle = -middle
    }
    let side0 = buffer[(write + buffer_size - delays[0]) & mask] * side_gain
    let side1 = buffer[(write + buffer_size - delays[1]) & mask] * side_gain
    output[0][i] = (middle + side0 * balance_left[0] - side1 * balance_left[1]) *
      level_out
    output[1][i] = (
        middle + side1 * balance_right[1] - side0 * balance_right[0]
      ) *
      level_out
  }
  Ok(output)
}
