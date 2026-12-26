// Ported from libspeex 1.2.1: ltp.c (floating-point build).
//
// Copyright 2002-2008  Xiph.org Foundation
// Copyright 2002-2008  Jean-Marc Valin
// Copyright 2005-2007  Analog Devices Inc.
// Copyright 2005-2008  Commonwealth Scientific and Industrial Research Organisation (CSIRO)
// Copyright 1993, 2002, 2006 David Rowe
// Copyright 2003       EpicGames
// Copyright 1992-1994  Jutta Degener, Carsten Bormann
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions
// are met:
//
// - Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//
// - Redistributions in binary form must reproduce the above copyright
// notice, this list of conditions and the following disclaimer in the
// documentation and/or other materials provided with the distribution.
//
// - Neither the name of the Xiph.org Foundation nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// ``AS IS'' AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED.  IN NO EVENT SHALL THE FOUNDATION OR
// CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// Speex 1.2.1 encoder: long-term prediction (open-loop pitch search, 3-tap
// pitch quantizer, forced pitch quantizer). Ported from libspeex ltp.c
// (floating-point build semantics).
///|
/// `compute_pitch_error` (float build).
fn speex_enc_compute_pitch_error(
  c : FixedArray[Float],
  g : FixedArray[Float],
  pitch_control : Float,
) -> Float {
  let mut sum : Float = 0.0
  sum = sum + g[0] * pitch_control * c[0]
  sum = sum + g[1] * pitch_control * c[1]
  sum = sum + g[2] * pitch_control * c[2]
  sum = sum - g[0] * g[1] * c[3]
  sum = sum - g[2] * g[1] * c[4]
  sum = sum - g[2] * g[0] * c[5]
  sum = sum - g[0] * g[0] * c[6]
  sum = sum - g[1] * g[1] * c[7]
  sum = sum - g[2] * g[2] * c[8]
  sum
}

///|
/// `open_loop_nbest_pitch`: `sw[base + k]` is sample `k` of the current frame;
/// samples at negative offsets up to `-end` are read from history.
/// When `gain` is `Some`, the normalized gain of each pitch candidate is
/// stored at `gain[gain_off + j]`; the best pitch indices are written at
/// `pitch[pitch_off + j]`.
fn speex_enc_open_loop_nbest_pitch(
  sw : FixedArray[Float],
  base : Int32,
  start : Int32,
  end : Int32,
  len : Int32,
  pitch : FixedArray[Int32],
  pitch_off : Int32,
  gain : FixedArray[Float]?,
  gain_off : Int32,
  n : Int32,
) -> Unit {
  let nb_pitch = end - start + 1
  let energy : FixedArray[Float] = FixedArray::make(end - start + 2, 0.0)
  let corr : FixedArray[Float] = FixedArray::make(nb_pitch, 0.0)
  let best_score : FixedArray[Float] = FixedArray::make(n, -1.0)
  let best_ener : FixedArray[Float] = FixedArray::make(n, 0.0)
  for i in 0..<n {
    pitch[pitch_off + i] = start
  }
  energy[0] = speex_enc_inner_prod(sw, base - start, sw, base - start, len)
  let e0 = speex_enc_inner_prod(sw, base, sw, base, len)
  for i in start..<end {
    let a = sw[base - i - 1]
    let b = sw[base - i + len - 1]
    let mut e = energy[i - start] + a * a
    e = e - b * b
    if e < 0.0 {
      e = 0.0
    }
    energy[i - start + 1] = e
  }
  for lag in start..=end {
    corr[lag - start] = speex_enc_inner_prod(sw, base, sw, base - lag, len)
  }
  for i in start..=end {
    let tmp = corr[i - start] * corr[i - start]
    let e1 = energy[i - start] + 1.0
    if tmp * best_ener[n - 1] > best_score[n - 1] * e1 {
      best_score[n - 1] = tmp
      best_ener[n - 1] = e1
      pitch[pitch_off + n - 1] = i
      let mut j = 0
      while j < n - 1 {
        if tmp * best_ener[j] > best_score[j] * e1 {
          let mut k = n - 1
          while k > j {
            best_score[k] = best_score[k - 1]
            best_ener[k] = best_ener[k - 1]
            pitch[pitch_off + k] = pitch[pitch_off + k - 1]
            k -= 1
          }
          best_score[j] = tmp
          best_ener[j] = e1
          pitch[pitch_off + j] = i
          break
        }
        j += 1
      }
    }
  }
  match gain {
    Some(g) => {
      for j in 0..<n {
        let i = pitch[pitch_off + j]
        let se0 : Float = Float::from_double(e0.to_double().sqrt())
        let se : Float = Float::from_double(energy[i - start].to_double().sqrt())
        let denom : Float = 10.0 + se0 * se
        let mut gv : Float = corr[i - start] / denom
        if gv < 0.0 {
          gv = 0.0
        }
        g[gain_off + j] = gv
      }
    }
    None => ()
  }
}

