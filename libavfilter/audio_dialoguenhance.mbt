// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_dialoguenhance.c
// and libavfilter/dialoguenhance_template.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: dialogue enhancement
// from the stereo windowed RDFT spectra, in float or double precision.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn dialog_f_hypot(x : Float, y : Float) -> Float {
  Float::from_double(
    @libavutil.av_hypot(x.to_double(), y.to_double()),
  )
}

///|
fn dialog_f_clip(x : Float, low : Float, high : Float) -> Float {
  if x < low {
    low
  } else if x > high {
    high
  } else {
    x
  }
}

///|
fn dialog_d_clip(x : Double, low : Double, high : Double) -> Double {
  if x < low {
    low
  } else if x > high {
    high
  } else {
    x
  }
}

///|
fn dialog_float(
  samples : Array[Array[Double]],
  original : Double,
  enhance : Double,
  voice : Double,
  sample_rate : Int32,
  length : Int32,
) -> Array[Array[Double]] {
  let fft_size : Int32 = if sample_rate > 100000 {
    8192
  } else if sample_rate > 50000 {
    4096
  } else {
    2048
  }
  let overlap = fft_size / 4
  let offset = fft_size - overlap
  let nb_coeffs = fft_size / 2 + 1
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let half = Float::from_double(0.5)
  let eps = Float::from_double(1.1920928955078125e-7)
  let window = Array::makei(fft_size, n => {
    let arg = Float::from_double(
      3.14159265358979323846 * n.to_double() / (fft_size - 1).to_double(),
    )
    @libavutil.av_sinf(arg)
  })
  let iscale = one /
    (Float::from_int(fft_size) * Float::from_double(1.5))
  let tx_left = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=false,
    len=fft_size,
    scale=one,
  ).unwrap()
  let tx_right = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=false,
    len=fft_size,
    scale=one,
  ).unwrap()
  let itx = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=true,
    len=fft_size,
    scale=iscale,
  ).unwrap()
  let left_in = Array::make(fft_size, zero)
  let right_in = Array::make(fft_size, zero)
  let left_out = Array::make(fft_size, zero)
  let windowed_left = Array::make(fft_size, zero)
  let windowed_right = Array::make(fft_size, zero)
  let windowed_oleft = Array::make(fft_size + 2, zero)
  let windowed_oright = Array::make(fft_size + 2, zero)
  let center = Array::make(fft_size + 2, zero)
  let center_prev = Array::make(fft_size + 2, zero)
  let windowed_pleft = Array::make(fft_size + 2, zero)
  let windowed_pright = Array::make(fft_size + 2, zero)
  let mut prev_vad = zero
  let original_f = Float::from_double(original)
  let enhance_f = Float::from_double(enhance)
  let voice_f = Float::from_double(voice)
  let out_left : Array[Double] = []
  let out_right : Array[Double] = []
  let out_center : Array[Double] = []
  let mut start = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < overlap { remaining } else { overlap }
    // Shift the sliding stereo input and append this hop. A short tail leaves
    // the untouched samples of the previous overlap in place, as upstream.
    for i in 0..<offset {
      left_in[i] = left_in[i + overlap]
      right_in[i] = right_in[i + overlap]
    }
    for i in 0..<nb_samples {
      left_in[offset + i] = Float::from_double(samples[0][start + i])
      right_in[offset + i] = Float::from_double(samples[1][start + i])
    }
    for i in 0..<offset {
      left_out[i] = left_out[i + overlap]
    }
    for i in offset..<fft_size {
      left_out[i] = zero
    }
    for i in 0..<fft_size {
      windowed_left[i] = left_in[i] * window[i]
      windowed_right[i] = right_in[i] * window[i]
    }
    tx_left.run(windowed_oleft, windowed_left)
    tx_right.run(windowed_oright, windowed_right)
    // `get_centere`.
    for i in 0..<nb_coeffs {
      let l_re = windowed_oleft[2 * i]
      let l_im = windowed_oleft[2 * i + 1]
      let r_re = windowed_oright[2 * i]
      let r_im = windowed_oright[2 * i + 1]
      let dl_re = l_re - r_re
      let dl_im = l_im - r_im
      let sl_re = l_re + r_re
      let sl_im = l_im + r_im
      let diff_sq = dl_re * dl_re + dl_im * dl_im
      let sum_sq = sl_re * sl_re + sl_im * sl_im
      let root = Float::from_double(
        (diff_sq / (sum_sq + eps)).to_double().sqrt(),
      )
      let a = half * (one - root)
      center[2 * i] = a * (l_re + r_re)
      center[2 * i + 1] = a * (l_im + r_im)
    }
    // `flux` over the center spectrum.
    let mut fc = zero
    for i in 0..<nb_coeffs {
      let c_re = center[2 * i]
      let c_im = center[2 * i + 1]
      let p_re = center_prev[2 * i]
      let p_im = center_prev[2 * i + 1]
      let d = dialog_f_hypot(c_re, c_im) - dialog_f_hypot(p_re, p_im)
      fc = fc + d * d
    }
    // `fluxlr` over the left/right spectrum differences.
    let mut flr = zero
    for i in 0..<nb_coeffs {
      let c_re = windowed_oleft[2 * i] - windowed_oright[2 * i]
      let c_im = windowed_oleft[2 * i + 1] - windowed_oright[2 * i + 1]
      let p_re = windowed_pleft[2 * i] - windowed_pright[2 * i]
      let p_im = windowed_pleft[2 * i + 1] - windowed_pright[2 * i + 1]
      let d = dialog_f_hypot(c_re, c_im) - dialog_f_hypot(p_re, p_im)
      flr = flr + d * d
    }
    // `calc_vad`.
    let vad_raw = voice_f * (fc / (fc + flr) - half)
    let vad_clipped = dialog_f_clip(vad_raw, zero, one)
    let vad = Float::from_double(
      vad_clipped.to_double() * 0.1 + 0.9 * prev_vad.to_double(),
    )
    prev_vad = vad
    // `memcpy(..., fft_size * sizeof(ftype))`: only the first fft_size
    // elements; the last complex pair stays zero as the reference's.
    for i in 0..<fft_size {
      center_prev[i] = center[i]
      windowed_pleft[i] = windowed_oleft[i]
      windowed_pright[i] = windowed_oright[i]
    }
    // `get_final`.
    for i in 0..<nb_coeffs {
      let c_re = center[2 * i]
      let c_im = center[2 * i + 1]
      let l_re = windowed_oleft[2 * i]
      let l_im = windowed_oleft[2 * i + 1]
      let r_re = windowed_oright[2 * i]
      let r_im = windowed_oright[2 * i + 1]
      let cP = c_re * c_re + c_im * c_im
      let lrP = (l_re - r_re) * (l_re - r_re) +
        (l_im - r_im) * (l_im - r_im)
      let g = cP / (cP + lrP + eps)
      let factor = original_f + vad * g * enhance_f
      center[2 * i] = c_re * factor
      center[2 * i + 1] = c_im * factor
    }
    itx.run(windowed_oleft, center)
    for i in 0..<fft_size {
      left_out[i] = left_out[i] + windowed_oleft[i] * window[i]
    }
    for i in 0..<nb_samples {
      out_left.push(left_in[i].to_double())
      out_right.push(right_in[i].to_double())
      out_center.push(left_out[i].to_double())
    }
    start += nb_samples
  }
  [out_left, out_right, out_center]
}

