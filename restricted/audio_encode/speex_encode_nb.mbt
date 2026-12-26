// Ported from libspeex 1.2.1: nb_celp.c (floating-point build).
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
// Speex 1.2.1 narrowband CELP encoder (`nb_celp.c`, floating-point build).
// Ported from libspeex 1.2.1 (BSD-3-Clause, see NOTICE / third_party/speex).

///|
/// Encoder state for all Speex modes. A narrowband encoder is a leaf; a
/// wideband encoder is a split-band layer whose `low` is a narrowband encoder;
/// an ultra-wideband encoder is a split-band layer whose `low` is a wideband
/// encoder (which in turn holds a narrowband encoder).
priv struct SpeexEncState {
  mode_id : Int32
  is_sb : Bool
  low : SpeexEncState?
  mut sampling_rate : Int32
  mut encode_submode : Bool
  mut complexity : Int32
  mut submode_id : Int32
  mut submode_select : Int32
  mut first : Bool
  gamma1 : Float
  gamma2 : Float
  lpc_floor : Float
  mut is_wideband : Bool
  mut highpass_enabled : Bool
  mut plc_tuning : Int32
  mut relative_quality : Float
  mut nb_bounded_pitch : Bool
  mut nb_cumul_gain : Float
  nb_pitch : FixedArray[Int32]
  nb_win_buf : FixedArray[Float]
  nb_exc_buf : FixedArray[Float]
  nb_sw_buf : FixedArray[Float]
  nb_old_lsp : FixedArray[Float]
  nb_old_qlsp : FixedArray[Float]
  nb_mem_sp : FixedArray[Float]
  nb_mem_sw : FixedArray[Float]
  nb_mem_sw_whole : FixedArray[Float]
  nb_mem_exc : FixedArray[Float]
  nb_mem_exc2 : FixedArray[Float]
  nb_mem_hp : FixedArray[Float]
  nb_pi_gain : FixedArray[Float]
  sb_full_frame_size : Int32
  sb_frame_size : Int32
  sb_subframe_size : Int32
  sb_nb_subframes : Int32
  sb_window_size : Int32
  sb_lpc_size : Int32
  sb_high : FixedArray[Float]
  sb_h0_mem : FixedArray[Float]
  sb_old_lsp : FixedArray[Float]
  sb_old_qlsp : FixedArray[Float]
  sb_interp_qlpc : FixedArray[Float]
  sb_pi_gain : FixedArray[Float]
  sb_exc_rms : FixedArray[Float]
  sb_mem_sp : FixedArray[Float]
  sb_mem_sp2 : FixedArray[Float]
  sb_mem_sw : FixedArray[Float]
  mut innov_rms_save : FixedArray[Float]?
}

///|
/// Constants from `nb_celp.c`.
let speex_enc_nb_frame_size : Int32 = 160

///|
let speex_enc_nb_subframe_size : Int32 = 40

///|
let speex_enc_nb_lookahead : Int32 = 40

///|
let speex_enc_nb_pitch_start : Int32 = 17

///|
let speex_enc_nb_pitch_end : Int32 = 144

///|
let speex_enc_nb_exc_history : Int32 = 146

