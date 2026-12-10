// E-AC-3 (ATSC A/52 Part 2) syntax layer for the AC-3 encoder family —
// MoonBit port of FFmpeg 9.0.3 `eac3enc.c` plus the E-AC-3 branches of
// `ac3enc.c` (`count_frame_bits*`, block packing). Frame layout, exponent
// strategies and coupling states ride on the fixed AC-3 encoder
// infrastructure. The frame exponent strategy table comes from `eac3_data.c`.
//
// Copyright (c) 2000 Fabrice Bellard
// Copyright (c) 2006–2011 Justin Ruggles <justin.ruggles@gmail.com>
// Copyright (c) 2006–2010 Prakash Punnoor <prakash@punnoor.de>
// Copyright (c) 2007 Bartlomiej Wolowiec <bartek.wolowiec@gmail.com>
// MoonBit adaptation, 2026-12-10. LGPL-2.1-or-later. Distributed WITHOUT
// ANY WARRANTY. See the GNU Lesser General Public License for details.

///|
/// `ff_eac3_frm_expstr[32][6]`: the 32 legal per-frame combinations of
/// per-block exponent strategies (`eac3_data.c`).
let eac3_frm_expstr : FixedArray[FixedArray[Int32]] = [
  FixedArray::from_array([
    ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse,
    ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse,
    ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_d25, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_d25, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_d25, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_d25, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d15, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse, ac3e_exp_d45,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d25, ac3e_exp_reuse,
  ]),
  FixedArray::from_array([
    ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45, ac3e_exp_d45,
  ]),
]

///|
/// `eac3_frame_expstr_index_tab[3][4][4][4][4][4]` flattened: for one
/// channel, the frame exponent strategy index that matches its six block
/// strategies, or -1 when the combination is illegal. First dimension is
/// `strategy[0] - 1`.
let eac3_frame_expstr_index_tab : FixedArray[Int32] = {
  let t : FixedArray[Int32] = FixedArray::make(3 * 4 * 4 * 4 * 4 * 4, -1)
  for i = 0; i < 32; i = i + 1 {
    let e = eac3_frm_expstr[i]
    let idx = (((((e[0] - 1) * 4 + e[1]) * 4 + e[2]) * 4 + e[3]) * 4 + e[4]) * 4 +
      e[5]
    t[idx] = i
  }
  t
}

///|
/// `ff_eac3_get_frame_exp_strategy`: with six blocks, try to express every
/// channel's block exponent strategies as one frame-level strategy index;
/// any unmatched channel falls back to per-block syntax.
fn Ac3FixedEncoder::eac3_get_frame_exp_strategy(self : Ac3FixedEncoder) -> Unit {
  if self.num_blocks < 6 {
    self.use_frame_exp_strategy = false
    return
  }
  self.use_frame_exp_strategy = true
  let mut ch = if self.cpl_on { 0 } else { 1 }
  while ch <= self.fbw_channels {
    let es = self.exp_strategy[ch]
    let idx = eac3_frame_expstr_index_tab[(
        ((((es[0] - 1) * 4 + es[1]) * 4 + es[2]) * 4 + es[3]) * 4 + es[4]
      ) *
      4 +
      es[5]]
    if idx < 0 {
      self.use_frame_exp_strategy = false
      return
    }
    self.frame_exp_strategy[ch] = idx
    ch += 1
  }
}

///|
/// `ff_eac3_set_cpl_states`: mark the first coupled block of a coupling run
/// (`new_cpl_coords[ch] = 2`) and the first coupled block of the frame
/// (`new_cpl_leak = 2`) so the block writer skips their flag bits.
fn Ac3FixedEncoder::eac3_set_cpl_states(self : Ac3FixedEncoder) -> Unit {
  let first_cpl_coords : FixedArray[Int32] = FixedArray::make(
    self.fbw_channels + 1,
    1,
  )
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    let block = self.blocks[blk]
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      if block.channel_in_cpl[ch] != 0 {
        if first_cpl_coords[ch] == 1 {
          block.new_cpl_coords[ch] = 2
          first_cpl_coords[ch] = 0
        }
      } else {
        first_cpl_coords[ch] = 1
      }
    }
  }
  for blk = 0; blk < self.num_blocks; blk = blk + 1 {
    let block = self.blocks[blk]
    if block.cpl_in_use {
      block.new_cpl_leak = 2
      break
    }
  }
}

