// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_apulsator.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald
// Johansen and others
// MoonBit port by the project contributors, 2026-12-12: a stereo audio
// panner driven by two low frequency oscillators.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The oscillator shapes.
pub(all) enum AudioPulsatorMode {
  Sine
  Triangle
  Square
  SawUp
  SawDown
}

///|
/// What `freq` is expressed in: beats per minute, milliseconds or hertz.
pub(all) enum AudioPulsatorTiming {
  Bpm
  Ms
  Hz
}

///|
priv struct PulsatorLFO {
  mut phase : Double
  offset : Double
  amount : Double
  pwidth : Double
  mode : AudioPulsatorMode
}

///|
/// Apply the filter to a stereo pair of planes: `in[0]` left, `in[1]`
/// right. Each sample is split between the channels by the oscillators'
/// `amount`, with `offset_l` and `offset_r` shifting their phases and
/// `width` setting the pulse width.
pub fn audio_apulsator(
  samples : Array[Array[Double]],
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  mode~ : AudioPulsatorMode = Sine,
  amount~ : Double = 1.0,
  offset_l~ : Double = 0.0,
  offset_r~ : Double = 0.5,
  width~ : Double = 1.0,
  timing~ : AudioPulsatorTiming = Hz,
  freq~ : Double = 2.0,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 else {
    return Err("apulsator requires stereo PCM planes")
  }
  let left = pulsator_lfo(offset_l, amount, width, mode)
  let right = pulsator_lfo(offset_r, amount, width, mode)
  let step = freq / sample_rate.to_double()
  let dry = 1.0 - amount
  Ok(
    Array::makei(2, channel => {
      let lfo = if channel == 0 { left } else { right }
      samples[channel].map(sample => {
        let input = sample * level_in
        let gain = pulsator_lfo_value(lfo) * 0.5 + amount / 2.0
        let value = (input * gain + input * dry) * level_out
        lfo.phase = (lfo.phase + step).abs()
        if lfo.phase >= 1.0 {
          lfo.phase = lfo.phase % 1.0
        }
        value
      })
    }),
  )
}

///|
fn pulsator_lfo(
  offset : Double,
  amount : Double,
  width : Double,
  mode : AudioPulsatorMode,
) -> PulsatorLFO {
  { phase: 0.0, offset, amount, pwidth: width, mode }
}

///|
fn pulsator_lfo_value(lfo : PulsatorLFO) -> Double {
  let width = if lfo.pwidth < 0.01 {
    0.01
  } else if lfo.pwidth > 1.99 {
    1.99
  } else {
    lfo.pwidth
  }
  let mut phs = lfo.phase / width + lfo.offset
  if phs > 100.0 {
    phs = 100.0
  }
  if phs > 1.0 {
    phs = phs % 1.0
  }
  let value = match lfo.mode {
    Sine => @libavutil.av_sin(phs * 2.0 * @math.PI)
    Triangle =>
      if phs > 0.75 {
        (phs - 0.75) * 4.0 - 1.0
      } else if phs > 0.25 {
        -4.0 * phs + 2.0
      } else {
        phs * 4.0
      }
    Square => if phs < 0.5 { -1.0 } else { 1.0 }
    SawUp => phs * 2.0 - 1.0
    SawDown => 1.0 - phs * 2.0
  }
  value * lfo.amount
}

///|
test "apulsator pans a constant input with sine oscillators" {
  let input = [Array::make(6, 0.25), Array::make(6, 0.25)]
  let out = audio_apulsator(input, sample_rate=4, freq=1.0).unwrap()
  assert_eq(out[0][0], 0.125)
  assert_eq(out[0][1], 0.25)
  assert_eq(out[0][3], 0.0)
  assert_true((out[1][0] - 0.125).abs() < 0.000000000000001)
}

///|
test "apulsator modes other than sine" {
  let input = [Array::make(1, 0.5), Array::make(1, 0.5)]
  let square = audio_apulsator(input, sample_rate=8000, mode=Square).unwrap()
  assert_eq(square[0][0], 0.0)
  let saw = audio_apulsator(input, sample_rate=8000, mode=SawDown, offset_r=0.25, timing=Ms, freq=500.0).unwrap()
  assert_eq(saw[0][0], 0.5)
  assert_eq(saw[1][0], 0.375)
}

///|
test "apulsator with amount zero keeps the input" {
  let input = [Array::make(4, 0.1), Array::make(4, -0.2)]
  let out = audio_apulsator(input, sample_rate=8000, amount=0.0).unwrap()
  assert_eq(out[0][3], 0.1)
  assert_eq(out[1][3], -0.2)
}
