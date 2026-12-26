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
/// `sb_decode`: one wideband or ultra-wideband frame. The lower layer
/// decodes into `out[out_off ..)` first; the high band goes into
/// `out[out_off + frame_size ..)` and both are combined by the QMF bank.
fn SpeexDecoderState::sb_decode(
  self : SpeexDecoderState,
  dec : SpeexDecoder,
  gb : SpeexBits,
  out : FixedArray[Float],
  out_off : Int32,
  packets_left : Int32,
) -> Bool {
  if self.mode_id > 0 {
    if packets_left * dec.frame_size < 2 * self.frame_size {
      return false
    }
    let low = dec.st[self.mode_id - 1]
    low.innov_save = Some(out)
    low.innov_save_off = out_off + self.frame_size
    let ok = if self.mode_id == 1 {
      dec.st[0].nb_decode(dec, gb, out, out_off, packets_left)
    } else {
      dec.st[1].sb_decode(dec, gb, out, out_off, packets_left)
    }
    if !ok {
      return false
    }
  }
  // Wideband bit: 1 opens a submode, 0 marks a narrowband-only frame.
  let wideband = if gb.left() > 0 { gb.show1() } else { 0 }
  if wideband == 1 {
    let _ = gb.read1()
    self.submode_id = gb.read(3)
  } else {
    self.submode_id = 0
  }
  if self.submode_id != 0 && self.mode.submodes[self.submode_id] is None {
    return false
  }
  // Null submode: fade the high band towards silence.
  if self.mode.submodes[self.submode_id] is None {
    let tiny : Float = 1.0e-15
    for i in 0..<self.frame_size {
      out[out_off + self.frame_size + i] = tiny
    }
    self.first = true
    speex_iir_mem(
      out,
      out_off + self.frame_size,
      self.interp_qlpc,
      out,
      out_off + self.frame_size,
      self.frame_size,
      self.lpc_size,
      self.mem_sp,
    )
    speex_qmf_synth(
      out,
      out_off,
      out,
      out_off + self.frame_size,
      out,
      out_off,
      self.full_frame_size,
      self.g0_mem,
      self.g1_mem,
    )
    return true
  }
  let submode = self.mode.submodes[self.submode_id].unwrap()
  let low = dec.st[self.mode_id - 1]
  let low_pi_gain : FixedArray[Float] = FixedArray::make(4, 0.0)
  let low_exc_rms : FixedArray[Float] = FixedArray::make(4, 0.0)
  for i in 0..<4 {
    low_pi_gain[i] = low.pi_gain[i]
    low_exc_rms[i] = low.exc_rms[i]
  }
  let qlsp : FixedArray[Float] = FixedArray::make(self.lpc_size, 0.0)
  let interp_qlsp : FixedArray[Float] = FixedArray::make(self.lpc_size, 0.0)
  let ak : FixedArray[Float] = FixedArray::make(self.lpc_size, 0.0)
  speex_lsp_unquant_high(qlsp, self.lpc_size, gb)
  if self.first {
    for i in 0..<self.lpc_size {
      self.old_qlsp[i] = qlsp[i]
    }
  }
  let exc : FixedArray[Float] = FixedArray::make(80, 0.0)
  for sub in 0..<self.nb_subframes {
    let offset = self.subframe_size * sub
    let sp = out_off + self.frame_size + offset
    let mut innov_off = 0
    let mut have_innov = false
    if self.innov_save is Some(arr) {
      innov_off = self.innov_save_off + 2 * offset
      for i in 0..<(2 * self.subframe_size) {
        arr[innov_off + i] = 0.0
      }
      have_innov = true
      let _ = arr
    }
    speex_lsp_interpolate(
      self.old_qlsp,
      qlsp,
      interp_qlsp,
      self.lpc_size,
      sub,
      self.nb_subframes,
      0.05,
    )
    speex_lsp_to_lpc(interp_qlsp, ak, self.lpc_size)
    // Response ratio between the low and high filter at 4000 Hz.
    let mut rh : Float = 1.0
    self.pi_gain[sub] = 1.0
    let mut i = 0
    while i < self.lpc_size {
      rh = rh + (ak[i + 1] - ak[i])
      self.pi_gain[sub] = self.pi_gain[sub] + (ak[i] + ak[i + 1])
      i += 2
    }
    let rl = low_pi_gain[sub]
    let c01 : Float = 0.01
    let filter_ratio : Float = (rl + c01) / (rh + c01)
    for i in 0..<self.subframe_size {
      exc[i] = 0.0
    }
    if submode.innovation_kind == 0 {
      // Noise folding from the lower layer's innovation.
      let k0125 : Float = 0.125
      let g : Float = Float::from_double(
          @math.exp((k0125 * Float::from_int(gb.read(5) - 10)).to_double()),
        ) /
        filter_ratio
      let fg = self.mode.folding_gain
      let alias_base = out_off + self.frame_size
      let mut j = 0
      while j < self.subframe_size {
        exc[j] = fg * out[alias_base + offset + j] * g
        exc[j + 1] = -fg * out[alias_base + offset + j + 1] * g
        j += 2
      }
    } else {
      let el = low_exc_rms[sub]
      let k87360 : Float = 0.87360
      let mut gc : Float = k87360 * speex_gc_quant_bound[gb.read(4)]
      if self.subframe_size == 80 {
        gc = Float::from_double(gc.to_double() * 1.4142135623730951)
      }
      let scale : Float = gc * el / filter_ratio
      self.seed = speex_innovation_unquant(exc, submode, gb, self.seed)
      speex_signal_mul(exc, exc, 0, scale, self.subframe_size)
      if submode.double_codebook {
        let innov2 : FixedArray[Float] = FixedArray::make(
          self.subframe_size,
          0.0,
        )
        self.seed = speex_innovation_unquant(innov2, submode, gb, self.seed)
        let k04 : Float = 0.4
        speex_signal_mul(innov2, innov2, 0, k04 * scale, self.subframe_size)
        for i in 0..<self.subframe_size {
          exc[i] = exc[i] + innov2[i]
        }
      }
    }
    if have_innov {
      let arr = self.innov_save.unwrap()
      for i in 0..<self.subframe_size {
        arr[innov_off + 2 * i] = exc[i]
      }
    }
    // The C filters the previous subframe's excitation, then stores the
    // current one.
    speex_iir_mem(
      self.exc_buf,
      0,
      self.interp_qlpc,
      out,
      sp,
      self.subframe_size,
      self.lpc_size,
      self.mem_sp,
    )
    for i in 0..<80 {
      self.exc_buf[i] = exc[i]
    }
    for i in 0..<self.lpc_size {
      self.interp_qlpc[i] = ak[i]
    }
    self.exc_rms[sub] = speex_compute_rms(self.exc_buf, 0, self.subframe_size)
  }
  speex_qmf_synth(
    out,
    out_off,
    out,
    out_off + self.frame_size,
    out,
    out_off,
    self.full_frame_size,
    self.g0_mem,
    self.g1_mem,
  )
  for i in 0..<self.lpc_size {
    self.old_qlsp[i] = qlsp[i]
  }
  self.first = false
  true
}