///|
/// Build a zero-initialized encoder state shell (mirrors `speex_alloc` calloc).
/// `frame_size`/`subframe_size`/`lpc_size` are the split-band parameters
/// (ignored for a narrowband leaf).
fn speex_enc_state_shell(
  mode_id : Int32,
  is_sb : Bool,
  low : SpeexEncState?,
  frame_size : Int32,
  subframe_size : Int32,
  lpc_size : Int32,
) -> SpeexEncState {
  let lpc_n = if is_sb { lpc_size } else { 10 }
  let nb_exc_n = if is_sb { 0 } else { 306 }
  let nb_s = if is_sb { 0 } else { subframe_size }
  let sub_n = if is_sb { frame_size / subframe_size } else { 0 }
  let win_n = if is_sb { frame_size + subframe_size } else { 0 }
  let default_submode = match mode_id {
    0 => 5
    1 => 3
    2 => 1
    _ => 0
  }
  let gamma1 : Float = if is_sb { 0.9 } else { 0.92 }
  let gamma2 : Float = 0.6
  let lpc_floor : Float = 0.0002
  let sampling_rate = match mode_id {
    0 => 8000
    1 => 16000
    2 => 32000
    _ => 8000
  }
  {
    mode_id,
    is_sb,
    low,
    sampling_rate,
    encode_submode: true,
    complexity: 2,
    submode_id: default_submode,
    submode_select: default_submode,
    first: true,
    gamma1,
    gamma2,
    lpc_floor,
    is_wideband: false,
    highpass_enabled: true,
    plc_tuning: 2,
    relative_quality: 0.0,
    nb_bounded_pitch: true,
    nb_cumul_gain: 1024.0,
    nb_pitch: FixedArray::make(if is_sb { 0 } else { 4 }, 0),
    nb_win_buf: FixedArray::make(if is_sb { 0 } else { 40 }, 0.0),
    nb_exc_buf: FixedArray::make(nb_exc_n, 0.0),
    nb_sw_buf: FixedArray::make(nb_exc_n, 0.0),
    nb_old_lsp: FixedArray::make(if is_sb { 0 } else { 10 }, 0.0),
    nb_old_qlsp: FixedArray::make(if is_sb { 0 } else { 10 }, 0.0),
    nb_mem_sp: FixedArray::make(lpc_n, 0.0),
    nb_mem_sw: FixedArray::make(lpc_n, 0.0),
    nb_mem_sw_whole: FixedArray::make(lpc_n, 0.0),
    nb_mem_exc: FixedArray::make(lpc_n, 0.0),
    nb_mem_exc2: FixedArray::make(lpc_n, 0.0),
    nb_mem_hp: FixedArray::make(if is_sb { 0 } else { 2 }, 0.0),
    nb_pi_gain: FixedArray::make(if is_sb { 0 } else { 4 }, 0.0),
    sb_full_frame_size: if is_sb { 2 * frame_size } else { 0 },
    sb_frame_size: if is_sb { frame_size } else { 0 },
    sb_subframe_size: if is_sb { subframe_size } else { 0 },
    sb_nb_subframes: sub_n,
    sb_window_size: win_n,
    sb_lpc_size: if is_sb { lpc_size } else { 0 },
    sb_high: FixedArray::make(if is_sb { subframe_size } else { 0 }, 0.0),
    sb_h0_mem: FixedArray::make(if is_sb { 64 } else { 0 }, 0.0),
    sb_old_lsp: FixedArray::make(if is_sb { lpc_size } else { 0 }, 0.0),
    sb_old_qlsp: FixedArray::make(if is_sb { lpc_size } else { 0 }, 0.0),
    sb_interp_qlpc: FixedArray::make(if is_sb { lpc_size } else { 0 }, 0.0),
    sb_pi_gain: FixedArray::make(sub_n, 0.0),
    sb_exc_rms: FixedArray::make(sub_n, 0.0),
    sb_mem_sp: FixedArray::make(if is_sb { lpc_size } else { 0 }, 0.0),
    sb_mem_sp2: FixedArray::make(if is_sb { lpc_size } else { 0 }, 0.0),
    sb_mem_sw: FixedArray::make(if is_sb { lpc_size } else { 0 }, 0.0),
    innov_rms_save: None,
  }
}

///|
/// `nb_encoder_init`: narrowband encoder with default submode 5.
fn speex_enc_new_nb() -> SpeexEncState {
  let st = speex_enc_state_shell(0, false, None, 160, 40, 10)
  let pi : Float = 3.1415927
  for i in 0..<10 {
    st.nb_old_lsp[i] = (pi * Float::from_int(i + 1)) / 11.0
  }
  st
}

///|
/// `SPEEX_SET_INNOVATION_SAVE`: install (or clear) the per-subframe
/// innovation RMS output sink.
fn speex_enc_set_innov_save(
  st : SpeexEncState,
  save : FixedArray[Float]?,
) -> Unit {
  st.innov_rms_save = save
}

