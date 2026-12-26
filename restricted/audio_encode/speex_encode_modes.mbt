// Ported from libspeex 1.2.1: modes.c (floating-point build).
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
// Speex 1.2.1 mode and codebook descriptors for the encoder.
///|
/// Long-term prediction parameter set (`ltp_params`).
priv struct SpeexEncLtpParam {
  gain_cdbk : FixedArray[Float]
  gain_bits : Int32
  pitch_bits : Int32
}

///|
/// Split innovation codebook parameters (`split_cb_params`).
priv struct SpeexEncSplitParam {
  subvect_size : Int32
  nb_subvect : Int32
  shape_cb : FixedArray[Float]
  shape_bits : Int32
  have_sign : Bool
}

///|
/// LSP quantizer used by a submode.
let speex_enc_lsp_lbr : Int32 = 0

///|
let speex_enc_lsp_nb : Int32 = 1

///|
let speex_enc_lsp_high : Int32 = 2

///|
/// LTP quantizers.
let speex_enc_ltp_forced : Int32 = 0

///|
let speex_enc_ltp_3tap : Int32 = 1

///|
let speex_enc_ltp_none : Int32 = 2

///|
/// Innovation quantizers.
let speex_enc_innov_noise : Int32 = 0

///|
let speex_enc_innov_split : Int32 = 1

///|
let speex_enc_innov_folding : Int32 = 2

///|
/// Description of a Speex sub-mode (`SpeexSubmode`).
priv struct SpeexEncSubmode {
  lbr_pitch : Int32
  forced_pitch_gain : Bool
  have_subframe_gain : Int32
  double_codebook : Bool
  lsp_quant : Int32
  ltp_quant : Int32
  /// Index into `speex_enc_ltp_params`, or -1 for NULL.
  ltp_params : Int32
  innovation_quant : Int32
  /// Index into `speex_enc_split_params`, or -1 for NULL.
  innovation_params : Int32
  comb_gain : Float
  bits_per_frame : Int32
}

///|
/// `ltp_params_nb`.
let speex_enc_ltp_params_nb : SpeexEncLtpParam = {
  gain_cdbk: @audio_decode.speex_gain_cdbk_nb,
  gain_bits: 7,
  pitch_bits: 7,
}

///|
/// `ltp_params_vlbr`.
let speex_enc_ltp_params_vlbr : SpeexEncLtpParam = {
  gain_cdbk: @audio_decode.speex_gain_cdbk_lbr,
  gain_bits: 5,
  pitch_bits: 0,
}

///|
/// `ltp_params_lbr`.
let speex_enc_ltp_params_lbr : SpeexEncLtpParam = {
  gain_cdbk: @audio_decode.speex_gain_cdbk_lbr,
  gain_bits: 5,
  pitch_bits: 7,
}

///|
/// `ltp_params_med`.
let speex_enc_ltp_params_med : SpeexEncLtpParam = {
  gain_cdbk: @audio_decode.speex_gain_cdbk_lbr,
  gain_bits: 5,
  pitch_bits: 7,
}

///|
/// `split_cb_nb_vlbr`.
let speex_enc_split_cb_nb_vlbr : SpeexEncSplitParam = {
  subvect_size: 10,
  nb_subvect: 4,
  shape_cb: @audio_decode.speex_exc_10_16_table,
  shape_bits: 4,
  have_sign: false,
}

///|
/// `split_cb_nb_ulbr`.
let speex_enc_split_cb_nb_ulbr : SpeexEncSplitParam = {
  subvect_size: 20,
  nb_subvect: 2,
  shape_cb: @audio_decode.speex_exc_20_32_table,
  shape_bits: 5,
  have_sign: false,
}

///|
/// `split_cb_nb_lbr`.
let speex_enc_split_cb_nb_lbr : SpeexEncSplitParam = {
  subvect_size: 10,
  nb_subvect: 4,
  shape_cb: @audio_decode.speex_exc_10_32_table,
  shape_bits: 5,
  have_sign: false,
}

///|
/// `split_cb_nb`.
let speex_enc_split_cb_nb : SpeexEncSplitParam = {
  subvect_size: 5,
  nb_subvect: 8,
  shape_cb: @audio_decode.speex_exc_5_64_table,
  shape_bits: 6,
  have_sign: false,
}

///|
/// `split_cb_nb_med`.
let speex_enc_split_cb_nb_med : SpeexEncSplitParam = {
  subvect_size: 8,
  nb_subvect: 5,
  shape_cb: @audio_decode.speex_exc_8_128_table,
  shape_bits: 7,
  have_sign: false,
}

///|
/// `split_cb_sb`.
let speex_enc_split_cb_sb : SpeexEncSplitParam = {
  subvect_size: 5,
  nb_subvect: 8,
  shape_cb: @audio_decode.speex_exc_5_256_table,
  shape_bits: 8,
  have_sign: false,
}

///|
/// `split_cb_high_lbr`.
let speex_enc_split_cb_high_lbr : SpeexEncSplitParam = {
  subvect_size: 10,
  nb_subvect: 4,
  shape_cb: @audio_decode.speex_hexc_10_32_table,
  shape_bits: 5,
  have_sign: false,
}