///|
/// `pitch_gain_search_3tap_vq`.
fn speex_enc_pitch_gain_search_3tap_vq(
  gain_cdbk : FixedArray[Float],
  cb_off : Int32,
  gain_cdbk_size : Int32,
  c : FixedArray[Float],
  max_gain : Float,
) -> Int32 {
  let g : FixedArray[Float] = FixedArray::make(3, 0.0)
  let pitch_control : Float = 64.0
  let mut best_cdbk = 0
  let mut best_sum : Float = -1.0e15
  for i in 0..<gain_cdbk_size {
    let base = cb_off + 4 * i
    g[0] = gain_cdbk[base] + 32.0
    g[1] = gain_cdbk[base + 1] + 32.0
    g[2] = gain_cdbk[base + 2] + 32.0
    let gain_sum = gain_cdbk[base + 3]
    let sum = speex_enc_compute_pitch_error(c, g, pitch_control)
    if sum > best_sum && gain_sum <= max_gain {
      best_sum = sum
      best_cdbk = i
    }
  }
  best_cdbk
}

///|
/// `pitch_gain_search_3tap`: evaluates one pitch value; fills `new_target`
/// and `exc_out` (at `exc_out_off`). `exc_buf[exc2_off + k]` holds the
/// excitation signal at offset `k` (negative = past).
/// Returns `(err, cdbk_index)`.
fn speex_enc_pitch_gain_search_3tap(
  target : FixedArray[Float],
  target_off : Int32,
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  exc_out : FixedArray[Float],
  exc_out_off : Int32,
  exc_buf : FixedArray[Float],
  exc2_off : Int32,
  gain_cdbk : FixedArray[Float],
  cb_off : Int32,
  gain_cdbk_size : Int32,
  pitch : Int32,
  p : Int32,
  nsf : Int32,
  r : FixedArray[Float],
  r_off : Int32,
  new_target : FixedArray[Float],
  nt_off : Int32,
  plc_tuning_in : Int32,
  cumul_gain : Float,
) -> (Float, Int32) {
  let e : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let x : FixedArray[FixedArray[Float]] = FixedArray::make(
    3,
    FixedArray::make(0, 0.0),
  )
  let mm : FixedArray[Float] = FixedArray::make(p, 0.0)
  for j in 0..<nsf {
    new_target[nt_off + j] = target[target_off + j]
  }
  {
    let pp = pitch - 1
    let mut bound = nsf
    if nsf - pp > 0 {
      bound = pp
    }
    for j in 0..<bound {
      e[j] = exc_buf[exc2_off + j - pp]
    }
    let mut bound2 = nsf
    if nsf - pp - pitch > 0 {
      bound2 = pp + pitch
    }
    for j in bound..<bound2 {
      e[j] = exc_buf[exc2_off + j - pp - pitch]
    }
    for j in bound2..<nsf {
      e[j] = 0.0
    }
    for j in 0..<p {
      mm[j] = 0.0
    }
    speex_enc_iir_mem16(e, 0, ak, e, 0, nsf, p, mm)
    for j in 0..<p {
      mm[j] = 0.0
    }
    speex_enc_filter_mem16(e, 0, awk1, awk2, e, 0, nsf, 10, mm)
    x[2] = FixedArray::make(nsf, 0.0)
    for j in 0..<nsf {
      x[2][j] = e[j]
    }
  }
  x[1] = FixedArray::make(nsf, 0.0)
  x[0] = FixedArray::make(nsf, 0.0)
  let mut i = 1
  while i >= 0 {
    let e0 = exc_buf[exc2_off - pitch - 1 + i]
    x[i][0] = r[r_off] * e0
    for j in 0..<(nsf - 1) {
      x[i][j + 1] = x[i + 1][j] + r[r_off + j + 1] * e0
    }
    i -= 1
  }
  let corr : FixedArray[Float] = FixedArray::make(3, 0.0)
  let a : FixedArray[Float] = FixedArray::make(9, 0.0)
  for i in 0..<3 {
    corr[i] = speex_enc_inner_prod(x[i], 0, new_target, nt_off, nsf)
  }
  for i in 0..<3 {
    for j in 0..=i {
      let v = speex_enc_inner_prod(x[i], 0, x[j], 0, nsf)
      a[3 * i + j] = v
      a[3 * j + i] = v
    }
  }
  let c : FixedArray[Float] = FixedArray::make(9, 0.0)
  c[0] = corr[2]
  c[1] = corr[1]
  c[2] = corr[0]
  c[3] = a[3 * 1 + 2]
  c[4] = a[3 * 0 + 1]
  c[5] = a[3 * 0 + 2]
  c[6] = a[3 * 2 + 2]
  c[7] = a[3 * 1 + 1]
  c[8] = a[3 * 0 + 0]
  let mut plc_tuning = plc_tuning_in
  if plc_tuning < 2 {
    plc_tuning = 2
  }
  if plc_tuning > 30 {
    plc_tuning = 30
  }
  let fac : Double = 0.5 * (1.0 + 0.02 * plc_tuning.to_double())
  c[6] = Float::from_double(c[6].to_double() * fac)
  c[7] = Float::from_double(c[7].to_double() * fac)
  c[8] = Float::from_double(c[8].to_double() * fac)
  let mut max_gain : Float = 128.0
  if cumul_gain > 262144.0 {
    max_gain = 31.0
  }
  let best_cdbk = speex_enc_pitch_gain_search_3tap_vq(
    gain_cdbk, cb_off, gain_cdbk_size, c, max_gain,
  )
  let gain : FixedArray[Float] = FixedArray::make(3, 0.0)
  for k in 0..<3 {
    gain[k] = Float::from_double(
      0.015625 * gain_cdbk[cb_off + best_cdbk * 4 + k].to_double() + 0.5,
    )
  }
  for j in 0..<nsf {
    exc_out[exc_out_off + j] = 0.0
  }
  for i in 0..<3 {
    let pp = pitch + 1 - i
    let mut tmp1 = nsf
    if tmp1 > pp {
      tmp1 = pp
    }
    for j in 0..<tmp1 {
      exc_out[exc_out_off + j] = exc_out[exc_out_off + j] +
        gain[2 - i] * exc_buf[exc2_off + j - pp]
    }
    let mut tmp3 = nsf
    if tmp3 > pp + pitch {
      tmp3 = pp + pitch
    }
    for j in tmp1..<tmp3 {
      exc_out[exc_out_off + j] = exc_out[exc_out_off + j] +
        gain[2 - i] * exc_buf[exc2_off + j - pp - pitch]
    }
  }
  for i in 0..<nsf {
    let tmp = gain[0] * x[2][i] + gain[1] * x[1][i] + gain[2] * x[0][i]
    new_target[nt_off + i] = new_target[nt_off + i] - tmp
  }
  let err = speex_enc_inner_prod(new_target, nt_off, new_target, nt_off, nsf)
  (err, best_cdbk)
}

