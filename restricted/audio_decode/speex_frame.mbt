// Moved to the restricted image_decode package on 2026-12-08.
// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavcodec/speexdec.c.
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
// This file is part of FFmpeg (libavcodec/speexdec.c), LGPL-2.1-or-later;
// this port keeps that license. Distributed WITHOUT ANY WARRANTY.
//
///|
/// Frame-level Speex decoding: LSP interpolation and conversion, the pitch
/// and innovation codebooks, the LPC enhancer and the QMF synthesis bank.
/// Float literals rely on annotated lets for single-precision typing, like
/// the Opus port.

///|
/// `lsp_interpolate`.
fn speex_lsp_interpolate(
  old_lsp : FixedArray[Float],
  new_lsp : FixedArray[Float],
  lsp : FixedArray[Float],
  len : Int32,
  subframe : Int32,
  nb_subframes : Int32,
  margin : Float,
) -> Unit {
  let tmp : Float = (1.0 + Float::from_int(subframe)) /
    Float::from_int(nb_subframes)
  let upper : Float = Float::from_double(
    3.14159265358979323846 - margin.to_double(),
  )
  for i in 0..<len {
    let v : Float = (1.0 - tmp) * old_lsp[i] + tmp * new_lsp[i]
    lsp[i] = v.clamp(min=margin, max=upper)
  }
  for i in 1..<(len - 1) {
    lsp[i] = lsp[i].max(lsp[i - 1] + margin)
    if lsp[i] > lsp[i + 1] - margin {
      let merged : Float = 0.5 * (lsp[i] + lsp[i + 1] - margin)
      lsp[i] = merged
    }
  }
}

///|
/// `lsp_to_lpc`: LSP frequencies to LPC coefficients via the second-order
/// polynomial cascade.
fn speex_lsp_to_lpc(
  freq : FixedArray[Float],
  ak : FixedArray[Float],
  lpcrdr : Int32,
) -> Unit {
  let wp : FixedArray[Float] = FixedArray::make(4 * 10 + 2, 0.0)
  let x_freq : FixedArray[Float] = FixedArray::make(10, 0.0)
  let m = lpcrdr >> 1
  for i in 0..<lpcrdr {
    x_freq[i] = -speex_cosf(freq[i])
  }
  let mut xin1 : Float = 1.0
  let mut xin2 : Float = 1.0
  let half : Float = 0.5
  for j in 0..<=lpcrdr {
    let mut i2 = 0
    for i in 0..<m {
      let n0 = i * 4
      let xout1 : Float = xin1 + (x_freq[i2] + x_freq[i2]) * wp[n0] + wp[n0 + 1]
      let xout2 : Float = xin2 +
        (x_freq[i2 + 1] + x_freq[i2 + 1]) * wp[n0 + 2] +
        wp[n0 + 3]
      wp[n0 + 1] = wp[n0]
      wp[n0 + 3] = wp[n0 + 2]
      wp[n0] = xin1
      wp[n0 + 2] = xin2
      xin1 = xout1
      xin2 = xout2
      i2 += 2
    }
    // After the loop the C points `n0` at the last cascade slot:
    // n0[4] / n0[5] are wp[4 * m] / wp[4 * m + 1].
    let xout1 : Float = xin1 + wp[4 * m]
    let xout2 : Float = xin2 - wp[4 * m + 1]
    if j > 0 {
      ak[j - 1] = (xout1 + xout2) * half
    }
    wp[4 * m] = xin1
    wp[4 * m + 1] = xin2
    xin1 = 0.0
    xin2 = 0.0
  }
}

///|
/// `forced_pitch_unquant`: repeat the previous excitation at the forced
/// pitch. Returns the pitch and the three gains.
fn speex_forced_pitch_unquant(
  exc : FixedArray[Float],
  exc_base : Int32,
  exc_out : FixedArray[Float],
  start : Int32,
  nsf : Int32,
  pitch_coef : Float,
) -> (Int32, FixedArray[Float]) {
  let limit : Float = 0.99
  let coef : Float = pitch_coef.min(limit)
  for i in 0..<nsf {
    let v : Float = exc[exc_base + i - start] * coef
    exc_out[i] = v
    exc[exc_base + i] = v
  }
  let gains : FixedArray[Float] = FixedArray::make(3, 0.0)
  gains[1] = coef
  (start, gains)
}

