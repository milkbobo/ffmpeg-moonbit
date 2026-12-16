// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_apsyclip.c.
// Copyright (c) 2014 - 2021 Jason Jang
// Copyright (c) 2021 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: psychoacoustic
// clipping with masking spread tables and iterative clipping filtering.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn apsyclip_absf(x : Float) -> Float {
  if x < Float::from_double(0.0) {
    -x
  } else {
    x
  }
}

///|
fn apsyclip_hypotf(x : Float, y : Float) -> Float {
  Float::from_double(
    @libavutil.av_hypot(x.to_double(), y.to_double()),
  )
}

///|
fn apsyclip_log2(x : Int32) -> Int32 {
  let mut v = x
  let mut n : Int32 = 0
  while v > 1 {
    v = v / 2
    n += 1
  }
  n
}

///|
fn apsyclip_r2c(buffer : Array[Float], size : Int32) -> Unit {
  let mut i = size - 1
  while i >= 0 {
    buffer[2 * i] = buffer[i]
    i -= 1
  }
  i = size - 1
  while i >= 0 {
    buffer[2 * i + 1] = Float::from_double(0.0)
    i -= 1
  }
}

///|
fn apsyclip_c2r(buffer : Array[Float], size : Int32) -> Unit {
  for i in 0..<size {
    buffer[i] = buffer[2 * i]
  }
  for i in 0..<size {
    buffer[i + size] = Float::from_double(0.0)
  }
}

///|
priv struct ApsyClipChannel {
  fft : @libavutil.AvTxFloat
  ifft : @libavutil.AvTxFloat
  in_frame : Array[Float]
  out_dist : Array[Float]
  windowed : Array[Float]
  clipping_delta : Array[Float]
  spectrum : Array[Float]
  mask_curve : Array[Float]
  in_buffer : Array[Float]
}

///|
priv struct ApsyClipTables {
  margin_curve : Array[Float]
  spread_table : Array[Float]
  range_start : Array[Int32]
  range_end : Array[Int32]
  table_index : Array[Int32]
  num_psy_bins : Int32
}

///|
fn apsyclip_set_margin_curve(
  margin_curve : Array[Float],
  fft_size : Int32,
  sample_rate : Int32,
) -> Unit {
  let points : Array[(Int32, Int32)] = [
    (0, 14), (125, 14), (250, 16), (500, 18), (1000, 20), (2000, 20),
    (4000, 20), (8000, 17), (16000, 14), (20000, -10),
  ]
  let num_points = 10
  let mut j : Int32 = 0
  margin_curve[0] = Float::from_int(points[0].1)
  for i in 0..<(num_points - 1) {
    while j < fft_size / 2 + 1 &&
      j * sample_rate / fft_size < points[i + 1].0 {
      let bin_hz = j * sample_rate / fft_size
      let value = points[i].1 +
        (bin_hz - points[i].0) * (points[i + 1].1 - points[i].1) /
        (points[i + 1].0 - points[i].0)
      margin_curve[j] = Float::from_int(value)
      j += 1
    }
  }
  while j < fft_size / 2 + 1 {
    margin_curve[j] = Float::from_int(points[num_points - 1].1)
    j += 1
  }
  for j in 0..<(fft_size / 2 + 1) {
    margin_curve[j] = @libavutil.av_powf(
      Float::from_double(10.0),
      margin_curve[j] / Float::from_double(20.0),
    )
  }
}

