///|
/// Slice, macroblock and block decoding of the MPEG-1/2 decoder:
/// `mpeg_decode_slice`, `mpeg_decode_mb`, `mpeg_decode_motion`, the three
/// block decoders and `ff_mpeg1_decode_block_intra` of
/// `libavcodec/mpeg12dec.c` / `mpeg12.c`. See `mpeg12_dec.mbt` for the scope
/// and the license notice.
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>

///|
/// `mpeg_get_qscale`.
pub fn M12Ctx::get_qscale(self : M12Ctx) -> Int {
  let q = self.bits(5)
  if self.q_scale_type {
    m12_non_linear_qscale[q]
  } else {
    q << 1
  }
}

///|
/// `decode_dc`: the DC size code, then the differential in MPEG's
/// "one's complement plus one" form. An invalid code reads as zero.
pub fn M12Ctx::decode_dc(self : M12Ctx, component : Int) -> Int {
  let code = self.vlc(if component == 0 { self.v_dc_lum } else { self.v_dc_chroma })
  if code <= 0 {
    return 0
  }
  let b = self.bits(code)
  if ((b >> (code - 1)) & 1) == 1 {
    b
  } else {
    b - (1 << code) + 1
  }
}

///|
/// `mpeg_decode_motion`. An invalid code reads as 0xffff, as upstream.
pub fn M12Ctx::decode_motion(self : M12Ctx, fcode : Int, pred : Int) -> Int {
  // The symbol is the motion vector magnitude; 0 means "no motion".
  let code = self.vlc(self.v_mv)
  if code == 0 {
    return pred
  }
  if code < 0 {
    return 0xffff
  }
  let sign = self.bit()
  let shift = fcode - 1
  let mut val = code
  if shift != 0 {
    val = (val - 1) << shift
    val = val | self.bits(shift)
    val = val + 1
  }
  if sign == 1 {
    val = -val
  }
  val = val + pred
  // modulo decoding
  ;(val << (27 - shift)) >> (27 - shift)
}

///|
/// `get_dmv`.
pub fn M12Ctx::get_dmv(self : M12Ctx) -> Int {
  if self.bit() == 1 {
    1 - (self.bit() << 1)
  } else {
    0
  }
}

///|
/// `ff_mpeg1_decode_block_intra`. Returns false when the coefficients run
/// past the block.
pub fn M12Ctx::block_intra_mpeg1(self : M12Ctx, blk : Array[Int32], n : Int) -> Bool {
  let component = if n <= 3 { 0 } else { n - 3 }
  let diff = self.decode_dc(component)
  let dc = self.last_dc[component] + diff
  self.last_dc[component] = dc
  blk[0] = m12_i16(dc * self.intra_matrix[0])
  let q = self.qscale
  let m = self.intra_matrix
  let scan = self.scan
  let mut i = 0
  // The block ends with the two-bit code '10' (table B-14 end of block).
  if self.peek(2) == 0b10 {
    self.skip(2)
    return true
  }
  while true {
    let sym = self.vlc(self.v_rl1)
    if sym < 0 {
      return false
    }
    let mut level = 0
    let mut j = 0
    if sym == 111 {
      // escape
      let run = self.bits(6) + 1
      level = self.sbits(8)
      if level == -128 {
        level = self.bits(8) - 256
      } else if level == 0 {
        level = self.bits(8)
      }
      i += run
      if i > 63 {
        return false
      }
      j = scan[i]
      level = self.m1_intra_escape_level(level, q, m[j])
    } else {
      i += m12_rl_run[sym] + 1
      if i > 63 {
        return false
      }
      j = scan[i]
      level = (m12_rl_level[sym] * q * m[j]) >> 4
      level = (level - 1) | 1
      if self.bit() == 1 {
        level = -level
      }
    }
    blk[j] = m12_i16(level)
    blk[j] = m12_i16(level)
    if self.peek(2) == 0b10 {
      self.skip(2) // end of block
      break
    }
  }
  true
}

