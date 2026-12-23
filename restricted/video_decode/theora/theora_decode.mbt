///|
/// Bitstream unpacking and rendering for the VP3/Theora decoder port:
/// `unpack_superblocks`, `unpack_modes`, `unpack_vectors`,
/// `unpack_block_qpis`, `unpack_vlcs`, `unpack_dct_coeffs`,
/// `reverse_dc_prediction`, `vp3_dequant`, `apply_loop_filter` and
/// `render_slice` from FFmpeg 9.0.3 `libavcodec/vp3.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003-2004 The FFmpeg project
/// Copyright (c) 2019 Peter Ross
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
fn TheoraDecoder::active_coded(self : TheoraDecoder) -> Array[Int] {
  if self.keyframe {
    self.kf_coded
  } else {
    self.nkf_coded
  }
}

///|
fn TheoraDecoder::write_token(self : TheoraDecoder, v : Int) -> Unit {
  if self.token_write < self.dct_tokens.length() {
    self.dct_tokens[self.token_write] = v
  } else {
    self.dct_tokens.push(v)
  }
  self.token_write += 1
}

///|
/// Port of `unpack_superblocks`.
fn TheoraDecoder::unpack_superblocks(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  let superblock_starts = [0, self.u_superblock_start, self.v_superblock_start]
  let mut bit = 0
  let mut current_superblock = 0
  let mut current_run = 0
  let mut num_partial_superblocks = 0
  let mut plane0_num_coded_frags = 0
  if self.keyframe {
    for i in 0..<self.superblock_count {
      self.superblock_coding[i] = sb_fully_coded
    }
  } else {
    bit = gb.bit() ^ 1
    current_run = 0
    while current_superblock < self.superblock_count && gb.left() > 0 {
      if self.is_theora && current_run == maximum_long_bit_run {
        bit = gb.bit()
      } else {
        bit = bit ^ 1
      }
      current_run = self.sb_run_vlc.decode(gb)
      if current_run == vlc_invalid || current_run < 0 {
        return false
      }
      if current_run == 34 {
        current_run += gb.bits(12)
      }
      if current_run > self.superblock_count - current_superblock {
        return false
      }
      for i in 0..<current_run {
        self.superblock_coding[current_superblock + i] = bit
      }
      current_superblock += current_run
      if bit != 0 {
        num_partial_superblocks += current_run
      }
    }
    if num_partial_superblocks < self.superblock_count {
      let mut superblocks_decoded = 0
      current_superblock = 0
      bit = gb.bit() ^ 1
      current_run = 0
      while superblocks_decoded <
        self.superblock_count - num_partial_superblocks && gb.left() > 0 {
        if self.is_theora && current_run == maximum_long_bit_run {
          bit = gb.bit()
        } else {
          bit = bit ^ 1
        }
        current_run = self.sb_run_vlc.decode(gb)
        if current_run == vlc_invalid || current_run < 0 {
          return false
        }
        if current_run == 34 {
          current_run += gb.bits(12)
        }
        let mut j = 0
        while j < current_run {
          if current_superblock >= self.superblock_count {
            return false
          }
          if self.superblock_coding[current_superblock] == sb_not_coded {
            self.superblock_coding[current_superblock] = 2 * bit
            j += 1
          }
          current_superblock += 1
        }
        superblocks_decoded += current_run
      }
    }
    if num_partial_superblocks != 0 {
      current_run = 0
      bit = gb.bit()
      bit = bit ^ 1
    }
  }

  self.total_num_coded_frags = 0
  for i in 0..<self.macroblock_count {
    self.macroblock_coding[i] = mode_copy
  }
  let coded_arr = self.active_coded()
  let mut plane_cursor = 0
  for plane in 0..<3 {
    let sb_start = superblock_starts[plane]
    let sb_end = sb_start +
      (if plane != 0 {
        self.c_superblock_count
      } else {
        self.y_superblock_count
      })
    let mut num_coded_frags = 0
    self.coded_plane_start[plane] = plane_cursor
    if self.keyframe {
      if self.num_kf_coded_fragment[plane] == -1 {
        let mut i = sb_start
        while i < sb_end {
          for j in 0..<16 {
            let cf = self.superblock_fragments[i * 16 + j]
            if cf != -1 {
              coded_arr[plane_cursor + num_coded_frags] = cf
              num_coded_frags += 1
            }
          }
          i += 1
        }
        self.num_kf_coded_fragment[plane] = num_coded_frags
      } else {
        num_coded_frags = self.num_kf_coded_fragment[plane]
      }
    } else {
      let mut i = sb_start
      while i < sb_end && gb.left() > 0 {
        if gb.left() < (plane0_num_coded_frags >> 2) {
          return false
        }
        for j in 0..<16 {
          let cf = self.superblock_fragments[i * 16 + j]
          if cf != -1 {
            let mut coded = self.superblock_coding[i]
            if coded == sb_partially_coded {
              let old_run = current_run
              current_run -= 1
              if old_run == 0 {
                bit = bit ^ 1
                current_run = self.frag_run_vlc.decode(gb)
                if current_run == vlc_invalid || current_run < 0 {
                  return false
                }
              }
              coded = bit
            }
            if coded != 0 {
              self.frag_mode[cf] = mode_inter_no_mv
              coded_arr[plane_cursor + num_coded_frags] = cf
              num_coded_frags += 1
            } else {
              self.frag_mode[cf] = mode_copy
            }
          }
        }
        i += 1
      }
    }
    if plane == 0 {
      plane0_num_coded_frags = num_coded_frags
    }
    self.total_num_coded_frags += num_coded_frags
    for k in 0..<64 {
      self.num_coded_frags[plane * 64 + k] = num_coded_frags
    }
    plane_cursor += num_coded_frags
  }
  true
}

