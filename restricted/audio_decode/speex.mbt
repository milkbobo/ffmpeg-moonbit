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
/// Speex decoder ported from FFmpeg 9.0.3 (`libavcodec/speexdec.c`, itself
/// derived from libspeex). One packet holds `frames_per_packet` frames of
/// `frame_size` samples; the narrowband layer is a CELP codec and the
/// wideband / ultra-wideband layers are folded on top with a QMF synthesis
/// bank. All arithmetic is single precision, like the C.

///|
/// FFmpeg's `GetBitContext`: MSB-first reads with a fixed total size.
priv struct SpeexBits {
  data : Bytes
  mut pos : Int32
  size : Int32
}

///|
fn SpeexBits::init(data : Bytes) -> SpeexBits {
  { data, pos: 0, size: data.length() * 8, }
}

///|
fn SpeexBits::read(self : SpeexBits, n : Int32) -> Int32 {
  let mut v = 0
  for i = 0; i < n; i = i + 1 {
    let p = self.pos + i
    let bit = if p >= 0 && p < self.size {
      (self.data[p >> 3].to_int() >> (7 - (p & 7))) & 1
    } else {
      0
    }
    v = (v << 1) | bit
  }
  self.pos += n
  v
}

///|
/// `get_bitsz`: a zero-width read consumes nothing.
fn SpeexBits::readz(self : SpeexBits, n : Int32) -> Int32 {
  if n == 0 {
    0
  } else {
    self.read(n)
  }
}

///|
fn SpeexBits::read1(self : SpeexBits) -> Int32 {
  self.read(1)
}

///|
fn SpeexBits::left(self : SpeexBits) -> Int32 {
  self.size - self.pos
}

///|
fn SpeexBits::skip(self : SpeexBits, n : Int32) -> Unit {
  self.pos += n
}

///|
/// `show_bits1`: peek the next bit.
fn SpeexBits::show1(self : SpeexBits) -> Int32 {
  let p = self.pos
  if p >= 0 && p < self.size {
    (self.data[p >> 3].to_int() >> (7 - (p & 7))) & 1
  } else {
    0
  }
}

///|
/// `show_bits(5)`.
fn SpeexBits::show5(self : SpeexBits) -> Int32 {
  let saved = self.pos
  let v = self.read(5)
  self.pos = saved
  v
}

///|
priv struct SpeexLtpParam {
  gain_cdbk : FixedArray[Float]
  gain_bits : Int32
  pitch_bits : Int32
}

///|
priv struct SpeexSplitParam {
  subvect_size : Int32
  nb_subvect : Int32
  shape_cb : FixedArray[Float]
  shape_bits : Int32
  have_sign : Bool
}

///|
priv struct SpeexSubmode {
  lbr_pitch : Int32
  forced_pitch_gain : Bool
  have_subframe_gain : Int32
  double_codebook : Bool
  /// 0 = `lsp_unquant_lbr`, 1 = `lsp_unquant_nb`, 2 = `lsp_unquant_high`.
  lsp_kind : Int32
  /// 0 = forced pitch, 1 = three-tap. WB submodes have none.
  ltp_kind : Int32
  ltp_param : SpeexLtpParam?
  /// 0 = none, 1 = noise codebook, 2 = split codebook.
  innovation_kind : Int32
  innovation_param : SpeexSplitParam?
  comb_gain : Float
}

///|
priv struct SpeexMode {
  mode_id : Int32
  frame_size : Int32
  subframe_size : Int32
  lpc_size : Int32
  folding_gain : Float
  submodes : FixedArray[SpeexSubmode?]
  default_submode : Int32
}

///|
fn speex_ltp(
  cdbk : FixedArray[Float],
  gain_bits : Int32,
  pitch_bits : Int32,
) -> SpeexLtpParam {
  { gain_cdbk: cdbk, gain_bits, pitch_bits, }
}

