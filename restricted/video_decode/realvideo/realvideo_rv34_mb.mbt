///|
/// Macroblock header decoding, intra type decoding and macroblock
/// reconstruction of the RealVideo RV30 / RV40 decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv34.c` (`rv34_decode_intra_mb_header`,
/// `rv34_decode_inter_mb_header`, `rv34_output_i16x16`, `rv34_output_intra`,
/// `rv34_decode_inter_macroblock`, `rv34_decode_intra_macroblock`),
/// `libavcodec/rv30.c` (`rv30_decode_intra_types`, `rv30_decode_mb_info`)
/// and `libavcodec/rv40.c` (`rv40_decode_intra_types`,
/// `rv40_decode_mb_info`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Mike Melanson, Konstantin Shishkov,
/// Copyright (c) 2007 Konstantin Shishkov.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let rv34_mb_type_to_lavc : Array[Int] = [
  1,
  2 | 0x1000000,
  8 | 4096,
  64 | 4096,
  8 | 4096,
  8 | 8192,
  1 << 17,
  256 | 8,
  16 | 4096,
  32 | 4096,
  8 | 4096 | 8192,
  8 | 4096 | 0x1000000,
]

///|
let rv34_ittrans : Array[Int] = [2, 0, 1, 4, 3, 5, 7, 8, 6]

///|
let rv34_ittrans16 : Array[Int] = [0, 2, 1, 3]

///|
let rv30_p_types : Array[Int] = [6, 2, 3, -1, 0, 1]

///|
let rv30_b_types : Array[Int] = [6, 7, 4, 5, 0, 1]

///|
/// MB position with the array border that mirrors FFmpeg's offset
/// `mb_type` pointer.
fn Rv34State::mb_pos(self : Rv34State) -> Int {
  self.mb_x + self.mb_y * self.mb_stride + self.mb_border
}

///|
fn Rv34State::cur_vlcs(self : Rv34State) -> Rv34VlcSet {
  if self.cur_vlcs_inter {
    rv34_inter_vlcs[self.cur_vlcs_idx]
  } else {
    rv34_intra_vlcs[self.cur_vlcs_idx]
  }
}

///|
fn Rv34State::luma_dc_quant_i(self : Rv34State, q : Int) -> Int {
  if self.rv30 {
    rv30_luma_dc_quant[q]
  } else {
    rv40_luma_dc_quant[q]
  }
}

///|
fn Rv34State::luma_dc_quant_p(self : Rv34State, q : Int) -> Int {
  if self.rv30 {
    rv30_luma_dc_quant[q]
  } else {
    rv40_luma_dc_quant[32 + q]
  }
}

///|
/// `choose_vlc_set`, stored as the inter flag plus table index.
fn Rv34State::choose_vlc(self : Rv34State, type_ : Int) -> Unit {
  let mut quant = self.si.quant
  let mod_ = self.si.vlc_set
  if mod_ == 2 && quant < 19 {
    quant += 10
  } else if mod_ != 0 && quant < 26 {
    quant += 5
  }
  if quant < 0 {
    quant = 0
  }
  if quant > 31 {
    quant = 31
  }
  if type_ != 0 {
    self.cur_vlcs_inter = true
    self.cur_vlcs_idx = rv34_quant_to_vlc_set[32 + quant]
  } else {
    self.cur_vlcs_inter = false
    self.cur_vlcs_idx = rv34_quant_to_vlc_set[quant]
  }
}

///|
fn Rv34State::setup_avail(self : Rv34State) -> Unit {
  for i in 0..<12 {
    self.avail_cache[i] = 0
  }
  self.avail_cache[6] = 1
  self.avail_cache[7] = 1
  self.avail_cache[10] = 1
  self.avail_cache[11] = 1
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let mb_pos = self.mb_pos()
  let dist = (self.mb_x - self.resync_mb_x) +
    (self.mb_y - self.resync_mb_y) * self.mb_width
  if self.mb_x != 0 && dist != 0 {
    let t = cur.mb_type[mb_pos - 1]
    self.avail_cache[5] = t
    self.avail_cache[9] = t
  }
  if dist >= self.mb_width {
    let t = cur.mb_type[mb_pos - self.mb_stride]
    self.avail_cache[2] = t
    self.avail_cache[3] = t
  }
  if self.mb_x + 1 < self.mb_width && dist >= self.mb_width - 1 {
    self.avail_cache[4] = cur.mb_type[mb_pos - self.mb_stride + 1]
  }
  if self.mb_x != 0 && dist > self.mb_width {
    self.avail_cache[1] = cur.mb_type[mb_pos - self.mb_stride - 1]
  }
}