///|
fn TheoraDecoder::set_chroma_mode(
  self : TheoraDecoder,
  base : Int,
  cmode : Int,
) -> Unit {
  let u = self.fragment_start[1] + base
  if self.frag_mode[u] != mode_copy {
    self.frag_mode[u] = cmode
  }
  let v = self.fragment_start[2] + base
  if self.frag_mode[v] != mode_copy {
    self.frag_mode[v] = cmode
  }
}

///|
/// Port of `unpack_modes`.
fn TheoraDecoder::unpack_modes(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  if self.keyframe {
    for i in 0..<self.fragment_count {
      self.frag_mode[i] = mode_intra
    }
  } else {
    let scheme = gb.bits(3)
    let custom = Array::make(8, mode_inter_no_mv)
    let mut use_custom = false
    if scheme == 0 {
      for i in 0..<8 {
        let idx = gb.bits(3)
        if idx < 0 || idx >= 8 {
          return false
        }
        custom[idx] = i
      }
      use_custom = true
    }
    for sb_y in 0..<self.y_superblock_height {
      for sb_x in 0..<self.y_superblock_width {
        if gb.left() <= 0 {
          return false
        }
        for j in 0..<4 {
          let mb_x = 2 * sb_x + (j >> 1)
          let mb_y = 2 * sb_y + (((j >> 1) + j) & 1)
          if mb_x >= self.macroblock_width ||
            mb_y >= self.macroblock_height {
            continue
          }
          let current_macroblock = mb_y * self.macroblock_width + mb_x
          let mut k = 0
          while k < 4 {
            let bx = 2 * mb_x + (k & 1)
            let by = 2 * mb_y + (k >> 1)
            let cf = by * self.fw0 + bx
            if self.frag_mode[cf] != mode_copy {
              break
            }
            k += 1
          }
          if k == 4 {
            self.macroblock_coding[current_macroblock] = mode_inter_no_mv
            continue
          }
          let mut coding_mode = 0
          if scheme == 7 {
            coding_mode = gb.bits(3)
          } else {
            let vidx = self.mode_code_vlc.decode(gb)
            if vidx == vlc_invalid || vidx < 0 || vidx >= 8 {
              return false
            }
            if use_custom {
              coding_mode = custom[vidx]
            } else {
              coding_mode = theora_mode_alphabet[(scheme - 1) * 8 + vidx]
            }
          }
          self.macroblock_coding[current_macroblock] = coding_mode
          for k2 in 0..<4 {
            let bx = 2 * mb_x + (k2 & 1)
            let by = 2 * mb_y + (k2 >> 1)
            let cf = by * self.fw0 + bx
            if self.frag_mode[cf] != mode_copy {
              self.frag_mode[cf] = coding_mode
            }
          }
          if self.chroma_y_shift != 0 {
            let base = mb_y * self.fw1 + mb_x
            self.set_chroma_mode(base, coding_mode)
          } else if self.chroma_x_shift != 0 {
            let mut base = 2 * mb_y * self.fw1 + mb_x
            for _k in 0..<2 {
              self.set_chroma_mode(base, coding_mode)
              base += self.fw1
            }
          } else {
            for k2 in 0..<4 {
              let bx = 2 * mb_x + (k2 & 1)
              let by = 2 * mb_y + (k2 >> 1)
              let base = by * self.fw1 + bx
              self.set_chroma_mode(base, coding_mode)
            }
          }
        }
      }
    }
  }
  true
}

