// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_asupercut.c,
// which also registers asubcut, asuperpass and asuperstop.
// Copyright (c) 2005 Boğaç Topaktaş
// Copyright (c) 2020 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: cut or pass the
// frequency extremes through cascaded biquads, in the single precision of
// the upstream float path or in double precision on request. The section
// states carry across frames, as upstream's do.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The four high-order filters in `af_asupercut.c`: the lowpass and
/// highpass shelf cuts and the Butterworth band-pass and band-stop.
pub(all) enum AudioSuperCutKind {
  SuperCut
  SubCut
  SuperPass
  SuperStop
}

///|
/// One cascaded biquad: normalized feed-forward b0..cb2 and feedback a1,
/// a2.
priv struct ASuperCutBiquad {
  mut ca1 : Double
  mut ca2 : Double
  mut cb0 : Double
  mut cb1 : Double
  mut cb2 : Double
}

///|
/// Apply the filter: `cutoff` is the corner (or center) frequency, `order`
/// the total filter order (rounded up to even internally for the shelf
/// cuts), `level` an input gain and `qfactor` the resonance of the band
/// filters.
pub fn audio_asupercut(
  samples : Array[Array[Double]],
  kind~ : AudioSuperCutKind = SuperCut,
  cutoff~ : Double = 20000.0,
  order~ : Int = 10,
  level~ : Double = 1.0,
  qfactor~ : Double = 1.0,
  sample_rate~ : Int32,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("asupercut requires equally sized PCM planes")
  }
  let w0 = cutoff / sample_rate.to_double()
  if w0 >= 0.5 {
    // Upstream bypasses everything when the cutoff reaches Nyquist.
    return Ok(samples)
  }
  let k = @libavutil.av_tan(@math.PI * w0)
  let filter_count = order / 2 + (if order % 2 == 1 { 1 } else { 0 })
  let q = suprecut_q_factors(order)
  // The band designs write one section past an odd filter count into the
  // slack, as upstream's fixed ten-entry array does.
  let coeffs : Array[ASuperCutBiquad] = Array::makei(10, _ => {
    { ca1: 0.0, ca2: 0.0, cb0: 0.0, cb1: 0.0, cb2: 0.0 }
  })
  match kind {
    SuperCut =>
      suprecut_shelf(coeffs, k, q, order, w0, true)
    SubCut =>
      suprecut_shelf(coeffs, k, q, order, w0, false)
    SuperPass | SuperStop =>
      supercut_band(coeffs, kind, cutoff, qfactor, filter_count, sample_rate.to_double())
  }
  if double_precision {
    Ok(
      samples.map(plane => {
        let w = Array::make(filter_count * 2, 0.0)
        plane.map(sample => {
          let mut value = sample * level
          for b in 0..<filter_count {
            let c = coeffs[b]
            let sout = value * c.cb0 + w[b * 2]
            w[b * 2] = c.cb1 * value + w[b * 2 + 1] + c.ca1 * sout
            w[b * 2 + 1] = c.cb2 * value + c.ca2 * sout
            value = sout
          }
          value
        })
      }),
    )
  } else {
    let fcoeffs : Array[(Float, Float, Float, Float, Float)] = coeffs.map(c =>
      (
        Float::from_double(c.ca1),
        Float::from_double(c.ca2),
        Float::from_double(c.cb0),
        Float::from_double(c.cb1),
        Float::from_double(c.cb2),
      )
    )
    let flevel = Float::from_double(level)
    Ok(
      samples.map(plane => {
        let w : Array[Float] = Array::make(filter_count * 2, 0.0)
        plane.map(sample => {
          let mut value = Float::from_double(sample) * flevel
          for b in 0..<filter_count {
            let (a1, a2, b0, b1, b2) = fcoeffs[b]
            let sout = value * b0 + w[b * 2]
            w[b * 2] = b1 * value + w[b * 2 + 1] + a1 * sout
            w[b * 2 + 1] = b2 * value + a2 * sout
            value = sout
          }
          value.to_double()
        })
      }),
    )
  }
}

///|
/// The Q factors of the cascaded sections for one order.
fn suprecut_q_factors(n : Int) -> Array[Double] {
  Array::makei(n / 2, i =>
    1.0 /
    (-2.0 * @libavutil.av_cos(@math.PI * (2.0 * (i + 1).to_double() + n.to_double() - 1.0) / (2.0 * n.to_double()))))
}

