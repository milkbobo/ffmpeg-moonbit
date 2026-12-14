// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_acrossover.c.
// Copyright (c) 2018 Paul B Mahol <onemda@gmail.com>.
// MoonBit port by the project contributors, 2026-12-13: split complete
// planar PCM buffers into one buffer per frequency band.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The options of `acrossover`.
pub(all) struct ACrossoverOptions {
  /// The split frequencies, increasing; every one starts a new band.
  splits : Array[Double]
  /// The option value: 0 is second order, 9 is twentieth order.
  order : Int32
  /// The input gain, 0..1.
  level_in : Float
  /// The gain of every band, one more than there are splits.
  gains : Array[Float]
  /// The processing precision; `None` is the format of the input.
  precision : AudioBiquadPrecision?
}

///|
/// The five coefficients `[b0, b1, b2, a1, a2]` of a lowpass, highpass
/// or allpass section at `fc`, as `set_lp`, `set_hp` and `set_ap`
/// compute them; the allpass mirrors the denominator into the numerator.
fn xover_coeffs(
  lowpass : Bool,
  allpass : Bool,
  fc : Double,
  q : Double,
  sample_rate : Double,
) -> Array[Double] {
  let omega = 2.0 * @math.PI * fc / sample_rate
  let cosine = @libavutil.av_cos(omega)
  let alpha = @libavutil.av_sin(omega) / (2.0 * q)
  let a0 = 1.0 + alpha
  let a1 = -2.0 * cosine
  let a2 = 1.0 - alpha
  let (b0, b1, b2) = if allpass {
    (a2, a1, a0)
  } else if lowpass {
    ((1.0 - cosine) / 2.0, 1.0 - cosine, (1.0 - cosine) / 2.0)
  } else {
    ((1.0 + cosine) / 2.0, -1.0 - cosine, (1.0 + cosine) / 2.0)
  }
  [b0 / a0, b1 / a0, b2 / a0, -a1 / a0, -a2 / a0]
}

///|
/// The lowpass, highpass and allpass sections of every band, in double
/// precision and narrowed to single precision.
priv struct XoverCoeffs {
  filter_count : Int32
  first_order : Int32
  ap_filter_count : Int32
  lp : Array[Array[Array[Double]]]
  hp : Array[Array[Array[Double]]]
  ap : Array[Array[Array[Double]]]
}

///|
fn xover_coeffs_new(
  splits : Array[Double],
  order_opt : Int32,
  sample_rate : Double,
) -> XoverCoeffs {
  let order = (order_opt + 1) * 2
  let filter_count = order / 2
  let first_order = filter_count & 1
  let ap_filter_count = filter_count / 2 + first_order
  // `calc_q_factors`.
  let n = order.to_double() / 2.0
  let q = Array::makei((n / 2.0).to_int(), i => {
    1.0 /
    (
      -2.0 *
      @libavutil.av_cos(
        @math.PI * (2.0 * (i + 1).to_double() + n - 1.0) / (2.0 * n),
      )
    )
  })
  let bands = splits.length() + 1
  let section = fn(count : Int32) -> Array[Array[Array[Double]]] {
    let sections = []
    for _ in 0..<bands {
      let band : Array[Array[Double]] = []
      for _ in 0..<count {
        band.push(Array::make(5, 0.0))
      }
      sections.push(band)
    }
    sections
  }
  let lp = section(filter_count)
  let hp = section(filter_count)
  let ap = section(ap_filter_count)
  for band in 0..<bands {
    // Only the bands below the last have a split frequency of their own.
    let fc = if band < splits.length() { splits[band] } else { 0.0 }
    if first_order == 1 {
      lp[band][0] = xover_coeffs(true, false, fc, 0.5, sample_rate)
      hp[band][0] = xover_coeffs(false, false, fc, 0.5, sample_rate)
    }
    for n in first_order..<filter_count {
      let idx = filter_count / 2 - ((n + first_order) / 2 - first_order) - 1
      lp[band][n] = xover_coeffs(true, false, fc, q[idx], sample_rate)
      hp[band][n] = xover_coeffs(false, false, fc, q[idx], sample_rate)
    }
    if first_order == 1 {
      // `set_ap1`: a first order allpass.
      let e = @libavutil.av_exp(-(2.0 * @math.PI * fc / sample_rate))
      ap[band][0] = [-e, 1.0, 0.0, e, 0.0]
    }
    for n in first_order..<ap_filter_count {
      let idx = filter_count / 2 - ((n * 2 + first_order) / 2 - first_order) - 1
      ap[band][n] = xover_coeffs(false, true, fc, q[idx], sample_rate)
    }
  }
  { filter_count, first_order, ap_filter_count, lp, hp, ap, }
}

