// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_drmeter.c.
// Copyright (c) 2018 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-13.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct DrMeterChannel {
  mut nb_samples : Int
  mut blknum : Int64
  mut peak : Float
  mut sum : Float
  peaks : Array[Int64]
  rms : Array[Int64]
}

///|
/// `lrintf` of a small float, as the clip that follows allows.
fn drmeter_lrint(value : Float) -> Int64 {
  biquad_lrint(value.to_double())
}

///|
fn drmeter_finish_block(p : DrMeterChannel) -> Unit {
  let f = Float::from_double
  let bins = f(32768.0)
  let rms = (f(2.0) * p.sum / f(p.nb_samples.to_double())).sqrt()
  let clip = (v : Int64) => if v < 0L { 0L } else if v > 32768L { 32768L } else { v }
  p.rms[clip(drmeter_lrint(rms * bins)).to_int()] += 1L
  p.peaks[clip(drmeter_lrint(p.peak * bins)).to_int()] += 1L
  p.peak = f(0.0)
  p.sum = f(0.0)
  p.nb_samples = 0
  p.blknum += 1L
}

///|
/// The dynamic range of each channel of `samples`, normalized planes of
/// float PCM, over blocks of `tc_samples` samples, and their mean.
/// `None` when a channel ends without a partial block: upstream reports
/// no data then and prints nothing. Fewer than three blocks leave
/// `last` at zero and the range NaN.
pub fn audio_drmeter(
  samples : Array[Array[Double]],
  tc_samples : Int,
) -> (Array[Float], Float)? {
  let f = Float::from_double
  let stats = Array::makei(samples.length(), fn(_) {
    DrMeterChannel::{
      nb_samples: 0,
      blknum: 0L,
      peak: f(0.0),
      sum: f(0.0),
      peaks: Array::make(32769, 0L),
      rms: Array::make(32769, 0L),
    }
  })
  for ch in 0..<samples.length() {
    let p = stats[ch]
    for value in samples[ch] {
      let sample = f(value)
      let magnitude = if sample < f(0.0) { -sample } else { sample }
      if magnitude > p.peak {
        p.peak = magnitude
      }
      p.sum += sample * sample
      p.nb_samples += 1
      if p.nb_samples >= tc_samples {
        drmeter_finish_block(p)
      }
    }
  }
  if stats.any(p => p.nb_samples == 0) {
    return None
  }
  let bins = f(32768.0)
  let mut dr = f(0.0)
  let result = Array::make(samples.length(), f(0.0))
  for ch in 0..<samples.length() {
    let p = stats[ch]
    // Upstream takes `last` before the closing partial block counts.
    let last = drmeter_lrint(f(0.2) * f(p.blknum.to_double()))
    drmeter_finish_block(p)
    let mut peak_bin = 32768
    let mut first = false
    let mut i = 32768
    while i >= 0 {
      if p.peaks[i] != 0L {
        if first || p.peaks[i] > 1L {
          peak_bin = i
          break
        }
        first = true
      }
      i -= 1
    }
    let secondpeak = f(peak_bin.to_double()) / bins
    let mut rmssum = f(0.0)
    let mut j = 0L
    let mut i = 32768
    while i >= 0 && j < last {
      if p.rms[i] != 0L {
        let share = f(i.to_double()) / bins
        rmssum += share * share * f(p.rms[i].to_double())
        j += p.rms[i]
      }
      i -= 1
    }
    let chdr = f(20.0) *
      f(@libavutil.av_log10((secondpeak / (rmssum / f(last.to_double())).sqrt()).to_double()))
    dr += chdr
    result[ch] = chdr
  }
  Some((result, dr / f(stats.length().to_double())))
}


///|
test "drmeter counts blocks and reports the range" {
  // A loud stretch and a quiet stretch alternate within each block.
  let signal = [Array::makei(3500, n => if n % 500 < 250 { 0.5 } else { 0.05 })]
  // Two whole blocks plus a partial one: last rounds to zero.
  let (range, overall) = audio_drmeter(signal, 1200).unwrap()
  assert_true(range[0] != range[0])
  assert_true(overall != overall)
  // Five whole blocks plus a partial one.
  let (range, overall) = audio_drmeter(signal, 600).unwrap()
  assert_eq(range.length(), 1)
  // Peak 0.5 against the loudest block's rms: about -3.7 dB.
  assert_true(range[0] > -4.0 && range[0] < -3.0)
  assert_true(overall == range[0])

  // A whole number of blocks leaves nothing to measure.
  assert_true(audio_drmeter(signal, 500) is None)
}
