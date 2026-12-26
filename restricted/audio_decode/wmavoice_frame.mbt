// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// WMA Voice frame synthesis: the pitch-adaptive window pulse parser, the
/// fixed/adaptive codebook excitation and the LPC synthesis of one frame.

///|
///
/// Copyright (c) 2009 Ronald S. Bultje
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
priv struct WmavoiceFixed {
  x : FixedArray[Int32]
  y : FixedArray[Float]
  mut n : Int32
  pitch_lag : Int32
  mut no_repeat_mask : Int32
}

///|
/// `ff_set_fixed_vector` with `scale == 1` and `pitch_fac == 1`.
fn wmavoice_set_fixed_vector(
  out : Array[Float],
  fixed : WmavoiceFixed,
  size : Int32,
) -> Unit {
  for i in 0..<fixed.n {
    let mut x = fixed.x[i]
    let repeats = ((fixed.no_repeat_mask >> i) & 1) == 0
    let y = fixed.y[i]
    if fixed.pitch_lag > 0 {
      let mut first = true
      while x < size && (first || repeats) {
        out[x] = out[x] + y
        x = x + fixed.pitch_lag
        first = false
      }
    }
  }
}

///|
let wmavoice_aw_start_offset : FixedArray[Int32] = [
  -11, -9, -7, -5, -3, -1, 1, 3, 5, 7, 9, 11, 13, 15, 18, 17, 19, 20, 21, 22, 23,
  24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 35, 37, 39, 41, 43, 45, 47, 49, 51, 53,
  55, 57, 59, 61, 63, 65, 67, 69, 71, 73, 75, 77, 79, 81, 83, 85, 87, 89, 91, 93,
  95, 97, 99, 101, 103, 105, 107, 109, 111, 113, 115, 117, 119, 121, 123, 125, 127,
  129, 131, 133, 135, 137, 139, 141, 143, 145, 147, 149, 151, 153, 155, 157, 159,
]

///|
/// `aw_parse_coords`.
fn WmaVoiceDecoder::wmavoice_aw_parse_coords(
  self : WmaVoiceDecoder,
  gb : BitReader,
  pitch : FixedArray[Int32],
) -> Unit {
  // position of pulse
  self.aw_idx_is_ext = false
  let mut bits = gb.read(6).reinterpret_as_int()
  if bits >= 54 {
    self.aw_idx_is_ext = true
    bits = bits + (bits - 54) * 3 + gb.read(2).reinterpret_as_int()
  }
  // for a repeated pulse at pulse_off with a pitch_lag of pitch[], count
  // the distribution of the pulses in each block contained in this frame.
  self.aw_pulse_range = if pitch[0].min(pitch[1]) > 32 { 24 } else { 16 }
  let mut offset = wmavoice_aw_start_offset[bits]
  while offset < 0 {
    offset += pitch[0]
  }
  self.aw_n_pulses[0] = (pitch[0] - 1 + 80 - offset) / pitch[0]
  self.aw_first_pulse_off[0] = offset - self.aw_pulse_range / 2
  offset += self.aw_n_pulses[0] * pitch[0]
  self.aw_n_pulses[1] = (pitch[1] - 1 + 160 - offset) / pitch[1]
  self.aw_first_pulse_off[1] = offset - (160 + self.aw_pulse_range) / 2
  // if continuing from a position before the block, reset position to
  // start of block (when corrected for the range over which it can be
  // spread in aw_pulse_set1()).
  if wmavoice_aw_start_offset[bits] < 80 {
    while self.aw_first_pulse_off[1] - pitch[1] + self.aw_pulse_range > 0 {
      self.aw_first_pulse_off[1] = self.aw_first_pulse_off[1] - pitch[1]
    }
    if wmavoice_aw_start_offset[bits] < 0 {
      while self.aw_first_pulse_off[0] - pitch[0] + self.aw_pulse_range > 0 {
        self.aw_first_pulse_off[0] = self.aw_first_pulse_off[0] - pitch[0]
      }
    }
  }
}

