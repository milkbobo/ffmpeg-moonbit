// Adapted from FFmpeg n9.0.3 libavfilter/ebur128.c.
// Copyright (c) 2011 Jan Kokemüller. LGPL-2.1-or-later.
// Distributed WITHOUT ANY WARRANTY. See the libebur128 permission notice
// in audio_loudnorm.mbt.

///|
const LOUDNORM_BLOCK : Int32 = 19200

///|
const LOUDNORM_WINDOW : Int32 = 576000

///|
const LOUDNORM_GATE : Int32 = 76800

///|
priv struct LoudnormMeter {
  filters : Array[(LoudnessFilter, LoudnessFilter)]
  powers : Array[Double]
  histogram : Array[Int32]
  weight : Double
  mut cursor : Int32
  mut count : Int32
  mut momentary : Double
  mut shortterm : Double
}

///|
fn LoudnormMeter::new(channels : Int32, dual_mono : Bool) -> LoudnormMeter {
  {
    filters: Array::makei(channels, _ => {
      (loudness_filter(192000, true), loudness_filter(192000, false))
    }),
    powers: Array::make(LOUDNORM_WINDOW, 0.0),
    histogram: Array::make(1000, 0),
    weight: if dual_mono && channels == 1 {
      2.0
    } else {
      1.0
    },
    cursor: 0,
    count: 0,
    momentary: 0.0,
    shortterm: 0.0,
  }
}

///|
fn LoudnormMeter::add(
  self : LoudnormMeter,
  samples : Array[Array[Double]],
  start : Int32,
  end : Int32,
) -> Unit {
  let mut cursor = self.cursor
  let mut count = self.count
  let mut momentary = self.momentary
  let mut shortterm = self.shortterm
  for i in start..<end {
    let mut power = 0.0
    for ch, filter in self.filters {
      let (shelf, highpass) = filter
      let value = highpass.step(shelf.step(samples[ch][i]))
      power += value * value
    }
    power *= self.weight
    let outgoing = if cursor >= LOUDNORM_GATE {
      cursor - LOUDNORM_GATE
    } else {
      cursor + LOUDNORM_WINDOW - LOUDNORM_GATE
    }
    momentary += power - self.powers[outgoing]
    shortterm += power - self.powers[cursor]
    self.powers[cursor] = power
    cursor += 1
    if cursor == LOUDNORM_WINDOW {
      cursor = 0
    }
    count += 1
    if count >= LOUDNORM_GATE && count % LOUDNORM_BLOCK == 0 {
      let energy = momentary / LOUDNORM_GATE.to_double()
      if energy >= loudness_bounds[0] {
        self.histogram[loudness_bin(energy)] += 1
      }
    }
  }
  self.cursor = cursor
  self.count = count
  self.momentary = momentary
  self.shortterm = shortterm
}

///|
fn LoudnormMeter::shortterm_lufs(self : LoudnormMeter) -> Double {
  energy_lufs(self.shortterm.max(0.0) / LOUDNORM_WINDOW.to_double())
}

///|
fn LoudnormMeter::integrated_and_threshold(
  self : LoudnormMeter,
) -> (Double?, Double) {
  guard loudness_histogram_average(self.histogram, 0) is Some(average) else {
    return (None, -70.0)
  }
  let gate = average * 0.1
  (
    loudness_histogram_average(self.histogram, loudness_gate_bin(gate)).map(
      energy_lufs,
    ),
    energy_lufs(gate),
  )
}