///|
/// `RSHIFT` from libavutil/common.h.
fn theora_rshift(a : Int, b : Int) -> Int {
  if a > 0 {
    (a + ((1 << b) >> 1)) >> b
  } else {
    (a + ((1 << b) >> 1) - 1) >> b
  }
}

///|
/// Port of `unpack_vectors`. VP4 (`coding_mode == 2`) is unsupported.
fn TheoraDecoder::unpack_vectors(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  if self.keyframe {
    return true
  }
  let coding_mode = if self.version < 2 { gb.bit() } else { 2 }
  if coding_mode == 2 {
    return false
  }
  let mx = Array::make(4, 0)
  let my = Array::make(4, 0)
  let mut last_mx = 0
  let mut last_my = 0
  let mut prior_mx = 0
  let mut prior_my = 0
  for sb_y in 0..<self.y_superblock_height {
    for sb_x in 0..<self.y_superblock_width {
      if gb.left() <= 0 {
        return false
      }
      for j in 0..<4 {
        let mb_x = 2 * sb_x + (j >> 1)
        let mb_y = 2 * sb_y + (((j >> 1) + j) & 1)
        if mb_x >= self.macroblock_width ||
          mb_y >= self.macroblock_height {
          continue
        }
        let mb = mb_y * self.macroblock_width + mb_x
        let mb_mode = self.macroblock_coding[mb]
        if mb_mode == mode_copy {
          continue
        }
        if mb_mode == mode_golden_mv || mb_mode == mode_inter_plus_mv {
          if coding_mode == 0 {
            mx[0] = self.mv_vlc.decode(gb)
            my[0] = self.mv_vlc.decode(gb)
            if mx[0] == vlc_invalid || my[0] == vlc_invalid {
              return false
            }
          } else {
            mx[0] = vp3_fixed_motion_vector_table[gb.bits(6)]
            my[0] = vp3_fixed_motion_vector_table[gb.bits(6)]
          }
          if mb_mode == mode_inter_plus_mv {
            prior_mx = last_mx
            prior_my = last_my
            last_mx = mx[0]
            last_my = my[0]
          }
        } else if mb_mode == mode_inter_fourmv {
          prior_mx = last_mx
          prior_my = last_my
          for k in 0..<4 {
            let bx = 2 * mb_x + (k & 1)
            let by = 2 * mb_y + (k >> 1)
            let cf = by * self.fw0 + bx
            if self.frag_mode[cf] != mode_copy {
              if coding_mode == 0 {
                mx[k] = self.mv_vlc.decode(gb)
                my[k] = self.mv_vlc.decode(gb)
                if mx[k] == vlc_invalid || my[k] == vlc_invalid {
                  return false
                }
              } else {
                mx[k] = vp3_fixed_motion_vector_table[gb.bits(6)]
                my[k] = vp3_fixed_motion_vector_table[gb.bits(6)]
              }
              last_mx = mx[k]
              last_my = my[k]
            } else {
              mx[k] = 0
              my[k] = 0
            }
          }
        } else if mb_mode == mode_inter_last_mv {
          mx[0] = last_mx
          my[0] = last_my
        } else if mb_mode == mode_inter_prior_last {
          mx[0] = prior_mx
          my[0] = prior_my
          prior_mx = last_mx
          prior_my = last_my
          last_mx = mx[0]
          last_my = my[0]
        } else {
          mx[0] = 0
          my[0] = 0
        }
        for k in 0..<4 {
          let bx = 2 * mb_x + (k & 1)
          let by = 2 * mb_y + (k >> 1)
          let cf = by * self.fw0 + bx
          if mb_mode == mode_inter_fourmv {
            self.motion_val0[2 * cf] = mx[k]
            self.motion_val0[2 * cf + 1] = my[k]
          } else {
            self.motion_val0[2 * cf] = mx[0]
            self.motion_val0[2 * cf + 1] = my[0]
          }
        }
        if self.chroma_y_shift != 0 {
          if mb_mode == mode_inter_fourmv {
            mx[0] = theora_rshift(mx[0] + mx[1] + mx[2] + mx[3], 2)
            my[0] = theora_rshift(my[0] + my[1] + my[2] + my[3], 2)
          }
          if self.version <= 2 {
            mx[0] = (mx[0] >> 1) | (mx[0] & 1)
            my[0] = (my[0] >> 1) | (my[0] & 1)
          }
          let frag = mb_y * self.fw1 + mb_x
          self.motion_val1[2 * frag] = mx[0]
          self.motion_val1[2 * frag + 1] = my[0]
        } else if self.chroma_x_shift != 0 {
          if mb_mode == mode_inter_fourmv {
            mx[0] = theora_rshift(mx[0] + mx[1], 1)
            my[0] = theora_rshift(my[0] + my[1], 1)
            mx[1] = theora_rshift(mx[2] + mx[3], 1)
            my[1] = theora_rshift(my[2] + my[3], 1)
          } else {
            mx[1] = mx[0]
            my[1] = my[0]
          }
          if self.version <= 2 {
            mx[0] = (mx[0] >> 1) | (mx[0] & 1)
            mx[1] = (mx[1] >> 1) | (mx[1] & 1)
          }
          let mut frag = 2 * mb_y * self.fw1 + mb_x
          for k in 0..<2 {
            self.motion_val1[2 * frag] = mx[k]
            self.motion_val1[2 * frag + 1] = my[k]
            frag += self.fw1
          }
        } else {
          for k in 0..<4 {
            let bx = 2 * mb_x + (k & 1)
            let by = 2 * mb_y + (k >> 1)
            let frag = by * self.fw1 + bx
            if mb_mode == mode_inter_fourmv {
              self.motion_val1[2 * frag] = mx[k]
              self.motion_val1[2 * frag + 1] = my[k]
            } else {
              self.motion_val1[2 * frag] = mx[0]
              self.motion_val1[2 * frag + 1] = my[0]
            }
          }
        }
      }
    }
  }
  true
}