///|
/// Layer dispatch.
fn SpeexDecoderState::decode(
  self : SpeexDecoderState,
  dec : SpeexDecoder,
  gb : SpeexBits,
  out : FixedArray[Float],
  out_off : Int32,
  packets_left : Int32,
) -> Bool {
  if self.mode_id == 0 {
    self.nb_decode(dec, gb, out, out_off, packets_left)
  } else {
    self.sb_decode(dec, gb, out, out_off, packets_left)
  }
}

///|
fn speex_le32(data : Bytes, off : Int32) -> Int32 {
  (data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24))
  .reinterpret_as_uint()
  .reinterpret_as_int()
}

///|
/// `decoder_init` for one layer.
fn speex_init_state(mode_ref : SpeexMode) -> SpeexDecoderState {
  {
    mode: mode_ref,
    mode_id: mode_ref.mode_id,
    first: true,
    full_frame_size: (if mode_ref.mode_id > 0 { 2 } else { 1 }) *
    mode_ref.frame_size,
    is_wideband: mode_ref.mode_id > 0,
    count_lost: false,
    frame_size: mode_ref.frame_size,
    subframe_size: mode_ref.subframe_size,
    nb_subframes: mode_ref.frame_size / mode_ref.subframe_size,
    lpc_size: mode_ref.lpc_size,
    innov_save: None,
    innov_save_off: 0,
    last_pitch_gain: 0.0,
    seed: 1000U,
    submode_id: mode_ref.default_submode,
    lpc_enh_enabled: true,
    voc_m1: 0.0,
    voc_m2: 0.0,
    voc_mean: 0.0,
    voc_offset: 0,
    highpass_enabled: mode_ref.mode_id == 0,
    exc_buf: FixedArray::make(speex_nb_dec_buffer, 0.0),
    mem_hp: FixedArray::make(2, 0.0),
    old_qlsp: FixedArray::make(10, 0.0),
    interp_qlpc: FixedArray::make(10, 0.0),
    mem_sp: FixedArray::make(10, 0.0),
    g0_mem: FixedArray::make(64, 0.0),
    g1_mem: FixedArray::make(64, 0.0),
    pi_gain: FixedArray::make(4, 0.0),
    exc_rms: FixedArray::make(4, 0.0),
  }
}