///|
/// Quantize an escaped MPEG-1 intra level.
pub fn M12Ctx::m1_intra_escape_level(
  self : M12Ctx,
  level : Int,
  q : Int,
  m : Int,
) -> Int {
  ignore(self)
  // Upstream negates first, so the product never rounds towards minus
  // infinity.
  let mag = if level < 0 { -level } else { level }
  let v = (mag * q * m) >> 4
  if level < 0 { -((v - 1) | 1) } else { (v - 1) | 1 }
}

///|
/// `mpeg2_decode_block_intra`. Returns false when the coefficients run
/// past the block.
pub fn M12Ctx::block_intra_mpeg2(self : M12Ctx, blk : Array[Int32], n : Int) -> Bool {
  let component = if n < 4 { 0 } else { (n & 1) + 1 }
  let diff = self.decode_dc(component)
  let dc = self.last_dc[component] + diff
  self.last_dc[component] = dc
  blk[0] = m12_i16(dc << (3 - self.intra_dc_precision))
  let mut mismatch = blk[0].to_int() ^ 1
  let q = self.qscale
  let m = if n < 4 { self.intra_matrix } else { self.chroma_intra_matrix }
  let scan = self.scan
  let rl = if self.intra_vlc_format { self.v_rl2 } else { self.v_rl1 }
  let mut i = 0
  while true {
    let sym = self.vlc(rl)
    if sym < 0 {
      return false
    }
    if sym == 112 {
      break
    }
    let mut level = 0
    let mut j = 0
    if sym == 111 {
      // escape
      let run = self.bits(6) + 1
      level = self.sbits(12)
      i += run
      if i > 63 {
        break
      }
      j = scan[i]
      if level < 0 {
        level = -((-level * q * m[j]) >> 4)
      } else {
        level = (level * q * m[j]) >> 4
      }
    } else {
      i += m12_rl_run[sym] + 1
      if i > 63 {
        break
      }
      j = scan[i]
      level = (m12_rl_level[sym] * q * m[j]) >> 4
      if self.bit() == 1 {
        level = -level
      }
    }
    mismatch = mismatch ^ level
    blk[j] = m12_i16(level)
  }
  blk[63] = m12_i16(blk[63].to_int() ^ (mismatch & 1))
  i <= 63
}

///|
/// Shared body of the two non-intra block decoders (`mpeg1_decode_block_inter`
/// and `mpeg2_decode_block_non_intra`). The DC coefficient is present when
/// the first bit is 1; otherwise the AC coefficients follow at once. The
/// block ends with the two-bit code '10'. Returns false when the
/// coefficients run past the block.
///|
/// Slice, macroblock and block decoding of the MPEG-1/2 decoder:
/// `mpeg_decode_slice`, `mpeg_decode_mb`, `mpeg_decode_motion`, the three
/// block decoders and `ff_mpeg1_decode_block_intra` of
/// `libavcodec/mpeg12dec.c` / `mpeg12.c`. See `mpeg12_dec.mbt` for the scope
/// and the license notice.

