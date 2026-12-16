// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_firequalizer.c.
// Copyright (c) 2016 Muhammad Faiz <mfcc64@gmail.com>
// MoonBit port by the project contributors, 2026-12-15: FIR equalizer with
// gain expressions, gain-entry interpolation, linear/minimum phase kernels
// and overlap-add float RDFT/FFT convolution.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
#derive(Eq, Debug)
pub(all) enum FirequalizerWindow {
  FQ_WFUNC_RECTANGULAR
  FQ_WFUNC_HANN
  FQ_WFUNC_HAMMING
  FQ_WFUNC_BLACKMAN
  FQ_WFUNC_NUTTALL3
  FQ_WFUNC_MNUTTALL3
  FQ_WFUNC_NUTTALL
  FQ_WFUNC_BNUTTALL
  FQ_WFUNC_BHARRIS
  FQ_WFUNC_TUKEY
}

///|
#derive(Eq, Debug)
pub(all) enum FirequalizerScale {
  FQ_SCALE_LINLIN
  FQ_SCALE_LINLOG
  FQ_SCALE_LOGLIN
  FQ_SCALE_LOGLOG
}

///|
fn fireq_abs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn fireq_channel_from_index(layout : UInt32, index : Int) -> Double {
  let mut seen = 0
  for bit in 0..<32 {
    if ((layout >> bit) & 1U) != 0U {
      if seen == index {
        return bit.to_double()
      }
      seen += 1
    }
  }
  -1.0
}

///|
fn fireq_window_value(wfunc : FirequalizerWindow, u : Double) -> Double {
  let pi = 3.14159265358979323846
  match wfunc {
    FQ_WFUNC_RECTANGULAR => 1.0
    FQ_WFUNC_HANN => 0.5 + 0.5 * @libavutil.av_cos(u)
    FQ_WFUNC_HAMMING => 0.53836 + 0.46164 * @libavutil.av_cos(u)
    FQ_WFUNC_BLACKMAN =>
      0.42 + 0.5 * @libavutil.av_cos(u) + 0.08 * @libavutil.av_cos(2.0 * u)
    FQ_WFUNC_NUTTALL3 =>
      0.40897 + 0.5 * @libavutil.av_cos(u) +
      0.09103 * @libavutil.av_cos(2.0 * u)
    FQ_WFUNC_MNUTTALL3 =>
      0.4243801 + 0.4973406 * @libavutil.av_cos(u) +
      0.0782793 * @libavutil.av_cos(2.0 * u)
    FQ_WFUNC_NUTTALL =>
      0.355768 + 0.487396 * @libavutil.av_cos(u) +
      0.144232 * @libavutil.av_cos(2.0 * u) +
      0.012604 * @libavutil.av_cos(3.0 * u)
    FQ_WFUNC_BNUTTALL =>
      0.3635819 + 0.4891775 * @libavutil.av_cos(u) +
      0.1365995 * @libavutil.av_cos(2.0 * u) +
      0.0106411 * @libavutil.av_cos(3.0 * u)
    FQ_WFUNC_BHARRIS =>
      0.35875 + 0.48829 * @libavutil.av_cos(u) +
      0.14128 * @libavutil.av_cos(2.0 * u) +
      0.01168 * @libavutil.av_cos(3.0 * u)
    FQ_WFUNC_TUKEY =>
      if u <= 0.5 * pi {
        1.0
      } else {
        0.5 + 0.5 * @libavutil.av_cos(2.0 * u - pi)
      }
  }
}

///|
fn fireq_gain_interpolate(
  freq : Double,
  entry_freqs : Array[Double],
  entry_gains : Array[Double],
) -> Double {
  if freq != freq {
    return freq
  }
  let nb = entry_freqs.length()
  if nb == 0 {
    return 0.0
  }
  if freq <= entry_freqs[0] {
    return entry_gains[0]
  }
  if freq >= entry_freqs[nb - 1] {
    return entry_gains[nb - 1]
  }
  let mut i = 0
  while i + 1 < nb && freq > entry_freqs[i + 1] {
    i += 1
  }
  let d = entry_freqs[i + 1] - entry_freqs[i]
  let d0 = freq - entry_freqs[i]
  let d1 = entry_freqs[i + 1] - freq
  if d0 != 0.0 && d1 != 0.0 {
    (d0 * entry_gains[i + 1] + d1 * entry_gains[i]) / d
  } else if d0 != 0.0 {
    entry_gains[i + 1]
  } else {
    entry_gains[i]
  }
}