///|
/// `aw_pulse_set1`: the first set of pitch-adaptive window pulses.
fn WmaVoiceDecoder::wmavoice_aw_pulse_set1(
  self : WmaVoiceDecoder,
  gb : BitReader,
  block : Int32,
  fcb : WmavoiceFixed,
) -> Unit {
  let mut val = gb
    .read(12 - 2 * (if self.aw_idx_is_ext && block == 0 { 1 } else { 0 }))
    .reinterpret_as_int()
  if self.aw_n_pulses[block] > 0 {
    let (pulses, value_mask, index_mask, shift) = if self.aw_pulse_range == 24 {
      (3, 8, 7, 4)
    } else {
      (4, 4, 3, 3)
    }
    for n = pulses - 1; n >= 0; n = n - 1 {
      fcb.y[fcb.n] = if (val & value_mask) != 0 { -1.0 } else { 1.0 }
      fcb.x[fcb.n] = (val & index_mask) * pulses +
        n +
        self.aw_first_pulse_off[block]
      while fcb.x[fcb.n] < 0 {
        fcb.x[fcb.n] = fcb.x[fcb.n] + fcb.pitch_lag
      }
      if fcb.x[fcb.n] < 80 {
        fcb.n += 1
      }
      val = val >> shift
    }
  } else {
    let num2 = (val & 0x1FF) >> 1
    let (delta, index) = if num2 < 79 {
      (1, num2 + 1)
    } else if num2 < 156 {
      (3, num2 + 1 - 77)
    } else if num2 < 231 {
      (5, num2 + 1 - 152)
    } else {
      (7, num2 + 1 - 225)
    }
    let v : Float = if (val & 0x200) != 0 { -1.0 } else { 1.0 }
    fcb.no_repeat_mask = fcb.no_repeat_mask | (3 << fcb.n)
    fcb.x[fcb.n] = index - delta
    fcb.y[fcb.n] = v
    fcb.x[fcb.n + 1] = index
    fcb.y[fcb.n + 1] = if (val & 1) != 0 { -v } else { v }
    fcb.n += 2
  }
}

///|
/// `aw_pulse_set2`: the second set of pitch-adaptive window pulses.
/// Returns `false` where the C returns -1.
fn WmaVoiceDecoder::wmavoice_aw_pulse_set2(
  self : WmaVoiceDecoder,
  gb : BitReader,
  block : Int32,
  fcb : WmavoiceFixed,
) -> Bool {
  let mut pulse_off = self.aw_first_pulse_off[block]
  // set offset of first pulse to within this block
  if self.aw_n_pulses[block] > 0 {
    while pulse_off + self.aw_pulse_range < 1 {
      pulse_off += fcb.pitch_lag
    }
  }
  // find range per pulse
  let range = if self.aw_n_pulses[0] > 0 {
    if block == 0 {
      32
    } else {
      if self.aw_n_pulses[block] > 0 {
        pulse_off = self.aw_next_pulse_off_cache
      }
      8
    }
  } else {
    16
  }
  let mut pulse_start = if self.aw_n_pulses[block] > 0 {
    pulse_off - range / 2
  } else {
    0
  }
  // aw_pulse_set1() already applies pulses around pulse_off (to be
  // exactly, in the range of [pulse_off, pulse_off + s->aw_pulse_range],
  // and thus we exclude that range from being pulsed again in this
  // function.
  let available = Array::make(80, true)
  if self.aw_n_pulses[block] > 0 {
    let mut idx = pulse_off
    while idx < 80 {
      let mut excluded = idx
      while excluded < idx + self.aw_pulse_range && excluded < 80 {
        if excluded >= 0 {
          available[excluded] = false
        }
        excluded += 1
      }
      idx += fcb.pitch_lag
    }
  }
  // find the 'aidx'th offset that is not excluded
  let selected = gb
    .read(if self.aw_n_pulses[0] > 0 { 5 - 2 * block } else { 4 })
    .reinterpret_as_int()
  let mut start_off = 0
  let mut n = 0
  while n <= selected {
    let mut idx = pulse_start
    while idx < 0 {
      idx += fcb.pitch_lag
    }
    if idx >= 80 { // find from zero
      idx = -1
      for candidate in 0..<80 {
        if available[candidate] {
          idx = candidate
          break
        }
      }
      if idx < 0 {
        return false
      }
    }
    if available[idx] {
      available[idx] = false
      n += 1
      start_off = idx
    }
    pulse_start += 1
  }
  fcb.x[fcb.n] = start_off
  fcb.y[fcb.n] = if gb.read1() == 1U { -1.0 } else { 1.0 }
  fcb.n += 1
  // set offset for next block, relative to start of that block
  let remainder = (80 - start_off) % fcb.pitch_lag
  self.aw_next_pulse_off_cache = if remainder != 0 {
    fcb.pitch_lag - remainder
  } else {
    0
  }
  true
}