///|
/// Shared body of the two non-intra block decoders (`mpeg1_decode_block_inter`
/// and `mpeg2_decode_block_non_intra`). The DC coefficient is present when
/// the first bit is 1; otherwise the AC coefficients follow at once. The
/// block ends with the two-bit code '10'. Returns false when the
/// coefficients run past the block.
pub fn M12Ctx::block_inter_core(
  self : M12Ctx,
  blk : Array[Int32],
  m : Array[Int],
  mpeg1 : Bool,
) -> Int {
  let q = self.qscale
  let scan = self.scan
  let mut i = -1
  let mut mismatch = 1
  let mut over = false
  if self.peek(1) == 1 {
    // first coefficient
    self.skip(1)
    let mut level = (3 * q * m[0]) >> 5
    if mpeg1 {
      level = (level - 1) | 1
    }
    if self.bit() == 1 {
      level = -level
    }
    blk[0] = m12_i16(level)
    mismatch = mismatch ^ level
    i += 1
    if self.peek(2) == 0b10 {
      self.skip(2) // end of block
      over = true
    }
  }
  while !over {
    let sym = self.vlc(self.v_rl1)
    if sym < 0 || sym == 112 {
      return -100
    }
    let mut level = 0
    let mut j = 0
    if sym == 111 {
      // escape
      let run = self.bits(6) + 1
      level = if mpeg1 {
        let v = self.sbits(8)
        if v == -128 {
          self.bits(8) - 256
        } else if v == 0 {
          self.bits(8)
        } else {
          v
        }
      } else {
        self.sbits(12)
      }
      i += run
      if i > 63 {
        break
      }
      j = scan[i]
      let v = if mpeg1 {
        if level < 0 { (-level * 2 + 1) * q * m[j] } else { (level * 2 + 1) * q * m[j] }
      } else {
        if level < 0 { (-level * 2 + 1) * q * m[j] } else { (level * 2 + 1) * q * m[j] }
      }
      let v = v >> 5
      if mpeg1 {
        level = if level < 0 { -((v - 1) | 1) } else { (v - 1) | 1 }
      } else if level < 0 {
        level = -v
      } else {
        level = v
      }
    } else {
      i += m12_rl_run[sym] + 1
      if i > 63 {
        break
      }
      j = scan[i]
      level = ((m12_rl_level[sym] * 2 + 1) * q * m[j]) >> 5
      if mpeg1 {
        level = (level - 1) | 1
      }
      if self.bit() == 1 {
        level = -level
      }
    }
    mismatch = mismatch ^ level
    blk[j] = m12_i16(level)
    if self.peek(2) == 0b10 {
      self.skip(2) // end of block
      break
    }
  }
  // MPEG-1 has no mismatch control.
  if !mpeg1 {
    blk[63] = m12_i16(blk[63].to_int() ^ (mismatch & 1))
  }
  if i > 63 { -100 } else { i }
}

///|
/// `mpeg1_decode_block_inter`. Returns false when the coefficients run past
/// the block.
pub fn M12Ctx::block_inter_mpeg1(self : M12Ctx, blk : Array[Int32], n : Int) -> Bool {
  let last = self.block_inter_core(blk, self.inter_matrix, true)
  self.block_last_index[n] = last
  last != -100
}

///|
/// `mpeg2_decode_block_non_intra`. Returns false when the coefficients run
/// past the block.
pub fn M12Ctx::block_inter_mpeg2(self : M12Ctx, blk : Array[Int32], n : Int) -> Bool {
  let m = if n < 4 { self.inter_matrix } else { self.chroma_inter_matrix }
  let last = self.block_inter_core(blk, m, false)
  self.block_last_index[n] = last
  last != -100
}
///|
/// The coded block pattern: `ff_mb_pat_vlc`, then the extra high bits of
/// 4:2:2 and 4:4:4 macroblocks. Returns 0 on an invalid pattern.
pub fn M12Ctx::read_cbp(self : M12Ctx, mb_block_count : Int) -> Int {
  let cbp = self.vlc(self.v_mbpat)
  if cbp < 0 {
    return 0
  }
  if mb_block_count > 6 {
    let extra = mb_block_count - 6
    (cbp << extra) | self.bits(extra)
  } else {
    cbp
  }
}

///|
pub fn M12Ctx::clear_blocks(self : M12Ctx) -> Unit {
  for i in 0..<12 {
    for k in 0..<64 {
      self.block[i][k] = 0
    }
  }
}

