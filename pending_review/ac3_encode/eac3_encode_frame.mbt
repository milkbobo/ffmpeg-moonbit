// Float-template front end of the E-AC-3 encoder (eac3enc.c +
// ac3enc_template.c with AC3ENC_FLOAT, ac3enc_float.c): KBD-windowed float
// MDCT, `scale_coefficients` into the shared 24-bit fixed domain, and the
// float-domain rematrixing decision. Exponent extraction, bit allocation
// and quantization afterwards ride on the shared integer pipeline in
// `ac3_encode_frame*.mbt`, exactly like the C encoder shares them across
// the float and fixed templates.
//
// FFmpeg n9.0.3 sources: libavcodec/ac3enc_template.c, ac3enc_float.c,
// ac3dsp.c and eac3enc.c.
// Copyright (c) 2000 Fabrice Bellard
// Copyright (c) 2006–2011 Justin Ruggles <justin.ruggles@gmail.com>
// Copyright (c) 2006–2010 Prakash Punnoor <prakash@punnoor.de>
// MoonBit adaptation, 2026-12-10. LGPL-2.1-or-later. Distributed WITHOUT
// ANY WARRANTY. See the GNU Lesser General Public License for details.

///|
/// `float_to_fixed24` (ac3dsp.c): `lrintf(src[i] * (1 << 24))`. */
fn ac3_float_to_fixed24(x : Float) -> Int32 {
  ac3_tx_lrintf32(x * Float::from_int(1 << 24))
}

///|
/// Float-template `apply_mdct`: window the float PCM per block with the
/// float KBD window (`vector_fmul` + `vector_fmul_reverse`, the latter
/// reversing the window), run the float MDCT and store the
/// coefficients into the linear `mdct_coef_buffer` layout with slot 0 =
/// coupling channel.
fn Ac3FixedEncoder::apply_mdct_float(
  self : Ac3FixedEncoder,
  samples : Array[FixedArray[Float]],
) -> Unit {
  let ws = self.windowed_samples_f
  let win = self.window_f
  let chan_size = ac3e_max_coefs * self.num_blocks
  for ch = 0; ch < self.channels; ch = ch + 1 {
    let prev = self.planar_samples_f[ch]
    let cur = samples[self.channel_map[ch]]
    let dst_base = (ch + 1) * chan_size
    let mut in0 = prev
    let mut in0_off = 0
    let mut off1 = 0
    for blk = 0; blk < self.num_blocks; blk = blk + 1 {
      // vector_fmul(windowed_samples[0..256], input_samples0, mdct_window)
      for i = 0; i < ac3e_block_size; i = i + 1 {
        ws[i] = in0[in0_off + i] * win[i]
      }
      // vector_fmul_reverse(windowed_samples[256..512], input_samples1,
      // mdct_window): fdsp semantics `dst[i] = src0[i] * src1[len-1-i]` —
      // the samples are consumed forward, only the window is reversed.
      for i = 0; i < ac3e_block_size; i = i + 1 {
        ws[ac3e_block_size + i] = cur[off1 + i] * win[ac3e_block_size - 1 - i]
      }
      let coef_dst : FixedArray[Float] = FixedArray::make(256, 0.0)
      self.mdct_f.run(coef_dst, ws)
      let base = dst_base + blk * 256
      for i = 0; i < 256; i = i + 1 {
        self.mdct_coef_f[base + i] = coef_dst[i]
      }
      in0 = cur
      in0_off = off1
      off1 += ac3e_block_size
    }
    // Store the last 256 samples of the current frame for the next call.
    for i = 0; i < ac3e_block_size; i = i + 1 {
      prev[i] = cur[off1 - ac3e_block_size + i]
    }
  }
}