///|
/// Port of `unpack_block_qpis`.
fn TheoraDecoder::unpack_block_qpis(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  let mut num_blocks = self.total_num_coded_frags
  let coded = self.active_coded()
  let mut qpi = 0
  while qpi < self.nqps - 1 && num_blocks > 0 {
    let mut i = 0
    let mut blocks_decoded = 0
    let mut num_blocks_at_qpi = 0
    let mut bit = gb.bit() ^ 1
    let mut run_length = 0
    let mut first = true
    while first || (blocks_decoded < num_blocks && gb.left() > 0) {
      first = false
      if run_length == maximum_long_bit_run {
        bit = gb.bit()
      } else {
        bit = bit ^ 1
      }
      run_length = self.sb_run_vlc.decode(gb)
      if run_length == vlc_invalid || run_length < 0 {
        return false
      }
      if run_length == 34 {
        run_length += gb.bits(12)
      }
      blocks_decoded += run_length
      if bit == 0 {
        num_blocks_at_qpi += run_length
      }
      let mut j = 0
      while j < run_length {
        if i >= self.total_num_coded_frags {
          return false
        }
        let frag = coded[i]
        if self.frag_qpi[frag] == qpi {
          self.frag_qpi[frag] += bit
          j += 1
        }
        i += 1
      }
    }
    num_blocks -= num_blocks_at_qpi
    qpi += 1
  }
  true
}

///|
fn theora_get_eob_run(gb : TheoraBits, token : Int) -> Int {
  let base = vp3_eob_run_table[token * 2]
  let bits = vp3_eob_run_table[token * 2 + 1]
  if bits != 0 {
    base + gb.bits(bits)
  } else {
    base
  }
}

///|
fn theora_coeff_table_value(token : Int, idx : Int) -> Int {
  match token {
    7 | 8 => vp3_coeff_table_token_7_8[idx]
    9 => vp3_coeff_table_token_9[idx]
    10 => vp3_coeff_table_token_10[idx]
    11 => vp3_coeff_table_token_11[idx]
    12 => vp3_coeff_table_token_12[idx]
    13 => vp3_coeff_table_token_13[idx]
    14 => vp3_coeff_table_token_14[idx]
    15 => vp3_coeff_table_token_15[idx]
    16 => vp3_coeff_table_token_16[idx]
    17 => vp3_coeff_table_token_17[idx]
    18 => vp3_coeff_table_token_18[idx]
    19 => vp3_coeff_table_token_19[idx]
    20 => vp3_coeff_table_token_20[idx]
    21 => vp3_coeff_table_token_21[idx]
    22 => vp3_coeff_table_token_22[idx]
    23 | 24 | 25 | 26 | 27 | 28 | 29 =>
      vp3_coeff_table_token_23_29[idx]
    30 | 31 => vp3_coeff_table_token_30_31[idx]
    _ => 0
  }
}