///|
fn fireq_cubic_interpolate(
  freq : Double,
  entry_freqs : Array[Double],
  entry_gains : Array[Double],
) -> Double {
  let nb = entry_freqs.length()
  if nb == 0 {
    return 0.0
  }
  if freq <= entry_freqs[0] {
    return entry_gains[0]
  }
  if freq >= entry_freqs[nb - 1] {
    return entry_gains[nb - 1]
  }
  if nb == 1 {
    return entry_gains[0]
  }
  let mut i = 0
  while i + 1 < nb && freq > entry_freqs[i + 1] {
    i += 1
  }
  let unit = entry_freqs[i + 1] - entry_freqs[i]
  let mut m0 = if i > 0 {
    unit * (entry_gains[i] - entry_gains[i - 1]) /
    (entry_freqs[i] - entry_freqs[i - 1])
  } else {
    0.0
  }
  let mut m1 = entry_gains[i + 1] - entry_gains[i]
  let m2 = if i < nb - 2 {
    unit * (entry_gains[i + 2] - entry_gains[i + 1]) /
    (entry_freqs[i + 2] - entry_freqs[i + 1])
  } else {
    0.0
  }
  let mut msum = fireq_abs(m0) + fireq_abs(m1)
  m0 = if msum > 0.0 {
    (fireq_abs(m0) * m1 + fireq_abs(m1) * m0) / msum
  } else {
    0.0
  }
  msum = fireq_abs(m1) + fireq_abs(m2)
  m1 = if msum > 0.0 {
    (fireq_abs(m1) * m2 + fireq_abs(m2) * m1) / msum
  } else {
    0.0
  }
  let d = entry_gains[i]
  let c = m0
  let b = 3.0 * entry_gains[i + 1] - m1 - 2.0 * c - 3.0 * d
  let a = entry_gains[i + 1] - b - c - d
  let x = (freq - entry_freqs[i]) / unit
  let x2 = x * x
  let x3 = x2 * x
  a * x3 + b * x2 + c * x + d
}

///|
fn fireq_generate_min_phase_kernel(
  rdft_buf : Array[Float],
  fir_len : Int32,
  rdft_len : Int32,
  cepstrum_len : Int32,
  cep_rdft : @libavutil.AvTxFloat,
  cep_irdft : @libavutil.AvTxFloat,
  cep_buf : Array[Float],
  cep_tbuf : Array[Float],
) -> Unit {
  let zero = Float::from_double(0.0)
  let two = Float::from_double(2.0)
  let rdft_half = rdft_len / 2
  let norm = 2.0 / cepstrum_len.to_double()
  let minval = 1.0e-7 / rdft_len.to_double()
  for i in 0..<cepstrum_len {
    cep_buf[i] = zero
  }
  for i in 0..<(cepstrum_len + 2) {
    cep_tbuf[i] = zero
  }
  for i in 0..<rdft_half {
    cep_buf[i] = rdft_buf[i]
  }
  for i in 0..<rdft_half {
    cep_buf[cepstrum_len - rdft_half + i] = rdft_buf[rdft_half + i]
  }
  cep_rdft.run(cep_tbuf, cep_buf)
  let mut k = 0
  while k < cepstrum_len + 2 {
    let v = cep_tbuf[k].to_double()
    let m = if v > minval { v } else { minval }
    cep_tbuf[k] = Float::from_double(@libavutil.av_log(m))
    cep_tbuf[k + 1] = zero
    k += 2
  }
  cep_irdft.run(cep_buf, cep_tbuf)
  for i in (cepstrum_len / 2 + 1)..<cepstrum_len {
    cep_buf[i] = zero
  }
  for i in 1..=(cepstrum_len / 2) {
    cep_buf[i] = cep_buf[i] * two
  }
  cep_rdft.run(cep_tbuf, cep_buf)
  k = 0
  while k < cepstrum_len + 2 {
    let mag = @libavutil.av_exp(cep_tbuf[k].to_double() * norm) * norm
    let ph = cep_tbuf[k + 1].to_double() * norm
    cep_tbuf[k] = Float::from_double(mag * @libavutil.av_cos(ph))
    cep_tbuf[k + 1] = Float::from_double(mag * @libavutil.av_sin(ph))
    k += 2
  }
  cep_irdft.run(cep_buf, cep_tbuf)
  for i in 0..<rdft_len {
    rdft_buf[i] = zero
  }
  for i in 0..<fir_len {
    rdft_buf[i] = cep_buf[i]
  }
}

