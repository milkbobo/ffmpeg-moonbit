// Ported from libspeex 1.2.1: sb_celp.c (floating-point build).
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
// Speex 1.2.1 split-band (wideband / ultra-wideband) CELP encoder
// (`sb_celp.c`, floating-point build).
// Ported from libspeex 1.2.1 (BSD-3-Clause, see NOTICE / third_party/speex).

///|
/// Submode table of a split-band layer.
fn speex_enc_sb_submodes(st : SpeexEncState) -> FixedArray[SpeexEncSubmode?] {
  if st.mode_id == 1 {
    speex_enc_wb_submodes
  } else {
    speex_enc_uwb_submodes
  }
}

///|
/// Current submode descriptor of a split-band layer.
fn speex_enc_sb_submode(st : SpeexEncState) -> SpeexEncSubmode? {
  let subs = speex_enc_sb_submodes(st)
  let id = st.submode_id
  if id >= 0 && id < subs.length() {
    subs[id]
  } else {
    None
  }
}

///|
/// `SPEEX_SET_QUALITY` for any encoder layer.
fn speex_enc_set_quality(st : SpeexEncState, q_in : Int32) -> Unit {
  if st.is_sb {
    let mut q = q_in
    if q < 0 {
      q = 0
    }
    if q > 10 {
      q = 10
    }
    let qmap = if st.mode_id == 1 {
      speex_enc_wb_quality_map
    } else {
      speex_enc_uwb_quality_map
    }
    let lqmap = if st.mode_id == 1 {
      speex_enc_wb_low_quality_map
    } else {
      speex_enc_uwb_low_quality_map
    }
    st.submode_select = qmap[q]
    st.submode_id = st.submode_select
    speex_enc_set_mode(speex_enc_state_low(st), lqmap[q])
  } else {
    speex_enc_nb_set_quality(st, q_in)
  }
}

///|
/// `SPEEX_SET_MODE`: on a split-band layer this is an alias of quality
/// selection; on a narrowband encoder it sets the submode directly.
fn speex_enc_set_mode(st : SpeexEncState, v : Int32) -> Unit {
  if st.is_sb {
    speex_enc_set_quality(st, v)
  } else {
    speex_enc_nb_set_mode(st, v)
  }
}

///|
/// `sb_encoder_init` for wideband (mode 1) or ultra-wideband (mode 2).
fn speex_enc_new_sb(mode_id : Int32) -> SpeexEncState {
  let low = if mode_id == 2 {
    speex_enc_new_sb(1)
  } else {
    speex_enc_new_nb()
  }
  let frame_size = if mode_id == 2 { 320 } else { 160 }
  let sub_size = if mode_id == 2 { 80 } else { 40 }
  let st = speex_enc_state_shell(
    mode_id, true, Some(low), frame_size, sub_size, 8,
  )
  let pi : Float = 3.1415927
  for i in 0..<8 {
    st.sb_old_lsp[i] = (pi * Float::from_int(i + 1)) / 9.0
  }
  speex_enc_set_quality(low, 9)
  speex_enc_set_wideband(low, true)
  st
}

///|
/// Submode id of the narrowband leaf reached by following `low`.
fn speex_enc_lowest_submode_id(st : SpeexEncState) -> Int32 {
  let mut cur = st
  while cur.is_sb {
    cur = speex_enc_state_low(cur)
  }
  cur.submode_id
}

///|
/// `SPEEX_GET_PI_GAIN` of an encoder layer (NB or split-band).
fn speex_enc_pi_gain(st : SpeexEncState, out : FixedArray[Float]) -> Unit {
  if st.is_sb {
    for i in 0..<4 {
      out[i] = st.sb_pi_gain[i]
    }
  } else {
    for i in 0..<4 {
      out[i] = st.nb_pi_gain[i]
    }
  }
}

///|
/// `SPEEX_GET_EXC` of an encoder layer: per-subframe RMS of the excitation.
fn speex_enc_get_exc(st : SpeexEncState, out : FixedArray[Float]) -> Unit {
  if st.is_sb {
    for i in 0..<4 {
      out[i] = st.sb_exc_rms[i]
    }
  } else {
    for i in 0..<4 {
      out[i] = speex_enc_compute_rms(
        st.nb_exc_buf, speex_enc_nb_exc_history + i * 40, 40,
      )
    }
  }
}