///|
fn speex_split(
  subvect_size : Int32,
  nb_subvect : Int32,
  shape_cb : FixedArray[Float],
  shape_bits : Int32,
  have_sign : Bool,
) -> SpeexSplitParam {
  { subvect_size, nb_subvect, shape_cb, shape_bits, have_sign, }
}

///|
/// Submodes of the narrowband mode. Index 0 is the null submode.
let speex_nb_submodes : FixedArray[SpeexSubmode?] = [
  None,
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: true,
    have_subframe_gain: 0,
    double_codebook: false,
    lsp_kind: 0,
    ltp_kind: 0,
    ltp_param: None,
    innovation_kind: 1,
    innovation_param: None,
    comb_gain: -1.0,
  }), // 2150 bps vocoder-like comfort noise
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 0,
    double_codebook: false,
    lsp_kind: 0,
    ltp_kind: 1,
    ltp_param: Some(speex_ltp(speex_gain_cdbk_lbr, 5, 0)),
    innovation_kind: 2,
    innovation_param: Some(speex_split(10, 4, speex_exc_10_16_table, 4, false)),
    comb_gain: 0.6,
  }), // 5.95 kbps
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_kind: 0,
    ltp_kind: 1,
    ltp_param: Some(speex_ltp(speex_gain_cdbk_lbr, 5, 7)),
    innovation_kind: 2,
    innovation_param: Some(speex_split(10, 4, speex_exc_10_32_table, 5, false)),
    comb_gain: 0.55,
  }), // 8 kbps
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_kind: 0,
    ltp_kind: 1,
    ltp_param: Some(speex_ltp(speex_gain_cdbk_lbr, 5, 7)),
    innovation_kind: 2,
    innovation_param: Some(speex_split(8, 5, speex_exc_8_128_table, 7, false)),
    comb_gain: 0.45,
  }), // 11 kbps
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 3,
    double_codebook: false,
    lsp_kind: 1,
    ltp_kind: 1,
    ltp_param: Some(speex_ltp(speex_gain_cdbk_nb, 7, 7)),
    innovation_kind: 2,
    innovation_param: Some(speex_split(5, 8, speex_exc_5_64_table, 6, false)),
    comb_gain: 0.25,
  }), // 15 kbps
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 3,
    double_codebook: false,
    lsp_kind: 1,
    ltp_kind: 1,
    ltp_param: Some(speex_ltp(speex_gain_cdbk_nb, 7, 7)),
    innovation_kind: 2,
    innovation_param: Some(speex_split(5, 8, speex_exc_5_256_table, 8, false)),
    comb_gain: 0.15,
  }), // 18.2 kbps
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 3,
    double_codebook: true,
    lsp_kind: 1,
    ltp_kind: 1,
    ltp_param: Some(speex_ltp(speex_gain_cdbk_nb, 7, 7)),
    innovation_kind: 2,
    innovation_param: Some(speex_split(5, 8, speex_exc_5_256_table, 8, false)),
    comb_gain: 0.05,
  }), // 24.6 kbps
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: true,
    have_subframe_gain: 0,
    double_codebook: false,
    lsp_kind: 0,
    ltp_kind: 0,
    ltp_param: None,
    innovation_kind: 2,
    innovation_param: Some(speex_split(20, 2, speex_exc_20_32_table, 5, false)),
    comb_gain: 0.5,
  }), // 3.95 kbps
]

///|
/// wideband submode 1: QMF folding only.
let speex_wb_submode1 : SpeexSubmode = {
  lbr_pitch: 0,
  forced_pitch_gain: false,
  have_subframe_gain: 1,
  double_codebook: false,
  lsp_kind: 2,
  ltp_kind: -1,
  ltp_param: None,
  innovation_kind: 0,
  innovation_param: None,
  comb_gain: -1.0,
}

///|
/// wideband submode 2: low-rate high band.
let speex_wb_submode2 : SpeexSubmode = {
  lbr_pitch: 0,
  forced_pitch_gain: false,
  have_subframe_gain: 1,
  double_codebook: false,
  lsp_kind: 2,
  ltp_kind: -1,
  ltp_param: None,
  innovation_kind: 2,
  innovation_param: Some(speex_split(10, 4, speex_hexc_10_32_table, 5, false)),
  comb_gain: -1.0,
}