///|
/// `pRNG`: a pseudo random offset into the 1000-entry codebook, using the
/// C's `FASTDIV`-style approximation of `49995 * x / y`.
fn wmavoice_prng(frame : Int32, block : Int32, size : Int32) -> Int32 {
  let div_tbl : FixedArray[UInt32] = [
    8332U,
    3U * 715827883U,
    4545U,
    0U,
    3124U,
    11U * 268435456U,
    2380U,
    15U * 204522253U,
    1922U,
    23U * 165191050U,
    1612U,
    23U * 138547333U,
    1388U,
    27U * 119304648U,
    1219U,
    16U * 104755300U,
    1086U,
    39U * 93368855U,
  ]
  let mut x = block * 1877 + frame
  if x >= 0xFFFF {
    x -= 0xFFFF // max value of x is 8*1877+0xFFFE=0x13AA6, so this is a modulo
  }
  let xu = x.to_uint64()
  let y = (xu - 9UL * ((477218589UL * xu) >> 32)).to_int() // x % 9
  let z = (
      xu * div_tbl[y * 2].to_uint64() +
      ((xu * div_tbl[y * 2 + 1].to_uint64()) >> 32)
    ) &
    0xFFFFUL
  (z % (1000 - size).to_uint64()).to_int()
}

///|
/// `synth_block_hardcoded`.
fn WmaVoiceDecoder::wmavoice_synth_hardcoded(
  self : WmaVoiceDecoder,
  gb : BitReader,
  block : Int32,
  size : Int32,
  desc : WmavoiceFrameDesc,
  excitation : Array[Float],
  off : Int32,
) -> Unit {
  // Set the offset from which we start reading wmavoice_std_codebook
  let (index, gain) = if desc.fcb_type == wmavoice_fcb_silence {
    (wmavoice_prng(self.frame_cntr, block, size), self.silence_gain)
  } else {
    let index = gb.read(8).reinterpret_as_int()
    (index, wmavoice_gain_universal[gb.read(6).reinterpret_as_int()])
  }
  // Clear gain prediction parameters
  for i in 0..<6 {
    self.gain_pred_err[i] = 0.0
  }
  // Apply gain to hardcoded codebook and use that as excitation signal
  for n in 0..<size {
    excitation[off + n] = wmavoice_std_codebook[index + n] * gain
  }
}