///|
/// Float `scale_coefficients` (ac3enc_float.c): convert the whole float
/// coefficient buffer to 24-bit fixed point and scatter it into the
/// per-block integer slots the bit-allocation pipeline reads.
fn Ac3FixedEncoder::scale_coefficients_float(self : Ac3FixedEncoder) -> Unit {
  let chan_size = ac3e_max_coefs * self.num_blocks
  for ch = 0; ch <= self.channels; ch = ch + 1 {
    let base = ch * chan_size
    for blk = 0; blk < self.num_blocks; blk = blk + 1 {
      let src = base + blk * 256
      let dst = self.blocks[blk].mdct_coef[ch]
      for i = 0; i < 256; i = i + 1 {
        dst[i] = ac3_float_to_fixed24(self.mdct_coef_f[src + i])
      }
    }
  }
}

///|
/// Float-domain `compute_rematrixing_strategy` (stereo only; reads the
/// float coefficient buffer before `scale_coefficients`). */
fn Ac3FixedEncoder::compute_rematrixing_strategy_float(
  self : Ac3FixedEncoder,
) -> Unit {
  if self.channel_mode != ac3e_chmode_stereo {
    return
  }
  let chan_size = ac3e_max_coefs * self.num_blocks
  let mut block0 = -1
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    let block = self.blocks[blk]
    block.new_rematrixing_strategy = blk == 0
    block.num_rematrixing_bands = 4
    if block.cpl_in_use {
      block.num_rematrixing_bands -= if self.start_freq[0] <= 61 {
        1
      } else {
        0
      }
      block.num_rematrixing_bands -= if self.start_freq[0] == 37 {
        1
      } else {
        0
      }
      if blk > 0 &&
        block.num_rematrixing_bands != self.blocks[block0].num_rematrixing_bands {
        block.new_rematrixing_strategy = true
      }
    }
    let nb_coefs = if block.end_freq[1] < block.end_freq[2] {
      block.end_freq[1]
    } else {
      block.end_freq[2]
    }
    let base1 = 1 * chan_size + blk * 256
    let base2 = 2 * chan_size + blk * 256
    for bnd = 0; bnd < block.num_rematrixing_bands; bnd = bnd + 1 {
      let start = ac3_enc_rematrix_band_tab[bnd]
      let end = if nb_coefs < ac3_enc_rematrix_band_tab[bnd + 1] {
        nb_coefs
      } else {
        ac3_enc_rematrix_band_tab[bnd + 1]
      }
      // The C encoder reads mdct_coef via the block pointers, which hold
      // the float coefficients here, so mirror that with the float buffer.
      let (s0, s1, s2, s3) = {
        let mut a : Float = 0.0
        let mut b : Float = 0.0
        let mut c : Float = 0.0
        let mut d : Float = 0.0
        // ac3_sum_square_butterfly_float_c: sum[0]=l*l, sum[1]=r*r,
        // sum[2]=(l+r)^2, sum[3]=(l-r)^2
        for i = start; i < end; i = i + 1 {
          let l = self.mdct_coef_f[base1 + i]
          let r = self.mdct_coef_f[base2 + i]
          let m = l + r
          let n = l - r
          a += l * l
          b += r * r
          c += m * m
          d += n * n
        }
        (a, b, c, d)
      }
      // C: FFMIN(sum[2], sum[3]) < FFMIN(sum[0], sum[1])
      let min23 = if s2 < s3 { s2 } else { s3 }
      let min01 = if s0 < s1 { s0 } else { s1 }
      block.rematrixing_flags[bnd] = if min23 < min01 { 1 } else { 0 }
      if blk > 0 &&
        block.rematrixing_flags[bnd] !=
        self.blocks[block0].rematrixing_flags[bnd] {
        block.new_rematrixing_strategy = true
      }
    }
    block0 = blk
  }
}

