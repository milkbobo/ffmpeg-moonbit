// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_aemphasis.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald
// Johansen, Damien Zammit and others
// MoonBit port by the project contributors, 2026-12-12: apply the pre- or
// de-emphasis curve to a complete planar PCM buffer in double precision,
// the only precision the upstream filter negotiates. The biquad states
// carry across frames, as upstream's do.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The emphasis curves `aemphasis` knows.
pub(all) enum AudioEmphasisType {
  Columbia
  Emi
  Bsi78
  Riaa
  Cd
  Fm50
  Fm75
  FmKF50
  FmKF75
}

///|
/// One biquad of the emphasis chain: normalized a1, a2, b1, b2 (a0 is 1).
priv struct AemphasisCoeffs {
  mut a0 : Double
  mut a1 : Double
  mut a2 : Double
  mut b1 : Double
  mut b2 : Double
}

///|
/// Apply audio emphasis. `mode=false` is reproduction (de-emphasis) and
/// `mode=true` production (pre-emphasis); the curve types cover the
/// Columbia, EMI and BSI 78 rpm turnover curves, RIAA, the CD mastering
/// curve and the European and US FM pre/de-emphasis.
pub fn audio_aemphasis(
  samples : Array[Array[Double]],
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  production~ : Bool = false,
  kind~ : AudioEmphasisType = Cd,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("aemphasis requires equally sized PCM planes")
  }
  let sr = sample_rate.to_double()
  let r1 = aemphasis_coeffs(kind, production, sr)
  // The brickwall only runs with the turnover curves, never with the
  // highshelf FM-KF ones.
  let brickw = match kind {
    FmKF50 | FmKF75 => None
    _ => Some(aemphasis_brickwall(sr))
  }
  Ok(
    samples.map(plane => {
      // Two state words per biquad, the brickwall's pair first as upstream
      // keeps it behind the main one.
      let w1 : Array[Double] = Array::make(2, 0.0)
      let w2 : Array[Double] = Array::make(2, 0.0)
      let intermediate = match brickw {
        Some(bq) => {
          let out = Array::make(plane.length(), 0.0)
          aemphasis_process(bq, plane, out, w2, level_in, 1.0)
          Some(out)
        }
        None => None
      }
      let out = Array::make(plane.length(), 0.0)
      match intermediate {
        Some(mid) => {
          aemphasis_process(r1, mid, out, w1, 1.0, level_out)
        }
        None => {
          aemphasis_process(r1, plane, out, w1, level_in, level_out)
        }
      }
      out
    }),
  )
}

///|
/// The transposed direct form II run, carrying its two state words.
fn aemphasis_process(
  bq : AemphasisCoeffs,
  src : Array[Double],
  dst : Array[Double],
  w : Array[Double],
  level_in : Double,
  level_out : Double,
) -> Unit {
  let a0 = bq.a0
  let a1 = bq.a1
  let a2 = bq.a2
  let b1 = bq.b1
  let b2 = bq.b2
  let mut s1 = w[0]
  let mut s2 = w[1]
  for i in 0..<src.length() {
    let n = src[i] * level_in
    let tmp = n - s1 * b1 - s2 * b2
    let out = tmp * a0 + s1 * a1 + s2 * a2
    s2 = s1
    s1 = tmp
    dst[i] = out * level_out
  }
  w[0] = s1
  w[1] = s2
}