///|
/// Create a decoder. With the Ogg Speex header packet as `extradata` all
/// stream parameters come from the header; otherwise the sample rate picks
/// the mode (8000 narrowband, 16000 wideband, else ultra-wideband).
pub fn speex_decoder_new(
  extradata : Bytes?,
  sample_rate : Int32,
  channels : Int32,
) -> Result[SpeexDecoder, String] {
  let mut rate = 0
  let mut mode = 0
  let mut nb_channels = 0
  let mut frames_per_packet = 0
  let mut frame_size = 0
  if extradata is Some(data) && data.length() >= 80 {
    let magic = b"Speex   "
    let mut off = -1
    let mut i = 0
    while i + 8 <= data.length() {
      let mut same = true
      for k in 0..<8 {
        if data[i + k] != magic[k] {
          same = false
          break
        }
      }
      if same {
        off = i
        break
      }
      i += 1
    }
    guard off >= 0 && off + 72 <= data.length() else {
      return Err("speex: header magic not found")
    }
    let o = off
    rate = speex_le32(data, o + 36)
    if rate <= 0 {
      return Err("speex: invalid sample rate")
    }
    mode = speex_le32(data, o + 40)
    if mode < 0 || mode > 2 {
      return Err("speex: invalid mode")
    }
    let bitstream_version = speex_le32(data, o + 44)
    if bitstream_version != 4 {
      return Err("speex: unsupported bitstream version")
    }
    nb_channels = speex_le32(data, o + 48)
    if nb_channels < 1 || nb_channels > 2 {
      return Err("speex: invalid channel count")
    }
    let _ = speex_le32(data, o + 52)
    frame_size = speex_le32(data, o + 56)
    let shift = if mode > 1 { 1 } else { 0 }
    if frame_size < 160 << shift || frame_size > 0x7fffffff >> shift {
      return Err("speex: invalid frame size")
    }
    frame_size = (frame_size << shift).min(160 << mode)
    let _ = speex_le32(data, o + 60)
    frames_per_packet = speex_le32(data, o + 64)
    if frames_per_packet <= 0 ||
      frames_per_packet > 64 ||
      frames_per_packet >= 0x7fffffff / nb_channels / frame_size {
      return Err("speex: invalid frames per packet")
    }
    let _ = speex_le32(data, o + 68)
  } else {
    guard sample_rate > 0 else { return Err("speex: missing sample rate") }
    rate = sample_rate
    guard channels >= 1 && channels <= 2 else {
      return Err("speex: invalid channel count")
    }
    nb_channels = channels
    mode = match rate {
      8000 => 0
      16000 => 1
      _ => 2
    }
    frames_per_packet = 64
    frame_size = 160 << mode
  }
  let modes : FixedArray[SpeexMode] = [
    speex_mode_nb, speex_mode_wb, speex_mode_uwb,
  ]
  let st : FixedArray[SpeexDecoderState] = FixedArray::make(3, {
    mode: speex_mode_nb,
    mode_id: 0,
    first: false,
    full_frame_size: 160,
    is_wideband: false,
    count_lost: false,
    frame_size: 160,
    subframe_size: 40,
    nb_subframes: 4,
    lpc_size: 10,
    innov_save: None,
    innov_save_off: 0,
    last_pitch_gain: 0.0,
    seed: 1000U,
    submode_id: 5,
    lpc_enh_enabled: true,
    voc_m1: 0.0,
    voc_m2: 0.0,
    voc_mean: 0.0,
    voc_offset: 0,
    highpass_enabled: true,
    exc_buf: FixedArray::make(speex_nb_dec_buffer, 0.0),
    mem_hp: FixedArray::make(2, 0.0),
    old_qlsp: FixedArray::make(10, 0.0),
    interp_qlpc: FixedArray::make(10, 0.0),
    mem_sp: FixedArray::make(10, 0.0),
    g0_mem: FixedArray::make(64, 0.0),
    g1_mem: FixedArray::make(64, 0.0),
    pi_gain: FixedArray::make(4, 0.0),
    exc_rms: FixedArray::make(4, 0.0),
  })
  for m in 0..<=mode {
    st[m] = speex_init_state(modes[m])
  }
  Ok({
    rate,
    mode_id: mode,
    nb_channels,
    frame_size,
    frames_per_packet,
    stereo: { balance: 1.0, e_ratio: 0.5, smooth_left: 1.0, smooth_right: 1.0, },
    st,
  })
}

