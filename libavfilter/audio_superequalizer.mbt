// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_superequalizer.c.
// Copyright (c) 2002 Naoki Shibata
// Copyright (c) 2017 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: 18-band FIR
// equalizer built from the windowed sinc bank and applied by block
// overlap-add over the float RDFT.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
const SUPER_EQ_BANDS = 17

///|
const SUPER_EQ_M = 15

///|
const SUPER_EQ_WINLEN = 8191

///|
const SUPER_EQ_TABSIZE = 16384

///|
let supereq_band_hz : ReadOnlyArray[Float] = [
  Float::from_double(65.406392),
  Float::from_double(92.498606),
  Float::from_double(130.81278),
  Float::from_double(184.99721),
  Float::from_double(261.62557),
  Float::from_double(369.99442),
  Float::from_double(523.25113),
  Float::from_double(739.9884),
  Float::from_double(1046.5023),
  Float::from_double(1479.9768),
  Float::from_double(2093.0045),
  Float::from_double(2959.9536),
  Float::from_double(4186.0091),
  Float::from_double(5919.9072),
  Float::from_double(8372.0181),
  Float::from_double(11839.814),
  Float::from_double(16744.036),
]

///|
priv struct SuperEqParam {
  upper : Float
  gain : Float
}

///|
fn supereq_izero(fact : Array[Float], x : Float) -> Float {
  let one = Float::from_double(1.0)
  let half = x / Float::from_int(2)
  let mut ret = one
  for m in 1..=SUPER_EQ_M {
    let p = @libavutil.av_pow(half.to_double(), Float::from_int(m).to_double())
    let t = Float::from_double(p / fact[m].to_double())
    ret = ret + t * t
  }
  ret
}

///|
fn supereq_alpha(a : Float) -> Float {
  if a <= Float::from_int(21) {
    Float::from_double(0.0)
  } else if a <= Float::from_int(50) {
    let d = a - Float::from_int(21)
    let p = @libavutil.av_pow(
      d.to_double(),
      Float::from_double(0.4).to_double(),
    )
    let c1 = Float::from_double(0.5842)
    let c2 = Float::from_double(0.07886)
    Float::from_double(c1.to_double() * p + (c2 * d).to_double())
  } else {
    Float::from_double(0.1102) * (a - Float::from_double(8.7))
  }
}

///|
fn supereq_win(
  fact : Array[Float],
  iza : Float,
  aa_alpha : Float,
  n : Float,
) -> Float {
  let one = Float::from_double(1.0)
  let nn = n * n
  let denom = Float::from_int((SUPER_EQ_WINLEN - 1) * (SUPER_EQ_WINLEN - 1))
  let ratio = Float::from_int(4) * nn / denom
  let inside = one - ratio
  let sq = Float::from_double(inside.to_double().sqrt())
  supereq_izero(fact, aa_alpha * sq) / iza
}

///|
fn supereq_hn_lpf(n : Int, f : Float, fs : Float) -> Float {
  let t = Float::from_int(1) / fs
  let omega = Float::from_double(
    2.0 * 3.14159265358979323846 * f.to_double(),
  )
  let arg = Float::from_int(n) * omega * t
  let two = Float::from_int(2)
  if arg == Float::from_double(0.0) {
    two * f * t
  } else {
    two * f * t * @libavutil.av_sinf(arg) / arg
  }
}

///|
fn supereq_hn_imp(n : Int) -> Float {
  if n == 0 {
    Float::from_double(1.0)
  } else {
    Float::from_double(0.0)
  }
}

///|
fn supereq_hn(n : Int, params : Array[SuperEqParam], fs : Float) -> Float {
  let mut lhn = supereq_hn_lpf(n, params[0].upper, fs)
  let mut ret = params[0].gain * lhn
  let mut i = 1
  let half_fs = fs / Float::from_int(2)
  while i < SUPER_EQ_BANDS + 1 && params[i].upper < half_fs {
    let lhn2 = supereq_hn_lpf(n, params[i].upper, fs)
    ret = ret + params[i].gain * (lhn2 - lhn)
    lhn = lhn2
    i += 1
  }
  ret = ret + params[i].gain * (supereq_hn_imp(n) - lhn)
  ret
}