///|
/// `sb_encode` (float build, CBR / no VBR, VAD or DTX). Consumes one full-band
/// frame of `2 * sb_frame_size` samples starting at `in_off`.
fn speex_enc_sb_encode(
  st : SpeexEncState,
  in_arr : FixedArray[Float],
  in_off : Int32,
  bits : SpeexEncBits,
) -> Int32 {
  let frame = st.sb_frame_size
  let sub_size = st.sb_subframe_size
  let nsub = st.sb_nb_subframes
  let lpc_size = st.sb_lpc_size
  let window_size = st.sb_window_size
  let full = st.sb_full_frame_size
  // Split into low and high band via the QMF analysis filter bank.
  let low : FixedArray[Float] = FixedArray::make(frame, 0.0)
  let high_new : FixedArray[Float] = FixedArray::make(frame, 0.0)
  speex_enc_qmf_decomp(
    in_arr, in_off, @audio_decode.speex_h0, low, 0, high_new, 0, full, 64,
    st.sb_h0_mem,
  )
  // Assemble the high-band analysis window: `sub_size` samples of history
  // followed by the current high-band frame.
  let high : FixedArray[Float] = FixedArray::make(window_size, 0.0)
  for i in 0..<sub_size {
    high[i] = st.sb_high[i]
  }
  for i in 0..<frame {
    high[sub_size + i] = high_new[i]
  }
  for i in 0..<sub_size {
    st.sb_high[i] = high[frame + i]
  }
  // Encode the low band (recursing into the WB layer for UWB).
  let low_st = speex_enc_state_low(st)
  let low_innov_rms : FixedArray[Float] = FixedArray::make(nsub, 0.0)
  speex_enc_set_innov_save(low_st, Some(low_innov_rms))
  let _ = if low_st.is_sb {
    speex_enc_sb_encode(low_st, low, 0, bits)
  } else {
    speex_enc_nb_encode(low_st, low, 0, bits)
  }
  let low_pi_gain : FixedArray[Float] = FixedArray::make(nsub, 0.0)
  let low_exc_rms : FixedArray[Float] = FixedArray::make(nsub, 0.0)
  speex_enc_pi_gain(low_st, low_pi_gain)
  speex_enc_get_exc(low_st, low_exc_rms)
  let dtx = speex_enc_lowest_submode_id(low_st) == 0
  // High-band LPC analysis.
  let autocorr : FixedArray[Float] = FixedArray::make(lpc_size + 1, 0.0)
  let w_sig : FixedArray[Float] = FixedArray::make(window_size, 0.0)
  if sub_size == 80 {
    for i in 0..<window_size {
      w_sig[i] = high[i] * speex_enc_lpc_window[i >> 1]
    }
  } else {
    for i in 0..<window_size {
      w_sig[i] = high[i] * speex_enc_lpc_window[i]
    }
  }
  speex_enc_autocorr(w_sig, 0, autocorr, lpc_size + 1, window_size)
  autocorr[0] = autocorr[0] + autocorr[0] * st.lpc_floor
  for i in 0..=lpc_size {
    autocorr[i] = autocorr[i] * speex_enc_lag_window[i]
  }
  let lpc : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let _ = speex_enc_lpc(lpc, autocorr, lpc_size)
  let lsp : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let mut roots = speex_enc_lpc_to_lsp(lpc, 0, lpc_size, lsp, 0, 10, 0.2)
  if roots != lpc_size {
    roots = speex_enc_lpc_to_lsp(lpc, 0, lpc_size, lsp, 0, 10, 0.05)
    if roots != lpc_size {
      for i in 0..<lpc_size {
        lsp[i] = st.sb_old_lsp[i]
      }
    }
  }
  if st.encode_submode {
    bits.pack(1, 1)
    bits.pack(if dtx { 0 } else { st.submode_id }, 3)
  }
  // Null submode: transmit nothing, fade the high band to zero excitation.
  let sm = match speex_enc_sb_submode(st) {
    Some(s) if !dtx => s
    _ => {
      for i in 0..<frame {
        high[sub_size + i] = speex_enc_very_small
      }
      for i in 0..<lpc_size {
        st.sb_mem_sw[i] = 0.0
      }
      st.first = true
      speex_enc_iir_mem16(
        high, sub_size, st.sb_interp_qlpc, high, sub_size, frame, lpc_size,
        st.sb_mem_sp,
      )
      if dtx {
        return 0
      } else {
        return 1
      }
    }
  }
  // LSP quantization.
  let qlsp : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let sm_lsp = sm.lsp_quant
  if sm_lsp == 0 {
    // (no LSP-quantizer-less submode exists for split-band layers in 1.2.1)
    speex_enc_lsp_quant_lbr(lsp, 0, qlsp, 0, lpc_size, bits)
  } else if sm_lsp == 1 {
    speex_enc_lsp_quant_nb(lsp, 0, qlsp, 0, lpc_size, bits)
  } else {
    speex_enc_lsp_quant_high(lsp, 0, qlsp, 0, lpc_size, bits)
  }
  if st.first {
    for i in 0..<lpc_size {
      st.sb_old_lsp[i] = lsp[i]
      st.sb_old_qlsp[i] = qlsp[i]
    }
  }
  let interp_lsp : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let interp_qlsp : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let interp_lpc : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let bw_lpc1 : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let bw_lpc2 : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  let syn_resp : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let innov : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let innov2 : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let target : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let exc : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let res : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let sw : FixedArray[Float] = FixedArray::make(sub_size, 0.0)
  let mem : FixedArray[Float] = FixedArray::make(lpc_size, 0.0)
  for sub in 0..<nsub {
    let offset = sub_size * sub
    // C uses `sp = high + offset` where `high` points at the history-prefixed
    // buffer: the first windowSize-frameSize samples are the previous high
    // band tail, so the encoded high band lags the low band by one subframe.
    let sp_off = offset
    // LSP interpolation (unquantized and quantized).
    speex_enc_lsp_interpolate(
      st.sb_old_lsp, 0, lsp, 0, interp_lsp, 0, lpc_size, sub, nsub, 0.05,
    )
    speex_enc_lsp_interpolate(
      st.sb_old_qlsp, 0, qlsp, 0, interp_qlsp, 0, lpc_size, sub, nsub, 0.05,
    )
    speex_enc_lsp_to_lpc(interp_lsp, 0, interp_lpc, 0, lpc_size)
    speex_enc_lsp_to_lpc(interp_qlsp, 0, st.sb_interp_qlpc, 0, lpc_size)
    speex_enc_bw_lpc(st.gamma1, interp_lpc, 0, bw_lpc1, 0, lpc_size)
    speex_enc_bw_lpc(st.gamma2, interp_lpc, 0, bw_lpc2, 0, lpc_size)
    // Mid-band responses of low-band and high-band synthesis filters.
    let mut rh : Float = 1.0
    let mut pg : Float = 1.0
    let mut i = 0
    while i < lpc_size {
      let a0 = st.sb_interp_qlpc[i]
      let a1 = st.sb_interp_qlpc[i + 1]
      rh = rh + (a1 - a0)
      pg = pg + (a0 + a1)
      i += 2
    }
    st.sb_pi_gain[sub] = pg
    let rl = low_pi_gain[sub]
    let filter_ratio : Float = Float::from_double(
      (rl.to_double() + 0.01) / (rh.to_double() + 0.01),
    )
    // Real excitation of the high band.
    speex_enc_fir_mem16(
      high, sp_off, st.sb_interp_qlpc, exc, 0, sub_size, lpc_size,
      st.sb_mem_sp2,
    )
    let eh = speex_enc_compute_rms(exc, 0, sub_size)
    if sm.innovation_quant != 1 {
      // Spectral folding driven by the low-band innovation.
      let el = low_innov_rms[sub]
      let g : Float = (filter_ratio * eh) / (1.0 + el)
      let raw = speex_enc_scal_quant(g, speex_enc_fold_quant_bound, 0, 32)
      let quant = if raw < 0 {
        0
      } else if raw > 31 {
        31
      } else {
        raw
      }
      bits.pack(quant, 5)
      match st.innov_rms_save {
        Some(save) => save[sub] = eh
        None => ()
      }
      st.sb_exc_rms[sub] = eh
    } else {
      let el = low_exc_rms[sub]
      let mut gc : Float = (filter_ratio * (1.0 + eh)) / (1.0 + el)
      let k707 : Float = 0.70711
      if sub_size == 80 {
        gc = k707 * gc
      }
      let qgc = speex_enc_scal_quant(gc, speex_enc_gc_quant_bound, 0, 16)
      bits.pack(qgc, 4)
      gc = Float::from_double(
        0.87360 * speex_enc_gc_quant_bound[qgc].to_double(),
      )
      let k141 : Float = 1.4142
      if sub_size == 80 {
        gc = k141 * gc
      }
      let scale : Float = (gc / filter_ratio) * (1.0 + el)
      speex_enc_compute_impulse_response(
        st.sb_interp_qlpc, bw_lpc1, bw_lpc2, syn_resp, sub_size, lpc_size,
      )
      for i in 0..<sub_size {
        res[i] = speex_enc_very_small
      }
      for i in 0..<lpc_size {
        mem[i] = st.sb_mem_sp[i]
      }
      speex_enc_iir_mem16(
        res, 0, st.sb_interp_qlpc, res, 0, sub_size, lpc_size, mem,
      )
      for i in 0..<lpc_size {
        mem[i] = st.sb_mem_sw[i]
      }
      speex_enc_filter_mem16(
        res, 0, bw_lpc1, bw_lpc2, res, 0, sub_size, lpc_size, mem,
      )
      for i in 0..<lpc_size {
        mem[i] = st.sb_mem_sw[i]
      }
      speex_enc_filter_mem16(
        high, sp_off, bw_lpc1, bw_lpc2, sw, 0, sub_size, lpc_size, mem,
      )
      for i in 0..<sub_size {
        target[i] = sw[i] - res[i]
      }
      speex_enc_signal_div(target, 0, target, 0, scale, sub_size)
      for i in 0..<sub_size {
        innov[i] = 0.0
      }
      let sp_idx = sm.innovation_params
      let sp = speex_enc_split_params_at(sp_idx)
      speex_enc_split_cb_search_shape_sign(
        target, st.sb_interp_qlpc, bw_lpc1, bw_lpc2, sp, lpc_size, sub_size,
        innov, syn_resp, bits, st.complexity, sm.double_codebook,
      )
      speex_enc_signal_mul(innov, 0, innov, 0, scale, sub_size)
      if sm.double_codebook {
        for i in 0..<sub_size {
          innov2[i] = 0.0
          target[i] = 2.5 * target[i]
        }
        speex_enc_split_cb_search_shape_sign(
          target, st.sb_interp_qlpc, bw_lpc1, bw_lpc2, sp, lpc_size, sub_size,
          innov2, syn_resp, bits, st.complexity, false,
        )
        let k04 : Float = 0.4
        speex_enc_signal_mul(innov2, 0, innov2, 0, k04 * scale, sub_size)
        for i in 0..<sub_size {
          innov[i] = innov[i] + innov2[i]
        }
      }
      for i in 0..<sub_size {
        exc[i] = innov[i]
      }
      let k707_2 : Float = 0.70711
      match st.innov_rms_save {
        Some(save) =>
          save[sub] = k707_2 * speex_enc_compute_rms(innov, 0, sub_size)
        None => ()
      }
      st.sb_exc_rms[sub] = speex_enc_compute_rms(exc, 0, sub_size)
    }
    // Synthesize the high band and reweight it for the next subframe.
    speex_enc_iir_mem16(
      exc, 0, st.sb_interp_qlpc, high, sp_off, sub_size, lpc_size,
      st.sb_mem_sp,
    )
    speex_enc_filter_mem16(
      high, sp_off, bw_lpc1, bw_lpc2, sw, 0, sub_size, lpc_size, st.sb_mem_sw,
    )
  }
  for i in 0..<lpc_size {
    st.sb_old_lsp[i] = lsp[i]
    st.sb_old_qlsp[i] = qlsp[i]
  }
  st.first = false
  1
}