///|
fn theora_get_coeff(gb : TheoraBits, token : Int) -> (Int, Int) {
  let mut bits_to_get = vp3_coeff_get_bits[token]
  if bits_to_get != 0 {
    bits_to_get = gb.bits(bits_to_get)
  }
  let coeff = theora_coeff_table_value(token, bits_to_get)
  let mut zero_run = vp3_zero_run_base[token]
  let zr_bits = vp3_zero_run_get_bits[token]
  if zr_bits != 0 {
    zero_run += gb.bits(zr_bits)
  }
  (coeff, zero_run)
}

///|
/// Port of `unpack_vlcs`. Returns the residual EOB run (>= 0) or `-1` on
/// invalid data.
fn TheoraDecoder::unpack_vlcs(
  self : TheoraDecoder,
  gb : TheoraBits,
  vlc : Vlc,
  coeff_index : Int,
  plane : Int,
  eob_run_in : Int,
) -> Int {
  let mut zero_run = 0
  let mut coeff = 0
  let mut blocks_ended = 0
  let mut coeff_i = 0
  let mut eob_run = eob_run_in
  let num_coeffs = self.num_coded_frags[plane * 64 + coeff_index]
  if num_coeffs < 0 {
    return -1
  }
  if eob_run > num_coeffs {
    coeff_i = num_coeffs
    blocks_ended = num_coeffs
    eob_run -= num_coeffs
  } else {
    coeff_i = eob_run
    blocks_ended = eob_run
    eob_run = 0
  }
  if blocks_ended != 0 {
    self.write_token(blocks_ended << 2)
  }
  let coded = self.active_coded()
  while coeff_i < num_coeffs && gb.left() > 0 {
    let token = vlc.decode(gb)
    if token >= 0 && token <= 6 {
      let mut run2 = theora_get_eob_run(gb, token)
      if run2 == 0 {
        run2 = 0x7fffffff
      }
      if run2 > num_coeffs - coeff_i {
        let span = num_coeffs - coeff_i
        self.write_token(span << 2)
        blocks_ended += span
        run2 -= span
        coeff_i = num_coeffs
      } else {
        self.write_token(run2 << 2)
        blocks_ended += run2
        coeff_i += run2
        run2 = 0
      }
      eob_run = run2
    } else if token >= 7 && token <= 31 {
      let got = theora_get_coeff(gb, token)
      coeff = got.0
      zero_run = got.1
      if zero_run != 0 {
        self.write_token(coeff * 512 + (zero_run << 2) + 1)
      } else {
        if coeff_index == 0 {
          let frag = coded[self.coded_plane_start[plane] + coeff_i]
          self.frag_dc[frag] = idct_i16(coeff)
        }
        self.write_token(coeff * 4 + 2)
      }
      // FFmpeg's clipping (zero_run = 64 - coeff_index) still lets the
      // decrement loop touch index 64 of the 64-entry per-plane table when
      // a malformed run reaches the end. Reject such a run instead of
      // indexing past the plane.
      if coeff_index + zero_run >= 64 {
        return -1
      }
      let mut lvl = coeff_index + 1
      while lvl <= coeff_index + zero_run {
        self.num_coded_frags[plane * 64 + lvl] -= 1
        lvl += 1
      }
      coeff_i += 1
    } else {
      return -1
    }
  }
  if blocks_ended != 0 {
    let mut lvl = coeff_index + 1
    while lvl < 64 {
      self.num_coded_frags[plane * 64 + lvl] -= blocks_ended
      lvl += 1
    }
  }
  if plane < 2 {
    self.token_pos[(plane + 1) * 64 + coeff_index] = self.token_write
  } else if coeff_index < 63 {
    self.token_pos[coeff_index + 1] = self.token_write
  }
  eob_run
}