///|
/// The turnover curve sections: i, j and k are the angular corner rates.
fn aemphasis_coeffs(
  kind : AudioEmphasisType,
  production : Bool,
  sr : Double,
) -> AemphasisCoeffs {
  let coeffs : AemphasisCoeffs = {
    a0: 0.0,
    a1: 0.0,
    a2: 0.0,
    b1: 0.0,
    b2: 0.0,
  }
  match kind {
    Columbia => aemphasis_turnover(coeffs, 100.0, 500.0, 1590.0, production, sr)
    Emi => aemphasis_turnover(coeffs, 70.0, 500.0, 2500.0, production, sr)
    Bsi78 => aemphasis_turnover(coeffs, 50.0, 353.0, 3180.0, production, sr)
    Riaa => {
      let i = 1.0 / (2.0 * @math.PI * 0.003180) * (2.0 * @math.PI)
      let j = 1.0 / (2.0 * @math.PI * 0.000318) * (2.0 * @math.PI)
      let k = 1.0 / (2.0 * @math.PI * 0.000075) * (2.0 * @math.PI)
      aemphasis_section(coeffs, i, j, k, production, sr)
    }
    Cd => {
      let i = 1.0 / (2.0 * @math.PI * 0.000050) * (2.0 * @math.PI)
      let j = 1.0 / (2.0 * @math.PI * 0.000015) * (2.0 * @math.PI)
      let k = 1.0 / (2.0 * @math.PI * 0.0000001) * (2.0 * @math.PI)
      aemphasis_section(coeffs, i, j, k, production, sr)
    }
    Fm50 => {
      let i = 1.0 / (2.0 * @math.PI * 0.000050) * (2.0 * @math.PI)
      let j = 1.0 / (2.0 * @math.PI * (0.000050 / 20.0)) * (2.0 * @math.PI)
      let k = 1.0 / (2.0 * @math.PI * (0.000050 / 50.0)) * (2.0 * @math.PI)
      aemphasis_section(coeffs, i, j, k, production, sr)
    }
    Fm75 => {
      let i = 1.0 / (2.0 * @math.PI * 0.000075) * (2.0 * @math.PI)
      let j = 1.0 / (2.0 * @math.PI * (0.000075 / 20.0)) * (2.0 * @math.PI)
      let k = 1.0 / (2.0 * @math.PI * (0.000075 / 50.0)) * (2.0 * @math.PI)
      aemphasis_section(coeffs, i, j, k, production, sr)
    }
    FmKF50 | FmKF75 => {
      let tau = match kind {
        FmKF75 => 0.000075
        _ => 0.000050
      }
      let f = 1.0 / (2.0 * @math.PI * tau)
      let nyq = sr * 0.5
      let gain = (1.0 + nyq * nyq / (f * f)).sqrt()
      let cfreq = ((gain - 1.0) * f * f).sqrt()
      let q = match kind {
        FmKF75 => @libavutil.av_pow((sr / 3269.0) + 19.5, -0.25)
        _ => @libavutil.av_pow((sr / 4750.0) + 19.5, -0.25)
      }
      aemphasis_highshelf(coeffs, cfreq, q, if production { gain } else { 1.0 / gain }, sr)
    }
  }
  coeffs
}

///|
/// The turnover curves express i, j, k directly in Hz; the RIAA family
/// passes angular rates already scaled by 2*pi.
fn aemphasis_turnover(
  coeffs : AemphasisCoeffs,
  fi : Double,
  fj : Double,
  fk : Double,
  production : Bool,
  sr : Double,
) -> Unit {
  let i = fi * 2.0 * @math.PI
  let j = fj * 2.0 * @math.PI
  let k = fk * 2.0 * @math.PI
  aemphasis_section(coeffs, i, j, k, production, sr)
}