///|
/// The transposed direct form II of `biquad_process`, over a whole
/// plane and in single precision. The state starts at zero, as upstream
/// keeps it per frame; a plane may be its own destination.
fn xover_biquad_float(
  c : Array[Float],
  src : Array[Double],
  dst : Array[Double],
) -> Unit {
  let b0 = c[0]
  let b1 = c[1]
  let b2 = c[2]
  let a1 = c[3]
  let a2 = c[4]
  let mut z1 = Float::from_double(0.0)
  let mut z2 = Float::from_double(0.0)
  for n in 0..<src.length() {
    let input = Float::from_double(src[n])
    let out = input * b0 + z1
    z1 = b1 * input + z2 + a1 * out
    z2 = b2 * input + a2 * out
    dst[n] = out.to_double()
  }
}

///|
fn xover_biquad_double(
  c : Array[Double],
  src : Array[Double],
  dst : Array[Double],
) -> Unit {
  let b0 = c[0]
  let b1 = c[1]
  let b2 = c[2]
  let a1 = c[3]
  let a2 = c[4]
  let mut z1 = 0.0
  let mut z2 = 0.0
  for n in 0..<src.length() {
    let input = src[n]
    let out = input * b0 + z1
    z1 = b1 * input + z2 + a1 * out
    z2 = b2 * input + a2 * out
    dst[n] = out
  }
}

///|
/// Split planar, normalized PCM into one plane set per frequency band,
/// the lowest band first. The sample values are in -1..1.
pub fn audio_acrossover(
  samples : Array[Array[Double]],
  options~ : ACrossoverOptions,
  precision~ : AudioBiquadPrecision,
  sample_rate~ : Int32,
) -> Result[Array[Array[Array[Double]]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("acrossover requires equally sized PCM planes")
  }
  if sample_rate <= 0 {
    return Err("acrossover needs a positive sample rate")
  }
  if options.splits.length() > 16 ||
    options.order < 0 ||
    options.order > 9 ||
    options.gains.length() != options.splits.length() + 1 {
    return Err("acrossover needs 0..16 splits, order 0..9 and a gain per band")
  }
  let single = precision is Float
  let coeffs = xover_coeffs_new(
    options.splits,
    options.order,
    sample_rate.to_double(),
  )
  let bands = coeffs.lp.length()
  // `frames`: the band buffers, the first holding the scaled input.
  let frames = []
  for band in 0..<bands {
    let planes = []
    for ch in 0..<samples.length() {
      let source = samples[ch]
      let level = options.level_in
      let plane = Array::makei(length, n => {
        if band == 0 {
          xover_scale(source[n], level, single)
        } else {
          0.0
        }
      })
      planes.push(plane)
    }
    frames.push(planes)
  }
  let biquad = fn(c : Array[Double], src : Array[Double], dst : Array[Double]) {
    if single {
      xover_biquad_float(c.map(Float::from_double), src, dst)
    } else {
      xover_biquad_double(c, src, dst)
    }
  }
  let filter_count = coeffs.filter_count
  let first_order = coeffs.first_order
  let ap_filter_count = coeffs.ap_filter_count
  for ch in 0..<samples.length() {
    for band in 0..<bands {
      if band + 1 < bands {
        // The highpass cascade hands the next band its input; the
        // lowpass cascade keeps this band.
        for f in 0..<filter_count {
          let hsrc = if f == 0 {
            frames[band][ch]
          } else {
            frames[band + 1][ch]
          }
          biquad(coeffs.hp[band][f], hsrc, frames[band + 1][ch])
        }
        for f in 0..<filter_count {
          biquad(coeffs.lp[band][f], frames[band][ch], frames[band][ch])
        }
      }
      // The allpasses of the higher splits line this band up in time.
      let mut aband = band + 1
      while aband + 1 < bands {
        if first_order == 1 {
          biquad(coeffs.ap[aband][0], frames[band][ch], frames[band][ch])
        }
        let mut f = first_order
        while f < ap_filter_count {
          biquad(coeffs.ap[aband][f], frames[band][ch], frames[band][ch])
          f += 1
        }
        aband += 1
      }
    }
    // Every other band is inverted when the order is odd.
    for band in 0..<bands {
      let flip : Float = if (band & 1) == 1 && first_order == 1 {
        Float::from_double(-1.0)
      } else {
        Float::from_double(1.0)
      }
      let gain = options.gains[band] * flip
      let plane = frames[band][ch]
      for n in 0..<length {
        plane[n] = xover_scale(plane[n], gain, single)
      }
    }
  }
  Ok(frames)
}

///|
/// `vector_fmul_scalar` of one sample: a single- or double-precision
/// multiply.
fn xover_scale(value : Double, factor : Float, single : Bool) -> Double {
  if single {
    (Float::from_double(value) * factor).to_double()
  } else {
    value * factor.to_double()
  }
}