///|
/// wideband submode 3.
let speex_wb_submode3 : SpeexSubmode = {
  lbr_pitch: 0,
  forced_pitch_gain: false,
  have_subframe_gain: 1,
  double_codebook: false,
  lsp_kind: 2,
  ltp_kind: -1,
  ltp_param: None,
  innovation_kind: 2,
  innovation_param: Some(speex_split(8, 5, speex_hexc_table, 7, true)),
  comb_gain: -1.0,
}

///|
/// wideband submode 4: double codebook.
let speex_wb_submode4 : SpeexSubmode = {
  lbr_pitch: 0,
  forced_pitch_gain: false,
  have_subframe_gain: 1,
  double_codebook: true,
  lsp_kind: 2,
  ltp_kind: -1,
  ltp_param: None,
  innovation_kind: 2,
  innovation_param: Some(speex_split(8, 5, speex_hexc_table, 7, true)),
  comb_gain: -1.0,
}

///|
let speex_wb_submodes : FixedArray[SpeexSubmode?] = [
  None,
  Some(speex_wb_submode1),
  Some(speex_wb_submode2),
  Some(speex_wb_submode3),
  Some(speex_wb_submode4),
  None,
  None,
  None,
  None,
]

///|
/// The ultra-wideband mode only accepts its submode 1.
let speex_uwb_submodes : FixedArray[SpeexSubmode?] = [
  None,
  Some(speex_wb_submode1),
  None,
  None,
  None,
  None,
  None,
  None,
  None,
]

///|
let speex_mode_nb : SpeexMode = {
  mode_id: 0,
  frame_size: 160,
  subframe_size: 40,
  lpc_size: 10,
  folding_gain: 0.0,
  submodes: speex_nb_submodes,
  default_submode: 5,
}

///|
let speex_mode_wb : SpeexMode = {
  mode_id: 1,
  frame_size: 160,
  subframe_size: 40,
  lpc_size: 8,
  folding_gain: 0.9,
  submodes: speex_wb_submodes,
  default_submode: 3,
}

///|
let speex_mode_uwb : SpeexMode = {
  mode_id: 2,
  frame_size: 320,
  subframe_size: 80,
  lpc_size: 8,
  folding_gain: 0.7,
  submodes: speex_uwb_submodes,
  default_submode: 1,
}

///|
/// Per-layer decoder state (`DecoderState`).
struct SpeexDecoderState {
  mode : SpeexMode
  mode_id : Int32
  mut first : Bool
  full_frame_size : Int32
  is_wideband : Bool
  mut count_lost : Bool
  frame_size : Int32
  subframe_size : Int32
  nb_subframes : Int32
  lpc_size : Int32
  /// Innovation of the lower layer is written here (a region of the output
  /// buffer one layer up).
  mut innov_save : FixedArray[Float]?
  mut innov_save_off : Int32
  mut last_pitch_gain : Float
  mut seed : UInt32
  mut submode_id : Int32
  lpc_enh_enabled : Bool
  mut voc_m1 : Float
  mut voc_m2 : Float
  mut voc_mean : Float
  mut voc_offset : Int32
  highpass_enabled : Bool
  /// Excitation buffer of NB_DEC_BUFFER floats; the frame starts at
  /// `speex_exc_base`.
  exc_buf : FixedArray[Float]
  mem_hp : FixedArray[Float]
  old_qlsp : FixedArray[Float]
  interp_qlpc : FixedArray[Float]
  mem_sp : FixedArray[Float]
  g0_mem : FixedArray[Float]
  g1_mem : FixedArray[Float]
  pi_gain : FixedArray[Float]
  exc_rms : FixedArray[Float]
}

///|
let speex_exc_base : Int32 = 2 * 144 + 40 + 6

///|
let speex_nb_dec_buffer : Int32 = 160 + 288 + 40 + 12