///|
/// `ff_ac3_encode_frame` with the float template's `encode_frame`): frame
/// size adjustment, float MDCT, rematrixing, then the shared integer
/// pipeline. Frame length is 256×num_blocks float samples per channel in
/// SMPTE/WAV order.
fn Ac3FixedEncoder::encode_frame_float(
  self : Ac3FixedEncoder,
  samples : Array[FixedArray[Float]],
) -> Result[Bytes, String] {
  if self.sr_code == 1 || self.eac3 {
    self.adjust_frame_size()
  }
  self.apply_mdct_float(samples)
  self.cpl_on = self.cpl_enabled
  self.compute_coupling_strategy()
  if self.cpl_on {
    self.apply_channel_coupling_float()
  }
  self.compute_rematrixing_strategy_float()
  self.scale_coefficients_float()
  // ff_ac3_encode_frame: ac3_apply_rematrixing runs after the template's
  // encode_frame (which ends with scale_coefficients for the float encoder).
  self.apply_rematrixing()
  self.extract_exponents()
  self.compute_exp_strategy()
  self.encode_exponents()
  match self.compute_bit_allocation() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.group_exponents()
  self.quantize_mantissas()
  let out = self.output_frame()
  // avctx->frame_num advances after each successfully encoded frame.
  self.frame_num += 1
  Ok(out)
}

///|
/// Encode planar float PCM (±1.0, fltp) as an E-AC-3 stream (independent
/// substream 0). Same channel-order rules as the AC-3 entry; frame length
/// is 256 samples times the block count chosen from the bit rate.
pub fn ff_eac3_encode_stream(
  samples : Array[FixedArray[Float]],
  sample_rate : Int32,
  bit_rate : Int32,
  layout_mask : Int32,
) -> Result[Bytes, String] {
  match Ac3FixedEncoder::new(sample_rate, layout_mask, bit_rate, eac3=true) {
    Err(e) => Err(e)
    Ok(enc) => {
      if samples.length() != enc.channels {
        return Err("ac3: input channel count does not match layout")
      }
      let total = samples[0].length()
      if samples.any(fn(plane) { plane.length() != total }) {
        return Err("ac3: input planes must have equal lengths")
      }
      let frame_len = ac3e_block_size * enc.num_blocks
      if total % frame_len != 0 {
        return Err(
          "ac3: input length must be a multiple of \{frame_len} samples",
        )
      }
      let out : Array[Byte] = []
      let frame_ch : Array[FixedArray[Float]] = Array::makei(enc.channels, _ => {
        FixedArray::make(frame_len, 0.0)
      })
      for off = 0; off < total; off = off + frame_len {
        for ch = 0; ch < samples.length(); ch = ch + 1 {
          let part = frame_ch[ch]
          for i = 0; i < frame_len; i = i + 1 {
            part[i] = samples[ch][off + i]
          }
        }
        match enc.encode_frame_float(frame_ch) {
          Ok(bytes) =>
            for b in bytes {
              out.push(b)
            }
          Err(e) => return Err(e)
        }
      }
      Ok(Bytes::from_array(out))
    }
  }
}