///|
fn fireq_generate_kernel(
  sample_rate : Int32,
  channels : Int,
  layout : UInt32,
  fir_len : Int32,
  rdft_len : Int32,
  analysis_len : Int32,
  wfunc : FirequalizerWindow,
  scale_mode : FirequalizerScale,
  multi : Bool,
  min_phase : Bool,
  cepstrum_len : Int32,
  gain : String,
  gain_entry : String,
  rdft : @libavutil.AvTxFloat,
  analysis_irdft : @libavutil.AvTxFloat,
  cep_rdft : @libavutil.AvTxFloat?,
  cep_irdft : @libavutil.AvTxFloat?,
) -> Result[Array[Array[Float]], String] {
  let zero = Float::from_double(0.0)
  let entry_freqs : Array[Double] = []
  let entry_gains : Array[Double] = []
  let entry_errors : Array[String] = []
  let entry_cb = fn(
    _index : Int32,
    freq : Double,
    gain_value : Double,
  ) -> Double {
    if entry_errors.length() > 0 {
      return 0.0
    }
    if entry_freqs.length() >= 4096 {
      entry_errors.push("entry table overflow.")
      return 0.0
    }
    if freq != freq {
      entry_errors.push("nan frequency.")
      return 0.0
    }
    let nb = entry_freqs.length()
    if nb > 0 && freq <= entry_freqs[nb - 1] {
      entry_errors.push("unsorted frequency.")
      return 0.0
    }
    entry_freqs.push(freq)
    entry_gains.push(gain_value)
    0.0
  }
  if gain_entry != "" {
    let parsed_entry = match
      @libavutil.av_expr_parse(gain_entry, func2_names=["entry"]) {
      Ok(expr) => expr
      Err(message) => return Err(message)
    }
    ignore(parsed_entry.eval([], func2=entry_cb))
    if entry_errors.length() > 0 {
      return Err(entry_errors[0])
    }
  }
  let gain_expr = match
    @libavutil.av_expr_parse(
      gain,
      const_names=["f", "sr", "ch", "chid", "chs", "chlayout"],
      func1_names=["gain_interpolate", "cubic_interpolate"],
    ) {
    Ok(expr) => expr
    Err(message) => return Err(message)
  }
  let gain_cb = fn(index : Int32, x : Double) -> Double {
    if index == 0 {
      fireq_gain_interpolate(x, entry_freqs, entry_gains)
    } else {
      fireq_cubic_interpolate(x, entry_freqs, entry_gains)
    }
  }
  let xlog = scale_mode is FQ_SCALE_LOGLIN || scale_mode is FQ_SCALE_LOGLOG
  let ylog = scale_mode is FQ_SCALE_LINLOG || scale_mode is FQ_SCALE_LOGLOG
  let vars = Array::make(6, 0.0)
  vars[1] = sample_rate.to_double()
  vars[4] = channels.to_double()
  vars[5] = layout.to_double()
  let analysis_tbuf = Array::make(analysis_len + 2, zero)
  let analysis_buf = Array::make(analysis_len + 2, zero)
  let rdft_tbuf = Array::make(rdft_len, zero)
  let nb_kernels = if multi { channels } else { 1 }
  let kernel_blocks : Array[Array[Float]] = Array::makei(
    nb_kernels,
    _ => Array::make(2 * rdft_len, zero),
  )
  let center = fir_len / 2
  let pi = 3.14159265358979323846
  for ch in 0..<nb_kernels {
    vars[2] = ch.to_double()
    vars[3] = fireq_channel_from_index(layout, ch)
    let mut k = 0
    while k <= analysis_len / 2 {
      let mut fval = k.to_double() *
        (sample_rate.to_double() / analysis_len.to_double())
      if xlog {
        fval = @libavutil.av_log2_double(0.05 * fval)
      }
      vars[0] = fval
      let result = gain_expr.eval(vars, func1=gain_cb)
      let value = if ylog {
        @libavutil.av_pow(10.0, 0.05 * result)
      } else if min_phase {
        fireq_abs(result)
      } else {
        result
      }
      analysis_tbuf[2 * k] = Float::from_double(value)
      analysis_tbuf[2 * k + 1] = zero
      k += 1
    }
    analysis_irdft.run(analysis_buf, analysis_tbuf)
    for k in 0..=center {
      let u = k.to_double() * (pi / center.to_double())
      let win = fireq_window_value(wfunc, u)
      let factor = (2.0 / analysis_len.to_double()) *
        (2.0 / rdft_len.to_double()) *
        win
      analysis_buf[k] = Float::from_double(
        analysis_buf[k].to_double() * factor,
      )
      if k != 0 {
        analysis_buf[analysis_len - k] = analysis_buf[k]
      }
    }
    for i in (center + 1)..<(center + 1 + analysis_len - fir_len) {
      analysis_buf[i] = zero
    }
    let half = rdft_len / 2
    for i in 0..<half {
      rdft_tbuf[i] = analysis_buf[i]
    }
    for i in 0..<half {
      rdft_tbuf[half + i] = analysis_buf[analysis_len - half + i]
    }
    if min_phase {
      fireq_generate_min_phase_kernel(
        rdft_tbuf,
        fir_len,
        rdft_len,
        cepstrum_len,
        cep_rdft.unwrap(),
        cep_irdft.unwrap(),
        Array::make(cepstrum_len, zero),
        Array::make(cepstrum_len + 2, zero),
      )
    }
    let kernel = kernel_blocks[ch]
    rdft.run(kernel, rdft_tbuf)
    for i in 0..<(rdft_len + 2) {
      let v = kernel[i].to_double()
      if !v.is_finite() {
        return Err("filter kernel contains nan or infinity.")
      }
    }
    if !min_phase {
      for i in 0..=(rdft_len / 2) {
        kernel[i] = kernel[2 * i]
      }
    }
  }
  Ok(kernel_blocks)
}