///|
/// Fetch the mandatory low-band encoder state of a split-band layer.
fn speex_enc_state_low(st : SpeexEncState) -> SpeexEncState {
  match st.low {
    Some(l) => l
    None => abort("speex: missing low-band encoder")
  }
}

///|
/// `SPEEX_SET_WIDEBAND`: forwarded to the lowest (narrowband) encoder.
fn speex_enc_set_wideband(st : SpeexEncState, wb : Bool) -> Unit {
  if st.is_sb {
    speex_enc_set_wideband(speex_enc_state_low(st), wb)
  } else {
    st.is_wideband = wb
  }
}

///|
/// `SPEEX_SET_HIGHPASS`: forwarded to the lowest encoder.
fn speex_enc_set_highpass(st : SpeexEncState, enabled : Bool) -> Unit {
  if st.is_sb {
    speex_enc_set_highpass(speex_enc_state_low(st), enabled)
  } else {
    st.highpass_enabled = enabled
  }
}

///|
/// `SPEEX_SET_PLC_TUNING` (forwarded to the lowest encoder).
fn speex_enc_set_plc_tuning(st : SpeexEncState, v : Int32) -> Unit {
  if st.is_sb {
    speex_enc_set_plc_tuning(speex_enc_state_low(st), v)
  } else {
    let mut t = v
    if t > 100 {
      t = 100
    }
    st.plc_tuning = t
  }
}

///|
/// `SPEEX_SET_SAMPLING_RATE`: split-band layers halve the rate towards the
/// low-band encoder.
fn speex_enc_set_sampling_rate(st : SpeexEncState, rate : Int32) -> Unit {
  st.sampling_rate = rate
  if st.is_sb {
    speex_enc_set_sampling_rate(speex_enc_state_low(st), rate >> 1)
  }
}

///|
/// `SPEEX_SET_SUBMODE_ENCODING`, forwarded down the split-band chain.
fn speex_enc_set_submode_encoding(st : SpeexEncState, v : Bool) -> Unit {
  st.encode_submode = v
  if st.is_sb {
    speex_enc_set_submode_encoding(speex_enc_state_low(st), v)
  }
}

///|
/// `SPEEX_SET_COMPLEXITY`, forwarded down the chain. The split-band layer
/// clamps the value to at least 1.
fn speex_enc_set_complexity(st : SpeexEncState, c_in : Int32) -> Unit {
  if st.is_sb {
    speex_enc_set_complexity(speex_enc_state_low(st), c_in)
    let mut c = c_in
    if c < 1 {
      c = 1
    }
    st.complexity = c
  } else {
    speex_enc_nb_set_complexity(st, c_in)
  }
}

///|
/// Quality selection for a narrowband encoder (`SPEEX_SET_QUALITY`).
fn speex_enc_nb_set_quality(st : SpeexEncState, quality_in : Int32) -> Unit {
  let mut q = quality_in
  if q < 0 {
    q = 0
  }
  if q > 10 {
    q = 10
  }
  st.submode_select = speex_enc_nb_quality_map[q]
  st.submode_id = st.submode_select
}

///|
/// `SPEEX_SET_MODE` on a narrowband encoder sets the submode directly.
fn speex_enc_nb_set_mode(st : SpeexEncState, submode : Int32) -> Unit {
  st.submode_id = submode
  st.submode_select = submode
}

///|
/// `SPEEX_SET_COMPLEXITY` for narrowband.
fn speex_enc_nb_set_complexity(st : SpeexEncState, c_in : Int32) -> Unit {
  let mut c = c_in
  if c < 0 {
    c = 0
  }
  st.complexity = c
}

///|
/// Return the narrowband submode descriptor for the current submode id.
fn speex_enc_nb_submode(st : SpeexEncState) -> SpeexEncSubmode? {
  let id = st.submode_id
  if id >= 0 && id < speex_enc_nb_submodes.length() {
    speex_enc_nb_submodes[id]
  } else {
    None
  }
}