///|
/// `pitch_unquant_3tap`: three-tap long-term predictor with a codebook of
/// gain triples.
fn speex_pitch_unquant_3tap(
  exc : FixedArray[Float],
  exc_base : Int32,
  exc_out : FixedArray[Float],
  gb : SpeexBits,
  start : Int32,
  nsf : Int32,
  params : SpeexLtpParam,
  count_lost : Bool,
  subframe_offset : Int32,
  last_pitch_gain : Float,
) -> (Int32, FixedArray[Float]) {
  let gain_cdbk_size = 1 << params.gain_bits
  // The call site passes cdbk_offset = 0 for the narrowband mode.
  let cdbk_base = 4 * gain_cdbk_size * 0
  let pitch = gb.read(params.pitch_bits) + start
  let gain_index = gb.read(params.gain_bits)
  let gain : FixedArray[Float] = FixedArray::make(3, 0.0)
  let half : Float = 0.5
  let scale : Float = 0.015625
  for k in 0..<3 {
    gain[k] = scale * params.gain_cdbk[cdbk_base + gain_index * 4 + k] + half
  }
  if count_lost && pitch > subframe_offset {
    let mut tmp : Float = last_pitch_gain
    let bound : Float = 0.95
    tmp = tmp.min(bound)
    let gain_sum = speex_gain_3tap_to_1tap(gain)
    let zero : Float = 0.0
    if gain_sum > tmp && gain_sum > zero {
      let fact : Float = tmp / gain_sum
      for i in 0..<3 {
        gain[i] = gain[i] * fact
      }
    }
  }
  for i in 0..<nsf {
    exc_out[i] = 0.0
  }
  for i in 0..<3 {
    let pp = pitch + 1 - i
    let tmp1 = nsf.min(pp)
    for j in 0..<tmp1 {
      exc_out[j] = exc_out[j] + gain[2 - i] * exc[exc_base + j - pp]
    }
    let tmp3 = nsf.min(pp + pitch)
    for j in tmp1..<tmp3 {
      exc_out[j] = exc_out[j] + gain[2 - i] * exc[exc_base + j - pp - pitch]
    }
  }
  (pitch, gain)
}

///|
/// `lsp_unquant_lbr`.
fn speex_lsp_unquant_lbr(lsp : FixedArray[Float], gb : SpeexBits) -> Unit {
  let div256 : Float = 0.00390625
  let div512 : Float = 0.001953125
  let q25 : Float = 0.25
  for i in 0..<10 {
    lsp[i] = q25 * Float::from_int(i) + q25
  }
  let id1 = gb.read(6)
  for i in 0..<10 {
    lsp[i] = lsp[i] + div256 * speex_cdbk_nb[id1 * 10 + i]
  }
  let id2 = gb.read(6)
  for i in 0..<5 {
    lsp[i] = lsp[i] + div512 * speex_cdbk_nb_low1[id2 * 5 + i]
  }
  let id3 = gb.read(6)
  for i in 0..<5 {
    lsp[i + 5] = lsp[i + 5] + div512 * speex_cdbk_nb_high1[id3 * 5 + i]
  }
}

///|
/// `lsp_unquant_nb`.
fn speex_lsp_unquant_nb(lsp : FixedArray[Float], gb : SpeexBits) -> Unit {
  let div256 : Float = 0.00390625
  let div512 : Float = 0.001953125
  let div1024 : Float = 0.0009765625
  let q25 : Float = 0.25
  for i in 0..<10 {
    lsp[i] = q25 * Float::from_int(i) + q25
  }
  let id1 = gb.read(6)
  for i in 0..<10 {
    lsp[i] = lsp[i] + div256 * speex_cdbk_nb[id1 * 10 + i]
  }
  let id2 = gb.read(6)
  for i in 0..<5 {
    lsp[i] = lsp[i] + div512 * speex_cdbk_nb_low1[id2 * 5 + i]
  }
  let id3 = gb.read(6)
  for i in 0..<5 {
    lsp[i] = lsp[i] + div1024 * speex_cdbk_nb_low2[id3 * 5 + i]
  }
  let id4 = gb.read(6)
  for i in 0..<5 {
    lsp[i + 5] = lsp[i + 5] + div512 * speex_cdbk_nb_high1[id4 * 5 + i]
  }
  let id5 = gb.read(6)
  for i in 0..<5 {
    lsp[i + 5] = lsp[i + 5] + div1024 * speex_cdbk_nb_high2[id5 * 5 + i]
  }
}

///|
/// `lsp_unquant_high` for the wideband layers (`order` is 8).
fn speex_lsp_unquant_high(
  lsp : FixedArray[Float],
  order : Int32,
  gb : SpeexBits,
) -> Unit {
  let div256 : Float = 0.00390625
  let div512 : Float = 0.001953125
  let q3125 : Float = 0.3125
  let q75 : Float = 0.75
  for i in 0..<order {
    lsp[i] = q3125 * Float::from_int(i) + q75
  }
  let id1 = gb.read(6)
  for i in 0..<order {
    lsp[i] = lsp[i] + div256 * speex_high_lsp_cdbk[id1 * order + i]
  }
  let id2 = gb.read(6)
  for i in 0..<order {
    lsp[i] = lsp[i] + div512 * speex_high_lsp_cdbk2[id2 * order + i]
  }
}

///|
/// `noise_codebook_unquant`: 40 random values, advancing the LCG seed.
fn speex_noise_unquant(exc : FixedArray[Float], seed : UInt32) -> UInt32 {
  let one : Float = 1.0
  let mut s = seed
  for i in 0..<40 {
    let (v, next) = speex_rand(one, s)
    exc[i] = v
    s = next
  }
  s
}