///|
/// Decode one packet. Returns planar samples in [-1, 1), one row per
/// channel, `frame_size * frames_per_packet` samples per row at most; a
/// terminator or a short packet decodes fewer frames.
pub fn SpeexDecoder::decode_packet(
  self : SpeexDecoder,
  data : Bytes,
) -> Result[Array[Array[Double]], String] {
  if data.length() > 0x7fffffff / 8 {
    return Err("speex: packet too large")
  }
  let gb = SpeexBits::init(data)
  let fs = self.frame_size
  let ch = self.nb_channels
  let aligned = (fs * self.frames_per_packet + 3) & -4
  let dst : FixedArray[Float] = FixedArray::make(aligned * ch, 0.0)
  let mut fpp_left = self.frames_per_packet
  let mut i = 0
  while i < self.frames_per_packet {
    let st = self.st[self.mode_id]
    let ok = st.decode(self, gb, dst, i * fs, self.frames_per_packet - i)
    if !ok {
      return Err("speex: invalid bitstream")
    }
    if ch == 2 {
      speex_decode_stereo(dst, i * fs, fs, self.stereo)
    }
    if gb.left() < 5 || gb.show5() == 15 {
      fpp_left = i + 1
      break
    }
    i += 1
  }
  // 1.f / 32768.f (`fdsp->vector_fmul_scalar`)
  let scale : Float = 3.0517578125e-05
  speex_scale_output(dst, scale, aligned * ch)
  let total = fs * fpp_left
  let rows : Array[Array[Double]] = []
  for c in 0..<ch {
    let row : Array[Double] = []
    for k in 0..<total {
      row.push(dst[k * ch + c].to_double())
    }
    rows.push(row)
  }
  Ok(rows)
}

///|
/// `vector_fmul_scalar(dst, dst, scale, len)` of `speexdec`. Native/wasm
/// run it in `f32x4` (`float_dsp_v128`).
#cfg(any(target="native", target="wasm"))
fn speex_scale_output(
  dst : FixedArray[Float],
  scale : Float,
  len : Int32,
) -> Unit {
  @float_dsp_v128.vector_fmul_scalar_fixed_v128(dst, scale, len)
}

///|
#cfg(not(any(target="native", target="wasm")))
fn speex_scale_output(
  dst : FixedArray[Float],
  scale : Float,
  len : Int32,
) -> Unit {
  for k in 0..<len {
    dst[k] = dst[k] * scale
  }
}
