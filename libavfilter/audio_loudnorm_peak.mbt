// True peak limiter adapted from FFmpeg n9.0.3 libavfilter/af_loudnorm.c.
// Copyright (c) 2016 Kyle Swanson. LGPL-2.1-or-later.
// Distributed WITHOUT ANY WARRANTY.

///|
const LOUDNORM_LOOKAHEAD : Int32 = 1920

///|
const LOUDNORM_PEAK_BUFFER : Int32 = 40320

///|
priv enum LoudnormLimiterState {
  Idle
  Attack
  Sustain
  Release
}

///|
priv struct LoudnormLimiter {
  buffer : Array[Array[Double]]
  previous : Array[Double]
  ceiling : Double
  mut cursor : Int32
  mut state : LoudnormLimiterState
  mut envelope_pos : Int32
  mut envelope_count : Int32
  mut attack_length : Int32
  mut gain_start : Double
  mut gain_end : Double
}

///|
fn LoudnormLimiter::new(channels : Int32, ceiling : Double) -> LoudnormLimiter {
  {
    buffer: Array::makei(channels, _ => Array::make(LOUDNORM_PEAK_BUFFER, 0.0)),
    previous: Array::make(channels, 0.0),
    ceiling,
    cursor: 0,
    state: Idle,
    envelope_pos: 0,
    envelope_count: 0,
    attack_length: LOUDNORM_LOOKAHEAD,
    gain_start: 1.0,
    gain_end: 1.0,
  }
}

///|
fn LoudnormLimiter::write(
  self : LoudnormLimiter,
  samples : Array[Array[Double]],
  start : Int32,
  count : Int32,
  gain : Double,
  next : Double,
  offset_gain : Double,
) -> Unit {
  let length = samples[0].length()
  for i in 0..<count {
    let index = (self.cursor + i) % LOUDNORM_PEAK_BUFFER
    let factor = gain + i.to_double() / count.to_double() * (next - gain)
    for ch, row in self.buffer {
      row[index] = if start + i < length {
        samples[ch][start + i] * factor * offset_gain
      } else {
        0.0
      }
    }
  }
}

///|
fn LoudnormLimiter::detect(
  self : LoudnormLimiter,
  offset : Int32,
  count : Int32,
  first : Bool,
) -> (Int32, Int32, Double)? {
  let start = (self.cursor + offset + LOUDNORM_LOOKAHEAD) % LOUDNORM_PEAK_BUFFER
  if first {
    let prev = (start + LOUDNORM_PEAK_BUFFER - 1) % LOUDNORM_PEAK_BUFFER
    for ch, row in self.buffer {
      self.previous[ch] = row[prev].abs()
    }
  }
  for i in 0..<count {
    let index = (start + i) % LOUDNORM_PEAK_BUFFER
    for ch, row in self.buffer {
      let value = row[index].abs()
      if i > 0 &&
        value > self.ceiling &&
        self.previous[ch] <= value &&
        row[(index + 1) % LOUDNORM_PEAK_BUFFER].abs() <= value {
        let mut detected = true
        for next in 2..<12 {
          if row[(index + next) % LOUDNORM_PEAK_BUFFER].abs() > value {
            detected = false
            break
          }
        }
        if !detected {
          continue
        }
        let mut peak = value
        for ch, row in self.buffer {
          let at_peak = row[index].abs()
          self.previous[ch] = at_peak
          peak = peak.max(at_peak)
        }
        return Some((i, index, peak))
      }
      self.previous[ch] = value
    }
  }
  None
}

///|
fn LoudnormLimiter::apply_envelope(
  self : LoudnormLimiter,
  gain : Double,
) -> Unit {
  let index = self.envelope_pos
  for row in self.buffer {
    row[index] *= gain
  }
  self.envelope_pos = (index + 1) % LOUDNORM_PEAK_BUFFER
}

///|
fn LoudnormLimiter::render(
  self : LoudnormLimiter,
  output : Array[Array[Double]],
  start : Int32,
  count : Int32,
  first : Bool,
) -> Unit {
  if first {
    let mut peak = 0.0
    for row in self.buffer {
      for i in 0..<LOUDNORM_LOOKAHEAD {
        peak = peak.max(row[i].abs())
      }
    }
    if peak > self.ceiling {
      self.gain_end = self.ceiling / peak
      self.state = Sustain
      for row in self.buffer {
        for i in 0..<LOUDNORM_LOOKAHEAD {
          row[i] *= self.gain_end
        }
      }
    }
  }
  let mut pos = 0
  while pos < count {
    match self.state {
      Idle =>
        match self.detect(pos, count - pos, first) {
          None => pos = count
          Some((delta, index, peak)) => {
            self.envelope_count = 0
            pos += delta - self.attack_length
            self.gain_start = 1.0
            self.gain_end = self.ceiling / peak
            self.state = Attack
            self.envelope_pos = (
                index + LOUDNORM_PEAK_BUFFER - self.attack_length
              ) %
              LOUDNORM_PEAK_BUFFER
          }
        }
      Attack | Release => {
        let attacking = self.state is Attack
        let length = if attacking { self.attack_length } else { LOUDNORM_BLOCK }
        while self.envelope_count < length && pos < count {
          let fraction = self.envelope_count.to_double() /
            (length - 1).to_double()
          let gain = if attacking {
            self.gain_start - fraction * (self.gain_start - self.gain_end)
          } else {
            self.gain_start + fraction * (self.gain_end - self.gain_start)
          }
          self.apply_envelope(gain)
          self.envelope_count += 1
          pos += 1
        }
        if pos < count {
          self.envelope_count = 0
          if attacking {
            self.attack_length = LOUDNORM_LOOKAHEAD
            self.state = Sustain
          } else {
            self.state = Idle
          }
        }
      }
      Sustain =>
        match self.detect(pos, count, first) {
          None => {
            self.state = Release
            self.gain_start = self.gain_end
            self.gain_end = 1.0
            self.envelope_count = 0
          }
          Some((delta, _, peak)) => {
            let gain = self.ceiling / peak
            if gain < self.gain_end {
              self.attack_length = delta.max(2)
              self.gain_start = self.gain_end
              self.gain_end = gain
              self.envelope_count = 0
              self.state = Attack
            } else {
              for _ in 0..<delta.min(count - pos) {
                self.apply_envelope(self.gain_end)
                pos += 1
              }
            }
          }
        }
    }
  }
  for ch, row in self.buffer {
    for i in 0..<count {
      let value = row[(self.cursor + i) % LOUDNORM_PEAK_BUFFER]
      output[ch][start + i] = value.clamp(min=-self.ceiling, max=self.ceiling)
    }
  }
}