///|
struct SpeexStereoState {
  mut balance : Float
  mut e_ratio : Float
  mut smooth_left : Float
  mut smooth_right : Float
}

///|
/// Decoder for one Speex stream. Create with `speex_decoder_new` (or the
/// `_from_extradata` variant for Ogg).
pub struct SpeexDecoder {
  rate : Int32
  mode_id : Int32
  nb_channels : Int32
  frame_size : Int32
  frames_per_packet : Int32
  stereo : SpeexStereoState
  st : FixedArray[SpeexDecoderState]
}

///|
/// `speex_rand`: LCG into [−1.5, 1.5) scaled by `std`.
fn speex_rand(std : Float, seed : UInt32) -> (Float, UInt32) {
  let next = 1664525U * seed + 1013904223U
  let bits = 0x3f800000U | (0x007fffffU & next)
  let fran = Float::from_double(
      1.0 + (bits & 0x007fffffU).to_double() / 8388608.0,
    ) -
    Float::from_double(1.5)
  (fran * std, next)
}

///|
/// `compute_rms`.
fn speex_compute_rms(x : FixedArray[Float], off : Int32, len : Int32) -> Float {
  let mut sum : Float = 0.0
  for i in off..<(off + len) {
    sum = sum + x[i] * x[i]
  }
  let base : Float = 0.1 + sum / Float::from_int(len)
  base.sqrt()
}

///|
/// `bw_lpc`: bandwidth-expanded LPC coefficients.
fn speex_bw_lpc(
  gamma : Float,
  lpc_in : FixedArray[Float],
  lpc_out : FixedArray[Float],
  order : Int32,
) -> Unit {
  let mut tmp = gamma
  for i in 0..<order {
    lpc_out[i] = tmp * lpc_in[i]
    tmp = tmp * gamma
  }
}

///|
/// `iir_mem`: all-pole synthesis filter.
fn speex_iir_mem(
  x : FixedArray[Float],
  x_off : Int32,
  den : FixedArray[Float],
  y : FixedArray[Float],
  y_off : Int32,
  n : Int32,
  ord : Int32,
  mem : FixedArray[Float],
) -> Unit {
  for i in 0..<n {
    let yi = x[x_off + i] + mem[0]
    let nyi : Float = -yi
    for j in 0..<(ord - 1) {
      mem[j] = mem[j + 1] + den[j] * nyi
    }
    mem[ord - 1] = den[ord - 1] * nyi
    y[y_off + i] = yi
  }
}

///|
/// `highpass`: the input high-pass filter (narrow or wide variant).
fn speex_highpass(
  x : FixedArray[Float],
  off : Int32,
  len : Int32,
  mem : FixedArray[Float],
  wide : Bool,
) -> Unit {
  // Pcoef[2][3] = {{1.00000,-1.92683,0.93071},{1.00000,-1.97226,0.97332}}
  // Zcoef[2][3] = {{0.96446,-1.92879,0.96446},{0.98645,-1.97277,0.98645}}
  let den1 : Float = if wide { -1.97226 } else { -1.92683 }
  let den2 : Float = if wide { 0.97332 } else { 0.93071 }
  let num0 : Float = if wide { 0.98645 } else { 0.96446 }
  let num1 : Float = if wide { -1.97277 } else { -1.92879 }
  let num2 : Float = num0
  for i in off..<(off + len) {
    let xi = x[i]
    let yi = num0 * xi + mem[0]
    mem[0] = mem[1] + num1 * xi - den1 * yi
    mem[1] = num2 * xi - den2 * yi
    x[i] = yi
  }
}

///|
/// `sanitize_values`: zero out non-normal or tiny values, clip the rest.
fn speex_sanitize(
  vec : FixedArray[Float],
  min_val : Float,
  max_val : Float,
  len : Int32,
) -> Unit {
  let tiny = Float::from_double(1.0e-8)
  let min_normal = Float::from_double(1.1754943508222875e-38)
  let max_normal = Float::from_double(3.4028234663852886e38)
  for i in 0..<len {
    let v = vec[i]
    let a = v.abs()
    if a.is_nan() || a < min_normal || a > max_normal {
      vec[i] = Float::from_int(0)
    } else if a < tiny {
      vec[i] = Float::from_int(0)
    } else {
      vec[i] = v.clamp(min=min_val, max=max_val)
    }
  }
}

