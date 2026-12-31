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
/// What the LFO frequency is expressed in: beats per minute, milliseconds or
/// hertz.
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
fn pulsator_in_range(value : Double, low : Double, high : Double) -> Bool {
  value >= low && value <= high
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
fn pulsator_lfo_advance(
  lfo : PulsatorLFO,
  frequency : Double,
  sample_rate : Int32,
) -> Unit {
  let mut phase = (lfo.phase + frequency / sample_rate.to_double()).abs()
  if phase >= 1.0 {
    phase = phase % 1.0
  }
  lfo.phase = phase
}

///|
/// A stateful apulsator: the LFO phases advance on every processed sample
/// and are kept across `process` calls, matching the filter context in
/// FFmpeg. `reset` returns both oscillators to the start of their cycle.
pub struct AudioPulsator {
  priv lfo_l : PulsatorLFO
  priv lfo_r : PulsatorLFO
  priv level_in : Double
  priv level_out : Double
  priv amount : Double
  priv sample_rate : Int32
  priv frequency : Double
}

///|
/// Configure the pulsator with the FFmpeg option ranges.
/// `timing` selects which frequency source is used: `Bpm` uses `bpm / 60`,
/// `Ms` uses `1000 / ms`, `Hz` uses `hz`. `freq` is an optional alias for
/// `hz` kept for existing callers; when supplied it takes precedence.
/// All arguments must be valid regardless of the selected timing, as FFmpeg
/// validates each option when it is set.
pub fn AudioPulsator::new(
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  mode~ : AudioPulsatorMode = Sine,
  amount~ : Double = 1.0,
  offset_l~ : Double = 0.0,
  offset_r~ : Double = 0.5,
  width~ : Double = 1.0,
  timing~ : AudioPulsatorTiming = Hz,
  freq? : Double,
  bpm~ : Double = 120.0,
  ms~ : Int = 500,
  hz~ : Double = 2.0,
  sample_rate~ : Int32,
) -> Result[AudioPulsator, String] {
  pulsator_create(
    level_in, level_out, mode, amount, offset_l, offset_r, width, timing,
    freq, bpm, ms, hz, sample_rate,
  )
}

///|
fn pulsator_create(
  level_in : Double,
  level_out : Double,
  mode : AudioPulsatorMode,
  amount : Double,
  offset_l : Double,
  offset_r : Double,
  width : Double,
  timing : AudioPulsatorTiming,
  freq : Double?,
  bpm : Double,
  ms : Int,
  hz : Double,
  sample_rate : Int32,
) -> Result[AudioPulsator, String] {
  guard sample_rate > 0 else {
    return Err("apulsator requires a positive sample rate")
  }
  guard pulsator_in_range(level_in, 0.015625, 64.0) &&
    pulsator_in_range(level_out, 0.015625, 64.0) &&
    pulsator_in_range(amount, 0.0, 1.0) &&
    pulsator_in_range(offset_l, 0.0, 1.0) &&
    pulsator_in_range(offset_r, 0.0, 1.0) &&
    pulsator_in_range(width, 0.0, 2.0) else {
    return Err(
      "apulsator requires level_in and level_out in 0.015625..64, amount and offsets in 0..1 and width in 0..2",
    )
  }
  guard pulsator_in_range(bpm, 30.0, 300.0) else {
    return Err("apulsator requires bpm in 30..300")
  }
  guard ms >= 10 && ms <= 2000 else {
    return Err("apulsator requires ms in 10..2000")
  }
  guard pulsator_in_range(hz, 0.01, 100.0) else {
    return Err("apulsator requires hz in 0.01..100")
  }
  let hertz = match freq {
    Some(value) =>
      if pulsator_in_range(value, 0.01, 100.0) {
        value
      } else {
        return Err("apulsator requires freq in 0.01..100")
      }
    None => hz
  }
  let frequency = match timing {
    Bpm => bpm / 60.0
    Ms => 1000.0 / ms.to_double()
    Hz => hertz
  }
  Ok({
    lfo_l: pulsator_lfo(offset_l, amount, width, mode),
    lfo_r: pulsator_lfo(offset_r, amount, width, mode),
    level_in,
    level_out,
    amount,
    sample_rate,
    frequency,
  })
}

///|
/// Reset both LFO phases to the beginning of their cycle.
pub fn AudioPulsator::reset(self : AudioPulsator) -> Unit {
  self.lfo_l.phase = 0.0
  self.lfo_r.phase = 0.0
}

///|
/// Process the next chunk of planar stereo PCM (`samples[0]` left,
/// `samples[1]` right). The LFO state is retained for the next chunk.
pub fn AudioPulsator::process(
  self : AudioPulsator,
  samples : Array[Array[Double]],
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 else {
    return Err("apulsator requires stereo PCM planes")
  }
  let input_l = samples[0]
  let input_r = samples[1]
  let length = input_l.length()
  guard length == input_r.length() else {
    return Err("apulsator requires equally sized stereo PCM planes")
  }
  let out_l = Array::make(length, 0.0)
  let out_r = Array::make(length, 0.0)
  let dry = 1.0 - self.amount
  for i in 0..<length {
    let in_l = input_l[i] * self.level_in
    let in_r = input_r[i] * self.level_in
    let gain_l = pulsator_lfo_value(self.lfo_l) * 0.5 + self.amount / 2.0
    let gain_r = pulsator_lfo_value(self.lfo_r) * 0.5 + self.amount / 2.0
    out_l[i] = (in_l * gain_l + in_l * dry) * self.level_out
    out_r[i] = (in_r * gain_r + in_r * dry) * self.level_out
    pulsator_lfo_advance(self.lfo_l, self.frequency, self.sample_rate)
    pulsator_lfo_advance(self.lfo_r, self.frequency, self.sample_rate)
  }
  Ok([out_l, out_r])
}

///|
/// Apply the filter to a stereo pair of planes: `in[0]` left, `in[1]`
/// right. Each sample is split between the channels by the oscillators'
/// `amount`, with `offset_l` and `offset_r` shifting their phases and
/// `width` setting the pulse width. This is a one-shot wrapper around
/// `AudioPulsator`; use that type to keep phase continuity across chunks.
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
  freq? : Double,
  bpm~ : Double = 120.0,
  ms~ : Int = 500,
  hz~ : Double = 2.0,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  let state = match
    AudioPulsator::new(
      level_in~,
      level_out~,
      mode~,
      amount~,
      offset_l~,
      offset_r~,
      width~,
      timing~,
      freq?,
      bpm~,
      ms~,
      hz~,
      sample_rate~,
    ) {
    Ok(state) => state
    Err(error) => return Err(error)
  }
  state.process(samples)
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
  let saw = audio_apulsator(
    input,
    sample_rate=8000,
    mode=SawDown,
    offset_r=0.25,
    timing=Ms,
    ms=500,
  ).unwrap()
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

///|
test "apulsator timing units select bpm, ms or hz without order dependence" {
  let input = [Array::make(40, 0.25), Array::make(40, -0.5)]
  let by_hz = audio_apulsator(input, sample_rate=8000, timing=Hz, hz=2.0).unwrap()
  let by_bpm = audio_apulsator(
    input,
    sample_rate=8000,
    timing=Bpm,
    bpm=120.0,
    hz=50.0,
    ms=10,
  ).unwrap()
  let by_ms = audio_apulsator(
    input,
    sample_rate=8000,
    timing=Ms,
    ms=500,
    bpm=300.0,
    hz=50.0,
  ).unwrap()
  for c in 0..<2 {
    for i in 0..<40 {
      assert_true((by_hz[c][i] - by_bpm[c][i]).abs() < 1.0e-12)
      assert_true((by_hz[c][i] - by_ms[c][i]).abs() < 1.0e-12)
    }
  }
  // Explicit ms changes the rate; bpm/hz must not override it.
  let fast = audio_apulsator(
    input,
    sample_rate=8000,
    timing=Ms,
    ms=100,
    bpm=120.0,
    hz=2.0,
  ).unwrap()
  let same_as_10hz = audio_apulsator(
    input,
    sample_rate=8000,
    timing=Hz,
    hz=10.0,
  ).unwrap()
  for c in 0..<2 {
    for i in 0..<40 {
      assert_true((fast[c][i] - same_as_10hz[c][i]).abs() < 1.0e-12)
    }
  }
}

///|
test "apulsator state keeps phase across chunks and reset restarts it" {
  let a = [Array::make(7, 0.3), Array::make(7, -0.4)]
  let b = [Array::make(9, 0.2), Array::make(9, 0.1)]
  let whole = [
    Array::makei(16, i => if i < 7 { a[0][i] } else { b[0][i - 7] }),
    Array::makei(16, i => if i < 7 { a[1][i] } else { b[1][i - 7] }),
  ]
  let expected = audio_apulsator(
    whole,
    sample_rate=48000,
    mode=Triangle,
    offset_l=0.125,
    offset_r=0.625,
    width=0.75,
  ).unwrap()
  let state = AudioPulsator::new(
    sample_rate=48000,
    mode=Triangle,
    offset_l=0.125,
    offset_r=0.625,
    width=0.75,
  ).unwrap()
  let first = state.process(a).unwrap()
  let second = state.process(b).unwrap()
  for c in 0..<2 {
    for i in 0..<7 {
      assert_true((first[c][i] - expected[c][i]).abs() < 1.0e-12)
    }
    for i in 0..<9 {
      assert_true((second[c][i] - expected[c][7 + i]).abs() < 1.0e-12)
    }
  }
  state.reset()
  let again = state.process(a).unwrap()
  for c in 0..<2 {
    for i in 0..<7 {
      assert_true((again[c][i] - first[c][i]).abs() < 1.0e-12)
    }
  }
}

///|
test "apulsator validates option ranges, stereo layout and plane sizes" {
  let stereo = [Array::make(4, 0.1), Array::make(4, 0.1)]
  let fails = fn(f : () -> Result[Array[Array[Double]], String]) -> Bool {
    match f() {
      Ok(_) => false
      Err(_) => true
    }
  }
  assert_true(pulsator_test_fails(fn() { audio_apulsator([Array::make(4, 0.1)], sample_rate=8000) }))
  assert_true(fails(fn() { audio_apulsator([Array::make(4, 0.1), Array::make(3, 0.1)], sample_rate=8000) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=0) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, level_in=0.01) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, level_out=65.0) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, amount=1.1) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, offset_l=-0.1) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, offset_r=1.1) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, width=2.1) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, timing=Bpm, bpm=29.0) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, timing=Bpm, bpm=301.0) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, timing=Ms, ms=9) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, timing=Ms, ms=2001) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, timing=Hz, hz=0.009) }))
  assert_true(fails(fn() { audio_apulsator(stereo, sample_rate=8000, timing=Hz, hz=101.0) }))
  let ok = audio_apulsator(
    stereo,
    sample_rate=8000,
    level_in=0.015625,
    level_out=64.0,
    amount=1.0,
    offset_l=1.0,
    offset_r=0.0,
    width=2.0,
    bpm=30.0,
    ms=10,
    hz=100.0,
  )
  assert_true(ok is Ok(_))
  let empty = audio_apulsator([[], []], sample_rate=8000).unwrap()
  assert_eq(empty[0].length(), 0)
  assert_eq(empty[1].length(), 0)
}

///|
fn pulsator_test_fails(
  f : () -> Result[Array[Array[Double]], String],
) -> Bool {
  match f() {
    Ok(_) => false
    Err(_) => true
  }
}