///|
/// `synth_block_fcb_acb`.
fn WmaVoiceDecoder::wmavoice_synth_fcb_acb(
  self : WmaVoiceDecoder,
  gb : BitReader,
  block : Int32,
  size : Int32,
  block_pitch_sh2 : Int32,
  desc : WmavoiceFrameDesc,
  excitation : Array[Float],
  off : Int32,
) -> Unit {
  let gain_coeff : FixedArray[Float] = [
    0.8169, -0.06545, 0.1726, 0.0185, -0.0359, 0.0458,
  ]
  let pulses = Array::make(size, (0.0 : Float))
  let fcb : WmavoiceFixed = {
    x: FixedArray::make(10, 0),
    y: FixedArray::make(10, (0.0 : Float)),
    n: 0,
    pitch_lag: block_pitch_sh2 >> 2,
    no_repeat_mask: 0,
  }
  // For the other frame types, this is where we apply the innovation
  // (fixed) codebook pulses of the speech signal.
  if desc.fcb_type == wmavoice_fcb_aw_pulses {
    self.wmavoice_aw_pulse_set1(gb, block, fcb)
    if !self.wmavoice_aw_pulse_set2(gb, block, fcb) {
      // Conceal the block with silence and return.
      // Skip the correct amount of bits to read the next
      // block from the correct offset.
      let index = wmavoice_prng(self.frame_cntr, block, size)
      for n in 0..<size {
        excitation[off + n] = wmavoice_std_codebook[index + n] *
          self.silence_gain
      }
      gb.skip(7 + 1)
      return
    }
  } else {
    // FCB_TYPE_EXC_PULSES: similar to ff_decode_10_pulses_35bits(), but
    // with single pulses (instead of double) for a subset of pulses
    let offset_nbits = 5 - desc.log_n_blocks
    fcb.no_repeat_mask = -1
    for n in 0..<5 {
      let sign : Float = if gb.read1() == 1U { 1.0 } else { -1.0 }
      let pos1 = gb.read(offset_nbits).reinterpret_as_int()
      fcb.x[fcb.n] = n + 5 * pos1
      fcb.y[fcb.n] = sign
      fcb.n += 1
      if n < desc.dbl_pulses {
        let pos2 = gb.read(offset_nbits).reinterpret_as_int()
        fcb.x[fcb.n] = n + 5 * pos2
        fcb.y[fcb.n] = if pos1 < pos2 { -sign } else { sign }
        fcb.n += 1
      }
    }
  }
  wmavoice_set_fixed_vector(pulses, fcb, size)
  // Calculate gain for adaptive & fixed codebook signal.
  // see ff_amr_set_fixed_gain().
  let index = gb.read(7).reinterpret_as_int()
  let codebook = wmavoice_gain_codebook_fcb[index]
  let mut predicted : Float = 0.0
  for i in 0..<6 {
    predicted = predicted + self.gain_pred_err[i] * gain_coeff[i]
  }
  let fcb_gain = wmavoice_expf(
    Float::from_double(
      predicted.to_double() - 5.2409161640 + codebook.to_double(),
    ),
  )
  let acb_gain = wmavoice_gain_codebook_acb[index]
  let pred_err = codebook.clamp(
    min=(-2.9957322736 : Float),
    max=(1.6094379124 : Float),
  )
  let gain_weight = 8 >> desc.log_n_blocks
  for i = 5; i >= gain_weight; i = i - 1 {
    self.gain_pred_err[i] = self.gain_pred_err[i - gain_weight]
  }
  for i in 0..<gain_weight {
    self.gain_pred_err[i] = pred_err
  }
  // Calculation of adaptive codebook
  if desc.acb_type == wmavoice_acb_asymmetric {
    let mut n = 0
    while n < size {
      let abs_idx = block * size + n
      let pitch_sh16 = (self.last_pitch_val << 16) +
        self.pitch_diff_sh16 * abs_idx
      let pitch = (pitch_sh16 + 0x6FFF) >> 16
      let idx_sh16 = ((pitch << 16) - pitch_sh16) * 8 + 0x58000
      let idx = idx_sh16 >> 16
      let len = if self.pitch_diff_sh16 != 0 {
        let next_idx_sh16 = if self.pitch_diff_sh16 > 0 {
          idx_sh16 & -65536
        } else {
          (idx_sh16 + 0x10000) & -65536
        }
        let value = (idx_sh16 - next_idx_sh16) / self.pitch_diff_sh16 / 8
        if value < 1 {
          1
        } else if value > size - n {
          size - n
        } else {
          value
        }
      } else {
        size
      }
      wmavoice_interpolatef(
        excitation,
        off + n,
        excitation,
        off + n - pitch,
        wmavoice_ipol1_coeffs,
        17,
        idx,
        9,
        len,
      )
      n += len
    }
  } else {
    // ACB_TYPE_HAMMING
    let pitch = block_pitch_sh2 >> 2
    let idx = block_pitch_sh2 & 3
    if idx != 0 {
      wmavoice_interpolatef(
        excitation,
        off,
        excitation,
        off - pitch,
        wmavoice_ipol2_coeffs,
        4,
        idx,
        8,
        size,
      )
    } else {
      for i in 0..<size {
        excitation[off + i] = excitation[off + i - pitch]
      }
    }
  }
  // Interpolate ACB/FCB and use as excitation signal
  wmavoice_weighted_vector_sum(
    excitation, off, excitation, off, pulses, 0, acb_gain, fcb_gain, size,
  )
}