///|
/// `split_cb_shape_sign_unquant`.
fn speex_split_unquant(
  exc : FixedArray[Float],
  params : SpeexSplitParam,
  gb : SpeexBits,
) -> Unit {
  let signs : FixedArray[Int32] = FixedArray::make(10, 0)
  let ind : FixedArray[Int32] = FixedArray::make(10, 0)
  for i in 0..<params.nb_subvect {
    signs[i] = if params.have_sign { gb.read1() } else { 0 }
    ind[i] = gb.readz(params.shape_bits)
  }
  let scale : Float = 0.03125
  let one : Float = 1.0
  for i in 0..<params.nb_subvect {
    let s : Float = if signs[i] == 1 { -one } else { one }
    for j in 0..<params.subvect_size {
      let idx = params.subvect_size * i + j
      exc[idx] = exc[idx] +
        s * scale * params.shape_cb[ind[i] * params.subvect_size + j]
    }
  }
}

///|
/// The innovation codebook dispatch shared by both layers. Returns the
/// updated LCG seed.
fn speex_innovation_unquant(
  exc : FixedArray[Float],
  submode : SpeexSubmode,
  gb : SpeexBits,
  seed : UInt32,
) -> UInt32 {
  match submode.innovation_kind {
    1 => speex_noise_unquant(exc, seed)
    2 => {
      speex_split_unquant(exc, submode.innovation_param.unwrap(), gb)
      seed
    }
    _ => seed
  }
}

///|
/// `multicomb`: the LPC enhancement comb filter.
fn speex_multicomb(
  exc : FixedArray[Float],
  exc_base : Int32,
  new_exc : FixedArray[Float],
  new_off : Int32,
  nsf : Int32,
  pitch : Int32,
  max_pitch : Int32,
  comb_gain : Float,
) -> Unit {
  // The C also takes the LPC coefficients but never uses them.
  let iexc : FixedArray[Float] = FixedArray::make(4 * 40, 0.0)
  // The C ignores interp_pitch's refined return value; corr_pitch stays
  // the incoming pitch.
  let corr_pitch = pitch
  let _ = speex_interp_pitch(exc, exc_base, iexc, 0, corr_pitch, 80)
  if corr_pitch > max_pitch {
    let _ = speex_interp_pitch(exc, exc_base, iexc, nsf, 2 * corr_pitch, 80)
  } else {
    let _ = speex_interp_pitch(exc, exc_base, iexc, nsf, -corr_pitch, 80)
  }
  let thousand : Float = 1000.0
  let iexc0_mag : Float = (thousand + speex_inner_prod(iexc, 0, iexc, 0, nsf)).sqrt()
  let iexc1_mag : Float = (thousand +
  speex_inner_prod(iexc, nsf, iexc, nsf, nsf)).sqrt()
  let one : Float = 1.0
  let exc_mag : Float = (one +
  speex_inner_prod(exc, exc_base, exc, exc_base, nsf)).sqrt()
  let corr0 = speex_inner_prod(iexc, 0, exc, exc_base, nsf)
  let corr1 = speex_inner_prod(iexc, nsf, exc, exc_base, nsf)
  let pgain1 : Float = if corr0 > iexc0_mag * exc_mag {
    one
  } else {
    corr0 / exc_mag / iexc0_mag
  }
  let pgain2 : Float = if corr1 > iexc1_mag * exc_mag {
    one
  } else {
    corr1 / exc_mag / iexc1_mag
  }
  let gg1 : Float = exc_mag / iexc0_mag
  let gg2 : Float = exc_mag / iexc1_mag
  let zero : Float = 0.0
  let (c1, c2) : (Float, Float) = if comb_gain > zero {
    let k04 : Float = 0.4
    let k07 : Float = 0.07
    let k172 : Float = 1.72
    let k05 : Float = 0.5
    let kf : Float = k04 * comb_gain + k07
    (kf, k05 + k172 * (kf - k07))
  } else {
    (zero, zero)
  }
  let g1_before : Float = (one - c2 * pgain1 * pgain1).max(c1)
  let g2_before : Float = (one - c2 * pgain2 * pgain2).max(c1)
  let g1 : Float = c1 / g1_before
  let g2 : Float = c1 / g2_before
  let gain0 : Float = if corr_pitch > max_pitch {
    0.7 * g1 * gg1
  } else {
    0.6 * g1 * gg1
  }
  let gain1 : Float = if corr_pitch > max_pitch {
    0.3 * g2 * gg2
  } else {
    0.6 * g2 * gg2
  }
  for i in 0..<nsf {
    new_exc[new_off + i] = exc[exc_base + i] +
      gain0 * iexc[i] +
      gain1 * iexc[i + nsf]
  }
  let new_ener0 = speex_compute_rms(new_exc, new_off, nsf)
  let old_ener0 = speex_compute_rms(exc, exc_base, nsf)
  let new_ener = new_ener0.max(one)
  let mut old_ener = old_ener0.max(one)
  old_ener = old_ener.min(new_ener)
  let ngain : Float = old_ener / new_ener
  for i in 0..<nsf {
    new_exc[new_off + i] = new_exc[new_off + i] * ngain
  }
}