///|
/// Apply the 18-band FIR equalizer (`superequalizer`). `gains` are the
/// band gains (`1b`..`18b`, each 0 to 20); missing entries use 1. The
/// result has the same length as the input.
pub fn audio_superequalizer(
  samples : Array[Array[Double]],
  gains~ : ArrayView[Float],
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("superequalizer requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("superequalizer requires a positive sample rate")
  }
  guard gains.length() <= SUPER_EQ_BANDS + 1 else {
    return Err("superequalizer accepts at most 18 band gains")
  }
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let band_gains = Array::make(SUPER_EQ_BANDS + 1, one)
  for i in 0..<(SUPER_EQ_BANDS + 1) {
    if gains.get(i) is Some(value) {
      guard value >= zero && value <= Float::from_int(20) else {
        return Err("superequalizer band gain must be between 0 and 20")
      }
      band_gains[i] = value
    }
  }
  let fs = Float::from_int(sample_rate)
  // `process_param`: gains fill each band between its neighbouring
  // cutoffs; the last band runs from the highest cutoff to fs.
  let params : Array[SuperEqParam] = Array::makei(SUPER_EQ_BANDS + 1, i => {
    let upper = if i == SUPER_EQ_BANDS { fs } else { supereq_band_hz[i] }
    ({ upper, gain: band_gains[i] } : SuperEqParam)
  })
  let fact = Array::make(SUPER_EQ_M + 1, one)
  for i in 0..=SUPER_EQ_M {
    fact[i] = one
    for j in 1..=i {
      fact[i] = fact[i] * Float::from_int(j)
    }
  }
  let aa_alpha = supereq_alpha(Float::from_double(96.0))
  let iza = supereq_izero(fact, aa_alpha)
  // `make_fir`: windowed sinc impulse response, zero-padded and transformed
  // by the same unscaled RDFT the frames use.
  let irest = Array::make(SUPER_EQ_TABSIZE, zero)
  for i in 0..<SUPER_EQ_WINLEN {
    let n = i - SUPER_EQ_WINLEN / 2
    let tap = supereq_hn(n, params, fs) *
      supereq_win(fact, iza, aa_alpha, Float::from_int(n))
    irest[i] = tap
  }
  let rdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=false,
    len=SUPER_EQ_TABSIZE,
    scale=Float::from_double(1.0),
  ).unwrap()
  let irdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=true,
    len=SUPER_EQ_TABSIZE,
    scale=Float::from_double(1.0),
  ).unwrap()
  let ires = Array::make(SUPER_EQ_TABSIZE + 2, zero)
  rdft.run(ires, irest)
  let fsamples = Array::make(SUPER_EQ_TABSIZE, zero)
  let fsamples_out = Array::make(SUPER_EQ_TABSIZE + 2, zero)
  let nb_channels = samples.length()
  let delays = Array::makei(nb_channels, _ => {
    Array::make(SUPER_EQ_TABSIZE, zero)
  })
  let outputs = Array::makei(nb_channels, _ => {
    let plane : Array[Double] = []
    plane
  })
  let scale = Float::from_int(SUPER_EQ_TABSIZE)
  let mut start = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < SUPER_EQ_WINLEN {
      remaining
    } else {
      SUPER_EQ_WINLEN
    }
    for ch in 0..<nb_channels {
      for i in 0..<SUPER_EQ_TABSIZE {
        fsamples[i] = zero
      }
      for i in 0..<nb_samples {
        fsamples[i] = Float::from_double(samples[ch][start + i])
      }
      rdft.run(fsamples_out, fsamples)
      for i in 0..=(SUPER_EQ_TABSIZE / 2) {
        let re = ires[2 * i] * fsamples_out[2 * i] -
          ires[2 * i + 1] * fsamples_out[2 * i + 1]
        let im = ires[2 * i + 1] * fsamples_out[2 * i] +
          ires[2 * i] * fsamples_out[2 * i + 1]
        fsamples_out[2 * i] = re
        fsamples_out[2 * i + 1] = im
      }
      irdft.run(fsamples, fsamples_out)
      let delay = delays[ch]
      for i in 0..<SUPER_EQ_WINLEN {
        delay[i] = delay[i] + fsamples[i] / scale
      }
      for i in SUPER_EQ_WINLEN..<SUPER_EQ_TABSIZE {
        delay[i] = fsamples[i] / scale
      }
      for i in 0..<nb_samples {
        outputs[ch].push(delay[i].to_double())
      }
      for i in 0..<SUPER_EQ_WINLEN {
        delay[i] = delay[i + SUPER_EQ_WINLEN]
      }
    }
    start += nb_samples
  }
  Ok(outputs)
}