///|
/// `synth_block`.
fn WmaVoiceDecoder::wmavoice_synth_block(
  self : WmaVoiceDecoder,
  gb : BitReader,
  block : Int32,
  size : Int32,
  block_pitch_sh2 : Int32,
  lsps : Array[Double],
  prev_lsps : Array[Double],
  desc : WmavoiceFrameDesc,
  excitation : Array[Float],
  excitation_off : Int32,
  synth : Array[Float],
  synth_off : Int32,
) -> Unit {
  if desc.acb_type == wmavoice_acb_none {
    self.wmavoice_synth_hardcoded(
      gb, block, size, desc, excitation, excitation_off,
    )
  } else {
    self.wmavoice_synth_fcb_acb(
      gb, block, size, block_pitch_sh2, desc, excitation, excitation_off,
    )
  }
  // convert interpolated LSPs to LPCs
  let fac = Float::from_double(
    (block.to_double() + 0.5) / desc.n_blocks.to_double(),
  )
  let i_lsps = Array::make(wmavoice_max_lsps, 0.0)
  for n in 0..<self.lsps {
    // LSF -> LSP
    i_lsps[n] = @math.cos(
      prev_lsps[n] + fac.to_double() * (lsps[n] - prev_lsps[n]),
    )
  }
  let lpc = Array::make(wmavoice_max_lsps, (0.0 : Float))
  wmavoice_lspd2lpc(i_lsps, lpc, self.lsps >> 1)
  // Speech synthesis
  wmavoice_lp_synthesis_filterf(
    synth,
    synth_off,
    excitation,
    excitation_off,
    lpc,
    size,
    self.lsps,
  )
}