///|
/// Port of `unpack_dct_coeffs`.
fn TheoraDecoder::unpack_dct_coeffs(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  self.token_write = 0
  self.token_pos[0] = 0
  if gb.left() < 16 {
    return false
  }
  let dc_y_table = gb.bits(4)
  let dc_c_table = gb.bits(4)
  let mut residual = self.unpack_vlcs(
    gb,
    self.coeff_vlcs[dc_y_table],
    0,
    0,
    0,
  )
  if residual < 0 {
    return false
  }
  if gb.left() < 8 {
    return false
  }
  self.reverse_dc_prediction(0, self.fw0, self.fh0)
  residual = self.unpack_vlcs(
    gb,
    self.coeff_vlcs[dc_c_table],
    0,
    1,
    residual,
  )
  if residual < 0 {
    return false
  }
  residual = self.unpack_vlcs(
    gb,
    self.coeff_vlcs[dc_c_table],
    0,
    2,
    residual,
  )
  if residual < 0 {
    return false
  }
  self.reverse_dc_prediction(
    self.fragment_start[1],
    self.fw1,
    self.fh1,
  )
  self.reverse_dc_prediction(
    self.fragment_start[2],
    self.fw1,
    self.fh1,
  )
  if gb.left() < 8 {
    return false
  }
  let ac_y_table = gb.bits(4)
  let ac_c_table = gb.bits(4)
  let mut level = 1
  while level <= 63 {
    let group_off = if level <= 5 {
      16
    } else if level <= 14 {
      32
    } else if level <= 27 {
      48
    } else {
      64
    }
    residual = self.unpack_vlcs(
      gb,
      self.coeff_vlcs[ac_y_table + group_off],
      level,
      0,
      residual,
    )
    if residual < 0 {
      return false
    }
    residual = self.unpack_vlcs(
      gb,
      self.coeff_vlcs[ac_c_table + group_off],
      level,
      1,
      residual,
    )
    if residual < 0 {
      return false
    }
    residual = self.unpack_vlcs(
      gb,
      self.coeff_vlcs[ac_c_table + group_off],
      level,
      2,
      residual,
    )
    if residual < 0 {
      return false
    }
    level += 1
  }
  true
}

///|
fn abs_int(v : Int) -> Int {
  if v < 0 {
    -v
  } else {
    v
  }
}

///|
/// Port of `reverse_dc_prediction`.
fn TheoraDecoder::reverse_dc_prediction(
  self : TheoraDecoder,
  first_fragment : Int,
  fragment_width : Int,
  fragment_height : Int,
) -> Unit {
  let mut vl = 0
  let mut vul = 0
  let mut vu = 0
  let mut vur = 0
  let last_dc = [0, 0, 0]
  for y in 0..<fragment_height {
    for x in 0..<fragment_width {
      let i = first_fragment + y * fragment_width + x
      if self.frag_mode[i] != mode_copy {
        let current_frame_type = theora_compatible_frame[self.frag_mode[i]]
        let mut transform = 0
        if x != 0 {
          let l = i - 1
          vl = self.frag_dc[l]
          if theora_compatible_frame[self.frag_mode[l]] == current_frame_type {
            transform = transform | 1
          }
        }
        if y != 0 {
          let u = i - fragment_width
          vu = self.frag_dc[u]
          if theora_compatible_frame[self.frag_mode[u]] == current_frame_type {
            transform = transform | 4
          }
          if x != 0 {
            let ul = i - fragment_width - 1
            vul = self.frag_dc[ul]
            if theora_compatible_frame[self.frag_mode[ul]] ==
              current_frame_type {
              transform = transform | 8
            }
          }
          if x + 1 < fragment_width {
            let ur = i - fragment_width + 1
            vur = self.frag_dc[ur]
            if theora_compatible_frame[self.frag_mode[ur]] ==
              current_frame_type {
              transform = transform | 2
            }
          }
        }
        let mut predicted_dc = 0
        if transform == 0 {
          predicted_dc = last_dc[current_frame_type]
        } else {
          let pt = transform * 4
          predicted_dc = theora_predictor_transform[pt] * vul +
            theora_predictor_transform[pt + 1] * vu +
            theora_predictor_transform[pt + 2] * vur +
            theora_predictor_transform[pt + 3] * vl
          predicted_dc = predicted_dc / 128
          if transform == 15 || transform == 13 {
            if abs_int(predicted_dc - vu) > 128 {
              predicted_dc = vu
            } else if abs_int(predicted_dc - vl) > 128 {
              predicted_dc = vl
            } else if abs_int(predicted_dc - vul) > 128 {
              predicted_dc = vul
            }
          }
        }
        self.frag_dc[i] = idct_i16(self.frag_dc[i] + predicted_dc)
        last_dc[current_frame_type] = self.frag_dc[i]
      }
    }
  }
}