///|
/// `pitch_search_3tap`: returns `(best_pitch, new_cumul_gain)`.
fn speex_enc_pitch_search_3tap(
  target : FixedArray[Float],
  target_off : Int32,
  sw : FixedArray[Float],
  sw_base : Int32,
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  exc_out : FixedArray[Float],
  exc_out_off : Int32,
  exc_buf : FixedArray[Float],
  exc2_off : Int32,
  gain_cdbk : FixedArray[Float],
  cb_off_base : Int32,
  gain_bits : Int32,
  pitch_bits : Int32,
  start : Int32,
  end : Int32,
  p : Int32,
  nsf : Int32,
  bits : SpeexEncBits,
  r : FixedArray[Float],
  r_off : Int32,
  complexity : Int32,
  cdbk_offset : Int32,
  plc_tuning : Int32,
  cumul_gain : Float,
) -> (Int32, Float) {
  let gain_cdbk_size = 1 << gain_bits
  let cb_off = cb_off_base + 4 * gain_cdbk_size * cdbk_offset
  let mut n = complexity
  if n > 10 {
    n = 10
  }
  if n < 1 {
    n = 1
  }
  if end < start {
    bits.pack(0, pitch_bits)
    bits.pack(0, gain_bits)
    for i in 0..<nsf {
      exc_out[exc_out_off + i] = 0.0
    }
    return (start, cumul_gain)
  }
  if n > end - start + 1 {
    n = end - start + 1
  }
  let nbest : FixedArray[Int32] = FixedArray::make(n, 0)
  if end != start {
    speex_enc_open_loop_nbest_pitch(
      sw, sw_base, start, end, nsf, nbest, 0, None, 0, n,
    )
  } else {
    nbest[0] = start
  }
  let best_exc : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let new_target : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let best_target : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let mut best_err : Float = -1.0
  let mut best_pitch = 0
  let mut best_gain_index = 0
  for idx in 0..<n {
    let pitch = nbest[idx]
    for i in 0..<nsf {
      exc_out[exc_out_off + i] = 0.0
    }
    let (err, cdbk_index) = speex_enc_pitch_gain_search_3tap(
      target, target_off, ak, awk1, awk2, exc_out, exc_out_off, exc_buf, exc2_off,
      gain_cdbk, cb_off, gain_cdbk_size, pitch, p, nsf, r, r_off, new_target, 0,
      plc_tuning, cumul_gain,
    )
    if err < best_err || best_err < 0.0 {
      for i in 0..<nsf {
        best_exc[i] = exc_out[exc_out_off + i]
        best_target[i] = new_target[i]
      }
      best_err = err
      best_pitch = pitch
      best_gain_index = cdbk_index
    }
  }
  bits.pack(best_pitch - start, pitch_bits)
  bits.pack(best_gain_index, gain_bits)
  let cg : Double = if 1024.0 > cumul_gain.to_double() {
    1024.0
  } else {
    cumul_gain.to_double()
  }
  let cdbk_val = gain_cdbk[cb_off + 4 * best_gain_index + 3].to_double()
  let new_cumul : Float = Float::from_double(0.03125 * cg * cdbk_val)
  for i in 0..<nsf {
    exc_out[exc_out_off + i] = best_exc[i]
    target[target_off + i] = best_target[i]
  }
  (best_pitch, new_cumul)
}