///|
fn apsyclip_generate_spread_table(
  num_psy_bins : Int32,
  margin_curve : Array[Float],
) -> ApsyClipTables {
  let zero = Float::from_double(0.0)
  let rows = apsyclip_log2(num_psy_bins) * 2
  let spread_table = Array::make(rows * num_psy_bins, zero)
  let range_start = Array::make(rows, 0)
  let range_end = Array::make(rows, 0)
  let table_index = Array::make(num_psy_bins, 0)
  let mut ti : Int32 = 0
  let mut bin : Int32 = 0
  let mut increment : Int32 = 1
  while bin < num_psy_bins {
    let mut sum = zero
    let base_idx = ti * num_psy_bins
    let start_bin = bin * 3 / 4
    let end_raw = ((bin + 1) * 4 + 2) / 3
    let end_bin = if end_raw < num_psy_bins { end_raw } else { num_psy_bins }
    for j in start_bin..<end_bin {
      let ratio = (Float::from_int(j) + Float::from_double(0.5)) /
        (Float::from_int(bin) + Float::from_double(0.5))
      let log_value = @libavutil.av_logf(ratio)
      let rel_idx_log = if log_value < zero {
        -log_value
      } else {
        log_value
      }
      let value = if j >= bin {
        @libavutil.av_expf(-rel_idx_log * Float::from_double(40.0))
      } else {
        @libavutil.av_expf(-rel_idx_log * Float::from_double(80.0))
      }
      sum = sum + value
      spread_table[base_idx + num_psy_bins / 2 + j - bin] = value
    }
    for j in start_bin..<end_bin {
      let idx = base_idx + num_psy_bins / 2 + j - bin
      spread_table[idx] = spread_table[idx] / sum
    }
    range_start[ti] = start_bin - bin
    range_end[ti] = end_bin - bin
    let next_bin = if bin <= 1 {
      bin + 1
    } else {
      if (bin & (bin - 1)) == 0 {
        increment = bin / 2
      }
      bin + increment
    }
    for i in bin..<next_bin {
      table_index[i] = ti
    }
    bin = next_bin
    ti += 1
  }
  {
    margin_curve,
    spread_table,
    range_start,
    range_end,
    table_index,
    num_psy_bins,
  }
}

///|
fn apsyclip_calculate_mask_curve(
  tables : ApsyClipTables,
  fft_size : Int32,
  spectrum : Array[Float],
  mask_curve : Array[Float],
) -> Unit {
  let zero = Float::from_double(0.0)
  for i in 0..<(fft_size / 2 + 1) {
    mask_curve[i] = zero
  }
  for i in 0..<tables.num_psy_bins {
    let magnitude = if i == 0 {
      apsyclip_absf(spectrum[0])
    } else if i == fft_size / 2 {
      apsyclip_absf(spectrum[fft_size])
    } else {
      apsyclip_hypotf(spectrum[2 * i], spectrum[2 * i + 1]) *
      Float::from_double(2.0)
    }
    let table_idx = tables.table_index[i]
    let range0 = tables.range_start[table_idx]
    let range1 = tables.range_end[table_idx]
    let base_idx = table_idx * tables.num_psy_bins
    let start_bin = if i + range0 > 0 { i + range0 } else { 0 }
    let end_raw = i + range1
    let end_bin = if end_raw < tables.num_psy_bins {
      end_raw
    } else {
      tables.num_psy_bins
    }
    for j in start_bin..<end_bin {
      let idx = base_idx + tables.num_psy_bins / 2 + j - i
      mask_curve[j] = mask_curve[j] + tables.spread_table[idx] * magnitude
    }
  }
  for i in tables.num_psy_bins..<(fft_size / 2 + 1) {
    let magnitude = if i == fft_size / 2 {
      apsyclip_absf(spectrum[fft_size])
    } else {
      apsyclip_hypotf(spectrum[2 * i], spectrum[2 * i + 1]) *
      Float::from_double(2.0)
    }
    mask_curve[i] = magnitude
  }
  for i in 0..<(fft_size / 2 + 1) {
    mask_curve[i] = mask_curve[i] / tables.margin_curve[i]
  }
}

///|
fn apsyclip_clip_to_window(
  window : Array[Float],
  clip_level : Double,
  fft_size : Int32,
  windowed_frame : Array[Float],
  clipping_delta : Array[Float],
  delta_boost : Float,
) -> Unit {
  for i in 0..<fft_size {
    let limit = Float::from_double(clip_level * window[i].to_double())
    let effective_value = windowed_frame[i] + clipping_delta[i]
    if effective_value > limit {
      clipping_delta[i] = clipping_delta[i] +
      (limit - effective_value) * delta_boost
    } else if effective_value < -limit {
      clipping_delta[i] = clipping_delta[i] +
      (-limit - effective_value) * delta_boost
    }
  }
}