///|
/// Port of `vp3_dequant`: pull tokens from the packed 64-level token lists
/// for one fragment and fill `self.block` (int16-truncated values). Returns
/// the last processed coefficient index (0 for a DC-only block).
fn TheoraDecoder::vp3_dequant(
  self : TheoraDecoder,
  plane : Int,
  inter : Int,
  frag_idx : Int,
) -> Int {
  let qpi = self.frag_qpi[frag_idx]
  let dq_base = ((qpi * 2 + inter) * 3 + plane) * 64
  let perm = self.idct_scantable
  let mut i = 0
  let mut goto_end = false
  while !goto_end && i < 64 {
    let tslot = plane * 64 + i
    let pos = self.token_pos[tslot]
    let token = if pos >= 0 && pos < self.token_write {
      self.dct_tokens[pos]
    } else {
      0
    }
    let typ = token & 3
    if typ == 0 {
      let ntok = token - 1
      if ntok < 4 {
        self.token_pos[tslot] = pos + 1
      } else {
        if pos >= 0 && pos < self.dct_tokens.length() {
          self.dct_tokens[pos] = ntok & (-4)
        }
      }
      goto_end = true
    } else if typ == 1 {
      self.token_pos[tslot] = pos + 1
      let zr = (token >> 2) & 0x7f
      i += zr
      if i > 63 {
        return i
      }
      let pi = perm[i]
      self.block[pi] = idct_i16((token >> 9) * self.qmat[dq_base + pi])
      i += 1
    } else if typ == 2 {
      let pi = perm[i]
      self.block[pi] = idct_i16((token >> 2) * self.qmat[dq_base + pi])
      self.token_pos[tslot] = pos + 1
      i += 1
    } else {
      return i
    }
  }
  if !goto_end {
    i -= 1
  }
  let dc_dq = ((0 * 2 + inter) * 3 + plane) * 64
  self.block[0] = idct_i16(self.frag_dc[frag_idx] * self.qmat[dc_dq])
  i
}

///|
/// Port of `apply_loop_filter`.
fn TheoraDecoder::apply_loop_filter(
  self : TheoraDecoder,
  cur : Vp3FrameBuf,
  plane : Int,
  ystart : Int,
  yend : Int,
) -> Unit {
  let width = if plane != 0 { self.fw1 } else { self.fw0 }
  let height = if plane != 0 { self.fh1 } else { self.fh0 }
  let mut fragment = self.fragment_start[plane] + ystart * width
  let plane_arr = cur.planes[plane]
  let plane_w = cur.pw[plane]
  let plane_h = cur.ph[plane]
  let stride = if self.flipped_image { plane_w } else { -plane_w }
  let data_offset = if self.flipped_image {
    0
  } else {
    (plane_h - 1) * plane_w
  }
  let mut plane_data = data_offset + 8 * ystart * stride
  let mut y = ystart
  while y < yend {
    for x in 0..<width {
      if self.frag_mode[fragment] != mode_copy {
        if x > 0 {
          vp3_h_loop_filter(
            plane_arr,
            plane_data + 8 * x,
            stride,
            self.bounding_values,
          )
        }
        if y > 0 {
          vp3_v_loop_filter(
            plane_arr,
            plane_data + 8 * x,
            stride,
            self.bounding_values,
          )
        }
        if x < width - 1 &&
          self.frag_mode[fragment + 1] == mode_copy {
          vp3_h_loop_filter(
            plane_arr,
            plane_data + 8 * x + 8,
            stride,
            self.bounding_values,
          )
        }
        if y < height - 1 &&
          self.frag_mode[fragment + width] == mode_copy {
          vp3_v_loop_filter(
            plane_arr,
            plane_data + 8 * x + 8 * stride,
            stride,
            self.bounding_values,
          )
        }
      }
      fragment += 1
    }
    plane_data += 8 * stride
    y += 1
  }
}