///|
fn dialog_double(
  samples : Array[Array[Double]],
  original : Double,
  enhance : Double,
  voice : Double,
  sample_rate : Int32,
  length : Int32,
) -> Array[Array[Double]] {
  let fft_size : Int32 = if sample_rate > 100000 {
    8192
  } else if sample_rate > 50000 {
    4096
  } else {
    2048
  }
  let overlap = fft_size / 4
  let offset = fft_size - overlap
  let nb_coeffs = fft_size / 2 + 1
  let zero = 0.0
  let one = 1.0
  let half = 0.5
  let eps = 2.220446049250313e-16
  let window = Array::makei(fft_size, n => {
    @libavutil.av_sin(
      3.14159265358979323846 * n.to_double() / (fft_size - 1).to_double(),
    )
  })
  let iscale = 1.0 /
    (Float::from_int(fft_size) * Float::from_double(1.5)).to_double()
  let tx_left = @libavutil.AvTxDouble::init(
    kind=AvTxDoubleRDFT,
    inv=false,
    len=fft_size,
    scale=one,
  ).unwrap()
  let tx_right = @libavutil.AvTxDouble::init(
    kind=AvTxDoubleRDFT,
    inv=false,
    len=fft_size,
    scale=one,
  ).unwrap()
  let itx = @libavutil.AvTxDouble::init(
    kind=AvTxDoubleRDFT,
    inv=true,
    len=fft_size,
    scale=iscale,
  ).unwrap()
  let left_in = Array::make(fft_size, zero)
  let right_in = Array::make(fft_size, zero)
  let left_out = Array::make(fft_size, zero)
  let windowed_left = Array::make(fft_size, zero)
  let windowed_right = Array::make(fft_size, zero)
  let windowed_oleft = Array::make(fft_size + 2, zero)
  let windowed_oright = Array::make(fft_size + 2, zero)
  let center = Array::make(fft_size + 2, zero)
  let center_prev = Array::make(fft_size + 2, zero)
  let windowed_pleft = Array::make(fft_size + 2, zero)
  let windowed_pright = Array::make(fft_size + 2, zero)
  let mut prev_vad = zero
  let out_left : Array[Double] = []
  let out_right : Array[Double] = []
  let out_center : Array[Double] = []
  let mut start = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < overlap { remaining } else { overlap }
    for i in 0..<offset {
      left_in[i] = left_in[i + overlap]
      right_in[i] = right_in[i + overlap]
    }
    for i in 0..<nb_samples {
      left_in[offset + i] = samples[0][start + i]
      right_in[offset + i] = samples[1][start + i]
    }
    for i in 0..<offset {
      left_out[i] = left_out[i + overlap]
    }
    for i in offset..<fft_size {
      left_out[i] = zero
    }
    for i in 0..<fft_size {
      windowed_left[i] = left_in[i] * window[i]
      windowed_right[i] = right_in[i] * window[i]
    }
    tx_left.run(windowed_oleft, windowed_left)
    tx_right.run(windowed_oright, windowed_right)
    for i in 0..<nb_coeffs {
      let l_re = windowed_oleft[2 * i]
      let l_im = windowed_oleft[2 * i + 1]
      let r_re = windowed_oright[2 * i]
      let r_im = windowed_oright[2 * i + 1]
      let dl_re = l_re - r_re
      let dl_im = l_im - r_im
      let sl_re = l_re + r_re
      let sl_im = l_im + r_im
      let diff_sq = dl_re * dl_re + dl_im * dl_im
      let sum_sq = sl_re * sl_re + sl_im * sl_im
      let root = (diff_sq / (sum_sq + eps)).sqrt()
      let a = half * (one - root)
      center[2 * i] = a * (l_re + r_re)
      center[2 * i + 1] = a * (l_im + r_im)
    }
    let mut fc = zero
    for i in 0..<nb_coeffs {
      let c_re = center[2 * i]
      let c_im = center[2 * i + 1]
      let p_re = center_prev[2 * i]
      let p_im = center_prev[2 * i + 1]
      let d = @libavutil.av_hypot(c_re, c_im) -
        @libavutil.av_hypot(p_re, p_im)
      fc = fc + d * d
    }
    let mut flr = zero
    for i in 0..<nb_coeffs {
      let c_re = windowed_oleft[2 * i] - windowed_oright[2 * i]
      let c_im = windowed_oleft[2 * i + 1] - windowed_oright[2 * i + 1]
      let p_re = windowed_pleft[2 * i] - windowed_pright[2 * i]
      let p_im = windowed_pleft[2 * i + 1] - windowed_pright[2 * i + 1]
      let d = @libavutil.av_hypot(c_re, c_im) -
        @libavutil.av_hypot(p_re, p_im)
      flr = flr + d * d
    }
    let vad_raw = voice * (fc / (fc + flr) - half)
    let vad_clipped = dialog_d_clip(vad_raw, zero, one)
    let vad = vad_clipped * 0.1 + 0.9 * prev_vad
    prev_vad = vad
    for i in 0..<fft_size {
      center_prev[i] = center[i]
      windowed_pleft[i] = windowed_oleft[i]
      windowed_pright[i] = windowed_oright[i]
    }
    for i in 0..<nb_coeffs {
      let c_re = center[2 * i]
      let c_im = center[2 * i + 1]
      let l_re = windowed_oleft[2 * i]
      let l_im = windowed_oleft[2 * i + 1]
      let r_re = windowed_oright[2 * i]
      let r_im = windowed_oright[2 * i + 1]
      let cP = c_re * c_re + c_im * c_im
      let lrP = (l_re - r_re) * (l_re - r_re) +
        (l_im - r_im) * (l_im - r_im)
      let g = cP / (cP + lrP + eps)
      let factor = original + vad * g * enhance
      center[2 * i] = c_re * factor
      center[2 * i + 1] = c_im * factor
    }
    itx.run(windowed_oleft, center)
    for i in 0..<fft_size {
      left_out[i] = left_out[i] + windowed_oleft[i] * window[i]
    }
    for i in 0..<nb_samples {
      out_left.push(left_in[i])
      out_right.push(right_in[i])
      out_center.push(left_out[i])
    }
    start += nb_samples
  }
  [out_left, out_right, out_center]
}

///|
/// Dialogue enhancement (`dialoguenhance`): a stereo input becomes three
/// channels (FL, FR, FC). `single_precision` selects the float path, else
/// the double path. `original`, `enhance` and `voice` are validated against
/// the upstream option ranges.
pub fn audio_dialoguenhance(
  samples : Array[Array[Double]],
  original~ : Double = 1.0,
  enhance~ : Double = 1.0,
  voice~ : Double = 2.0,
  single_precision~ : Bool = true,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 else {
    return Err("dialoguenhance requires stereo PCM")
  }
  guard audio_plane_length(samples) is Some(length) else {
    return Err("dialoguenhance requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("dialoguenhance requires a positive sample rate")
  }
  guard original >= 0.0 && original <= 1.0 &&
    enhance >= 0.0 && enhance <= 3.0 &&
    voice >= 2.0 && voice <= 32.0 else {
    return Err("dialoguenhance options are outside the supported ranges")
  }
  if single_precision {
    Ok(dialog_float(samples, original, enhance, voice, sample_rate, length))
  } else {
    Ok(dialog_double(samples, original, enhance, voice, sample_rate, length))
  }
}