///|
fn apsyclip_limit_clip_spectrum(
  fft_size : Int32,
  clip_spectrum : Array[Float],
  mask_curve : Array[Float],
) -> Unit {
  let one = Float::from_double(1.0)
  let two = Float::from_double(2.0)
  let mut relative_distortion_level = apsyclip_absf(clip_spectrum[0]) /
    mask_curve[0]
  if relative_distortion_level > one {
    clip_spectrum[0] = clip_spectrum[0] / relative_distortion_level
  }
  for i in 1..<(fft_size / 2) {
    let real = clip_spectrum[i * 2]
    let imag = clip_spectrum[i * 2 + 1]
    relative_distortion_level = apsyclip_hypotf(real, imag) * two /
      mask_curve[i]
    if relative_distortion_level > one {
      clip_spectrum[i * 2] = clip_spectrum[i * 2] /
        relative_distortion_level
      clip_spectrum[i * 2 + 1] = clip_spectrum[i * 2 + 1] /
        relative_distortion_level
      let mirror = fft_size * 2 - i * 2
      clip_spectrum[mirror] = clip_spectrum[mirror] /
        relative_distortion_level
      clip_spectrum[mirror + 1] = clip_spectrum[mirror + 1] /
        relative_distortion_level
    }
  }
  relative_distortion_level = apsyclip_absf(clip_spectrum[fft_size]) /
    mask_curve[fft_size / 2]
  if relative_distortion_level > one {
    clip_spectrum[fft_size] = clip_spectrum[fft_size] /
      relative_distortion_level
  }
}