///|
fn Rv34State::fill_intra_types(
  self : Rv34State,
  intra_off : Int,
  t : Int,
) -> Unit {
  let stride = self.intra_types_stride
  for r in 0..<4 {
    for c in 0..<4 {
      self.intra_types[intra_off + r * stride + c] = t
    }
  }
}

///|
/// `rv30_decode_intra_types`.
fn Rv34State::rv30_decode_intra_types(
  self : Rv34State,
  intra_off : Int,
) -> Bool {
  let stride = self.intra_types_stride
  for i in 0..<4 {
    for jj in 0..<2 {
      let code = rv_interleaved_ue(self.gb) << 1
      if code < 0 || code > 160 {
        return false
      }
      for k in 0..<2 {
        let pos = intra_off + i * stride + jj * 2 + k
        let a = self.intra_types[pos - stride] + 1
        let b = self.intra_types[pos - 1] + 1
        if a < 0 || a > 9 || b < 0 || b > 9 {
          return false
        }
        let idx = a * 90 + b * 9 + rv30_itype_code[code + k]
        let v = rv30_itype_from_context[idx]
        if v == 9 {
          return false
        }
        self.intra_types[pos] = v
      }
    }
  }
  true
}

///|
/// `rv40_decode_intra_types`.
fn Rv34State::rv40_decode_intra_types(
  self : Rv34State,
  intra_off : Int,
) -> Bool {
  let stride = self.intra_types_stride
  for i in 0..<4 {
    let row_off = intra_off + i * stride
    if i == 0 && self.first_slice_line {
      let pattern = rv40_aic_top_vlc.decode(self.gb)
      if pattern < 0 {
        return false
      }
      self.intra_types[row_off] = (pattern >> 2) & 2
      self.intra_types[row_off + 1] = (pattern >> 1) & 2
      self.intra_types[row_off + 2] = pattern & 2
      self.intra_types[row_off + 3] = (pattern << 1) & 2
      continue
    }
    let mut p = row_off
    let mut j = 0
    while j < 4 {
      let a = self.intra_types[p - stride + 1]
      let b = self.intra_types[p - stride]
      let c = self.intra_types[p - 1]
      let pattern = a + (b << 4) + (c << 8)
      let mut k = 0
      while k < 20 {
        if rv40_aic_table_index[k] == pattern {
          break
        }
        k += 1
      }
      if j < 3 && k < 20 {
        let v = rv40_aic_mode2_vlcs[k].decode(self.gb)
        if v < 0 {
          return false
        }
        self.intra_types[p] = (v >> 4) & 0xF
        self.intra_types[p + 1] = v & 0xF
        p += 2
        j += 1
      } else {
        let mut v = 0
        if b != -1 && c != -1 {
          let idx = b + c * 10
          if idx < 0 || idx >= 90 {
            return false
          }
          v = rv40_aic_mode1_vlcs[idx].decode(self.gb)
          if v < 0 {
            return false
          }
        } else if c == -1 {
          if b < 2 {
            v = self.gb.bit() ^ 1
          }
        } else if c == 0 || c == 2 {
          v = (self.gb.bit() ^ 1) << 1
        }
        self.intra_types[p] = v
        p += 1
      }
      j += 1
    }
  }
  true
}

///|
fn Rv34State::decode_intra_types(
  self : Rv34State,
  intra_off : Int,
) -> Bool {
  if self.rv30 {
    self.rv30_decode_intra_types(intra_off)
  } else {
    self.rv40_decode_intra_types(intra_off)
  }
}