///|
/// `synth_frame`: `synth_off` is the first output sample of this frame in
/// `synth`; the `lsps` LPC history precedes it.
fn WmaVoiceDecoder::wmavoice_synth_frame(
  self : WmaVoiceDecoder,
  gb : BitReader,
  frame_index : Int32,
  samples : Array[Float],
  samples_off : Int32,
  lsps : Array[Double],
  prev_lsps : Array[Double],
  excitation : Array[Float],
  excitation_off : Int32,
  synth : Array[Float],
  synth_off : Int32,
) -> Result[Unit, String] {
  // Parse frame type ("frame header"), see frame_descs
  let desc_index = match self.wmavoice_frame_type(gb) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let desc = wmavoice_frame_descs[desc_index]
  let block_nsamples = wmavoice_frame_size / desc.n_blocks
  let pitch = FixedArray::make(wmavoice_max_blocks, 0)
  pitch[0] = 2147483647
  // Pitch calculation for ACB_TYPE_ASYMMETRIC ("pitch-per-frame")
  let mut cur_pitch_val = 0
  if desc.acb_type == wmavoice_acb_asymmetric {
    cur_pitch_val = self.min_pitch_val +
      gb.read(self.pitch_nbits).reinterpret_as_int()
    cur_pitch_val = cur_pitch_val.min(self.max_pitch_val - 1)
    if self.last_acb_type == wmavoice_acb_none ||
      20 * (cur_pitch_val - self.last_pitch_val).abs() >
      cur_pitch_val + self.last_pitch_val {
      self.last_pitch_val = cur_pitch_val
    }
    // pitch per block
    let n_blocks_x2 = desc.n_blocks << 1
    let log_n_blocks_x2 = desc.log_n_blocks + 1
    for n in 0..<desc.n_blocks {
      let factor = n * 2 + 1
      pitch[n] = (
          factor * cur_pitch_val +
          (n_blocks_x2 - factor) * self.last_pitch_val +
          desc.n_blocks
        ) >>
        log_n_blocks_x2
    }
    // "pitch-diff-per-sample" for calculation of pitch per sample
    self.pitch_diff_sh16 = (cur_pitch_val - self.last_pitch_val) *
      (1 << 16) /
      wmavoice_frame_size
  }
  // Global gain (if silence) and pitch-adaptive window coordinates
  if desc.fcb_type == wmavoice_fcb_silence {
    self.silence_gain = wmavoice_gain_silence[gb.read(8).reinterpret_as_int()]
  } else if desc.fcb_type == wmavoice_fcb_aw_pulses {
    self.wmavoice_aw_parse_coords(gb, pitch)
  }
  let mut last_block_pitch = 0
  for n in 0..<desc.n_blocks {
    // Pitch calculation for ACB_TYPE_HAMMING ("pitch-per-block")
    let block_pitch_sh2 = if desc.acb_type == wmavoice_acb_hamming {
      // Pitch is given per block. Per-block pitches are encoded as an
      // absolute value for the first block, and then delta values
      // (relative to this value) for all subsequent blocks. The scale of
      // this pitch value is semi-logarithmic compared to its use in the
      // decoder, so we convert it to normal scale also.
      let t1 = (self.block_conv_table[1] - self.block_conv_table[0]) << 2
      let t2 = (self.block_conv_table[2] - self.block_conv_table[1]) << 1
      let t3 = self.block_conv_table[3] - self.block_conv_table[2] + 1
      let mut block_pitch = if n == 0 {
        gb.read(self.block_pitch_nbits).reinterpret_as_int()
      } else {
        last_block_pitch -
        self.block_delta_pitch_hrange +
        gb.read(self.block_delta_pitch_nbits).reinterpret_as_int()
      }
      // Convert last_ so that any next delta is within _range
      if block_pitch < self.block_delta_pitch_hrange {
        last_block_pitch = self.block_delta_pitch_hrange
      } else if block_pitch >
        self.block_pitch_range - self.block_delta_pitch_hrange {
        last_block_pitch = self.block_pitch_range -
          self.block_delta_pitch_hrange
      } else {
        last_block_pitch = block_pitch
      }
      // Convert semi-log-style scale back to normal scale
      let converted = if block_pitch < t1 {
        (self.block_conv_table[0] << 2) + block_pitch
      } else {
        block_pitch -= t1
        if block_pitch < t2 {
          (self.block_conv_table[1] << 2) + (block_pitch << 1)
        } else {
          block_pitch -= t2
          if block_pitch < t3 {
            (self.block_conv_table[2] + block_pitch) << 2
          } else {
            self.block_conv_table[3] << 2
          }
        }
      }
      pitch[n] = converted >> 2
      converted
    } else if desc.acb_type == wmavoice_acb_asymmetric {
      pitch[n] << 2
    } else {
      0 // ACB_TYPE_NONE has no pitch
    }
    self.wmavoice_synth_block(
      gb,
      n,
      block_nsamples,
      block_pitch_sh2,
      lsps,
      prev_lsps,
      desc,
      excitation,
      excitation_off + n * block_nsamples,
      synth,
      synth_off + n * block_nsamples,
    )
  }
  // Averaging projection filter, if applicable. Else, just copy samples
  // from synthesis buffer
  if self.do_apf {
    if desc.fcb_type >= wmavoice_fcb_aw_pulses && pitch[0] == 2147483647 {
      return Err("wmavoice: missing pitch")
    }
    let i_lsps = Array::make(wmavoice_max_lsps, 0.0)
    let lpc = Array::make(wmavoice_max_lsps, (0.0 : Float))
    for n in 0..<self.lsps { // LSF -> LSP
      i_lsps[n] = @math.cos(0.5 * (prev_lsps[n] + lsps[n]))
    }
    wmavoice_lspd2lpc(i_lsps, lpc, self.lsps >> 1)
    self.wmavoice_postfilter(
      synth,
      synth_off,
      samples,
      samples_off,
      80,
      lpc,
      self.history_nsamples + wmavoice_frame_size * frame_index,
      desc.fcb_type,
      pitch[0],
    )
    for n in 0..<self.lsps { // LSF -> LSP
      i_lsps[n] = @math.cos(lsps[n])
    }
    wmavoice_lspd2lpc(i_lsps, lpc, self.lsps >> 1)
    self.wmavoice_postfilter(
      synth,
      synth_off + 80,
      samples,
      samples_off + 80,
      80,
      lpc,
      self.history_nsamples + wmavoice_frame_size * frame_index + 80,
      desc.fcb_type,
      pitch[0],
    )
  } else {
    for i in 0..<wmavoice_frame_size {
      samples[samples_off + i] = synth[synth_off + i]
    }
  }
  // Cache values for next frame
  self.frame_cntr += 1
  if self.frame_cntr >= 0xFFFF {
    self.frame_cntr -= 0xFFFF // i.e. modulo (%)
  }
  self.last_acb_type = desc.acb_type
  self.last_pitch_val = if desc.acb_type == wmavoice_acb_none {
    0
  } else if desc.acb_type == wmavoice_acb_asymmetric {
    cur_pitch_val
  } else {
    pitch[desc.n_blocks - 1]
  }
  Ok(())
}