///|
/// `nb_encode` (float build, CBR / no VBR or DTX). Writes one frame of
/// `nb_frame_size` float samples starting at `in_off`.
fn speex_enc_nb_encode(
  st : SpeexEncState,
  in_arr : FixedArray[Float],
  in_off : Int32,
  bits : SpeexEncBits,
) -> Int32 {
  let exc_base = speex_enc_nb_exc_history
  let frame = speex_enc_nb_frame_size
  let sub_size = speex_enc_nb_subframe_size
  // Move signals one frame towards the past.
  for i in 0..<exc_base {
    st.nb_exc_buf[i] = st.nb_exc_buf[i + frame]
    st.nb_sw_buf[i] = st.nb_sw_buf[i + frame]
  }
  // High-pass filter the input in place.
  if st.highpass_enabled {
    let filt_id = if st.is_wideband { 2 } else { 0 }
    speex_enc_highpass(in_arr, in_off, in_arr, in_off, frame, filt_id, st.nb_mem_hp)
  }
  let w_sig : FixedArray[Float] = FixedArray::make(200, 0.0)
  let autocorr : FixedArray[Float] = FixedArray::make(11, 0.0)
  for i in 0..<40 {
    w_sig[i] = st.nb_win_buf[i] * speex_enc_lpc_window[i]
  }
  for i in 40..<200 {
    w_sig[i] = in_arr[in_off + i - 40] * speex_enc_lpc_window[i]
  }
  speex_enc_autocorr(w_sig, 0, autocorr, 11, 200)
  autocorr[0] = autocorr[0] + autocorr[0] * st.lpc_floor
  for i in 0..<11 {
    autocorr[i] = autocorr[i] * speex_enc_lag_window[i]
  }
  autocorr[0] = autocorr[0] + 1.0
  let lpc : FixedArray[Float] = FixedArray::make(10, 0.0)
  let _ = speex_enc_lpc(lpc, autocorr, 10)
  let lsp : FixedArray[Float] = FixedArray::make(10, 0.0)
  let roots = speex_enc_lpc_to_lsp(lpc, 0, 10, lsp, 0, 10, 0.2)
  if roots != 10 {
    for i in 0..<10 {
      lsp[i] = st.nb_old_lsp[i]
    }
  }
  let bw_lpc1 : FixedArray[Float] = FixedArray::make(10, 0.0)
  let bw_lpc2 : FixedArray[Float] = FixedArray::make(10, 0.0)
  let interp_lsp : FixedArray[Float] = FixedArray::make(10, 0.0)
  let interp_qlsp : FixedArray[Float] = FixedArray::make(10, 0.0)
  let interp_lpc : FixedArray[Float] = FixedArray::make(10, 0.0)
  let interp_qlpc : FixedArray[Float] = FixedArray::make(10, 0.0)
  if st.first {
    for i in 0..<10 {
      interp_lsp[i] = lsp[i]
    }
  } else {
    speex_enc_lsp_interpolate(
      st.nb_old_lsp, 0, lsp, 0, interp_lsp, 0, 10, 4, 8, 0.002,
    )
  }
  speex_enc_lsp_to_lpc(interp_lsp, 0, interp_lpc, 0, 10)
  let mut ol_pitch = 0
  let mut ol_pitch_coef : Float = 0.0
  let submode0 = speex_enc_nb_submode(st)
  let do_open_loop = match submode0 {
    None => true
    Some(sm) =>
      (st.complexity > 2 && sm.have_subframe_gain < 3) ||
        sm.forced_pitch_gain ||
        sm.lbr_pitch != -1
  }
  if do_open_loop {
    let nol_pitch : FixedArray[Int32] = FixedArray::make(6, 0)
    let nol_pitch_coef : FixedArray[Float] = FixedArray::make(6, 0.0)
    speex_enc_bw_lpc(0.9, interp_lpc, 0, bw_lpc1, 0, 10)
    speex_enc_bw_lpc(0.55, interp_lpc, 0, bw_lpc2, 0, 10)
    for i in 0..<40 {
      st.nb_sw_buf[exc_base + i] = st.nb_win_buf[i]
    }
    for i in 0..<120 {
      st.nb_sw_buf[exc_base + 40 + i] = in_arr[in_off + i]
    }
    speex_enc_filter_mem16(
      st.nb_sw_buf, exc_base, bw_lpc1, bw_lpc2, st.nb_sw_buf, exc_base, frame, 10,
      st.nb_mem_sw_whole,
    )
    speex_enc_open_loop_nbest_pitch(
      st.nb_sw_buf, exc_base, speex_enc_nb_pitch_start, speex_enc_nb_pitch_end,
      frame, nol_pitch, 0, Some(nol_pitch_coef), 0, 6,
    )
    ol_pitch = nol_pitch[0]
    ol_pitch_coef = nol_pitch_coef[0]
    for i in 1..<6 {
      let pi = nol_pitch[i]
      if nol_pitch_coef[i].to_double() >
        0.85 * nol_pitch_coef[0].to_double() {
        if (2 * pi - ol_pitch).abs() <= 2 ||
          (3 * pi - ol_pitch).abs() <= 3 ||
          (4 * pi - ol_pitch).abs() <= 4 ||
          (5 * pi - ol_pitch).abs() <= 5 {
          ol_pitch = pi
        }
      }
    }
  }
  // Compute the real excitation.
  speex_enc_fir_mem16(
    st.nb_win_buf, 0, interp_lpc, st.nb_exc_buf, exc_base, 40, 10, st.nb_mem_exc,
  )
  speex_enc_fir_mem16(
    in_arr, in_off, interp_lpc, st.nb_exc_buf, exc_base + 40, 120, 10,
    st.nb_mem_exc,
  )
  let g = speex_enc_compute_rms(st.nb_exc_buf, exc_base, frame)
  let mut ol_gain : Float = 0.0
  if st.submode_id != 1 && ol_pitch > 0 {
    let cc : Float = ol_pitch_coef * ol_pitch_coef
    // Float32 chain as in the C float build: MULT16_32_Q15(.8, SHL32(cc,16)),
    // QCONST32(1.) - that, spx_sqrt (double sqrt rounded to float), then
    // MULT16_16_Q14(QCONST16(1.1), .) and MULT16_16(g, .).
    let c08 : Float = 0.8
    let c11 : Float = 1.1
    let inner : Float = 1.0 - c08 * cc
    let sq : Float = Float::from_double(inner.to_double().sqrt())
    let k : Float = c11 * sq
    ol_gain = g * k
  } else {
    ol_gain = g
  }
  // No VBR/VAD/DTX in this port.
  st.relative_quality = -1.0
  if st.encode_submode {
    bits.pack(0, 1)
    bits.pack(st.submode_id, 4)
  }
  let sm = match speex_enc_nb_submode(st) {
    None => {
      for i in 0..<frame {
        st.nb_exc_buf[exc_base + i] = speex_enc_very_small
        st.nb_sw_buf[exc_base + i] = speex_enc_very_small
      }
      for i in 0..<10 {
        st.nb_mem_sw[i] = 0.0
        st.nb_mem_sp[i] = 0.0
      }
      st.first = true
      st.nb_bounded_pitch = true
      for i in 0..<40 {
        st.nb_win_buf[i] = in_arr[in_off + 120 + i]
      }
      return 0
    }
    Some(s) => s
  }
  if st.first {
    for i in 0..<10 {
      st.nb_old_lsp[i] = lsp[i]
    }
  }
  let qlsp : FixedArray[Float] = FixedArray::make(10, 0.0)
  match sm.lsp_quant {
    0 => speex_enc_lsp_quant_lbr(lsp, 0, qlsp, 0, 10, bits)
    1 => speex_enc_lsp_quant_nb(lsp, 0, qlsp, 0, 10, bits)
    _ => speex_enc_lsp_quant_high(lsp, 0, qlsp, 0, 10, bits)
  }
  if sm.lbr_pitch != -1 {
    bits.pack(ol_pitch - 17, 7)
  }
  if sm.forced_pitch_gain {
    ol_pitch_coef = Float::from_double(0.9 * ol_pitch_coef.to_double())
    let t15 : Float = 15.0 * ol_pitch_coef
    let q_raw = @math.floor(0.5 + t15.to_double()).to_int()
    let quant = if q_raw < 0 {
      0
    } else if q_raw > 15 {
      15
    } else {
      q_raw
    }
    bits.pack(quant, 4)
    ol_pitch_coef = Float::from_double(
      0.066667 * Float::from_int(quant).to_double(),
    )
  }
  let qe_raw = @math.floor(
    0.5 + 3.5 * @math.ln(ol_gain.to_double() * 1.0),
  ).to_int()
  let qe = if qe_raw < 0 {
    0
  } else if qe_raw > 31 {
    31
  } else {
    qe_raw
  }
  bits.pack(qe, 5)
  ol_gain = Float::from_double(@math.exp(Float::from_int(qe).to_double() / 3.5))
  if st.first {
    for i in 0..<10 {
      st.nb_old_qlsp[i] = qlsp[i]
    }
  }
  let target : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let innov : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let innov2 : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let exc32 : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let syn_resp : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let mem : FixedArray[Float] = FixedArray::make(10, 0.0)
  for sub in 0..<4 {
    let offset = sub_size * sub
    let exc_off = exc_base + offset
    let sw_off = exc_base + offset
    speex_enc_lsp_interpolate(
      st.nb_old_lsp, 0, lsp, 0, interp_lsp, 0, 10, sub, 4, 0.002,
    )
    speex_enc_lsp_interpolate(
      st.nb_old_qlsp, 0, qlsp, 0, interp_qlsp, 0, 10, sub, 4, 0.002,
    )
    speex_enc_lsp_to_lpc(interp_lsp, 0, interp_lpc, 0, 10)
    speex_enc_lsp_to_lpc(interp_qlsp, 0, interp_qlpc, 0, 10)
    let mut pi_gain : Float = 1.0
    let mut i = 0
    while i < 10 {
      pi_gain = pi_gain + (interp_qlpc[i + 1] - interp_qlpc[i])
      i += 2
    }
    st.nb_pi_gain[sub] = pi_gain
    speex_enc_bw_lpc(st.gamma1, interp_lpc, 0, bw_lpc1, 0, 10)
    speex_enc_bw_lpc(st.gamma2, interp_lpc, 0, bw_lpc2, 0, 10)
    // Weighted signal for this subframe.
    if sub == 0 {
      for i in 0..<sub_size {
        st.nb_sw_buf[sw_off + i] = st.nb_win_buf[i]
      }
    } else {
      let in_base = in_off + (sub - 1) * sub_size
      for i in 0..<sub_size {
        st.nb_sw_buf[sw_off + i] = in_arr[in_base + i]
      }
    }
    let response_bound = if st.complexity == 0 { 20 } else { sub_size }
    speex_enc_compute_impulse_response(
      interp_qlpc, bw_lpc1, bw_lpc2, syn_resp, response_bound, 10,
    )
    for i in response_bound..<sub_size {
      syn_resp[i] = speex_enc_very_small
    }
    // Compute the zero response.
    for i in 0..<10 {
      mem[i] = st.nb_mem_sp[i]
    }
    for i in 0..<sub_size {
      st.nb_exc_buf[exc_off + i] = speex_enc_very_small
    }
    speex_enc_iir_mem16(
      st.nb_exc_buf, exc_off, interp_qlpc, st.nb_exc_buf, exc_off, sub_size, 10, mem,
    )
    for i in 0..<10 {
      mem[i] = st.nb_mem_sw[i]
    }
    speex_enc_filter_mem16(
      st.nb_exc_buf, exc_off, bw_lpc1, bw_lpc2, st.nb_exc_buf, exc_off, sub_size,
      10, mem,
    )
    // Weighted signal.
    for i in 0..<10 {
      mem[i] = st.nb_mem_sw[i]
    }
    speex_enc_filter_mem16(
      st.nb_sw_buf, sw_off, bw_lpc1, bw_lpc2, st.nb_sw_buf, sw_off, sub_size, 10,
      mem,
    )
    if st.complexity == 0 {
      for i in 0..<10 {
        st.nb_mem_sw[i] = mem[i]
      }
    }
    for i in 0..<sub_size {
      target[i] = st.nb_sw_buf[sw_off + i] - st.nb_exc_buf[exc_off + i]
    }
    // Excitation from the input signal (LPC analysis residual).
    if sub == 0 {
      for i in 0..<sub_size {
        st.nb_exc_buf[exc_off + i] = st.nb_win_buf[i]
      }
    } else {
      let in_base = in_off + (sub - 1) * sub_size
      for i in 0..<sub_size {
        st.nb_exc_buf[exc_off + i] = in_arr[in_base + i]
      }
    }
    speex_enc_fir_mem16(
      st.nb_exc_buf, exc_off, interp_qlpc, st.nb_exc_buf, exc_off, sub_size, 10,
      st.nb_mem_exc2,
    )
    // Long-term prediction.
    let mut pit_min = 17
    let mut pit_max = 144
    if sm.lbr_pitch != -1 {
      let margin = sm.lbr_pitch
      if margin != 0 {
        if ol_pitch < 17 + margin - 1 {
          ol_pitch = 17 + margin - 1
        }
        if ol_pitch > 144 - margin {
          ol_pitch = 144 - margin
        }
        pit_min = ol_pitch - margin + 1
        pit_max = ol_pitch + margin
      } else {
        pit_min = ol_pitch
        pit_max = ol_pitch
      }
    }
    if st.nb_bounded_pitch && pit_max > offset {
      pit_max = offset
    }
    let pitch : Int32 = if sm.ltp_quant == 1 {
      let ltp = speex_enc_ltp_params_at(sm.ltp_params)
      let (p, new_cumul) = speex_enc_pitch_search_3tap(
        target, 0, st.nb_sw_buf, sw_off, interp_qlpc, bw_lpc1, bw_lpc2, exc32, 0,
        st.nb_exc_buf, exc_off, ltp.gain_cdbk, 0, ltp.gain_bits, ltp.pitch_bits,
        pit_min, pit_max, 10, sub_size, bits, syn_resp, 0, st.complexity, 0,
        st.plc_tuning, st.nb_cumul_gain,
      )
      st.nb_cumul_gain = new_cumul
      p
    } else {
      speex_enc_forced_pitch_quant(
        target, 0, interp_qlpc, bw_lpc1, bw_lpc2, exc32, 0, st.nb_exc_buf, exc_off,
        pit_min, ol_pitch_coef, 10, sub_size,
      )
    }
    st.nb_pitch[sub] = pitch
    for i in 0..<sub_size {
      innov[i] = 0.0
      st.nb_exc_buf[exc_off + i] = st.nb_exc_buf[exc_off + i] - exc32[i]
    }
    // Compute target innovation (excitation minus LTP prediction).
    let mut ener = speex_enc_compute_rms(st.nb_exc_buf, exc_off, sub_size)
    let fine_gain = ener / ol_gain
    match sm.have_subframe_gain {
      3 => {
        let qe2 = speex_enc_scal_quant(
          fine_gain, speex_enc_exc_gain_quant_scal3_bound, 0, 8,
        )
        bits.pack(qe2, 3)
        ener = speex_enc_exc_gain_quant_scal3[qe2] * ol_gain
      }
      1 => {
        let qe2 = speex_enc_scal_quant(
          fine_gain, speex_enc_exc_gain_quant_scal1_bound, 0, 2,
        )
        bits.pack(qe2, 1)
        ener = speex_enc_exc_gain_quant_scal1[qe2] * ol_gain
      }
      _ => ener = ol_gain
    }
    speex_enc_signal_div(target, 0, target, 0, ener, sub_size)
    // Innovation codebook search.
    match sm.innovation_quant {
      1 => {
        let sp = speex_enc_split_params_at(sm.innovation_params)
        speex_enc_split_cb_search_shape_sign(
          target, interp_qlpc, bw_lpc1, bw_lpc2, sp, 10, sub_size, innov, syn_resp,
          bits, st.complexity, sm.double_codebook,
        )
      }
      0 => {
        speex_enc_noise_codebook_quant(
          target, interp_qlpc, bw_lpc1, bw_lpc2, 10, sub_size, innov,
        )
      }
      _ =>
        abort("speex: innovation folding is only valid in split-band modes")
    }
    speex_enc_signal_mul(innov, 0, innov, 0, ener, sub_size)
    if sm.double_codebook {
      let scale22 : Float = 2.2
      for i in 0..<sub_size {
        innov2[i] = 0.0
        target[i] = scale22 * target[i]
      }
      match sm.innovation_quant {
        1 => {
          let sp = speex_enc_split_params_at(sm.innovation_params)
          speex_enc_split_cb_search_shape_sign(
            target, interp_qlpc, bw_lpc1, bw_lpc2, sp, 10, sub_size, innov2,
            syn_resp, bits, st.complexity, false,
          )
        }
        0 => {
          speex_enc_noise_codebook_quant(
            target, interp_qlpc, bw_lpc1, bw_lpc2, 10, sub_size, innov2,
          )
        }
        _ => abort("speex: innovation folding is only valid in split-band modes")
      }
      let scale : Float = 0.454545
      let s2 : Float = scale * ener
      speex_enc_signal_mul(innov2, 0, innov2, 0, s2, sub_size)
      for i in 0..<sub_size {
        innov[i] = innov[i] + innov2[i]
      }
    }
    // Keep the signal for the next subframe/A frame.
    for i in 0..<sub_size {
      st.nb_exc_buf[exc_off + i] = exc32[i] + innov[i]
    }
    match st.innov_rms_save {
      Some(save) =>
        save[sub] = speex_enc_compute_rms(innov, 0, sub_size)
      None => ()
    }
    // Compute the weighted signal for the next subframe.
    speex_enc_iir_mem16(
      st.nb_exc_buf, exc_off, interp_qlpc, st.nb_sw_buf, sw_off, sub_size, 10,
      st.nb_mem_sp,
    )
    if st.complexity != 0 {
      speex_enc_filter_mem16(
        st.nb_sw_buf, sw_off, bw_lpc1, bw_lpc2, st.nb_sw_buf, sw_off, sub_size, 10,
        st.nb_mem_sw,
      )
    }
  }
  if st.submode_id >= 1 {
    for i in 0..<10 {
      st.nb_old_lsp[i] = lsp[i]
      st.nb_old_qlsp[i] = qlsp[i]
    }
  }
  if st.submode_id == 1 {
    bits.pack(0, 4)
  }
  st.first = false
  // Update the window buffer.
  for i in 0..<40 {
    st.nb_win_buf[i] = in_arr[in_off + 120 + i]
  }
  let submode_end = speex_enc_nb_submode(st)
  let is_noise = match submode_end {
    Some(s) => s.innovation_quant == 0
    None => true
  }
  st.nb_bounded_pitch = is_noise || st.submode_id == 0
  1
}

///|
/// Look up an LTP parameter table by index.
fn speex_enc_ltp_params_at(idx : Int32) -> SpeexEncLtpParam {
  match idx {
    0 => speex_enc_ltp_params_nb
    1 => speex_enc_ltp_params_vlbr
    2 => speex_enc_ltp_params_lbr
    _ => speex_enc_ltp_params_med
  }
}

///|
/// Look up a split codebook parameter table by index.
fn speex_enc_split_params_at(idx : Int32) -> SpeexEncSplitParam {
  match idx {
    0 => speex_enc_split_cb_nb_vlbr
    1 => speex_enc_split_cb_nb_ulbr
    2 => speex_enc_split_cb_nb_lbr
    3 => speex_enc_split_cb_nb
    4 => speex_enc_split_cb_nb_med
    5 => speex_enc_split_cb_sb
    6 => speex_enc_split_cb_high_lbr
    _ => speex_enc_split_cb_high
  }
}