///|
/// `rv34_decode_intra_mb_header`; returns CBP or -1.
fn Rv34State::decode_intra_mb_header(
  self : Rv34State,
  intra_off : Int,
) -> Int {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return -1
  }
  let mb_pos = self.mb_pos()
  self.is16 = self.gb.bit() != 0
  if self.is16 {
    cur.mb_type[mb_pos] = 2
    let t = self.gb.bits(2)
    self.fill_intra_types(intra_off, t)
    self.luma_vlc = 2
  } else {
    if !self.rv30 {
      let _ = self.gb.bit()
    }
    cur.mb_type[mb_pos] = 1
    if !self.decode_intra_types(intra_off) {
      return -1
    }
    self.luma_vlc = 1
  }
  self.chroma_vlc = 0
  self.choose_vlc(0)
  let vlcs = self.cur_vlcs()
  rv34_decode_cbp(self.gb, vlcs, if self.is16 { 1 } else { 0 })
}

///|
/// `rv30_decode_mb_info`.
fn Rv34State::rv30_decode_mb_info(self : Rv34State) -> Int {
  let code = rv_interleaved_ue(self.gb)
  if code < 0 || code > 11 {
    return -1
  }
  let c = if code > 5 { code - 6 } else { code }
  if self.pict_type != 3 {
    rv30_p_types[c]
  } else {
    rv30_b_types[c]
  }
}

///|
/// `rv40_decode_mb_info`.
fn Rv34State::rv40_decode_mb_info(self : Rv34State) -> Int {
  if self.mb_skip_run == 0 {
    let ue = rv_interleaved_ue(self.gb)
    if ue < 0 || ue >= self.mb_num {
      return -1
    }
    self.mb_skip_run = ue + 1
  }
  self.mb_skip_run -= 1
  if self.mb_skip_run != 0 {
    return 6
  }
  let mb_pos = self.mb_pos()
  let mut prev_type = 0
  if self.avail_cache[2] != 0 {
    let blocks = Array::make(12, 0)
    let mut count = 0
    if self.avail_cache[5] != 0 {
      blocks[self.mb_type_arr[mb_pos - 1]] += 1
    }
    blocks[self.mb_type_arr[mb_pos - self.mb_stride]] += 1
    if self.avail_cache[4] != 0 {
      blocks[self.mb_type_arr[mb_pos - self.mb_stride + 1]] += 1
    }
    if self.avail_cache[1] != 0 {
      blocks[self.mb_type_arr[mb_pos - self.mb_stride - 1]] += 1
    }
    for i in 0..<12 {
      if blocks[i] > count {
        count = blocks[i]
        prev_type = i
        if count > 1 {
          break
        }
      }
    }
  } else if self.avail_cache[5] != 0 {
    prev_type = self.mb_type_arr[mb_pos - 1]
  }
  if self.pict_type == 2 {
    let pt = rv40_block_num_to_ptype[prev_type]
    let q = rv40_ptype_vlcs[pt].decode(self.gb)
    if q < 255 {
      return q
    }
    let _q2 = rv40_ptype_vlcs[pt].decode(self.gb)
    0
  } else {
    let bt = rv40_block_num_to_btype[prev_type]
    let q = rv40_btype_vlcs[bt].decode(self.gb)
    if q < 255 {
      return q
    }
    let _q2 = rv40_btype_vlcs[bt].decode(self.gb)
    0
  }
}

///|
/// `rv34_decode_inter_mb_header`; returns CBP or -1.
fn Rv34State::decode_inter_mb_header(
  self : Rv34State,
  intra_off : Int,
) -> Int {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return -1
  }
  let mb_pos = self.mb_pos()
  let bt = if self.rv30 {
    self.rv30_decode_mb_info()
  } else {
    self.rv40_decode_mb_info()
  }
  if bt < 0 {
    return -1
  }
  cur.mb_type[mb_pos] = rv34_mb_type_to_lavc[bt]
  self.mb_type_arr[mb_pos] = bt
  if bt == 6 {
    if self.pict_type == 2 {
      self.mb_type_arr[mb_pos] = 2
    }
    if self.pict_type == 3 {
      self.mb_type_arr[mb_pos] = 7
    }
  }
  self.is16 = (cur.mb_type[mb_pos] & 2) != 0
  if !self.decode_mv(bt) {
    return -1
  }
  if bt == 6 {
    self.fill_intra_types(intra_off, 0)
    return 0
  }
  self.chroma_vlc = 1
  self.luma_vlc = 0
  if rv34_is_intra(cur.mb_type[mb_pos]) {
    if self.is16 {
      let t = self.gb.bits(2)
      self.fill_intra_types(intra_off, t)
      self.luma_vlc = 2
    } else {
      if !self.decode_intra_types(intra_off) {
        return -1
      }
      self.luma_vlc = 1
    }
    self.chroma_vlc = 0
    self.choose_vlc(0)
  } else {
    let stride = self.intra_types_stride
    for i in 0..<16 {
      self.intra_types[intra_off + (i & 3) + (i >> 2) * stride] = 0
    }
    self.choose_vlc(1)
    if self.mb_type_arr[mb_pos] == 11 {
      self.is16 = true
      self.chroma_vlc = 1
      self.luma_vlc = 2
      self.choose_vlc(0)
    }
  }
  let vlcs = self.cur_vlcs()
  rv34_decode_cbp(self.gb, vlcs, if self.is16 { 1 } else { 0 })
}