///|
/// Float-domain `apply_channel_coupling` (ac3enc_template.c with
/// AC3ENC_FLOAT): coupling coefficients accumulate in float, energies and
/// coordinates are float, `calc_cpl_coord` is `0.125 * sqrtf(e_ch/e_cpl)`
/// (both IEEE-correctly-rounded, matching glibc bit for bit), and the
/// final coordinates are converted to the shared 24-bit fixed domain
/// before the exponent/mantissa extraction. */
fn Ac3FixedEncoder::apply_channel_coupling_float(
  self : Ac3FixedEncoder,
) -> Unit {
  let coord_min = Float::from_double(-16777215.0 / 16777216.0)
  let coord_max = Float::from_double(16777215.0 / 16777216.0)
  for i = 0; i < self.energy_f.length(); i = i + 1 {
    self.energy_f[i] = 0.0
    self.cpl_coords_f[i] = 0.0
  }
  let cpl_start0 = self.start_freq[0] - 1
  let num_cpl_coefs = (self.num_cpl_subbands * 12 + 1 + 31) / 32 * 32
  let cap = if 256 < cpl_start0 + num_cpl_coefs {
    256
  } else {
    cpl_start0 + num_cpl_coefs
  }
  let cpl_start = cap - num_cpl_coefs
  let chan_size = ac3e_max_coefs * self.num_blocks
  // calculate coupling channel from fbw channels (float buffer, slot 0)
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    if !self.blocks[blk].cpl_in_use {
      continue
    }
    let dst = 0 * chan_size + blk * 256 + cpl_start
    for i = 0; i < num_cpl_coefs; i = i + 1 {
      self.mdct_coef_f[dst + i] = 0.0
    }
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      if self.blocks[blk].channel_in_cpl[ch] == 0 {
        continue
      }
      let src = ch * chan_size + blk * 256 + cpl_start
      for i = 0; i < num_cpl_coefs; i = i + 1 {
        let v = self.mdct_coef_f[dst + i] + self.mdct_coef_f[src + i]
        // vector_clipf to the encodable float range
        self.mdct_coef_f[dst + i] = if v < coord_min {
          coord_min
        } else if v > coord_max {
          coord_max
        } else {
          v
        }
      }
    }
  }
  // calculate energy in each band
  let mut bnd = 0
  let mut i = self.start_freq[0]
  while i < self.cpl_end_freq {
    let band_size = self.cpl_band_sizes[bnd]
    for ch = 0; ch <= self.fbw_channels; ch = ch + 1 {
      for blk = 0; blk < self.num_blocks; blk = blk + 1 {
        if !self.blocks[blk].cpl_in_use ||
          (ch > 0 && self.blocks[blk].channel_in_cpl[ch] == 0) {
          continue
        }
        let base = ch * chan_size + blk * 256
        for j = 0; j < band_size; j = j + 1 {
          let v = self.mdct_coef_f[base + i + j]
          let eidx = (blk * 7 + ch) * 16 + bnd
          self.energy_f[eidx] += v * v
        }
      }
    }
    i += band_size
    bnd += 1
  }
  // calculate coupling coordinates for all blocks
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    if !self.blocks[blk].cpl_in_use {
      continue
    }
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      if self.blocks[blk].channel_in_cpl[ch] == 0 {
        continue
      }
      for b = 0; b < self.num_cpl_bands; b = b + 1 {
        self.cpl_coords_f[(blk * 7 + ch) * 16 + b] = ac3_calc_cpl_coord_f(
          self.energy_f[(blk * 7 + ch) * 16 + b],
          self.energy_f[(blk * 7 + 0) * 16 + b],
        )
      }
    }
  }
  // determine which blocks send new coordinates
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    let block = self.blocks[blk]
    for ch = 0; ch < 7; ch = ch + 1 {
      block.new_cpl_coords[ch] = 0
    }
    if block.cpl_in_use {
      if blk == 0 || !self.blocks[blk - 1].cpl_in_use {
        for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
          block.new_cpl_coords[ch] = 1
        }
      } else {
        for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
          if block.channel_in_cpl[ch] == 0 {
            continue
          }
          if self.blocks[blk - 1].channel_in_cpl[ch] == 0 {
            block.new_cpl_coords[ch] = 1
          } else {
            let mut coord_diff : Float = 0.0
            for b = 0; b < self.num_cpl_bands; b = b + 1 {
              let d = self.cpl_coords_f[((blk - 1) * 7 + ch) * 16 + b] -
                self.cpl_coords_f[(blk * 7 + ch) * 16 + b]
              coord_diff += if d < 0.0 { -d } else { d }
            }
            coord_diff = coord_diff / Float::from_int(self.num_cpl_bands)
            if coord_diff > 0.03 {
              block.new_cpl_coords[ch] = 1
            }
          }
        }
      }
    }
  }
  // final coupling coordinates, accounting for reuse
  for b = 0; b < self.num_cpl_bands; b = b + 1 {
    let mut blk = 0
    while blk < self.num_blocks {
      if !self.blocks[blk].cpl_in_use {
        blk += 1
        continue
      }
      let mut blk1 = blk + 1
      for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
        if self.blocks[blk].channel_in_cpl[ch] == 0 {
          continue
        }
        let mut energy_cpl = self.energy_f[(blk * 7 + 0) * 16 + b]
        let mut energy_ch = self.energy_f[(blk * 7 + ch) * 16 + b]
        blk1 = blk + 1
        while blk1 < self.num_blocks &&
              self.blocks[blk1].new_cpl_coords[ch] == 0 {
          if self.blocks[blk1].cpl_in_use {
            energy_cpl += self.energy_f[(blk1 * 7 + 0) * 16 + b]
            energy_ch += self.energy_f[(blk1 * 7 + ch) * 16 + b]
          }
          blk1 += 1
        }
        self.cpl_coords_f[(blk * 7 + ch) * 16 + b] = ac3_calc_cpl_coord_f(
          energy_ch, energy_cpl,
        )
      }
      blk = blk1
    }
  }
  // exponents/mantissas for the coupling coordinates; the float
  // coordinates go through float_to_fixed24 first, exactly like the C
  // float template's fixed_cpl_coords.
  let fixed_cpl : FixedArray[Int32] = FixedArray::make(7 * 16, 0)
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    if !self.blocks[blk].cpl_in_use {
      continue
    }
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      for b = 0; b < self.num_cpl_bands; b = b + 1 {
        fixed_cpl[ch * 16 + b] = ac3_float_to_fixed24(
          self.cpl_coords_f[(blk * 7 + ch) * 16 + b],
        )
      }
    }
    let block = self.blocks[blk]
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      for b = 0; b < self.num_cpl_bands; b = b + 1 {
        let v = fixed_cpl[ch * 16 + b]
        let a = if v < 0 { -v } else { v }
        block.cpl_coord_exp[ch][b] = if a != 0 { 23 - ac3e_log2(a) } else { 24 }
      }
    }
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      if block.new_cpl_coords[ch] == 0 {
        continue
      }
      let mut min_exp = block.cpl_coord_exp[ch][0]
      let mut max_exp = block.cpl_coord_exp[ch][0]
      for b = 1; b < self.num_cpl_bands; b = b + 1 {
        let e = block.cpl_coord_exp[ch][b]
        if e < min_exp {
          min_exp = e
        }
        if e > max_exp {
          max_exp = e
        }
      }
      let mut master_exp = (max_exp - 15 + 2) / 3
      if master_exp < 0 {
        master_exp = 0
      }
      while min_exp < master_exp * 3 {
        master_exp -= 1
      }
      for b = 0; b < self.num_cpl_bands; b = b + 1 {
        let mut e = block.cpl_coord_exp[ch][b] - master_exp * 3
        if e < 0 {
          e = 0
        }
        if e > 15 {
          e = 15
        }
        block.cpl_coord_exp[ch][b] = e
      }
      block.cpl_master_exp[ch] = master_exp
      for b = 0; b < self.num_cpl_bands; b = b + 1 {
        let cpl_exp = block.cpl_coord_exp[ch][b]
        let raw = (
            fixed_cpl[ch * 16 + b] * (1 << (5 + cpl_exp + master_exp * 3))
          ) >>
          24
        let mut cpl_mant = if cpl_exp == 15 { raw >> 1 } else { raw - 16 }
        if cpl_mant < 0 {
          cpl_mant = 0
        }
        block.cpl_coord_mant[ch][b] = cpl_mant
      }
    }
  }
  if self.eac3 {
    self.eac3_set_cpl_states()
  }
}

///|
/// Float `calc_cpl_coord` (ac3enc_float.c): `0.125 * sqrtf(e_ch/e_cpl)`
/// clipped to COEF_MAX. */
fn ac3_calc_cpl_coord_f(energy_ch : Float, energy_cpl : Float) -> Float {
  let mut coord : Float = 0.125
  if energy_cpl > 0.0 {
    coord *= (energy_ch / energy_cpl).sqrt()
  }
  let coord_max = Float::from_double(16777215.0 / 16777216.0)
  if coord > coord_max {
    coord_max
  } else {
    coord
  }
}
