// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_acrusher.c.
// Copyright (c) Markus Schmidt and Christian Holschuh
// MoonBit port by the project contributors, 2026-12-12: reduce the bit
// resolution of a complete planar PCM buffer in double precision, the only
// precision the upstream filter negotiates. The sample reduction counters
// and the LFO phase carry across frames, as upstream's do.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The rounding modes `acrusher` maps sample values to.
pub(all) enum AudioCrusherMode {
  Linear
  Logarithmic
}

///|
/// The per-channel sample reduction state, holding the last kept sample.
priv struct AudioCrusherReduction {
  mut target : Double
  mut real : Double
  mut count : Double
  mut last : Double
}

///|
/// C `roundf`: the value passes through a float first, then rounds ties
/// away from zero. MoonBit's own rounding rounds ties up, so it is written
/// out here.
fn acrusher_roundf(y : Double) -> Double {
  let f = Float::from_double(y)
  let rounded = if f >= 0.0 {
    let lower = f.floor()
    if f - lower >= Float::from_double(0.5) {
      lower + Float::from_double(1.0)
    } else {
      lower
    }
  } else {
    let upper = f.ceil()
    if upper - f >= Float::from_double(0.5) {
      upper - Float::from_double(1.0)
    } else {
      upper
    }
  }
  rounded.to_double()
}

///|
/// C `round` on doubles: ties away from zero.
fn acrusher_round(value : Double) -> Double {
  if value >= 0.0 {
    let lower = value.floor()
    if value - lower >= 0.5 {
      lower + 1.0
    } else {
      lower
    }
  } else {
    let upper = value.ceil()
    if upper - value >= 0.5 {
      upper - 1.0
    } else {
      upper
    }
  }
}

///|
/// The anti-aliasing skirt between two rounding steps.
fn acrusher_factor(y : Double, k : Double, aa1 : Double, aa : Double) -> Double {
  0.5 * (@libavutil.av_sin(@math.PI * ((y - k).abs() - aa1) / aa - @math.PI / 2.0) + 1.0)
}

///|
/// Reduce audio bit resolution. The sample reduction keeps one sample out
/// of every `reduction`, optionally steered by an LFO; the quantized value
/// blends between rounding steps when anti-aliasing is on.
pub fn audio_acrusher(
  samples : Array[Array[Double]],
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  bits~ : Double = 8.0,
  mix~ : Double = 0.5,
  mode~ : AudioCrusherMode = Linear,
  dc~ : Double = 1.0,
  aa~ : Double = 0.5,
  reduction~ : Double = 1.0,
  lfo~ : Bool = false,
  lforange~ : Double = 20.0,
  lforate~ : Double = 0.3,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("acrusher requires equally sized PCM planes")
  }
  let idc = 1.0 / dc
  let coeff = @libavutil.av_pow(2.0, bits) - 1.0
  let sqr = (coeff / 2.0).sqrt()
  let aa1 = (1.0 - aa) / 2.0
  let rad = lforange / 2.0
  let smin = (reduction - rad).max(1.0)
  let sunder = reduction - rad - smin
  let smax = (reduction + rad).min(250.0)
  let sover = reduction + rad - smax
  let smax = smax - sunder
  let smin = smin - sover
  let sdiff = smax - smin
  let channels = samples.length()
  let state : Array[AudioCrusherReduction] = Array::makei(channels, _ => {
    { target: 0.0, real: 0.0, count: 0.0, last: 0.0 }
  })
  // The LFO starts at phase zero with a unit pulse width and half depth.
  let mut phase = 0.0
  let step = lforate * (1.0 / sample_rate.to_double())
  let length = samples[0].length()
  let result = Array::makei(channels, _ => Array::make(length, 0.0))
  for n in 0..<length {
    // The LFO steers the group size once per sample, before the channels.
    // The upstream stores the steered value in the same field as the
    // option, so the sample-reduction bookkeeping below reads it too.
    let mut current = reduction
    let round = if lfo {
      // lfo_get: the pulse-width division collapses to phase / 1, and the
      // phase wraps once it passes one.
      let mut phs = phase / 1.0 + 0.0
      phs = phs.min(100.0)
      if phs > 1.0 {
        phs = phs % 1.0
      }
      let value = @libavutil.av_sin((phs * 360.0) * @math.PI / 180.0) * 0.5
      current = smin + sdiff * (value + 0.5)
      acrusher_round(current).to_int()
    } else {
      acrusher_round(reduction).to_int()
    }
    for channel in 0..<channels {
      let plane = samples[channel]
      let sr = state[channel]
      let input = plane[n] * level_in
      // Sample reduction: advance the group counter and hold the last kept
      // sample until the next group completes.
      sr.count += 1.0
      if sr.count >= round.to_double() {
        sr.target += current
        sr.real += round.to_double()
        if sr.target + current >= sr.real + 1.0 {
          sr.last = input
          sr.target = 0.0
          sr.real = 0.0
        }
        sr.count = 0.0
      }
      let sample = mix * sr.last + plane[n] * (1.0 - mix) * level_in
      // Bit reduction: shift into the DC, quantize, blend with the mix and
      // shift back out.
      let value = if sample > 0.0 { sample * dc } else { sample * idc }
      let k = match mode {
        Linear => {
          let y = value * coeff
          let mut k = acrusher_roundf(y)
          if k - aa1 <= y && y <= k + aa1 {
            k = k / coeff
          } else if y > k + aa1 {
            k = k / coeff + ((k + 1.0) / coeff - k / coeff) * acrusher_factor(y, k, aa1, aa)
          } else {
            k = k / coeff - (k / coeff - (k - 1.0) / coeff) * acrusher_factor(y, k, aa1, aa)
          }
          k
        }
        Logarithmic => {
          let y = sqr * @libavutil.av_log(value.abs()) + sqr * sqr
          let mut k = acrusher_roundf(y)
          if value == 0.0 {
            k = 0.0
          } else if k - aa1 <= y && y <= k + aa1 {
            k = value / value.abs() * @libavutil.av_exp(k / sqr - sqr)
          } else if y > k + aa1 {
            let x = @libavutil.av_exp(k / sqr - sqr)
            k = (if value > 0.0 { 1.0 } else { -1.0 }) *
              (x + (@libavutil.av_exp((k + 1.0) / sqr - sqr) - x) * acrusher_factor(y, k, aa1, aa))
          } else {
            let x = @libavutil.av_exp(k / sqr - sqr)
            k = value / value.abs() *
              (x - (x - @libavutil.av_exp((k - 1.0) / sqr - sqr)) * acrusher_factor(y, k, aa1, aa))
          }
          k
        }
      }
      let k = k + (value - k) * mix
      let k = if k > 0.0 { k * idc } else { k * dc }
      result[channel][n] = k * level_out
    }
    if lfo {
      phase = (phase + step).abs()
      if phase >= 1.0 {
        phase = phase % 1.0
      }
    }
  }
  Ok(result)
}