///|
/// `rv34_process_block`: decode one 4x4 block and add it to the plane.
fn Rv34State::process_block(
  self : Rv34State,
  plane : Array[Int],
  dst : Int,
  stride : Int,
  fc : Int,
  sc : Int,
  q_dc : Int,
  q_ac : Int,
) -> Unit {
  let vlcs = self.cur_vlcs()
  let has_ac = rv34_decode_block(
    self.block, self.gb, vlcs, fc, sc, q_dc, q_ac, q_ac,
  )
  if has_ac {
    rv34_idct_add(plane, dst, stride, self.block)
  } else {
    rv34_idct_dc_add(plane, dst, stride, self.block[0])
    self.block[0] = 0
  }
}

///|
/// `rv34_output_i16x16`.
fn Rv34State::output_i16x16(
  self : Rv34State,
  intra_off : Int,
  cbp : Int,
) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let ys = self.y_stride
  let uvs = self.uv_stride
  let q_dc = rv34_qscale_tab[self.luma_dc_quant_i(self.qscale)]
  let q_ac = rv34_qscale_tab[self.qscale]
  let mut dst = self.y_origin + self.mb_y * 16 * ys + self.mb_x * 16
  let block16 = Array::make(16, 0)
  let vlcs = self.cur_vlcs()
  let has_ac = rv34_decode_block(
    block16, self.gb, vlcs, 3, 0, q_dc, q_dc, q_ac,
  )
  if has_ac {
    rv34_inv_transform_noround(block16)
  } else {
    rv34_inv_transform_dc_noround(block16)
  }
  let itype0 = rv34_ittrans16[self.intra_types[intra_off]]
  let itype = rv34_adjust_pred16_mbr(
    itype0, self.avail_cache[2], self.avail_cache[5],
  )
  rv34_pred16x16(cur.y, dst, ys, itype)
  let mut cbp_bits = cbp
  for j in 0..<4 {
    for i in 0..<4 {
      let dc = block16[i + j * 4]
      let has = if (cbp_bits & 1) != 0 {
        rv34_decode_block(
          self.block, self.gb, vlcs, self.luma_vlc, 0, q_ac, q_ac, q_ac,
        )
      } else {
        false
      }
      if has {
        self.block[0] = dc
        rv34_idct_add(cur.y, dst + 4 * i, ys, self.block)
      } else {
        rv34_idct_dc_add(cur.y, dst + 4 * i, ys, dc)
      }
      cbp_bits = cbp_bits >> 1
    }
    dst += 4 * ys
  }
  let itype_c0 = rv34_ittrans16[self.intra_types[intra_off]]
  let itype_c = rv34_adjust_pred16_mbr(
    if itype_c0 == 3 { 0 } else { itype_c0 },
    self.avail_cache[2],
    self.avail_cache[5],
  )
  let q_dc_c = rv34_qscale_tab[rv34_chroma_quant[32 + self.qscale]]
  let q_ac_c = rv34_qscale_tab[rv34_chroma_quant[self.qscale]]
  for comp in 1..<3 {
    let plane = if comp == 1 { cur.u } else { cur.v }
    let cbase = self.uv_origin + self.mb_y * 8 * uvs + self.mb_x * 8
    rv34_pred8x8(plane, cbase, uvs, itype_c)
    for i in 0..<4 {
      if (cbp_bits & 1) != 0 {
        let pdst = cbase + (i & 1) * 4 + (i & 2) * 2 * uvs
        self.process_block(
          plane, pdst, uvs, self.chroma_vlc, 1, q_dc_c, q_ac_c,
        )
      }
      cbp_bits = cbp_bits >> 1
    }
  }
}

