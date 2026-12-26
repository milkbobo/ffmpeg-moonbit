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
/// `qmf_synth`: the QMF synthesis bank that combines the low and high band
/// into the full-band output.
fn speex_qmf_synth(
  x1 : FixedArray[Float],
  x1_off : Int32,
  x2 : FixedArray[Float],
  x2_off : Int32,
  y : FixedArray[Float],
  y_off : Int32,
  n : Int32,
  mem1 : FixedArray[Float],
  mem2 : FixedArray[Float],
) -> Unit {
  let a = speex_h0
  let m2 = 32
  let n2 = n >> 1
  let xx1 : FixedArray[Float] = FixedArray::make(352, 0.0)
  let xx2 : FixedArray[Float] = FixedArray::make(352, 0.0)
  for i in 0..<n2 {
    xx1[i] = x1[x1_off + n2 - 1 - i]
  }
  for i in 0..<m2 {
    xx1[n2 + i] = mem1[2 * i + 1]
  }
  for i in 0..<n2 {
    xx2[i] = x2[x2_off + n2 - 1 - i]
  }
  for i in 0..<m2 {
    xx2[n2 + i] = mem2[2 * i + 1]
  }
  let mut i = 0
  while i < n2 {
    let mut y0 : Float = 0.0
    let mut y1 : Float = 0.0
    let mut y2 : Float = 0.0
    let mut y3 : Float = 0.0
    let mut x10 = xx1[n2 - 2 - i]
    let mut x20 = xx2[n2 - 2 - i]
    let mut j = 0
    while j < m2 {
      let a0 = a[2 * j]
      let a1 = a[2 * j + 1]
      let x11 = xx1[n2 - 1 + j - i]
      let x21 = xx2[n2 - 1 + j - i]
      y0 = y0 + a0 * (x11 - x21)
      y1 = y1 + a1 * (x11 + x21)
      y2 = y2 + a0 * (x10 - x20)
      y3 = y3 + a1 * (x10 + x20)
      let a0b = a[2 * j + 2]
      let a1b = a[2 * j + 3]
      x10 = xx1[n2 + j - i]
      x20 = xx2[n2 + j - i]
      y0 = y0 + a0b * (x10 - x20)
      y1 = y1 + a1b * (x10 + x20)
      y2 = y2 + a0b * (x11 - x21)
      y3 = y3 + a1b * (x11 + x21)
      j += 2
    }
    y[y_off + 2 * i] = y0 + y0
    y[y_off + 2 * i + 1] = y1 + y1
    y[y_off + 2 * i + 2] = y2 + y2
    y[y_off + 2 * i + 3] = y3 + y3
    i += 2
  }
  for i in 0..<m2 {
    mem1[2 * i + 1] = xx1[i]
  }
  for i in 0..<m2 {
    mem2[2 * i + 1] = xx2[i]
  }
}

///|
/// `speex_inband_handler`: in-band requests; only the stereo message is
/// decoded, the rest is skipped.
fn speex_inband_handler(gb : SpeexBits, stereo : SpeexStereoState) -> Bool {
  let id = gb.read(4)
  if id == 9 {
    let sign : Float = if gb.read1() == 1 { -1.0 } else { 1.0 }
    let k025 : Float = 0.25
    // exp(sign * .25f * bits): the float product feeds the double exp.
    let arg : Float = sign * k025 * Float::from_int(gb.read(5))
    stereo.balance = Float::from_double(@math.exp(arg.to_double()))
    stereo.e_ratio = speex_e_ratio_quant[gb.read(2)]
    return true
  }
  let adv = if id < 2 {
    1
  } else if id < 8 {
    4
  } else if id < 10 {
    8
  } else if id < 12 {
    16
  } else if id < 14 {
    32
  } else {
    64
  }
  gb.skip(adv)
  true
}

