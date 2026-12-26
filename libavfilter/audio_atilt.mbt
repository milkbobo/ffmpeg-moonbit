// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_atilt.c.
// Upstream libavfilter/af_atilt.c carries no copyright line (LGPL-2.1-or-later only).
// MoonBit port by the project contributors, 2026-12-12: apply a spectral
// tilt through a cascade of first-order sections, in the single precision
// of the upstream float path or in double precision on request. The
// section states carry across frames, as upstream's do.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// One first-order section of the tilt: the normalized feed-forward and
/// feedback coefficients plus the output trim.
priv struct AtiltCoeffs {
  mut g : Double
  mut a1 : Double
  mut b0 : Double
  mut b1 : Double
}

///|
/// Apply spectral tilt: `order` cascaded first-order sections spread
/// between `freq` and `freq + width`, tilted by `slope`. The coefficients
/// are always designed in double; the float path then rounds them to float
/// and runs the cascade in float, as the C template does.
pub fn audio_atilt(
  samples : Array[Array[Double]],
  freq~ : Double = 10000.0,
  slope~ : Double = 0.0,
  width~ : Double = 1000.0,
  order~ : Int = 5,
  level~ : Double = 1.0,
  sample_rate~ : Int32,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("atilt requires equally sized PCM planes")
  }
  guard order >= 2 && order <= 30 else {
    return Err("atilt order must be between 2 and 30")
  }
  let w0 = 2.0 * @math.PI * freq
  let f1 = freq + width
  let r = @libavutil.av_pow(f1 / freq, 1.0 / (order.to_double() - 1.0))
  let t = 1.0 / sample_rate.to_double()
  // The design passes w1 = 1.0 as the prewarp center, as upstream does.
  let coeffs : Array[AtiltCoeffs] = Array::makei(order, _ => {
    { g: 0.0, a1: 0.0, b0: 0.0, b1: 0.0 }
  })
  for i in 0..<order {
    let b0 = atilt_prewarp(atilt_mz(i.to_double(), w0, r, slope), t, w0)
    let a0 = atilt_prewarp(atilt_mp(i.to_double(), w0, r), t, w0)
    let coeff = coeffs[i]
    atilt_set_tf1s(coeff, 1.0, b0, a0, 1.0, sample_rate.to_double())
  }
  if double_precision {
    Ok(
      samples.map(plane => {
        // One state pair per section, carried across calls.
        let w = Array::make(order * 2, 0.0)
        plane.map(sample => {
          let mut value = sample * level
          for b in 0..<order {
            let coeff = coeffs[b]
            let sain = value
            let saout = sain * coeff.b0 + w[b * 2] * coeff.b1 - w[b * 2 + 1] * coeff.a1
            w[b * 2] = sain
            w[b * 2 + 1] = saout
            value = saout * coeff.g
          }
          value
        })
      }),
    )
  } else {
    let fcoeffs : Array[(Float, Float, Float, Float)] = coeffs.map(coeff =>
      (
        Float::from_double(coeff.g),
        Float::from_double(coeff.a1),
        Float::from_double(coeff.b0),
        Float::from_double(coeff.b1),
      )
    )
    let flevel = Float::from_double(level)
    Ok(
      samples.map(plane => {
        let w : Array[Float] = Array::make(order * 2, 0.0)
        plane.map(sample => {
          let mut value = Float::from_double(sample) * flevel
          for b in 0..<order {
            let (g, a1, b0, b1) = fcoeffs[b]
            let sain = value
            let saout = sain * b0 + w[b * 2] * b1 - w[b * 2 + 1] * a1
            w[b * 2] = sain
            w[b * 2 + 1] = saout
            value = saout * g
          }
          value.to_double()
        })
      }),
    )
  }
}

///|
fn atilt_prewarp(w : Double, t : Double, wp : Double) -> Double {
  wp * @libavutil.av_tan(w * t * 0.5) / @libavutil.av_tan(wp * t * 0.5)
}

///|
fn atilt_mz(i : Double, w0 : Double, r : Double, alpha : Double) -> Double {
  w0 * @libavutil.av_pow(r, -alpha + i)
}

///|
fn atilt_mp(i : Double, w0 : Double, r : Double) -> Double {
  w0 * @libavutil.av_pow(r, i)
}

///|
fn atilt_set_tf1s(
  coeff : AtiltCoeffs,
  b1 : Double,
  b0 : Double,
  a0 : Double,
  w1 : Double,
  sr : Double,
) -> Unit {
  let c = 1.0 / @libavutil.av_tan(w1 * 0.5 / sr)
  let d = a0 + c
  coeff.b1 = (b0 - b1 * c) / d
  coeff.b0 = (b0 + b1 * c) / d
  coeff.a1 = (a0 - c) / d
  coeff.g = a0 / b0
}