///|
/// `eac3_output_frame_header`: BSI, metadata flags, the audio frame header
/// and the coupling/exponent strategy sections. Exp strategy, converter
/// strategy and SNR offsets follow `count_frame_bits_fixed`'s E-AC-3
/// branch bit for bit.
fn Ac3FixedEncoder::eac3_output_frame_header(
  self : Ac3FixedEncoder,
  pb : Ac3Pb,
) -> Unit {
  pb.put(16, 0x0b77) // sync word
  // BSI header
  pb.put(2, 0) // stream type = independent
  pb.put(3, 0) // substream id = 0
  pb.put(11, self.frame_size / 2 - 1) // frame size
  pb.put(2, self.sr_code)
  pb.put(2, self.num_blks_code)
  pb.put(3, self.channel_mode)
  pb.put(1, if self.lfe_on { 1 } else { 0 })
  pb.put(5, self.bitstream_id) // 16 = E-AC-3
  pb.put(5, -self.dialogue_level) // dialogue normalization
  pb.put(1, 0) // no compression gain
  // mixing metadata
  pb.put(1, if self.eac3_mixing_metadata { 1 } else { 0 })
  if self.eac3_mixing_metadata {
    if self.channel_mode > ac3e_chmode_stereo {
      pb.put(2, self.preferred_stereo_downmix)
    }
    if self.has_center {
      pb.put(3, self.ltrt_center_mix_level)
      pb.put(3, self.loro_center_mix_level)
    }
    if self.has_surround {
      pb.put(3, self.ltrt_surround_mix_level)
      pb.put(3, self.loro_surround_mix_level)
    }
    if self.lfe_on {
      pb.put(1, 0)
    }
    pb.put(1, 0) // no program scale
    pb.put(1, 0) // no ext program scale
    pb.put(2, 0) // no mixing parameters
    if self.channel_mode < ac3e_chmode_stereo {
      pb.put(1, 0) // no pan info
    }
    pb.put(1, 0) // no frame mix config info
  }
  // info metadata
  pb.put(1, if self.eac3_info_metadata { 1 } else { 0 })
  if self.eac3_info_metadata {
    pb.put(3, self.bitstream_mode)
    pb.put(1, self.copyright)
    pb.put(1, self.original)
    if self.channel_mode == ac3e_chmode_stereo {
      pb.put(2, self.dolby_surround_mode)
      pb.put(2, self.dolby_headphone_mode)
    }
    if self.channel_mode >= ac3e_chmode_2f2r {
      pb.put(2, self.dolby_surround_ex_mode)
    }
    pb.put(1, if self.audio_production_info { 1 } else { 0 })
    if self.audio_production_info {
      pb.put(5, self.mixing_level - 80)
      pb.put(2, self.room_type)
      pb.put(1, self.ad_converter_type)
    }
    pb.put(1, 0)
  }
  if self.num_blocks != 6 {
    pb.put(1, if self.frame_num % 6 == 0 { 1 } else { 0 }) // converter sync flag
  }
  pb.put(1, 0) // no additional bit stream info
  // frame header
  if self.num_blocks == 6 {
    pb.put(1, if self.use_frame_exp_strategy { 0 } else { 1 }) // exponent strategy syntax
    pb.put(1, 0) // aht enabled = no
  }
  pb.put(2, 0) // snr offset strategy = 1
  pb.put(1, 0) // transient pre-noise processing enabled = no
  pb.put(1, 0) // block switch syntax enabled = no
  pb.put(1, 0) // dither flag syntax enabled = no
  pb.put(1, 0) // bit allocation model syntax enabled = no
  pb.put(1, 0) // fast gain codes enabled = no
  pb.put(1, 0) // dba syntax enabled = no
  pb.put(1, 0) // skip field syntax enabled = no
  pb.put(1, 0) // spx enabled = no
  // coupling strategy use flags
  if self.channel_mode > ac3e_chmode_mono {
    pb.put(1, if self.blocks[0].cpl_in_use { 1 } else { 0 })
    for blk = 1; blk < self.num_blocks; blk = blk + 1 {
      let block = self.blocks[blk]
      pb.put(1, if block.new_cpl_strategy { 1 } else { 0 })
      if block.new_cpl_strategy {
        pb.put(1, if block.cpl_in_use { 1 } else { 0 })
      }
    }
  }
  // exponent strategy
  if self.use_frame_exp_strategy {
    let mut ch = if self.cpl_on { 0 } else { 1 }
    while ch <= self.fbw_channels {
      pb.put(5, self.frame_exp_strategy[ch])
      ch += 1
    }
  } else {
    for blk = 0; blk < self.num_blocks; blk = blk + 1 {
      let mut ch = if self.blocks[blk].cpl_in_use { 0 } else { 1 }
      while ch <= self.fbw_channels {
        pb.put(2, self.exp_strategy[ch][blk])
        ch += 1
      }
    }
  }
  if self.lfe_on {
    for blk = 0; blk < self.num_blocks; blk = blk + 1 {
      pb.put(1, self.exp_strategy[self.lfe_channel][blk])
    }
  }
  // E-AC-3 to AC-3 converter exponent strategy (not optional when 6 blocks)
  if self.num_blocks != 6 {
    pb.put(1, 0)
  } else {
    for ch = 1; ch <= self.fbw_channels; ch = ch + 1 {
      if self.use_frame_exp_strategy {
        pb.put(5, self.frame_exp_strategy[ch])
      } else {
        pb.put(5, 0)
      }
    }
  }
  // snr offsets
  pb.put(6, self.coarse_snr_offset)
  pb.put(4, self.fine_snr_offset[1])
  // block start info
  if self.num_blocks > 1 {
    pb.put(1, 0)
  }
}