///|
fn fireq_fast_convolute(
  rdft_len : Int32,
  fir_len : Int32,
  nsamples_max : Int32,
  rdft : @libavutil.AvTxFloat,
  irdft : @libavutil.AvTxFloat,
  kernel : Array[Float],
  conv_buf : Array[Float],
  buf_idx : Array[Int32],
  overlap_idx : Array[Int32],
  idx_ch : Int,
  data : Array[Float],
  start : Int32,
  nsamples : Int32,
  time_buf : Array[Float],
  tx_buf : Array[Float],
) -> Unit {
  let zero = Float::from_double(0.0)
  if nsamples <= nsamples_max {
    let center = fir_len / 2
    let buf_id = buf_idx[idx_ch]
    let slot = buf_id.to_int() * rdft_len.to_int()
    let old_overlap = overlap_idx[idx_ch]
    let other = (1 - buf_id).to_int() * rdft_len.to_int() +
      old_overlap.to_int()
    for i in 0..<center {
      time_buf[i.to_int()] = zero
    }
    for i in 0..<nsamples {
      time_buf[(center + i).to_int()] = data[(start + i).to_int()]
    }
    for i in (center + nsamples)..<rdft_len {
      time_buf[i.to_int()] = zero
    }
    rdft.run(tx_buf, time_buf)
    for k in 0..=(rdft_len / 2) {
      let x = kernel[k.to_int()]
      tx_buf[(2 * k).to_int()] = tx_buf[(2 * k).to_int()] * x
      tx_buf[(2 * k + 1).to_int()] = tx_buf[(2 * k + 1).to_int()] * x
    }
    irdft.run(time_buf, tx_buf)
    let limit = rdft_len.to_int() - old_overlap.to_int()
    for k in 0..<limit {
      time_buf[k] = time_buf[k] + conv_buf[other + k]
    }
    for k in 0..<rdft_len.to_int() {
      conv_buf[slot + k] = time_buf[k]
    }
    for k in 0..<nsamples {
      data[(start + k).to_int()] = time_buf[k.to_int()]
    }
    buf_idx[idx_ch] = 1 - buf_id
    overlap_idx[idx_ch] = nsamples
  } else {
    let mut pos = start
    let mut remaining = nsamples
    while remaining > nsamples_max * 2 {
      fireq_fast_convolute(
        rdft_len,
        fir_len,
        nsamples_max,
        rdft,
        irdft,
        kernel,
        conv_buf,
        buf_idx,
        overlap_idx,
        idx_ch,
        data,
        pos,
        nsamples_max,
        time_buf,
        tx_buf,
      )
      pos += nsamples_max
      remaining -= nsamples_max
    }
    let half = remaining / 2
    fireq_fast_convolute(
      rdft_len,
      fir_len,
      nsamples_max,
      rdft,
      irdft,
      kernel,
      conv_buf,
      buf_idx,
      overlap_idx,
      idx_ch,
      data,
      pos,
      half,
      time_buf,
      tx_buf,
    )
    fireq_fast_convolute(
      rdft_len,
      fir_len,
      nsamples_max,
      rdft,
      irdft,
      kernel,
      conv_buf,
      buf_idx,
      overlap_idx,
      idx_ch,
      data,
      pos + half,
      remaining - half,
      time_buf,
      tx_buf,
    )
  }
}