///|
/// `rv34_output_intra`: 4x4 intra prediction and residual reconstruction.
fn Rv34State::output_intra(
  self : Rv34State,
  intra_off : Int,
  cbp : Int,
) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let ys = self.y_stride
  let uvs = self.uv_stride
  let avail = Array::make(48, 0)
  if self.avail_cache[1] != 0 {
    avail[0] = 1
  }
  if self.avail_cache[2] != 0 {
    avail[1] = 1
    avail[2] = 1
  }
  if self.avail_cache[3] != 0 {
    avail[3] = 1
    avail[4] = 1
  }
  if self.avail_cache[4] != 0 {
    avail[5] = 1
  }
  if self.avail_cache[5] != 0 {
    avail[8] = 1
    avail[16] = 1
  }
  if self.avail_cache[9] != 0 {
    avail[24] = 1
    avail[32] = 1
  }
  let q_ac = rv34_qscale_tab[self.qscale]
  let mut dst = self.y_origin + self.mb_y * 16 * ys + self.mb_x * 16
  let mut cbp_bits = cbp
  let stride = self.intra_types_stride
  for j in 0..<4 {
    let mut idx = 9 + j * 8
    let row_off = intra_off + j * stride
    for i in 0..<4 {
      let itype = rv34_ittrans[self.intra_types[row_off + i]]
      rv34_pred_4x4_block(
        cur.y, dst, ys, itype, avail[idx - 8], avail[idx - 1], avail[idx + 7],
        avail[idx - 7],
      )
      avail[idx] = 1
      if (cbp_bits & 1) != 0 {
        self.process_block(cur.y, dst, ys, self.luma_vlc, 0, q_ac, q_ac)
      }
      cbp_bits = cbp_bits >> 1
      dst += 4
      idx += 1
    }
    dst += 4 * ys - 16
  }
  let q_dc_c = rv34_qscale_tab[rv34_chroma_quant[32 + self.qscale]]
  let q_ac_c = rv34_qscale_tab[rv34_chroma_quant[self.qscale]]
  for comp in 1..<3 {
    let plane = if comp == 1 { cur.u } else { cur.v }
    let mut dstc = self.uv_origin + self.mb_y * 8 * uvs + self.mb_x * 8
    self.avail_cache[6] = 0
    self.avail_cache[7] = 0
    self.avail_cache[10] = 0
    self.avail_cache[11] = 0
    for j in 0..<2 {
      let mut acache = 6 + j * 4
      for i in 0..<2 {
        let itype = rv34_ittrans[self.intra_types[intra_off +
          2 * j * stride +
          2 * i]]
        let up = self.avail_cache[acache - 4]
        let left = self.avail_cache[acache - 1]
        let right = self.avail_cache[acache - 3]
        let down = if i == 0 && j == 0 { 1 } else { 0 }
        rv34_pred_4x4_block(
          plane, dstc + 4 * i, uvs, itype, up, left, down, right,
        )
        self.avail_cache[acache] = 1
        if (cbp_bits & 1) != 0 {
          self.process_block(
            plane, dstc + 4 * i, uvs, self.chroma_vlc, 1, q_dc_c, q_ac_c,
          )
        }
        cbp_bits = cbp_bits >> 1
        acache += 1
      }
      dstc += 4 * uvs
    }
  }
}

///|
/// `rv34_decode_intra_macroblock`.
fn Rv34State::decode_intra_macroblock(
  self : Rv34State,
  intra_off : Int,
) -> Int {
  self.setup_avail()
  let cur = match self.cur_pic {
    Some(p) => p
    None => return -1
  }
  let mb_pos = self.mb_pos()
  self.qscale = self.si.quant
  let cbp = self.decode_intra_mb_header(intra_off)
  self.cbp_luma[mb_pos] = cbp & 0xFFFF
  self.cbp_chroma[mb_pos] = (cbp >> 16) & 0xFF
  self.deblock_coefs[mb_pos] = 0xFFFF
  cur.qscale_table[mb_pos] = self.qscale
  if cbp < 0 {
    return -1
  }
  if self.is16 {
    self.output_i16x16(intra_off, cbp)
  } else {
    self.output_intra(intra_off, cbp)
  }
  0
}