///|
/// Apply the psychoacoustic clipper (`apsyclip`). The result has the same
/// length as the input. A short final hop is zero-padded in the analysis
/// buffer.
pub fn audio_apsyclip(
  samples : Array[Array[Double]],
  level_in~ : Double = 1.0,
  level_out~ : Double = 1.0,
  clip~ : Double = 1.0,
  diff_only~ : Bool = false,
  adaptive~ : Double = 0.5,
  iterations~ : Int32 = 10,
  auto_level~ : Bool = false,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("apsyclip requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("apsyclip requires a positive sample rate")
  }
  guard level_in >= 0.015625 && level_in <= 64.0 &&
    level_out >= 0.015625 && level_out <= 64.0 &&
    clip >= 0.015625 && clip <= 1.0 &&
    adaptive >= 0.0 && adaptive <= 1.0 &&
    iterations >= 1 && iterations <= 20 else {
    return Err("apsyclip options are outside the supported ranges")
  }
  let fft_size : Int32 = if sample_rate > 100000 {
    1024
  } else if sample_rate > 50000 {
    512
  } else {
    256
  }
  let overlap = fft_size / 4
  let num_psy_bins : Int32 = if sample_rate <= 50000 {
    fft_size / 2
  } else if sample_rate <= 100000 {
    fft_size / 4
  } else {
    fft_size / 8
  }
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let half = Float::from_double(0.5)
  let two = Float::from_double(2.0)
  let window = Array::makei(fft_size, i => {
    let arg = Float::from_double(
      2.0 * 3.14159265358979323846 * i.to_double() / fft_size.to_double(),
    )
    half * (one - @libavutil.av_cosf(arg))
  })
  let inv_window = Array::makei(fft_size, i => {
    let value = window[i]
    if value > Float::from_double(0.1) {
      one / value
    } else {
      zero
    }
  })
  let margin_curve = Array::make(fft_size / 2 + 1, zero)
  apsyclip_set_margin_curve(margin_curve, fft_size, sample_rate)
  let tables = apsyclip_generate_spread_table(num_psy_bins, margin_curve)
  let clip_level_inv = Float::from_double(1.0 / clip)
  let level_out_f = Float::from_double(level_out)
  let nb_channels = samples.length()
  let states = Array::makei(nb_channels, _ => {
    {
      fft: @libavutil.AvTxFloat::init(
        kind=AvTxFFT,
        inv=false,
        len=fft_size,
      ).unwrap(),
      ifft: @libavutil.AvTxFloat::init(
        kind=AvTxFFT,
        inv=true,
        len=fft_size,
      ).unwrap(),
      in_frame: Array::make(fft_size, zero),
      out_dist: Array::make(fft_size, zero),
      windowed: Array::make(fft_size * 2, zero),
      clipping_delta: Array::make(fft_size * 2, zero),
      spectrum: Array::make(fft_size * 2, zero),
      mask_curve: Array::make(fft_size / 2 + 1, zero),
      in_buffer: Array::make(overlap, zero),
    }
  })
  let outputs = Array::makei(nb_channels, _ => {
    let plane : Array[Double] = []
    plane
  })
  let mut start : Int32 = 0
  while start < length {
    let remaining = length - start
    let nb_samples = if remaining < overlap { remaining } else { overlap }
    for ch in 0..<nb_channels {
      let state = states[ch]
      for i in 0..<overlap {
        let value = if i < nb_samples {
          Float::from_double(samples[ch][start + i])
        } else {
          zero
        }
        state.in_buffer[i] = Float::from_double(
          value.to_double() * level_in,
        )
      }
      // `feed`.
      let keep = fft_size - overlap
      for i in 0..<keep {
        state.in_frame[i] = state.in_frame[i + overlap]
        state.out_dist[i] = state.out_dist[i + overlap]
      }
      for i in 0..<overlap {
        state.in_frame[keep + i] = state.in_buffer[i]
        state.out_dist[keep + i] = zero
      }
      for i in 0..<fft_size {
        state.windowed[i] = state.in_frame[i] * window[i]
      }
      apsyclip_r2c(state.windowed, fft_size)
      state.fft.run(state.spectrum, state.windowed)
      apsyclip_c2r(state.windowed, fft_size)
      apsyclip_calculate_mask_curve(
        tables,
        fft_size,
        state.spectrum,
        state.mask_curve,
      )
      let mut orig_peak = zero
      for i in 0..<fft_size {
        let v = apsyclip_absf(state.windowed[i] * inv_window[i])
        if v > orig_peak {
          orig_peak = v
        }
      }
      orig_peak = orig_peak * clip_level_inv
      let mut peak = orig_peak
      for i in 0..<(fft_size * 2) {
        state.clipping_delta[i] = zero
      }
      for iter in 0..<iterations {
        let mut mask_curve_shift = Float::from_double(1.122)
        let mut delta_boost = one
        if iter >= iterations - iterations / 3 {
          if peak < two {
            delta_boost = two
          }
        }
        apsyclip_clip_to_window(
          window,
          clip,
          fft_size,
          state.windowed,
          state.clipping_delta,
          delta_boost,
        )
        apsyclip_r2c(state.clipping_delta, fft_size)
        state.fft.run(state.spectrum, state.clipping_delta)
        apsyclip_limit_clip_spectrum(
          fft_size,
          state.spectrum,
          state.mask_curve,
        )
        state.ifft.run(state.clipping_delta, state.spectrum)
        apsyclip_c2r(state.clipping_delta, fft_size)
        for j in 0..<fft_size {
          state.clipping_delta[j] = state.clipping_delta[j] /
            Float::from_int(fft_size)
        }
        peak = zero
        for j in 0..<fft_size {
          let v = apsyclip_absf(
            (state.windowed[j] + state.clipping_delta[j]) * inv_window[j],
          )
          if v > peak {
            peak = v
          }
        }
        peak = peak * clip_level_inv
        if orig_peak > one && peak > one {
          let diff_achieved = orig_peak - peak
          if iter + 1 < iterations - iterations / 3 && diff_achieved > zero {
            let diff_needed = orig_peak - one
            let mut diff_ratio = diff_needed / diff_achieved
            if peak < diff_ratio {
              diff_ratio = peak
            }
            if diff_ratio > mask_curve_shift {
              mask_curve_shift = diff_ratio
            }
          } else if peak > mask_curve_shift {
            mask_curve_shift = peak
          }
        }
        mask_curve_shift = Float::from_double(
          1.0 + (mask_curve_shift - one).to_double() * adaptive,
        )
        for j in 0..<(fft_size / 2 + 1) {
          state.mask_curve[j] = state.mask_curve[j] * mask_curve_shift
        }
      }
      for i in 0..<fft_size {
        state.out_dist[i] = state.out_dist[i] +
        state.clipping_delta[i] * window[i]
      }
      for i in 0..<nb_samples {
        let mut out = state.out_dist[i] / Float::from_double(1.5)
        if !diff_only {
          out = out + state.in_frame[i]
        }
        if auto_level {
          out = out * clip_level_inv
        }
        out = out * level_out_f
        outputs[ch].push(out.to_double())
      }
    }
    start += nb_samples
  }
  Ok(outputs)
}