///|
fn fireq_fast_convolute_nonlinear(
  rdft_len : Int32,
  fir_len : Int32,
  nsamples_max : Int32,
  rdft : @libavutil.AvTxFloat,
  irdft : @libavutil.AvTxFloat,
  kernel : Array[Float],
  conv_buf : Array[Float],
  buf_idx : Array[Int32],
  overlap_idx : Array[Int32],
  idx_ch : Int,
  data : Array[Float],
  start : Int32,
  nsamples : Int32,
  time_buf : Array[Float],
  tx_buf : Array[Float],
) -> Unit {
  let zero = Float::from_double(0.0)
  if nsamples <= nsamples_max {
    let buf_id = buf_idx[idx_ch]
    let slot = buf_id.to_int() * rdft_len.to_int()
    let old_overlap = overlap_idx[idx_ch]
    let other = (1 - buf_id).to_int() * rdft_len.to_int() +
      old_overlap.to_int()
    for i in 0..<nsamples {
      time_buf[i.to_int()] = data[(start + i).to_int()]
    }
    for i in nsamples..<rdft_len {
      time_buf[i.to_int()] = zero
    }
    rdft.run(tx_buf, time_buf)
    let mut k = 0
    while k < rdft_len + 2 {
      let ki = k.to_int()
      let re = tx_buf[ki] * kernel[ki] -
        tx_buf[ki + 1] * kernel[ki + 1]
      let im = tx_buf[ki] * kernel[ki + 1] +
        tx_buf[ki + 1] * kernel[ki]
      tx_buf[ki] = re
      tx_buf[ki + 1] = im
      k += 2
    }
    irdft.run(time_buf, tx_buf)
    let limit = rdft_len.to_int() - old_overlap.to_int()
    for k in 0..<limit {
      time_buf[k] = time_buf[k] + conv_buf[other + k]
    }
    for k in 0..<rdft_len.to_int() {
      conv_buf[slot + k] = time_buf[k]
    }
    for k in 0..<nsamples {
      data[(start + k).to_int()] = time_buf[k.to_int()]
    }
    buf_idx[idx_ch] = 1 - buf_id
    overlap_idx[idx_ch] = nsamples
  } else {
    let mut pos = start
    let mut remaining = nsamples
    while remaining > nsamples_max * 2 {
      fireq_fast_convolute_nonlinear(
        rdft_len,
        fir_len,
        nsamples_max,
        rdft,
        irdft,
        kernel,
        conv_buf,
        buf_idx,
        overlap_idx,
        idx_ch,
        data,
        pos,
        nsamples_max,
        time_buf,
        tx_buf,
      )
      pos += nsamples_max
      remaining -= nsamples_max
    }
    let half = remaining / 2
    fireq_fast_convolute_nonlinear(
      rdft_len,
      fir_len,
      nsamples_max,
      rdft,
      irdft,
      kernel,
      conv_buf,
      buf_idx,
      overlap_idx,
      idx_ch,
      data,
      pos,
      half,
      time_buf,
      tx_buf,
    )
    fireq_fast_convolute_nonlinear(
      rdft_len,
      fir_len,
      nsamples_max,
      rdft,
      irdft,
      kernel,
      conv_buf,
      buf_idx,
      overlap_idx,
      idx_ch,
      data,
      pos + half,
      remaining - half,
      time_buf,
      tx_buf,
    )
  }
}