///|
/// `rv34_decode_inter_macroblock`.
fn Rv34State::decode_inter_macroblock(
  self : Rv34State,
  intra_off : Int,
) -> Int {
  self.setup_avail()
  let cur = match self.cur_pic {
    Some(p) => p
    None => return -1
  }
  let mb_pos = self.mb_pos()
  self.qscale = self.si.quant
  let cbp = self.decode_inter_mb_header(intra_off)
  self.cbp_luma[mb_pos] = cbp & 0xFFFF
  self.cbp_chroma[mb_pos] = (cbp >> 16) & 0xFF
  let deblk = self.set_deblock_coef() | self.cbp_luma[mb_pos]
  self.deblock_coefs[mb_pos] = deblk & 0xFFFF
  cur.qscale_table[mb_pos] = self.qscale
  if cbp < 0 {
    return -1
  }
  if rv34_is_intra(cur.mb_type[mb_pos]) {
    if self.is16 {
      self.output_i16x16(intra_off, cbp)
    } else {
      self.output_intra(intra_off, cbp)
    }
    return 0
  }
  let ys = self.y_stride
  let uvs = self.uv_stride
  let mut dptr = self.y_origin + self.mb_y * 16 * ys + self.mb_x * 16
  let mut cbp_bits = cbp
  if self.is16 {
    // RV34_MB_P_MIX16x16
    let block16 = Array::make(16, 0)
    let q_dc = rv34_qscale_tab[self.luma_dc_quant_p(self.qscale)]
    let q_ac = rv34_qscale_tab[self.qscale]
    let vlcs = self.cur_vlcs()
    let has = rv34_decode_block(block16, self.gb, vlcs, 3, 0, q_dc, q_dc, q_ac)
    if has {
      rv34_inv_transform_noround(block16)
    } else {
      rv34_inv_transform_dc_noround(block16)
    }
    let q_ac2 = rv34_qscale_tab[self.qscale]
    for j in 0..<4 {
      for i in 0..<4 {
        let dc = block16[i + j * 4]
        let has_ac = if (cbp_bits & 1) != 0 {
          rv34_decode_block(
            self.block, self.gb, vlcs, self.luma_vlc, 0, q_ac2, q_ac2, q_ac2,
          )
        } else {
          false
        }
        if has_ac {
          self.block[0] = dc
          rv34_idct_add(cur.y, dptr + 4 * i, ys, self.block)
        } else {
          rv34_idct_dc_add(cur.y, dptr + 4 * i, ys, dc)
        }
        cbp_bits = cbp_bits >> 1
      }
      dptr += 4 * ys
    }
    self.choose_vlc(1)
  } else {
    let q_ac = rv34_qscale_tab[self.qscale]
    let vlcs = self.cur_vlcs()
    for _j in 0..<4 {
      for i in 0..<4 {
        if (cbp_bits & 1) != 0 {
          let has_ac = rv34_decode_block(
            self.block, self.gb, vlcs, self.luma_vlc, 0, q_ac, q_ac, q_ac,
          )
          if has_ac {
            rv34_idct_add(cur.y, dptr + 4 * i, ys, self.block)
          } else {
            rv34_idct_dc_add(cur.y, dptr + 4 * i, ys, self.block[0])
            self.block[0] = 0
          }
        }
        cbp_bits = cbp_bits >> 1
      }
      dptr += 4 * ys
    }
  }
  let q_dc_c = rv34_qscale_tab[rv34_chroma_quant[32 + self.qscale]]
  let q_ac_c = rv34_qscale_tab[rv34_chroma_quant[self.qscale]]
  for comp in 1..<3 {
    let plane = if comp == 1 { cur.u } else { cur.v }
    let cbase = self.uv_origin + self.mb_y * 8 * uvs + self.mb_x * 8
    for i in 0..<4 {
      if (cbp_bits & 1) != 0 {
        let pdst = cbase + (i & 1) * 4 + (i & 2) * 2 * uvs
        self.process_block(
          plane, pdst, uvs, self.chroma_vlc, 1, q_dc_c, q_ac_c,
        )
      }
      cbp_bits = cbp_bits >> 1
    }
  }
  0
}
