// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_speechnorm.c.
// Copyright (c) 2020 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-11: analyze a complete
// planar PCM buffer, then filter it in the single precision of the upstream
// float path, or in double precision on request.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.


///|
fn fmin(a : Double, b : Double) -> Double {
  if a < b { a } else { b }
}

///|
/// One run of samples with the same sign, or at most `max_period` samples.
priv struct SpeechPeriod {
  size : Int
  max_peak : Double
  rms_sum : Double
}

priv struct SpeechChannel {
  periods : Array[SpeechPeriod]
  mut index : Int
  mut remaining : Int
  mut gain_state : Double
}

priv struct SpeechNormalizer {
  rms_value : Double
  peak_value : Double
  max_expansion : Double
  max_compression : Double
  threshold_value : Double
  raise_amount : Double
  fall_amount : Double
  invert : Bool
}

///|
fn SpeechNormalizer::next_gain(
  self : SpeechNormalizer,
  max_peak : Double,
  state : Double,
  rms_sum : Double,
  size : Int,
) -> Double {
  let compression = 1.0 / self.max_compression
  let type_ = if self.invert {
    max_peak <= self.threshold_value
  } else {
    max_peak >= self.threshold_value
  }
  let mut expansion = fmin(self.max_expansion, self.peak_value / max_peak)
  if self.rms_value > 2.220446049250313e-16 {
    expansion = fmin(
      expansion,
      self.rms_value / (rms_sum / size.to_double()).sqrt(),
    )
  }
  if type_ {
    fmin(expansion, state + self.raise_amount)
  } else {
    fmin(
      expansion,
      if compression > state - self.fall_amount {
        compression
      } else {
        state - self.fall_amount
      },
    )
  }
}

///|
fn SpeechNormalizer::next_period(self : SpeechNormalizer, cc : SpeechChannel) -> Unit {
  if cc.remaining == 0 {
    guard cc.index < cc.periods.length() else { return }
    let item = cc.periods[cc.index]
    cc.remaining = item.size
    cc.index += 1
    cc.gain_state = self.next_gain(item.max_peak, cc.gain_state, item.rms_sum, item.size)
  }
}

///|
fn SpeechNormalizer::min_gain(
  self : SpeechNormalizer,
  cc : SpeechChannel,
  max_size : Int,
) -> Double {
  let mut gain = fmin(self.max_expansion, cc.gain_state)
  let mut state = cc.gain_state
  let mut size = cc.remaining
  let mut idx = cc.index
  while size <= max_size {
    guard idx < cc.periods.length() else { break }
    let item = cc.periods[idx]
    state = self.next_gain(item.max_peak, state, item.rms_sum, item.size)
    gain = fmin(gain, state)
    size += item.size
    idx += 1
  }
  gain
}