///|
/// `mpeg_decode_mb`. Returns false when the macroblock is invalid.
pub fn M12Ctx::decode_mb(self : M12Ctx) -> Bool {
  let mb_block_count = 4 + (1 << self.chroma_format)
  let frame = self.picture_structure == M12_PICT_FRAME
  let run = self.skip_run
  self.skip_run = run - 1
  let mb_xy = self.mb_x + self.mb_y * self.mb_width
  if run != 0 {
    // A skipped macroblock reads no bits.
    if self.pict_type == 2 {
      self.mb_type_buf[mb_xy] = M12_SKIP | M12_FOR | M12_T16X16
      return true
    }
    let prev = if self.mb_x > 0 {
      self.mb_type_buf[mb_xy - 1]
    } else if self.mb_y > 0 {
      self.mb_type_buf[mb_xy - 1]
    } else {
      return false
    }
    if (prev & 7) != 0 {
      // skipped macroblock after an intra one
      return false
    }
    self.mb_type_buf[mb_xy] = prev | M12_SKIP
    return true
  }
  let mut mb_type = 0
  match self.pict_type {
    1 =>
      if self.bit() == 0 {
        if self.bit() == 0 {
          return false
        }
        mb_type = M12_QUANT | M12_INTRA
      } else {
        mb_type = M12_INTRA
      }
    2 => {
      let code = self.vlc(self.v_ptype)
      if code < 0 {
        return false
      }
      mb_type = m12_ptype2mb_type[code]
    }
    _ => {
      let code = self.vlc(self.v_btype)
      if code < 0 {
        return false
      }
      mb_type = m12_btype2mb_type[code]
    }
  }
  if (mb_type & 7) != 0 {
    // intra macroblock
    self.clear_blocks()
    if frame && !self.frame_pred_frame_dct {
      self.interlaced_dct = self.bit() == 1
    }
    if (mb_type & M12_QUANT) != 0 {
      self.qscale = self.get_qscale()
    }
    if self.concealment_motion_vectors {
      // parsed, not used for pixels
      if !frame {
        ignore(self.bit()) // field select
      }
      let a = self.decode_motion(self.mpeg_f_code[0], self.last_mv[0][0][0])
      self.mv[0][0][0] = a
      self.last_mv[0][0][0] = a
      self.last_mv[0][1][0] = a
      let b = self.decode_motion(self.mpeg_f_code[1], self.last_mv[0][0][1])
      self.mv[0][0][1] = b
      self.last_mv[0][0][1] = b
      self.last_mv[0][1][1] = b
      ignore(self.bit()) // marker
    } else {
      for d in 0..<2 {
        for v in 0..<2 {
          self.last_mv[d][v][0] = 0
          self.last_mv[d][v][1] = 0
        }
      }
    }
    self.mb_intra = true
    for i in 0..<mb_block_count {
      let ok = if self.is_mpeg2 {
        self.block_intra_mpeg2(self.block[i], i)
      } else {
        self.block_intra_mpeg1(self.block[i], i)
      }
      if !ok {
        return false
      }
    }
  } else {
    if (mb_type & M12_ZERO_MV) != 0 {
      self.mv_dir = 1
      if frame {
        if !self.frame_pred_frame_dct {
          self.interlaced_dct = self.bit() == 1
        }
        self.mv_type = M12_MV_16X16
      } else {
        self.mv_type = M12_MV_FIELD
        mb_type = mb_type | M12_INTERLACED
        self.field_select[0][0] = self.picture_structure - 1
      }
      if (mb_type & M12_QUANT) != 0 {
        self.qscale = self.get_qscale()
      }
      for d in 0..<2 {
        for v in 0..<2 {
          self.last_mv[d][v][0] = 0
          self.last_mv[d][v][1] = 0
        }
      }
      self.mv[0][0][0] = 0
      self.mv[0][0][1] = 0
    } else {
      // motion vector type
      let mut motion_type = 0
      if frame && self.frame_pred_frame_dct {
        motion_type = M12_MT_FRAME
      } else {
        motion_type = self.bits(2)
        if frame && (mb_type & M12_CBP) != 0 {
          self.interlaced_dct = self.bit() == 1
        }
      }
      if (mb_type & M12_QUANT) != 0 {
        self.qscale = self.get_qscale()
      }
      self.mv_dir = (mb_type >> 12) & 3
      let fc = self.mpeg_f_code
      if motion_type == M12_MT_FRAME {
        if frame {
          mb_type = mb_type | M12_T16X16
          self.mv_type = M12_MV_16X16
          for i in 0..<2 {
            if (mb_type & (M12_FOR << i)) != 0 {
              let a = self.decode_motion(fc[i << 1], self.last_mv[i][0][0])
              self.mv[i][0][0] = a
              self.last_mv[i][0][0] = a
              self.last_mv[i][1][0] = a
              let b = self.decode_motion(fc[(i << 1) + 1], self.last_mv[i][0][1])
              self.mv[i][0][1] = b
              self.last_mv[i][0][1] = b
              self.last_mv[i][1][1] = b
              // full_pel: only for MPEG-1
              if self.full_pel[i] != 0 {
                self.mv[i][0][0] = self.mv[i][0][0] * 2
                self.mv[i][0][1] = self.mv[i][0][1] * 2
              }
            }
          }
        } else {
          mb_type = mb_type | M12_T16X8 | M12_INTERLACED
          self.mv_type = M12_MV_16X8
          for i in 0..<2 {
            if (mb_type & (M12_FOR << i)) != 0 {
              for j in 0..<2 {
                self.field_select[i][j] = self.bit()
                for k in 0..<2 {
                  let val = self.decode_motion(fc[(i << 1) + k], self.last_mv[i][j][k])
                  self.last_mv[i][j][k] = val
                  self.mv[i][j][k] = val
                }
              }
            }
          }
        }
      } else if motion_type == M12_MT_FIELD {
        self.mv_type = M12_MV_FIELD
        if frame {
          mb_type = mb_type | M12_T16X8 | M12_INTERLACED
          for i in 0..<2 {
            if (mb_type & (M12_FOR << i)) != 0 {
              for j in 0..<2 {
                self.field_select[i][j] = self.bit()
                let a = self.decode_motion(fc[i << 1], self.last_mv[i][j][0])
                self.last_mv[i][j][0] = a
                self.mv[i][j][0] = a
                let b = self.decode_motion(
                  fc[(i << 1) + 1],
                  self.last_mv[i][j][1] >> 1,
                )
                self.last_mv[i][j][1] = 2 * b
                self.mv[i][j][1] = b
              }
            }
          }
        } else {
          mb_type = mb_type | M12_T16X16 | M12_INTERLACED
          for i in 0..<2 {
            if (mb_type & (M12_FOR << i)) != 0 {
              self.field_select[i][0] = self.bit()
              for k in 0..<2 {
                let val = self.decode_motion(fc[(i << 1) + k], self.last_mv[i][0][k])
                self.last_mv[i][0][k] = val
                self.last_mv[i][1][k] = val
                self.mv[i][0][k] = val
              }
            }
          }
        }
      } else if motion_type == M12_MT_DMV {
        if self.progressive_sequence {
          return false
        }
        self.mv_type = M12_MV_DMV
        for i in 0..<2 {
          if (mb_type & (M12_FOR << i)) != 0 {
            let my_shift = if frame { 1 } else { 0 }
            let mx = self.decode_motion(fc[i << 1], self.last_mv[i][0][0])
            self.last_mv[i][0][0] = mx
            self.last_mv[i][1][0] = mx
            let dmx = self.get_dmv()
            let my = self.decode_motion(fc[(i << 1) + 1], self.last_mv[i][0][1] >> my_shift)
            let dmy = self.get_dmv()
            self.last_mv[i][0][1] = my << my_shift
            self.last_mv[i][1][1] = my << my_shift
            self.mv[i][0][0] = mx
            self.mv[i][0][1] = my
            self.mv[i][1][0] = mx // not used
            self.mv[i][1][1] = my // not used
            if frame {
              mb_type = mb_type | M12_T16X16 | M12_INTERLACED
              let m = if self.top_field_first { 1 } else { 3 }
              self.mv[i][2][0] = ((mx * m + (if mx > 0 { 1 } else { 0 })) >> 1) +
                dmx
              self.mv[i][2][1] = ((my * m + (if my > 0 { 1 } else { 0 })) >> 1) +
                dmy -
                1
              let m = 4 - m
              self.mv[i][3][0] = ((mx * m + (if mx > 0 { 1 } else { 0 })) >> 1) +
                dmx
              self.mv[i][3][1] = ((my * m + (if my > 0 { 1 } else { 0 })) >> 1) +
                dmy +
                1
            } else {
              mb_type = mb_type | M12_T16X16
              self.mv[i][2][0] = ((mx + (if mx > 0 { 1 } else { 0 })) >> 1) + dmx
              self.mv[i][2][1] = ((my + (if my > 0 { 1 } else { 0 })) >> 1) + dmy
              if self.picture_structure == 1 {
                self.mv[i][2][1] = self.mv[i][2][1] - 1
              } else {
                self.mv[i][2][1] = self.mv[i][2][1] + 1
              }
            }
          }
        }
      } else {
        return false
      }
    }
    self.mb_intra = false
    for c in 0..<3 {
      self.last_dc[c] = 128 << self.intra_dc_precision
    }
    if (mb_type & M12_CBP) != 0 {
      self.clear_blocks()
      let mut cbp = self.read_cbp(mb_block_count)
      if cbp <= 0 {
        return false
      }
      if self.is_mpeg2 {
        cbp = cbp << (12 - mb_block_count)
        for i in 0..<mb_block_count {
          if (cbp & (1 << 11)) != 0 {
            if !self.block_inter_mpeg2(self.block[i], i) {
              return false
            }
          } else {
            self.block_last_index[i] = -1
          }
          cbp += cbp
        }
      } else {
        for i in 0..<6 {
          if (cbp & 32) != 0 {
            if !self.block_inter_mpeg1(self.block[i], i) {
              return false
            }
          } else {
            self.block_last_index[i] = -1
          }
          cbp += cbp
        }
      }
    } else {
      for i in 0..<12 {
        self.block_last_index[i] = -1
      }
    }
  }
  self.mb_type_buf[mb_xy] = mb_type
  true
}