///|
/// The shelf cuts: an optional first-order section when the order is odd,
/// then the second-order sections. `lowpass` selects the cut direction.
fn suprecut_shelf(
  coeffs : Array[ASuperCutBiquad],
  k : Double,
  q : Array[Double],
  order : Int,
  w0 : Double,
  lowpass : Bool,
) -> Unit {
  if order % 2 == 1 {
    let coeff = coeffs[0]
    let omega = 2.0 * @libavutil.av_tan(@math.PI * w0)
    if lowpass {
      coeff.cb0 = omega / (2.0 + omega)
      coeff.cb1 = coeff.cb0
    } else {
      coeff.cb0 = 2.0 / (2.0 + omega)
      coeff.cb1 = -coeff.cb0
    }
    coeff.cb2 = 0.0
    coeff.ca1 = -(omega - 2.0) / (2.0 + omega)
    coeff.ca2 = 0.0
  }
  for b in (order % 2)..<(order / 2 + (if order % 2 == 1 { 1 } else { 0 })) {
    let coeff = coeffs[b]
    let idx = b - (order % 2)
    let norm = 1.0 / (1.0 + k / q[idx] + k * k)
    if lowpass {
      coeff.cb0 = k * k * norm
      coeff.cb1 = 2.0 * coeff.cb0
    } else {
      coeff.cb0 = norm
      coeff.cb1 = -2.0 * coeff.cb0
    }
    coeff.cb2 = coeff.cb0
    coeff.ca1 = -2.0 * (k * k - 1.0) * norm
    coeff.ca2 = -(1.0 - k / q[idx] + k * k) * norm
  }
}

///|
/// The Butterworth band filters, designed in pairs of sections.
fn supercut_band(
  coeffs : Array[ASuperCutBiquad],
  kind : AudioSuperCutKind,
  cutoff : Double,
  qfactor : Double,
  filter_count : Int,
  sr : Double,
) -> Unit {
  ignore(sr)
  let theta0 = 2.0 * @math.PI * cutoff / sr
  let d_e = (2.0 * @libavutil.av_tan(theta0 / (2.0 * qfactor))) / @libavutil.av_sin(theta0)
  let mut b = 0
  while b < filter_count {
    let d = 2.0 * @libavutil.av_sin(((b + 1).to_double() * @math.PI) / (2.0 * filter_count.to_double()))
    let a = (1.0 + @libavutil.av_pow(d_e / 2.0, 2.0)) / (d * d_e / 2.0)
    let sec = ((d_e * d) / (a + (a * a - 1.0).sqrt())).sqrt()
    let big_b = d * (d_e / 2.0) / sec
    let big_w = big_b + (big_b * big_b - 1.0).sqrt()
    for j in 0..<2 {
      let coeff = coeffs[b + j]
      let theta = if j == 1 {
        2.0 * @libavutil.av_atan(@libavutil.av_tan(theta0 / 2.0) / big_w)
      } else {
        2.0 * @libavutil.av_atan(big_w * @libavutil.av_tan(theta0 / 2.0))
      }
      let beta = 0.5 * ((1.0 - (sec / 2.0) * @libavutil.av_sin(theta)) / (1.0 + (sec / 2.0) * @libavutil.av_sin(theta)))
      let gamma = (0.5 + beta) * @libavutil.av_cos(theta)
      let is_pass = match kind {
        SuperPass => true
        _ => false
      }
      if is_pass {
        let alpha = 0.5 * (0.5 - beta) * (1.0 + @libavutil.av_pow((big_w - 1.0 / big_w) / sec, 2.0)).sqrt()
        coeff.ca1 = 2.0 * gamma
        coeff.ca2 = -2.0 * beta
        coeff.cb0 = 2.0 * alpha
        coeff.cb1 = 0.0
        coeff.cb2 = -2.0 * alpha
      } else {
        let alpha = 0.5 * (0.5 + beta) * ((1.0 - @libavutil.av_cos(theta)) / (1.0 - @libavutil.av_cos(theta0)))
        coeff.ca1 = 2.0 * gamma
        coeff.ca2 = -2.0 * beta
        coeff.cb0 = 2.0 * alpha
        coeff.cb1 = -4.0 * alpha * @libavutil.av_cos(theta0)
        coeff.cb2 = 2.0 * alpha
      }
    }
    b += 2
  }
}