///|
/// `forced_pitch_quant`: recursive pitch filter with fixed tap gain.
fn speex_enc_forced_pitch_quant(
  target : FixedArray[Float],
  target_off : Int32,
  ak : FixedArray[Float],
  awk1 : FixedArray[Float],
  awk2 : FixedArray[Float],
  exc_out : FixedArray[Float],
  exc_out_off : Int32,
  exc_buf : FixedArray[Float],
  exc2_off : Int32,
  start : Int32,
  pitch_coef_in : Float,
  p : Int32,
  nsf : Int32,
) -> Int32 {
  let pitch_coef : Float = if pitch_coef_in > 0.99 {
    Float::from_double(0.99)
  } else {
    pitch_coef_in
  }
  let res : FixedArray[Float] = FixedArray::make(nsf, 0.0)
  let mut i = 0
  while i < nsf && i < start {
    exc_out[exc_out_off + i] = pitch_coef * exc_buf[exc2_off + i - start]
    i += 1
  }
  while i < nsf {
    exc_out[exc_out_off + i] = pitch_coef * exc_out[exc_out_off + i - start]
    i += 1
  }
  for j in 0..<nsf {
    res[j] = exc_out[exc_out_off + j]
  }
  speex_enc_syn_percep_zero16(res, 0, ak, awk1, awk2, res, 0, nsf, p)
  for j in 0..<nsf {
    target[target_off + j] = target[target_off + j] - res[j]
  }
  start
}