///|
/// `speex_decode_stereo`: expand one mono frame to interleaved stereo in
/// place, back to front.
fn speex_decode_stereo(
  data : FixedArray[Float],
  off : Int32,
  frame_size : Int32,
  stereo : SpeexStereoState,
) -> Unit {
  let balance = stereo.balance
  let e_ratio = stereo.e_ratio
  let one : Float = 1.0
  let k098 : Float = 0.98
  let k002 : Float = 0.02
  let den : Float = e_ratio * (one + balance)
  let e_right : Float = one / den.sqrt()
  let e_left : Float = balance.sqrt() * e_right
  let mut i = frame_size - 1
  while i >= 0 {
    let tmp = data[off + i]
    stereo.smooth_left = stereo.smooth_left * k098 + e_left * k002
    stereo.smooth_right = stereo.smooth_right * k098 + e_right * k002
    data[off + 2 * i] = stereo.smooth_left * tmp
    data[off + 2 * i + 1] = stereo.smooth_right * tmp
    i -= 1
  }
}

///|
/// `nb_decode`: one narrowband frame into `out[out_off .. +160)`.
fn SpeexDecoderState::nb_decode(
  self : SpeexDecoderState,
  dec : SpeexDecoder,
  gb : SpeexBits,
  out : FixedArray[Float],
  out_off : Int32,
  packets_left : Int32,
) -> Bool {
  let zero : Float = 0.0
  let one : Float = 1.0
  let mut ol_pitch = 0
  let mut ol_pitch_coef : Float = zero
  let mut best_pitch_gain : Float = zero
  let mut best_pitch = 40
  let mut pitch_average : Float = zero
  let qlsp : FixedArray[Float] = FixedArray::make(10, 0.0)
  let interp_qlsp : FixedArray[Float] = FixedArray::make(10, 0.0)
  let ak : FixedArray[Float] = FixedArray::make(10, 0.0)
  let innov : FixedArray[Float] = FixedArray::make(40, 0.0)
  let exc32 : FixedArray[Float] = FixedArray::make(40, 0.0)
  let exc_buf = self.exc_buf
  let exc_base = speex_exc_base
  let _ = packets_left
  // Search for the narrowband block, skipping embedded wideband layers.
  let mut m = 0
  while true {
    if gb.left() < 5 {
      return false
    }
    if gb.read1() == 1 {
      let advance = speex_wb_skip_table[gb.read(3)] - (3 + 1)
      if advance < 0 {
        return false
      }
      gb.skip(advance)
      if gb.left() < 5 {
        return false
      }
      if gb.read1() == 1 {
        let advance2 = speex_wb_skip_table[gb.read(3)] - (3 + 1)
        if advance2 < 0 {
          return false
        }
        gb.skip(advance2)
        if gb.read1() == 1 {
          return false
        }
      }
    }
    if gb.left() < 4 {
      return false
    }
    m = gb.read(4)
    if m == 15 {
      return false
    }
    if m == 14 {
      let _ = speex_inband_handler(gb, dec.stereo)
    } else if m == 13 {
      let req = gb.read(4)
      gb.skip(5 + 8 * req)
    } else if m > 8 {
      return false
    }
    if m <= 8 {
      break
    }
  }
  self.submode_id = m
  // Shift the excitation buffer by one frame: 2*144 + 40 + 12 = 340 floats.
  for i in 0..<340 {
    exc_buf[i] = exc_buf[i + 160]
  }
  // Null submode: comfort noise from the previous LPC.
  if self.mode.submodes[self.submode_id] is None {
    let lpc : FixedArray[Float] = FixedArray::make(10, 0.0)
    speex_bw_lpc(0.93, self.interp_qlpc, lpc, 10)
    let innov_gain = speex_compute_rms(exc_buf, exc_base, 160)
    let mut s = self.seed
    for i in 0..<160 {
      let (v, next) = speex_rand(innov_gain, s)
      exc_buf[exc_base + i] = v
      s = next
    }
    self.seed = s
    speex_iir_mem(exc_buf, exc_base, lpc, out, out_off, 160, 10, self.mem_sp)
    self.count_lost = false
    return true
  }
  let submode = self.mode.submodes[self.submode_id].unwrap()
  match submode.lsp_kind {
    0 => speex_lsp_unquant_lbr(qlsp, gb)
    1 => speex_lsp_unquant_nb(qlsp, gb)
    _ => speex_lsp_unquant_high(qlsp, 10, gb)
  }
  // Damp the synthesis memory after a lost frame (dead in practice: the
  // decoder never marks a frame lost).
  if self.count_lost {
    let mut lsp_dist : Float = zero
    for i in 0..<10 {
      lsp_dist = lsp_dist + (self.old_qlsp[i] - qlsp[i]).abs()
    }
    // .6f * exp(-.2f * lsp_dist): the C calls the double exp here.
    let fact : Float = Float::from_double(
      0.6000000238418579 *
      @math.exp(-0.20000000298023224 * lsp_dist.to_double()),
    )
    for i in 0..<10 {
      self.mem_sp[i] = fact * self.mem_sp[i]
    }
  }
  if self.first || self.count_lost {
    for i in 0..<10 {
      self.old_qlsp[i] = qlsp[i]
    }
  }
  if submode.lbr_pitch != -1 {
    ol_pitch = 17 + gb.read(7)
  }
  if submode.forced_pitch_gain {
    let k : Float = 0.066667
    ol_pitch_coef = k * Float::from_int(gb.read(4))
  }
  let gain_bits = gb.read(5)
  // expf(get_bits(gb, 5) / 3.5f): the division happens in float.
  let k35 : Float = 3.5
  let exp_arg : Float = Float::from_int(gain_bits) / k35
  let ol_gain : Float = Float::from_double(@math.exp(exp_arg.to_double()))
  if self.submode_id == 1 {
    // DTX flag; only the encoder uses it.
    let _ = gb.read(4)
  }
  for sub in 0..<4 {
    let offset = 40 * sub
    let exc_off = exc_base + offset
    for i in 0..<40 {
      exc_buf[exc_off + i] = zero
    }
    // pit_max mirrors the C (passed to the unquant functions, unused).
    let (pit_min, _) : (Int32, Int32) = if submode.lbr_pitch != -1 {
      let margin = submode.lbr_pitch
      if margin != 0 {
        let pmin = (ol_pitch - margin + 1).max(17)
        // The C clips against NB_PITCH_START here, which pins both ends
        // to 17; no shipped submode sets lbr_pitch > 0, so this is dead.
        let pmax = (ol_pitch + margin).min(17)
        (pmin, pmax)
      } else {
        (ol_pitch, ol_pitch)
      }
    } else {
      (17, 144)
    }
    let (pitch, pitch_gain) : (Int32, FixedArray[Float]) = if submode.ltp_kind ==
      0 {
      speex_forced_pitch_unquant(
        exc_buf, exc_off, exc32, pit_min, 40, ol_pitch_coef,
      )
    } else {
      speex_pitch_unquant_3tap(
        exc_buf,
        exc_off,
        exc32,
        gb,
        pit_min,
        40,
        submode.ltp_param.unwrap(),
        self.count_lost,
        offset,
        self.last_pitch_gain,
      )
    }
    speex_sanitize(exc32, -32000.0, 32000.0, 40)
    let tmp = speex_gain_3tap_to_1tap(pitch_gain)
    pitch_average = pitch_average + tmp
    let d21 = (2 * best_pitch - pitch).abs()
    let d31 = (3 * best_pitch - pitch).abs()
    let d41 = (4 * best_pitch - pitch).abs()
    let d12 = (best_pitch - 2 * pitch).abs()
    let d13 = (best_pitch - 3 * pitch).abs()
    let d14 = (best_pitch - 4 * pitch).abs()
    let c06 : Float = 0.6
    let c067 : Float = 0.67
    let cond1 = tmp > best_pitch_gain && d21 >= 3 && d31 >= 4 && d41 >= 5
    let cond2 = tmp > c06 * best_pitch_gain && (d12 < 3 || d13 < 4 || d14 < 5)
    let cond3 = c067 * tmp > best_pitch_gain && (d21 < 3 || d31 < 4 || d41 < 5)
    if cond1 || cond2 || cond3 {
      best_pitch = pitch
      if tmp > best_pitch_gain {
        best_pitch_gain = tmp
      }
    }
    for i in 0..<40 {
      innov[i] = zero
    }
    let ener : Float = if submode.have_subframe_gain == 3 {
      speex_exc_gain_quant_scal3[gb.read(3)] * ol_gain
    } else if submode.have_subframe_gain == 1 {
      speex_exc_gain_quant_scal1[gb.read1()] * ol_gain
    } else {
      ol_gain
    }
    self.seed = speex_innovation_unquant(innov, submode, gb, self.seed)
    speex_signal_mul(innov, innov, 0, ener, 40)
    if submode.double_codebook {
      let innov2 : FixedArray[Float] = FixedArray::make(40, 0.0)
      self.seed = speex_innovation_unquant(innov2, submode, gb, self.seed)
      let k : Float = 0.454545
      speex_signal_mul(innov2, innov2, 0, k * ener, 40)
      for i in 0..<40 {
        innov[i] = innov[i] + innov2[i]
      }
    }
    for i in 0..<40 {
      exc_buf[exc_off + i] = exc32[i] + innov[i]
    }
    if self.innov_save is Some(arr) {
      for i in 0..<40 {
        arr[self.innov_save_off + offset + i] = innov[i]
      }
    }
    // Vocoder mode (submode 1).
    if self.submode_id == 1 {
      let k15 : Float = 1.5
      let k02 : Float = 0.2
      let g : Float = (k15 * (ol_pitch_coef - k02)).clamp(min=zero, max=one)
      for i in 0..<40 {
        exc_buf[exc_off + i] = zero
      }
      while self.voc_offset < 40 {
        if self.voc_offset >= 0 {
          let two : Float = 2.0
          let amp : Float = (two * Float::from_int(ol_pitch)).sqrt() *
            (g * ol_gain)
          exc_buf[exc_off + self.voc_offset] = amp
        }
        self.voc_offset += ol_pitch
      }
      self.voc_offset -= 40
      let k07 : Float = 0.7
      let k03 : Float = 0.3
      let k085 : Float = 0.85
      let k015 : Float = 0.15
      let k08 : Float = 0.8
      let k02b : Float = 0.2
      for i in 0..<40 {
        let exci = exc_buf[exc_off + i]
        let nv : Float = k07 * exc_buf[exc_off + i] +
          k03 * self.voc_m1 +
          (one - k085 * g) * innov[i] -
          k015 * g * self.voc_m2
        exc_buf[exc_off + i] = nv
        self.voc_m1 = exci
        self.voc_m2 = innov[i]
        self.voc_mean = k08 * self.voc_mean + k02b * exc_buf[exc_off + i]
        exc_buf[exc_off + i] = exc_buf[exc_off + i] - self.voc_mean
      }
    }
  }
  if self.lpc_enh_enabled && submode.comb_gain > zero && !self.count_lost {
    speex_multicomb(
      exc_buf,
      exc_base - 40,
      out,
      out_off,
      80,
      best_pitch,
      40,
      submode.comb_gain,
    )
    speex_multicomb(
      exc_buf,
      exc_base + 40,
      out,
      out_off + 80,
      80,
      best_pitch,
      40,
      submode.comb_gain,
    )
  } else {
    for i in 0..<160 {
      out[out_off + i] = exc_buf[exc_base - 40 + i]
    }
  }
  if self.count_lost {
    let exc_ener = speex_compute_rms(exc_buf, exc_base, 160)
    let gain : Float = (ol_gain / (exc_ener + one)).min(2.0)
    for i in 0..<160 {
      exc_buf[exc_base + i] = exc_buf[exc_base + i] * gain
      out[out_off + i] = exc_buf[exc_base + i - 40]
    }
  }
  for sub in 0..<4 {
    let offset = 40 * sub
    let mut pi_g : Float = one
    let sp = out_off + offset
    speex_lsp_interpolate(self.old_qlsp, qlsp, interp_qlsp, 10, sub, 4, 0.002)
    speex_lsp_to_lpc(interp_qlsp, ak, 10)
    let mut i = 0
    while i < 10 {
      pi_g = pi_g + (ak[i + 1] - ak[i])
      i += 2
    }
    self.pi_gain[sub] = pi_g
    self.exc_rms[sub] = speex_compute_rms(exc_buf, exc_base + offset, 40)
    speex_iir_mem(out, sp, self.interp_qlpc, out, sp, 40, 10, self.mem_sp)
    for i in 0..<10 {
      self.interp_qlpc[i] = ak[i]
    }
  }
  if self.highpass_enabled {
    speex_highpass(out, out_off, 160, self.mem_hp, self.is_wideband)
  }
  for i in 0..<10 {
    self.old_qlsp[i] = qlsp[i]
  }
  self.count_lost = false
  let q25 : Float = 0.25
  self.last_pitch_gain = q25 * pitch_average
  self.first = false
  true
}