///|
fn fireq_fast_convolute2(
  rdft_len : Int32,
  fir_len : Int32,
  nsamples_max : Int32,
  fft : @libavutil.AvTxFloat,
  kernel : Array[Float],
  conv_buf : Array[Float],
  buf_idx : Array[Int32],
  overlap_idx : Array[Int32],
  idx_ch : Int,
  data0 : Array[Float],
  data1 : Array[Float],
  start : Int32,
  nsamples : Int32,
  time_buf : Array[Float],
  tx_buf : Array[Float],
) -> Unit {
  let zero = Float::from_double(0.0)
  let half = Float::from_double(0.5)
  if nsamples <= nsamples_max {
    let center = fir_len / 2
    let buf_id = buf_idx[idx_ch]
    let slot = buf_id.to_int() * 2 * rdft_len.to_int()
    let old_overlap = overlap_idx[idx_ch]
    let other = (1 - buf_id).to_int() * 2 * rdft_len.to_int() +
      old_overlap.to_int() * 2
    for i in 0..<(2 * rdft_len.to_int()) {
      time_buf[i] = zero
    }
    for k in 0..<nsamples {
      let p = (center + k).to_int() * 2
      time_buf[p] = data0[(start + k).to_int()]
      time_buf[p + 1] = data1[(start + k).to_int()]
    }
    fft.run(tx_buf, time_buf)
    let mut tmp = tx_buf[0]
    let mut factor = half * kernel[0]
    tx_buf[0] = factor * tx_buf[1]
    tx_buf[1] = factor * tmp
    for k in 1..<(rdft_len / 2) {
      let ki = k.to_int()
      let m = (rdft_len - k).to_int() * 2
      factor = half * kernel[ki]
      tmp = tx_buf[2 * ki]
      tx_buf[2 * ki] = factor * tx_buf[2 * ki + 1]
      tx_buf[2 * ki + 1] = factor * tmp
      tmp = tx_buf[m]
      tx_buf[m] = factor * tx_buf[m + 1]
      tx_buf[m + 1] = factor * tmp
    }
    let ky = (rdft_len / 2).to_int()
    factor = half * kernel[ky]
    tmp = tx_buf[2 * ky]
    tx_buf[2 * ky] = factor * tx_buf[2 * ky + 1]
    tx_buf[2 * ky + 1] = factor * tmp
    fft.run(time_buf, tx_buf)
    let limit = rdft_len.to_int() - old_overlap.to_int()
    for k in 0..<limit {
      time_buf[2 * k] = time_buf[2 * k] + conv_buf[other + 2 * k]
      time_buf[2 * k + 1] = time_buf[2 * k + 1] +
        conv_buf[other + 2 * k + 1]
    }
    for k in 0..<(2 * rdft_len.to_int()) {
      conv_buf[slot + k] = time_buf[k]
    }
    for k in 0..<nsamples {
      let p = k.to_int()
      data0[(start + k).to_int()] = time_buf[2 * p + 1]
      data1[(start + k).to_int()] = time_buf[2 * p]
    }
    buf_idx[idx_ch] = 1 - buf_id
    overlap_idx[idx_ch] = nsamples
  } else {
    let mut pos = start
    let mut remaining = nsamples
    while remaining > nsamples_max * 2 {
      fireq_fast_convolute2(
        rdft_len,
        fir_len,
        nsamples_max,
        fft,
        kernel,
        conv_buf,
        buf_idx,
        overlap_idx,
        idx_ch,
        data0,
        data1,
        pos,
        nsamples_max,
        time_buf,
        tx_buf,
      )
      pos += nsamples_max
      remaining -= nsamples_max
    }
    let half_n = remaining / 2
    fireq_fast_convolute2(
      rdft_len,
      fir_len,
      nsamples_max,
      fft,
      kernel,
      conv_buf,
      buf_idx,
      overlap_idx,
      idx_ch,
      data0,
      data1,
      pos,
      half_n,
      time_buf,
      tx_buf,
    )
    fireq_fast_convolute2(
      rdft_len,
      fir_len,
      nsamples_max,
      fft,
      kernel,
      conv_buf,
      buf_idx,
      overlap_idx,
      idx_ch,
      data0,
      data1,
      pos + half_n,
      remaining - half_n,
      time_buf,
      tx_buf,
    )
  }
}