///|
/// `mpeg_decode_slice`: decode the slice that starts at `data` (after its
/// start code) at macroblock row `mb_y`. Returns the bytes consumed, or -1
/// when the slice is damaged.
pub fn M12Ctx::decode_slice(
  self : M12Ctx,
  data : Bytes,
  start : Int,
  mb_y_in : Int,
) -> Int {
  self.set_buf(data)
  self.gpos = start * 8
  if self.is_mpeg2 && self.mb_height > 2800 / 16 {
    self.skip(3) // slice vertical position extension
  }
  self.interlaced_dct = false
  self.qscale = self.get_qscale()
  if self.qscale == 0 {
    return -1
  }
  // extra_bit_slice: flag, then eight bits each
  while self.bit() == 1 {
    self.skip(8)
  }
  let mut mb_x = 0
  if mb_y_in == 0 && self.codec_tag == "SLIF" {
    self.skip(1)
  } else {
    while self.bits_left() > 0 {
      let code = self.vlc(self.v_mbincr)
      if code < 0 {
        return -1
      }
      if code >= 33 {
        if code == 33 {
          mb_x += 33
        }
        // otherwise stuffing, nothing to do
      } else {
        mb_x += code
        break
      }
    }
  }
  if mb_x >= self.mb_width {
    return -1
  }
  self.mb_x = mb_x
  self.mb_y = mb_y_in
  let field_pic = if self.picture_structure == M12_PICT_FRAME { 0 } else { 1 }
  for c in 0..<3 {
    self.last_dc[c] = 128 << self.intra_dc_precision
  }
  for d in 0..<2 {
    for v in 0..<2 {
      self.last_mv[d][v][0] = 0
      self.last_mv[d][v][1] = 0
    }
  }
  self.skip_run = 0
  let mut eos = false
  while !eos {
    if !self.decode_mb() {
      return -1
    }
    if self.bits_left() < 0 { return -1 }
    if self.lowres > 0 {
      self.reconstruct_lowres()
    } else {
      self.reconstruct()
    }
    let index = self.mb_y * self.mb_width + self.mb_x
    if index >= 0 && index < self.decoded_mb.length() {
      self.decoded_mb[index] = true
      if self.picture_structure == M12_PICT_FRAME && !self.mb_intra && self.mv_type == M12_MV_16X16 {
        self.decoded_motion[index] = Some({
          direction: self.mv_dir,
          forward_x: self.mv[0][0][0], forward_y: self.mv[0][0][1],
          backward_x: self.mv[1][0][0], backward_y: self.mv[1][0][1],
        })
      }
      if !self.mb_intra && (self.mv_type == M12_MV_FIELD || self.mv_type == M12_MV_16X8 || self.mv_type == M12_MV_DMV) {
        self.decoded_field_motion[index] = Some({
          direction: self.mv_dir,
          kind: self.mv_type,
          vectors: m12_clone_motion_vectors(self.mv),
          fields: m12_clone_field_select(self.field_select),
        })
      }
    }
    self.mb_x = self.mb_x + 1
    if self.mb_x >= self.mb_width {
      self.mb_x = 0
      self.mb_y = self.mb_y + (1 << field_pic)
      if self.mb_y >= self.mb_height {
        let left = self.bits_left()
        if left < 0 {
          return -1
        }
        let is_d10 = self.chroma_format == 2 &&
          self.pict_type == 1 &&
          self.profile == 0 &&
          self.level == 5 &&
          self.intra_dc_precision == 2 &&
          self.q_scale_type &&
          !self.alternate_scan &&
          !self.progressive_frame
        let mut is_d10 = is_d10
        if left >= 32 && !is_d10 {
          if self.peek(24) == 0x060E2B {
            is_d10 = true
          }
          if left > 32 && self.peek(32) == 0x201 {
            eos = true
          }
        }
        if !eos && left != 0 && self.peek(if left < 23 { left } else { 23 }) != 0 && !is_d10 {
          return -1
        }
        eos = true
      }
      if !eos {
        // Some streams lack the last slice when it lies outside the picture.
        let left = self.bits_left()
        if self.mb_y >= (self.height + 15) >> 4 &&
          !self.progressive_sequence &&
          left <= 25 &&
          left >= 0 &&
          self.skip_run == -1 &&
          (left == 0 || self.peek(left) == 0) {
          eos = true
        }
      }
    }
    if !eos && self.skip_run == -1 {
      // read the increment again
      self.skip_run = 0
      let mut stop = false
      while true {
        let code = self.vlc(self.v_mbincr)
        if code < 0 {
          return -1
        }
        if code >= 33 {
          if code == 33 {
            self.skip_run += 33
          } else if code == 35 {
            if self.skip_run != 0 || self.peek(15) != 0 {
              return -1
            }
            stop = true
          }
          // otherwise stuffing, nothing to do
        } else {
          self.skip_run += code
          break
        }
        if stop {
          break
        }
      }
      if stop {
        eos = true
      } else if self.skip_run != 0 {
        if self.pict_type == 1 {
          return -1
        }
        // skip macroblocks
        self.mb_intra = false
        for i in 0..<12 {
          self.block_last_index[i] = -1
        }
        for c in 0..<3 {
          self.last_dc[c] = 128 << self.intra_dc_precision
        }
        if self.picture_structure == M12_PICT_FRAME {
          self.mv_type = M12_MV_16X16
        } else {
          self.mv_type = M12_MV_FIELD
        }
        if self.pict_type == 2 {
          // zero motion vector is implied
          self.mv_dir = 1
          self.mv[0][0][0] = 0
          self.mv[0][0][1] = 0
          self.last_mv[0][0][0] = 0
          self.last_mv[0][0][1] = 0
          self.last_mv[0][1][0] = 0
          self.last_mv[0][1][1] = 0
          self.field_select[0][0] = (self.picture_structure - 1) & 1
        } else {
          // reuse the previous vectors and directions
          self.mv[0][0][0] = self.last_mv[0][0][0]
          self.mv[0][0][1] = self.last_mv[0][0][1]
          self.mv[1][0][0] = self.last_mv[1][0][0]
          self.mv[1][0][1] = self.last_mv[1][0][1]
          self.field_select[0][0] = (self.picture_structure - 1) & 1
          self.field_select[1][0] = (self.picture_structure - 1) & 1
        }
      }
    }
  }
  if self.bits_left() < 0 {
    return -1
  }
  (self.gpos - 1) / 8 - start
}
