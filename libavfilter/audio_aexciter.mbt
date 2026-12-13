// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aexciter.c.
// Copyright (c) Markus Schmidt and Christian Holschuh
// MoonBit port by the project contributors, 2026-12-12: add harmonics to
// the band between `freq` and `ceil` through an asymmetric soft clipper.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct ExciterParams {
  kpa : Double
  kpb : Double
  ap : Double
  kna : Double
  knb : Double
  an : Double
  srct : Double
  pwrq : Double
  lowpass_enabled : Bool
  hp : Array[Double]
  lp : Array[Double]
}

///|
priv struct ExciterChannel {
  p : ExciterParams
  mut prev_med : Double
  mut prev_out : Double
  hw : Array[Double]
  lw : Array[Double]
}

///|
/// Apply the filter: `drive` sets the amount of harmonics, `blend` their
/// balance, `freq` the bottom of the band and `ceil` its top (below 10000
/// nothing is lowpassed back). `listen` returns the added harmonics alone.
pub fn audio_aexciter(
  samples : Array[Array[Double]],
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  amount~ : Double = 1.0,
  drive~ : Double = 8.5,
  blend~ : Double = 0.0,
  freq~ : Double = 7500.0,
  ceil~ : Double = 9999.0,
  listen~ : Bool = false,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("aexciter requires equally sized PCM planes")
  }
  let params = exciter_params(blend, drive, sample_rate.to_double(), freq, ceil)
  let dry = if listen { 0.0 } else { 1.0 }
  Ok(
    samples.map(plane => {
      let state : ExciterChannel = {
        p: params,
        prev_med: 0.0,
        prev_out: 0.0,
        hw: Array::make(8, 0.0),
        lw: Array::make(4, 0.0),
      }
      plane.map(src => {
        let sample = exciter_distortion(state, src * level_in)
        (sample * amount + dry * src) * level_out
      })
    }),
  )
}

///|
/// Upstream's `M`: a value too small to matter is zeroed.
fn exciter_m(x : Double) -> Double {
  if x.abs() > 0.00000001 { x } else { 0.0 }
}

///|
/// Upstream's `D`: the square root, or zero for a tiny input.
fn exciter_d(x : Double) -> Double {
  let x = x.abs()
  if x > 0.00000001 { x.sqrt() } else { 0.0 }
}

///|
fn exciter_params(
  blend : Double,
  drive : Double,
  srate : Double,
  freq : Double,
  ceil : Double,
) -> ExciterParams {
  let rdrive = 12.0 / drive
  let rbdr = rdrive / (10.5 - blend) * 780.0 / 33.0
  let kpa = exciter_d(2.0 * (rdrive * rdrive) - 1.0) + 1.0
  let kpb = (2.0 - kpa) / 2.0
  let ap = ((rdrive * rdrive) - kpa + 1.0) / 2.0
  let kc = kpa /
    exciter_d(
      2.0 * exciter_d(2.0 * (rdrive * rdrive) - 1.0) - 2.0 * rdrive * rdrive,
    )
  let srct = (0.1 * srate) / (0.1 * srate + 1.0)
  let sq = kc * kc + 1.0
  let knb = -1.0 * rbdr / exciter_d(sq)
  let kna = 2.0 * kc * rbdr / exciter_d(sq)
  let an = rbdr * rbdr / sq
  let imr = 2.0 * knb + exciter_d(2.0 * kna + 4.0 * an - 1.0)
  let pwrq = 2.0 / (imr + 1.0)
  let biquad = (w0, lowpass) => {
    let alpha = @libavutil.av_sin(w0) / (2.0 * 0.707)
    let a0 = 1.0 + alpha
    let a1 = -2.0 * @libavutil.av_cos(w0)
    let a2 = 1.0 - alpha
    let (b0, b1, b2) = if lowpass {
      ((1.0 - @libavutil.av_cos(w0)) / 2.0, 1.0 - @libavutil.av_cos(w0), (1.0 - @libavutil.av_cos(w0)) / 2.0)
    } else {
      ((1.0 + @libavutil.av_cos(w0)) / 2.0, -(1.0 + @libavutil.av_cos(w0)), (1.0 + @libavutil.av_cos(w0)) / 2.0)
    }
    [-a1 / a0, -a2 / a0, b0 / a0, b1 / a0, b2 / a0]
  }
  ({
    kpa,
    kpb,
    ap,
    kna,
    knb,
    an,
    srct,
    pwrq,
    lowpass_enabled: ceil >= 10000.0,
    hp: biquad(2.0 * @math.PI * freq / srate, false),
    lp: biquad(2.0 * @math.PI * ceil / srate, true),
  })
}

///|
fn exciter_biquad(
  input : Double,
  c : Array[Double],
  w : Array[Double],
  at : Int,
) -> Double {
  let out = c[2] * input + w[at]
  w[at] = c[3] * input + w[at + 1] + c[0] * out
  w[at + 1] = c[4] * input + c[1] * out
  out
}

///|
fn exciter_distortion(state : ExciterChannel, input : Double) -> Double {
  let p = state.p
  let hp = p.hp
  let hw = state.hw
  let mut proc = exciter_biquad(input, hp, hw, 0)
  proc = exciter_biquad(proc, hp, hw, 2)
  let med = if proc >= 0.0 {
    (exciter_d(p.ap + proc * (p.kpa - proc)) + p.kpb) * p.pwrq
  } else {
    (exciter_d(p.an - proc * (p.kna + proc)) + p.knb) * p.pwrq * -1.0
  }
  proc = p.srct * (med - state.prev_med + state.prev_out)
  state.prev_med = exciter_m(med)
  state.prev_out = exciter_m(proc)
  proc = exciter_biquad(proc, hp, hw, 4)
  proc = exciter_biquad(proc, hp, hw, 6)
  if p.lowpass_enabled {
    proc = exciter_biquad(proc, p.lp, state.lw, 0)
    proc = exciter_biquad(proc, p.lp, state.lw, 2)
  }
  proc
}

///|
test "aexciter leaves silence silent" {
  let input = [Array::make(8, 0.0), Array::make(8, 0.0)]
  let out = audio_aexciter(input, sample_rate=48000).unwrap()
  for plane in out {
    for sample in plane {
      assert_true(sample.abs() < 0.000000000001)
    }
  }
}
