// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adecorrelate.c.
// Copyright (c) 2013-2020 Michael Barbour <barbour.michael.0@gmail.com>
// Copyright (c) 2021 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: decorrelate a
// complete planar PCM buffer through per-channel cascades of random-delay
// allpass sections in double precision, the only precision the upstream
// filter negotiates. The section buffers carry across frames, as
// upstream's do.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// One allpass section: the delay line of input and output history plus
/// the four coefficients.
priv struct AdecorrelateSection {
  mut p : Int
  mx : Array[Double]
  my : Array[Double]
  mut b0 : Double
  mut b1 : Double
  mut a0 : Double
  mut a1 : Double
}

///|
/// Apply decorrelation: every channel runs through `stages` allpass
/// sections whose delays come from the lagged Fibonacci generator seeded
/// with `seed`. The seed is explicit; the upstream default of -1 draws a
/// random seed the reference cannot be compared against byte for byte.
pub fn audio_adecorrelate(
  samples : Array[Array[Double]],
  stages~ : Int = 6,
  seed~ : UInt32 = 0x1234ABCDU,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("adecorrelate requires equally sized PCM planes")
  }
  guard stages >= 1 && stages <= 16 else {
    return Err("adecorrelate stages must be between 1 and 16")
  }
  let lfg = @libavutil.av_lfg_new()
  @libavutil.av_lfg_init(lfg, seed)
  let sections : Array[Array[AdecorrelateSection]] = Array::makei(
    samples.length(),
    _ =>
      Array::makei(stages, _ => {
        let delay = @libavutil.av_lfg_get(lfg).to_double() / 4294967295.0 * 2.2917e-3 +
          0.83333e-3
        adecorrelate_init(sample_rate.to_double(), delay)
      }),
  )
  Ok(
    samples.mapi((ch, plane) => {
      let aps = sections[ch]
      plane.map(sample => {
        let mut value = sample
        for i in 0..<stages {
          value = adecorrelate_run(aps[i], value)
        }
        value
      })
    }),
  )
}

///|
/// Design one allpass for the given delay in seconds. The filter reaches
/// -60 dB of damping after RT60_LF at low frequencies and RT60_HF at the
/// 1100 Hz crossover.
fn adecorrelate_init(fs : Double, delay : Double) -> AdecorrelateSection {
  let delay_samples = adecorrelate_lrint_round(delay * fs)
  let gain_lf = -60.0 / (0.1 * fs) * delay_samples.to_double()
  let gain_hf = -60.0 / (0.008 * fs) * delay_samples.to_double()
  let w0 = 2.0 * @math.PI * 1100.0 / fs
  let t = @libavutil.av_tan(w0 / 2.0)
  let g_hf = @libavutil.av_pow(10.0, gain_hf / 20.0)
  let gd = @libavutil.av_pow(10.0, (gain_lf - gain_hf) / 20.0)
  let sgd = gd.sqrt()
  let len = delay_samples + 1
  let section : AdecorrelateSection = {
    p: 0,
    mx: Array::make(len, 0.0),
    my: Array::make(len, 0.0),
    b0: 0.0,
    b1: 0.0,
    a0: 0.0,
    a1: 0.0,
  }
  let a0 = t + sgd
  section.a1 = (t - sgd) / a0
  section.b0 = (gd * t - sgd) / a0 * g_hf
  section.b1 = (gd * t + sgd) / a0 * g_hf
  section.a0 = 1.0
  section
}

///|
/// One sample through the allpass: a biquad over the delay line heads.
fn adecorrelate_run(ap : AdecorrelateSection, x : Double) -> Double {
  let len = ap.mx.length()
  let i0 = (if ap.p < 1 { len } else { ap.p }) - 1
  let i_n2 = if ap.p + 1 >= len { 0 } else { ap.p + 1 }
  let r = ap.b1 * x +
    ap.b0 * ap.mx[i0] +
    ap.a1 * ap.mx[i_n2] +
    ap.a0 * ap.mx[ap.p] -
    ap.a1 * ap.my[i0] -
    ap.b0 * ap.my[i_n2] -
    ap.b1 * ap.my[ap.p]
  ap.mx[ap.p] = x
  ap.my[ap.p] = r
  ap.p = if ap.p + 1 >= len { 0 } else { ap.p + 1 }
  r
}

///|
/// `lrint(round(x))`, the nearest integer in the default rounding mode.
fn adecorrelate_lrint_round(x : Double) -> Int {
  let lower = x.floor()
  let fraction = x - lower
  let nearer = if fraction > 0.5 || (fraction == 0.5 && lower.to_int() % 2 != 0) {
    lower + 1.0
  } else {
    lower
  }
  nearer.to_int()
}