///|
/// Apply `firequalizer`. The output has `length + fir_len - 1` samples per
/// channel when the input is non-empty (upstream's EOF flush), and is itself
/// produced through the FLTP link (samples are narrowed to float). `dumpfile`,
/// `dumpscale`, `fixed` and `zero_phase` only affect debug files, frame
/// boundaries or timestamps and are handled by the option parser as no-ops.
pub fn audio_firequalizer(
  samples : Array[Array[Double]],
  gain~ : String = "gain_interpolate(f)",
  gain_entry~ : String = "",
  delay~ : Double = 0.01,
  accuracy~ : Double = 5.0,
  wfunc~ : FirequalizerWindow = FQ_WFUNC_HANN,
  multi~ : Bool = false,
  scale~ : FirequalizerScale = FQ_SCALE_LINLOG,
  fft2~ : Bool = false,
  min_phase~ : Bool = false,
  channel_mask~ : UInt32 = 0xFFFFFFFFU,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("firequalizer requires equally sized PCM planes")
  }
  guard sample_rate > 0 else {
    return Err("firequalizer requires a positive sample rate")
  }
  let delay_samples = sample_rate.to_double() * delay
  if !delay_samples.is_finite() || delay_samples >= 1073741824.0 {
    return Err("too large or non-finite delay, please decrease it.")
  }
  guard delay_samples >= 0.0 else {
    return Err("firequalizer delay must be nonnegative")
  }
  guard accuracy >= 0.0 else {
    return Err("firequalizer accuracy must be nonnegative")
  }
  let delay_int = delay_samples.to_int()
  let fir_len = if 2 * delay_int + 1 > 3 {
    2 * delay_int + 1
  } else {
    3
  }
  let mut rdft_bits = 4
  let mut rdft_len = 0
  let mut nsamples_max = 0
  while rdft_bits <= 16 {
    rdft_len = 1 << rdft_bits
    nsamples_max = rdft_len - fir_len + 1
    if nsamples_max * 2 >= fir_len {
      break
    }
    rdft_bits += 1
  }
  guard rdft_bits <= 16 else {
    return Err("too large delay, please decrease it.")
  }
  let zero = Float::from_double(0.0)
  let one = Float::from_double(1.0)
  let rdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=false,
    len=rdft_len,
    scale=one,
  ).unwrap()
  let irdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=true,
    len=rdft_len,
    scale=Float::from_double(0.5),
  ).unwrap()
  let use_fft2 = fft2 && !multi && samples.length() > 1
  let fft_ctx : @libavutil.AvTxFloat? = if use_fft2 {
    Some(
      @libavutil.AvTxFloat::init(
        kind=AvTxFFT,
        inv=false,
        len=rdft_len,
        scale=one,
      ).unwrap(),
    )
  } else {
    None
  }
  let mut cepstrum_len = 0
  let cep_rdft : @libavutil.AvTxFloat? = if min_phase {
    let raw = rdft_bits + 2
    guard raw <= 16 else {
      return Err("too large delay, please decrease it.")
    }
    let bits = if raw + 1 < 16 { raw + 1 } else { 16 }
    cepstrum_len = 1 << bits
    Some(
      @libavutil.AvTxFloat::init(
        kind=AvTxRDFT,
        inv=false,
        len=cepstrum_len,
        scale=one,
      ).unwrap(),
    )
  } else {
    None
  }
  let cep_irdft : @libavutil.AvTxFloat? = if min_phase {
    Some(
      @libavutil.AvTxFloat::init(
        kind=AvTxRDFT,
        inv=true,
        len=cepstrum_len,
        scale=Float::from_double(0.5),
      ).unwrap(),
    )
  } else {
    None
  }
  let mut analysis_bits = rdft_bits
  let mut analysis_len = 0
  while analysis_bits <= 16 {
    analysis_len = 1 << analysis_bits
    if sample_rate.to_double() <=
      accuracy * analysis_len.to_double() {
      break
    }
    analysis_bits += 1
  }
  guard analysis_bits <= 16 else {
    return Err("too small accuracy, please increase it.")
  }
  let analysis_irdft = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=true,
    len=analysis_len,
    scale=Float::from_double(0.5),
  ).unwrap()
  let channels = samples.length()
  let layout = if channel_mask == 0U || channel_mask == 0xFFFFFFFFU {
    av_channel_layout_default(channels)
  } else {
    channel_mask
  }
  let kernel_blocks = match
    fireq_generate_kernel(
      sample_rate,
      channels,
      layout,
      fir_len,
      rdft_len,
      analysis_len,
      wfunc,
      scale,
      multi,
      min_phase,
      cepstrum_len,
      gain,
      gain_entry,
      rdft,
      analysis_irdft,
      cep_rdft,
      cep_irdft,
    ) {
    Ok(blocks) => blocks
    Err(message) => return Err(message)
  }
  if length == 0 {
    return Ok(Array::makei(channels, _ => []))
  }
  let total = length + fir_len - 1
  let datas = Array::makei(channels, ch => {
    let plane = Array::make(total.to_int(), zero)
    for i in 0..<length {
      plane[i.to_int()] = Float::from_double(samples[ch][i.to_int()])
    }
    plane
  })
  let conv_len = if use_fft2 {
    4 * rdft_len.to_int()
  } else {
    2 * rdft_len.to_int()
  }
  let conv_bufs = Array::makei(channels, _ => {
    Array::make(conv_len, zero)
  })
  let buf_idx = Array::make(channels, 0)
  let overlap_idx = Array::make(channels, 0)
  let time_buf = Array::make(rdft_len, zero)
  let time_fft = Array::make(2 * rdft_len, zero)
  let tx_buf = Array::make(2 * (rdft_len + 2), zero)
  if min_phase {
    for ch in 0..<channels {
      let kernel = kernel_blocks[if multi { ch } else { 0 }]
      fireq_fast_convolute_nonlinear(
        rdft_len,
        fir_len,
        nsamples_max,
        rdft,
        irdft,
        kernel,
        conv_bufs[ch],
        buf_idx,
        overlap_idx,
        ch,
        datas[ch],
        0,
        total,
        time_buf,
        tx_buf,
      )
    }
  } else if use_fft2 {
    let fft = fft_ctx.unwrap()
    let mut ch = 0
    while ch + 1 < channels {
      fireq_fast_convolute2(
        rdft_len,
        fir_len,
        nsamples_max,
        fft,
        kernel_blocks[0],
        conv_bufs[ch],
        buf_idx,
        overlap_idx,
        ch,
        datas[ch],
        datas[ch + 1],
        0,
        total,
        time_fft,
        tx_buf,
      )
      ch += 2
    }
    while ch < channels {
      fireq_fast_convolute(
        rdft_len,
        fir_len,
        nsamples_max,
        rdft,
        irdft,
        kernel_blocks[0],
        conv_bufs[ch],
        buf_idx,
        overlap_idx,
        ch,
        datas[ch],
        0,
        total,
        time_buf,
        tx_buf,
      )
      ch += 1
    }
  } else {
    for ch in 0..<channels {
      let kernel = kernel_blocks[if multi { ch } else { 0 }]
      fireq_fast_convolute(
        rdft_len,
        fir_len,
        nsamples_max,
        rdft,
        irdft,
        kernel,
        conv_bufs[ch],
        buf_idx,
        overlap_idx,
        ch,
        datas[ch],
        0,
        total,
        time_buf,
        tx_buf,
      )
    }
  }
  Ok(
    Array::makei(channels, ch => {
      Array::makei(total.to_int(), i => datas[ch][i].to_double())
    }),
  )
}