///|
/// The second-order section shared by the turnover curves, normalized to
/// 0 dB at 1 kHz.
fn aemphasis_section(
  coeffs : AemphasisCoeffs,
  i : Double,
  j : Double,
  k : Double,
  production : Bool,
  sr : Double,
) -> Unit {
  let t = 1.0 / sr
  let (a0, a1, a2, b1, b2) = if production {
    let g = 1.0 / (2.0 * t + j * t * t)
    (
      (4.0 + 2.0 * i * t + 2.0 * k * t + i * k * t * t) * g,
      (-8.0 + 2.0 * i * k * t * t) * g,
      (4.0 - 2.0 * i * t - 2.0 * k * t + i * k * t * t) * g,
      (2.0 * j * t * t) * g,
      (-2.0 * t + j * t * t) * g,
    )
  } else {
    let g = 1.0 / (4.0 + 2.0 * i * t + 2.0 * k * t + i * k * t * t)
    (
      (2.0 * t + j * t * t) * g,
      (2.0 * j * t * t) * g,
      (-2.0 * t + j * t * t) * g,
      (-8.0 + 2.0 * i * k * t * t) * g,
      (4.0 - 2.0 * i * t - 2.0 * k * t + i * k * t * t) * g,
    )
  }
  // The coefficients give a non-normalized value, so scale them to produce
  // 0 dB at 1 kHz.
  let probe : AemphasisCoeffs = { a0, a1, a2, b1, b2 }
  let gain = aemphasis_freq_gain(probe, 1000.0, sr)
  let gc = 1.0 / gain
  coeffs.a0 = a0 * gc
  coeffs.a1 = a1 * gc
  coeffs.a2 = a2 * gc
  coeffs.b1 = b1
  coeffs.b2 = b2
}

///|
/// The RBJ highshelf the FM-KF curves use, with the a/b roles swapped.
fn aemphasis_highshelf(
  bq : AemphasisCoeffs,
  freq : Double,
  q : Double,
  peak : Double,
  sr : Double,
) -> Unit {
  let a = peak.sqrt()
  let w0 = freq * 2.0 * @math.PI / sr
  let alpha = @libavutil.av_sin(w0) / (2.0 * q)
  let cw0 = @libavutil.av_cos(w0)
  let tmp = 2.0 * a.sqrt() * alpha
  let b0 = (a + 1.0) - (a - 1.0) * cw0 + tmp
  let ib0 = 1.0 / b0
  bq.a0 = a * ((a + 1.0) + (a - 1.0) * cw0 + tmp) * ib0
  bq.a1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cw0) * ib0
  bq.a2 = a * ((a + 1.0) + (a - 1.0) * cw0 - tmp) * ib0
  bq.b1 = 2.0 * ((a - 1.0) - (a + 1.0) * cw0) * ib0
  bq.b2 = ((a + 1.0) - (a - 1.0) * cw0 - tmp) * ib0
}

///|
/// The brickwall lowpass ahead of the turnover curves.
fn aemphasis_brickwall(sr : Double) -> AemphasisCoeffs {
  let bq : AemphasisCoeffs = {
    a0: 0.0,
    a1: 0.0,
    a2: 0.0,
    b1: 0.0,
    b2: 0.0,
  }
  let cutfreq = (0.45 * sr).min(21000.0)
  let omega = 2.0 * @math.PI * cutfreq / sr
  let sn = @libavutil.av_sin(omega)
  let cs = @libavutil.av_cos(omega)
  let alpha = sn / (2.0 * 0.707)
  let inv = 1.0 / (1.0 + alpha)
  bq.a2 = inv * (1.0 - cs) * 0.5
  bq.a0 = bq.a2
  bq.a1 = bq.a0 + bq.a0
  bq.b1 = -2.0 * cs * inv
  bq.b2 = (1.0 - alpha) * inv
  bq
}

///|
/// The magnitude of the biquad response at one frequency.
fn aemphasis_freq_gain(c : AemphasisCoeffs, freq : Double, sr : Double) -> Double {
  let omega = freq * 2.0 * @math.PI / sr
  let zr = @libavutil.av_cos(omega)
  let zi = -@libavutil.av_sin(omega)
  @libavutil.av_hypot(
    c.a0 + c.a1 * zr + c.a2 * (zr * zr - zi * zi),
    c.a1 * zi + 2.0 * c.a2 * zr * zi,
  ) /
  @libavutil.av_hypot(
    1.0 + c.b1 * zr + c.b2 * (zr * zr - zi * zi),
    c.b1 * zi + 2.0 * c.b2 * zr * zi,
  )
}