///|
/// `speechnorm`: raise quiet parts and tame loud ones.
///
/// ```
/// let out = @avfilter.audio_speechnorm(
///   [[0.25, -0.25, 0.5, 0.5], [0.25, -0.25, 0.5, 0.5]],
///   sample_rate=8000,
/// )
/// assert_eq(out.length(), 2)
/// ```
pub fn audio_speechnorm(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  peak~ : Double = 0.95,
  expansion~ : Double = 2.0,
  compression~ : Double = 2.0,
  threshold~ : Double = 0.0,
  raise_amount~ : Double = 0.001,
  fall~ : Double = 0.001,
  invert~ : Bool = false,
  link~ : Bool = false,
  rms~ : Double = 0.0,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) &&
    length > 0 &&
    sample_rate > 0 &&
    peak >= 0.0 &&
    peak <= 1.0 &&
    expansion >= 1.0 &&
    expansion <= 50.0 &&
    compression >= 1.0 &&
    compression <= 50.0 &&
    threshold >= 0.0 &&
    threshold <= 1.0 &&
    raise_amount >= 0.0 &&
    raise_amount <= 1.0 &&
    fall >= 0.0 &&
    fall <= 1.0 &&
    rms >= 0.0 &&
    rms <= 1.0 else {
    return Err("SpeechNorm option out of range")
  }
  let normalizer : SpeechNormalizer = {
    rms_value: rms,
    peak_value: peak,
    max_expansion: expansion,
    max_compression: compression,
    threshold_value: threshold,
    raise_amount,
    fall_amount: fall,
    invert,
  }
  let max_period = sample_rate / 10
  let channels = []
  for plane in samples {
    // The open item is kept in the fields, as upstream keeps it at pi_end.
    let periods : Array[SpeechPeriod] = []
    let mut state = plane[0] >= 0.0
    let mut max_peak = 0.0
    let mut rms_sum = 0.0
    let mut size = 0
    for value in plane {
      // The float path keeps the peak and the sum in float, and narrows the
      // DBL_MIN of a sign change to zero.
      let sample = if double_precision {
        value
      } else {
        Float::from_double(value).to_double()
      }
      let sample_state = sample >= 0.0
      if state != sample_state || size > max_period {
        if max_peak >= 1.0 / 32768.0 || size > max_period {
          periods.push({ size, max_peak, rms_sum })
          if sample_state != state {
            max_peak = if double_precision {
              2.2250738585072014e-308
            } else {
              0.0
            }
            rms_sum = 0.0
          }
          size = 0
        }
        state = sample_state
      }
      let magnitude = if state { sample } else { -sample }
      if magnitude > max_peak {
        max_peak = if double_precision {
          magnitude
        } else {
          Float::from_double(magnitude).to_double()
        }
      }
      if double_precision {
        rms_sum += sample * sample
      } else {
        rms_sum = (Float::from_double(rms_sum) +
          Float::from_double(sample * sample)).to_double()
      }
      size += 1
    }
    periods.push({ size, max_peak, rms_sum })
    channels.push({
      periods,
      index: 0,
      remaining: 0,
      gain_state: normalizer.max_expansion,
    })
  }
  let output = []
  for _ in samples {
    output.push([])
  }
  if link {
    let mut prev_gain = 1.0
    let mut n = 0
    while n < length {
      let mut min_size = length - n
      for cc in channels {
        normalizer.next_period(cc)
        if cc.remaining < min_size { min_size = cc.remaining }
      }
      let mut gain = normalizer.max_expansion
      for cc in channels {
        gain = fmin(gain, normalizer.min_gain(cc, min_size))
      }
      for ch in 0..<channels.length() {
        channels[ch].remaining -= min_size
        let src = samples[ch]
        let dst = output[ch]
        for i in n..<(n + min_size) {
          if double_precision {
            let mix = (i - n).to_double() / min_size.to_double()
            dst.push(src[i] * (prev_gain + (gain - prev_gain) * mix))
          } else {
            let from = Float::from_double(prev_gain)
            let to = Float::from_double(gain)
            let mix = Float::from_double((i - n).to_double()) /
              Float::from_double(min_size.to_double())
            let g = from + (to - from) * mix
            dst.push((Float::from_double(src[i]) * g).to_double())
          }
        }
      }
      prev_gain = gain
      n += min_size
    }
  } else {
    for ch in 0..<channels.length() {
      let cc = channels[ch]
      let src = samples[ch]
      let dst = output[ch]
      let mut n = 0
      while n < length {
        normalizer.next_period(cc)
        guard cc.remaining > 0 else { break }
        let size = if length - n < cc.remaining { length - n } else { cc.remaining }
        cc.remaining -= size
        if double_precision {
          let gain = cc.gain_state
          for i in n..<(n + size) {
            dst.push(src[i] * gain)
          }
        } else {
          let gain = Float::from_double(cc.gain_state)
          for i in n..<(n + size) {
            dst.push((Float::from_double(src[i]) * gain).to_double())
          }
        }
        n += size
      }
      for i in dst.length()..<length {
        dst.push(src[i])
      }
    }
  }
  Ok(output)
}