///|
/// `inner_prod`: dot product accumulated in chunks of eight products.
fn speex_inner_prod(
  x : FixedArray[Float],
  x_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  len : Int32,
) -> Float {
  let mut sum : Float = 0.0
  let mut k = 0
  while k < len {
    let mut part : Float = 0.0
    for j in 0..<8 {
      // At the extreme pitch (corr_pitch above 145) the C indexes before
      // exc_buf and reads struct bytes there; as float bits those are
      // denormal noise (~0), so out-of-range indices contribute zero.
      let xi = x_off + k + j
      let yi = y_off + k + j
      let xv = if xi >= 0 && xi < x.length() { x[xi] } else { 0.0 }
      let yv = if yi >= 0 && yi < y.length() { y[yi] } else { 0.0 }
      part = part + xv * yv
    }
    sum = sum + part
    k += 8
  }
  sum
}

///|
/// `signal_mul`.
fn speex_signal_mul(
  x : FixedArray[Float],
  y : FixedArray[Float],
  off : Int32,
  scale : Float,
  len : Int32,
) -> Unit {
  for i in off..<(off + len) {
    y[i] = scale * x[i]
  }
}

///|
/// `interp_pitch`: interpolate the pitch period by +-3 samples.
fn speex_interp_pitch(
  exc : FixedArray[Float],
  exc_base : Int32,
  interp : FixedArray[Float],
  interp_off : Int32,
  pitch : Int32,
  len : Int32,
) -> Int32 {
  let corr : FixedArray[Float] = FixedArray::make(28, 0.0)
  for i in 0..<7 {
    corr[i] = speex_inner_prod(
      exc,
      exc_base,
      exc,
      exc_base - pitch - 3 + i,
      len,
    )
  }
  for r in 0..<3 {
    for j in 0..<7 {
      let mut tmp : Float = 0.0
      let mut i1 = 3 - j
      if i1 < 0 {
        i1 = 0
      }
      let mut i2 = 10 - j
      if i2 > 7 {
        i2 = 7
      }
      for k in i1..<i2 {
        tmp = tmp + speex_shift_filt[r * 7 + k] * corr[j + k - 3]
      }
      corr[(r + 1) * 7 + j] = tmp
    }
  }
  let mut maxi = 0
  let mut maxj = 0
  let mut maxcorr = corr[0]
  for r in 0..<4 {
    for j in 0..<7 {
      if corr[r * 7 + j] > maxcorr {
        maxcorr = corr[r * 7 + j]
        maxi = r
        maxj = j
      }
    }
  }
  for i in 0..<len {
    let mut tmp : Float = 0.0
    if maxi > 0 {
      for k in 0..<7 {
        let idx = exc_base + i - (pitch - maxj + 3) + k - 3
        // Same out-of-range corner as inner_prod: contribute zero.
        let v = if idx >= 0 && idx < exc.length() { exc[idx] } else { 0.0 }
        tmp = tmp + v * speex_shift_filt[(maxi - 1) * 7 + k]
      }
    } else {
      let idx = exc_base + i - (pitch - maxj + 3)
      tmp = if idx >= 0 && idx < exc.length() { exc[idx] } else { 0.0 }
    }
    interp[interp_off + i] = tmp
  }
  pitch - maxj + 3
}

///|
/// `compute_rms` helper reused by `multicomb`.
fn speex_gain_3tap_to_1tap(g : FixedArray[Float]) -> Float {
  let g1 : Float = if g[0] > 0.0 { g[0] } else { -0.5 * g[0] }
  let g3 : Float = if g[2] > 0.0 { g[2] } else { -0.5 * g[2] }
  g[1].abs() + g1 + g3
}