///|
/// `split_cb_high`.
let speex_enc_split_cb_high : SpeexEncSplitParam = {
  subvect_size: 8,
  nb_subvect: 5,
  shape_cb: @audio_decode.speex_hexc_table,
  shape_bits: 7,
  have_sign: true,
}

///|
/// Narrowband submodes indexed by submode id (0..8); 0 is the null mode.
let speex_enc_nb_submodes : FixedArray[SpeexEncSubmode?] = [
  None,
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: true,
    have_subframe_gain: 0,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_lbr,
    ltp_quant: speex_enc_ltp_forced,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_noise,
    innovation_params: -1,
    comb_gain: -1.0,
    bits_per_frame: 43,
  }),
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 0,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_lbr,
    ltp_quant: speex_enc_ltp_3tap,
    ltp_params: 1,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 0,
    comb_gain: 0.6,
    bits_per_frame: 119,
  }),
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_lbr,
    ltp_quant: speex_enc_ltp_3tap,
    ltp_params: 2,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 2,
    comb_gain: 0.55,
    bits_per_frame: 160,
  }),
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_lbr,
    ltp_quant: speex_enc_ltp_3tap,
    ltp_params: 3,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 4,
    comb_gain: 0.45,
    bits_per_frame: 220,
  }),
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 3,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_nb,
    ltp_quant: speex_enc_ltp_3tap,
    ltp_params: 0,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 3,
    comb_gain: 0.25,
    bits_per_frame: 300,
  }),
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 3,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_nb,
    ltp_quant: speex_enc_ltp_3tap,
    ltp_params: 0,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 5,
    comb_gain: 0.15,
    bits_per_frame: 364,
  }),
  Some({
    lbr_pitch: -1,
    forced_pitch_gain: false,
    have_subframe_gain: 3,
    double_codebook: true,
    lsp_quant: speex_enc_lsp_nb,
    ltp_quant: speex_enc_ltp_3tap,
    ltp_params: 0,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 3,
    comb_gain: 0.05,
    bits_per_frame: 492,
  }),
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: true,
    have_subframe_gain: 0,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_lbr,
    ltp_quant: speex_enc_ltp_forced,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 1,
    comb_gain: 0.5,
    bits_per_frame: 79,
  }),
]

///|
/// Wideband submodes indexed by submode id (0..4); 0 is unused.
let speex_enc_wb_submodes : FixedArray[SpeexEncSubmode?] = [
  None,
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_high,
    ltp_quant: speex_enc_ltp_none,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_folding,
    innovation_params: -1,
    comb_gain: -1.0,
    bits_per_frame: 36,
  }),
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_high,
    ltp_quant: speex_enc_ltp_none,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 6,
    comb_gain: -1.0,
    bits_per_frame: 112,
  }),
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_high,
    ltp_quant: speex_enc_ltp_none,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 7,
    comb_gain: -1.0,
    bits_per_frame: 192,
  }),
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: true,
    lsp_quant: speex_enc_lsp_high,
    ltp_quant: speex_enc_ltp_none,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_split,
    innovation_params: 7,
    comb_gain: -1.0,
    bits_per_frame: 352,
  }),
]

///|
/// Ultra-wideband high-band submodes: only index 1 (`wb_submode1`, folding)
/// is defined; every other index behaves as the null mode.
let speex_enc_uwb_submodes : FixedArray[SpeexEncSubmode?] = [
  None,
  Some({
    lbr_pitch: 0,
    forced_pitch_gain: false,
    have_subframe_gain: 1,
    double_codebook: false,
    lsp_quant: speex_enc_lsp_high,
    ltp_quant: speex_enc_ltp_none,
    ltp_params: -1,
    innovation_quant: speex_enc_innov_folding,
    innovation_params: -1,
    comb_gain: -1.0,
    bits_per_frame: 36,
  }),
]

///|
/// `nb_mode`.
let speex_enc_nb_quality_map : FixedArray[Int32] = [
  1, 8, 2, 3, 3, 4, 4, 5, 5, 6, 7,
]

///|
/// `sb_wb_mode.low_quality_map`.
let speex_enc_wb_low_quality_map : FixedArray[Int32] = [
  1, 8, 2, 3, 4, 5, 5, 6, 6, 7, 7,
]

///|
/// `sb_wb_mode.quality_map`.
let speex_enc_wb_quality_map : FixedArray[Int32] = [
  1, 1, 1, 1, 1, 1, 2, 2, 3, 3, 4,
]

///|
/// `sb_uwb_mode.low_quality_map`.
let speex_enc_uwb_low_quality_map : FixedArray[Int32] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10,
]

///|
/// `sb_uwb_mode.quality_map`.
let speex_enc_uwb_quality_map : FixedArray[Int32] = [
  0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
]

///|
/// Sampling rate (Hz) for a Speex mode id.
fn speex_enc_rate_for_mode(mode : Int32) -> Int32 {
  match mode {
    0 => 8000
    1 => 16000
    2 => 32000
    _ => 0
  }
}

///|
/// Speex mode id for a sampling rate (Hz), or -1 when unsupported.
fn speex_enc_mode_for_rate(rate : Int32) -> Int32 {
  match rate {
    8000 => 0
    16000 => 1
    32000 => 2
    _ => -1
  }
}