///|
/// Port of `render_slice`.
fn TheoraDecoder::render_slice(
  self : TheoraDecoder,
  cur : Vp3FrameBuf,
  last : Vp3FrameBuf,
  golden : Vp3FrameBuf,
  slice : Int,
) -> Unit {
  if slice >= self.c_superblock_height {
    return
  }
  for plane in 0..<3 {
    let out_plane = cur.planes[plane]
    let plane_w = cur.pw[plane]
    let plane_h = cur.ph[plane]
    let stride = if self.flipped_image { plane_w } else { -plane_w }
    let data_offset = if self.flipped_image {
      0
    } else {
      (plane_h - 1) * plane_w
    }
    let motion_val = if plane != 0 {
      self.motion_val1
    } else {
      self.motion_val0
    }
    let slice_extra = if plane == 0 && self.chroma_y_shift != 0 {
      1
    } else {
      0
    }
    let sb_y_start = slice << slice_extra
    let slice_height = sb_y_start + 1 + slice_extra
    let slice_width = if plane != 0 {
      self.c_superblock_width
    } else {
      self.y_superblock_width
    }
    let fragment_width = if plane != 0 { self.fw1 } else { self.fw0 }
    let fragment_height = if plane != 0 { self.fh1 } else { self.fh0 }
    let fragment_start = self.fragment_start[plane]
    let mut sb_y = sb_y_start
    while sb_y < slice_height {
      for sb_x in 0..<slice_width {
        for j in 0..<16 {
          let x = 4 * sb_x + theora_hilbert_offset[2 * j]
          let y = 4 * sb_y + theora_hilbert_offset[2 * j + 1]
          if x >= fragment_width || y >= fragment_height {
            continue
          }
          let fragment = y * fragment_width + x
          let i = fragment_start + fragment
          let first_pixel = data_offset + 8 * y * stride + 8 * x
          let cmode = self.frag_mode[i]
          if cmode != mode_copy {
            let src_plane = if cmode == mode_using_golden ||
              cmode == mode_golden_mv {
              golden.planes[plane]
            } else {
              last.planes[plane]
            }
            let mut motion_offset = first_pixel
            let mut halfpel = 0
            let mut mxx = 0
            let mut myy = 0
            let mut need_edge = false
            let mut src_x = 0
            let mut src_y = 0
            if cmode > mode_intra && cmode != mode_using_golden {
              mxx = motion_val[2 * fragment]
              myy = motion_val[2 * fragment + 1]
              src_x = (mxx >> 1) + 8 * x
              src_y = (myy >> 1) + 8 * y
              halfpel = mxx & 1
              motion_offset += mxx >> 1
              halfpel = halfpel | ((myy & 1) << 1)
              motion_offset += (myy >> 1) * stride
              if src_x < 0 || src_y < 0 || src_x + 9 >= plane_w ||
                src_y + 9 >= plane_h {
                need_edge = true
              }
            }
            if cmode != mode_intra {
              if need_edge {
                let abs_stride = if stride < 0 { -stride } else { stride }
                let temp = Array::make(9 * abs_stride, b'\x00')
                let temp_base = if stride < 0 { 8 * abs_stride } else { 0 }
                emulated_edge_mc(
                  temp,
                  temp_base,
                  stride,
                  src_plane,
                  motion_offset,
                  stride,
                  9,
                  9,
                  src_x,
                  src_y,
                  plane_w,
                  plane_h,
                )
                if halfpel != 3 {
                  put_no_rnd_pixels8(
                    out_plane,
                    first_pixel,
                    temp,
                    temp_base,
                    stride,
                    halfpel,
                  )
                } else {
                  let d = (mxx ^ myy) >> 31
                  put_no_rnd_pixels_l2(
                    out_plane,
                    first_pixel,
                    temp,
                    temp_base - d,
                    temp_base + stride + 1 + d,
                    stride,
                  )
                }
              } else {
                if halfpel != 3 {
                  put_no_rnd_pixels8(
                    out_plane,
                    first_pixel,
                    src_plane,
                    motion_offset,
                    stride,
                    halfpel,
                  )
                } else {
                  let d = (mxx ^ myy) >> 31
                  put_no_rnd_pixels_l2(
                    out_plane,
                    first_pixel,
                    src_plane,
                    motion_offset - d,
                    motion_offset + stride + 1 + d,
                    stride,
                  )
                }
              }
            }
            if cmode == mode_intra {
              ignore(self.vp3_dequant(plane, 0, i))
              vp3_idct_put(out_plane, first_pixel, stride, self.block)
            } else {
              let has_ac = self.vp3_dequant(plane, 1, i)
              if has_ac != 0 {
                vp3_idct_add(out_plane, first_pixel, stride, self.block)
              } else {
                vp3_idct_dc_add(out_plane, first_pixel, stride, self.block)
              }
            }
          } else {
            put_pixels8_copy(
              out_plane,
              first_pixel,
              last.planes[plane],
              first_pixel,
              stride,
            )
          }
        }
      }
      if self.version < 2 && !self.skip_loop_filter {
        let ystart = 4 * sb_y - (if sb_y != 0 { 1 } else { 0 })
        let cap = fragment_height - 1
        let yend = if 4 * sb_y + 3 < cap { 4 * sb_y + 3 } else { cap }
        self.apply_loop_filter(cur, plane, ystart, yend)
      }
      sb_y += 1
    }
  }
}
