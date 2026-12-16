///|
/// Macroblock, block, prediction and reconstruction logic of the RealVideo
/// RV10 / RV20 decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv10.c`, `libavcodec/ituh263dec.c`,
/// `libavcodec/h263.c`, `libavcodec/h263dec.c`,
/// `libavcodec/mpegvideo_dec.c`, `libavcodec/mpegvideo_motion.c`,
/// `libavcodec/mpegvideo_unquantize.c`, `libavcodec/mpeg4video.c` and
/// `libavcodec/h263data.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000,2001 Fabrice Bellard,
/// Copyright (c) 2001 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let rv_quant_tab : Array[Int] = [-1, -2, 1, 2]

///|
/// Per-symbol flags of `h263_mb_type_b_map`, indexed by the
/// `h263_mbtype_b_vlc` symbol: bit 0 intra, bit 1 CBP, bit 2 quant,
/// bit 3 direct, bit 4 forward MV, bit 5 backward MV.
let rv_b_type_flags : Array[Int] = [
  8,
  10,
  14,
  16,
  18,
  22,
  32,
  34,
  38,
  48,
  50,
  54,
  0,
  3,
  7,
]

///|
/// Luma block index in the bordered 8x8-pair grid.
fn RvState::luma_block_index(
  self : RvState,
  mb_x : Int,
  mb_y : Int,
  block : Int,
) -> Int {
  (mb_y * 2 + (block >> 1) + 1) * self.b8w +
  (mb_x * 2 + (block & 1) + 1)
}

///|
/// Chroma block index in the bordered macroblock grid.
fn RvState::chroma_block_index(self : RvState, mb_x : Int, mb_y : Int) -> Int {
  (mb_y + 1) * self.cw + (mb_x + 1)
}

///|
/// `h263_pred_acdc`: AIC DC/AC prediction from the left/top neighbours, and
/// update of the DC and AC prediction tables.
fn RvState::pred_acdc(self : RvState, blk : Array[Int32], n : Int) -> Unit {
  let idx = if n < 4 {
    self.luma_block_index(self.mb_x, self.mb_y, n)
  } else {
    self.chroma_block_index(self.mb_x, self.mb_y)
  }
  let wrap = if n < 4 { self.b8w } else { self.cw }
  let dc_arr = if n < 4 {
    self.dc_y
  } else if n == 4 {
    self.dc_u
  } else {
    self.dc_v
  }
  let ac_arr = if n < 4 {
    self.ac_y
  } else if n == 4 {
    self.ac_u
  } else {
    self.ac_v
  }
  let scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
  let mut a = dc_arr[idx - 1]
  let mut c = dc_arr[idx - wrap]
  if self.first_slice_line && n != 3 {
    if n != 2 {
      c = 1024
    }
    if n != 1 && self.mb_x == self.resync_mb_x {
      a = 1024
    }
  }
  let mut pred_dc = 1024
  if self.ac_pred {
    if self.aic_dir != 0 {
      if a != 1024 {
        let nb = (idx - 1) * 16
        for i in 1..<8 {
          let pos = i * 8
          blk[pos] = rv_i16(blk[pos].to_int() + ac_arr[nb + i].to_int())
        }
        pred_dc = a
      }
    } else {
      if c != 1024 {
        let nb = (idx - wrap) * 16 + 8
        for i in 1..<8 {
          blk[i] = rv_i16(blk[i].to_int() + ac_arr[nb + i].to_int())
        }
        pred_dc = c
      }
    }
  } else if a != 1024 && c != 1024 {
    pred_dc = (a + c) >> 1
  } else if a != 1024 {
    pred_dc = a
  } else {
    pred_dc = c
  }
  let v = rv_i16(blk[0].to_int() * scale + pred_dc)
  blk[0] = if v < 0 { 0 } else { v | 1 }
  dc_arr[idx] = blk[0].to_int()
  let base = idx * 16
  for i in 1..<8 {
    ac_arr[base + i] = blk[i * 8]
    ac_arr[base + 8 + i] = blk[i]
  }
}

///|
/// `ff_rv_decode_dc`: RV10 DC differential VLC.
fn RvDecoder::rv_decode_dc(self : RvDecoder, gb : RvBits, n : Int) -> Int {
  if n < 4 {
    self.dc_lum.decode(gb)
  } else {
    let code = self.dc_chrom.decode(gb)
    if code < 0 {
      -1
    } else {
      code
    }
  }
}

///|
/// H.263 AIC intra block (`h263_decode_block` with `h263_aic`): RL from the
/// intra AIC table with optional alternate scan, followed by `pred_acdc`.
fn RvDecoder::decode_block_aic(
  self : RvDecoder,
  gb : RvBits,
  blk : Array[Int32],
  n : Int,
  coded : Bool,
) -> Bool {
  let s = self.s
  if coded {
    let scan = if s.ac_pred {
      if s.aic_dir != 0 {
        rv_alternate_v_scan
      } else {
        rv_alternate_h_scan
      }
    } else {
      rv_zigzag
    }
    let rl = self.rl_aic
    let mut i = -1
    while true {
      let idx = gb.peek(rl.width)
      let len = rl.len[idx]
      if len == 0 {
        return false
      }
      let is_esc = rl.esc[idx]
      gb.skip(len)
      let mut run = 0
      let mut level = 0
      if is_esc {
        run = gb.bits(7) + 1
        let u8 = gb.bits(8)
        let s8 = if u8 >= 128 { u8 - 256 } else { u8 }
        if s8 == -128 {
          if !s.is_rv20 {
            level = gb.sbits(12)
          } else {
            let low = gb.bits(5)
            let high = gb.sbits(6)
            level = low + high * 32
          }
        } else {
          level = s8
        }
      } else {
        run = rl.run[idx]
        level = rl.level[idx]
        if gb.bit() != 0 {
          level = -level
        }
      }
      let ni_tmp = i + run
      if ni_tmp >= 64 {
        let ni = i + ((run - 1) & 63) + 1
        if ni < 64 {
          blk[scan[ni]] = rv_i16(level)
          break
        }
        return false
      }
      i = ni_tmp
      blk[scan[i]] = rv_i16(level)
    }
  }
  s.pred_acdc(blk, n)
  true
}

///|
/// Standard (non-AIC) intra/inter block (`h263_decode_block`): fixed or
/// RV10 DC coding for intra blocks, H.263 inter RL for the AC coefficients.
fn RvDecoder::decode_block_std(
  self : RvDecoder,
  gb : RvBits,
  blk : Array[Int32],
  n : Int,
  coded : Bool,
  intra : Bool,
) -> Bool {
  let s = self.s
  let mut i = 0
  if intra {
    let mut level = 0
    if !s.is_rv20 && s.rv10_version == 3 && s.pict_type == 1 {
      let comp = if n <= 3 { 0 } else { n - 3 }
      level = s.last_dc[comp]
      if s.first_dc_coded[comp] {
        let diff = self.rv_decode_dc(gb, n)
        if diff < 0 {
          return false
        }
        level = (level + diff) & 0xFF
        s.last_dc[comp] = level
      } else {
        s.first_dc_coded[comp] = true
      }
    } else {
      level = gb.bits(8)
      if level == 255 {
        level = 128
      }
    }
    blk[0] = rv_i16(level)
    i = 1
  } else {
    i = 0
  }
  if !coded {
    return true
  }
  i -= 1
  let rl = self.rl_inter
  while true {
    let idx = gb.peek(rl.width)
    let len = rl.len[idx]
    if len == 0 {
      return false
    }
    let is_esc = rl.esc[idx]
    gb.skip(len)
    let mut run = 0
    let mut level = 0
    if is_esc {
      run = gb.bits(7) + 1
      let u8 = gb.bits(8)
      let s8 = if u8 >= 128 { u8 - 256 } else { u8 }
      if s8 == -128 {
        if !s.is_rv20 {
          level = gb.sbits(12)
        } else {
          let low = gb.bits(5)
          let high = gb.sbits(6)
          level = low + high * 32
        }
      } else {
        level = s8
      }
    } else {
      run = rl.run[idx]
      level = rl.level[idx]
      if gb.bit() != 0 {
        level = -level
      }
    }
    let ni_tmp = i + run
    if ni_tmp >= 64 {
      let ni = i + ((run - 1) & 63) + 1
      if ni < 64 {
        blk[rv_zigzag[ni]] = rv_i16(level)
        break
      }
      return false
    }
    i = ni_tmp
    blk[rv_zigzag[i]] = rv_i16(level)
  }
  true
}

///|
/// Shared intra macroblock header: AIC ac_pred/aic_dir bits, CBPY and
/// optional dquant. Returns the CBP or -1 on error.
fn RvDecoder::decode_intra_header(
  self : RvDecoder,
  gb : RvBits,
  cbpc : Int,
  dquant : Bool,
) -> Int {
  let s = self.s
  if s.h263_aic {
    s.ac_pred = gb.bit() != 0
    if s.ac_pred {
      s.aic_dir = gb.bit()
    } else {
      s.aic_dir = 0
    }
  } else {
    s.ac_pred = false
    s.aic_dir = 0
  }
  let cbpy = gb.vlc(self.v_cbpy)
  if cbpy < 0 {
    return -1
  }
  let cbp = (cbpc & 3) | (cbpy << 2)
  if dquant {
    self.decode_dquant(gb)
  }
  cbp
}

///|
/// `h263_decode_dquant`: RV20 modified quantization or the H.263 2-bit
/// quantizer delta.
fn RvDecoder::decode_dquant(self : RvDecoder, gb : RvBits) -> Unit {
  let s = self.s
  let mut q = s.qscale
  if s.modified_quant {
    if gb.bit() != 0 {
      let row = gb.bit()
      q = rv_modified_quant_tab[row * 32 + s.qscale]
    } else {
      q = gb.bits(5)
    }
  } else {
    q = s.qscale + rv_quant_tab[gb.bits(2)]
  }
  s.set_qscale(q)
}

///|
/// `ff_h263_pred_motion`: median motion vector prediction. Only 16x16
/// partitions are decoded, but the block argument is kept faithful to the
/// C helper.
fn RvState::pred_motion(self : RvState, block : Int, dir : Int) -> (Int, Int) {
  let offs : Array[Int] = [2, 1, 1, -1]
  let idx = self.luma_block_index(self.mb_x, self.mb_y, block)
  let mvx = match self.cur {
    Some(p) => if dir == 0 { p.mv0_x } else { p.mv1_x }
    None => return (0, 0)
  }
  let mvy = match self.cur {
    Some(p) => if dir == 0 { p.mv0_y } else { p.mv1_y }
    None => return (0, 0)
  }
  let wrap = self.b8w
  let mut ax = mvx[idx - 1]
  let mut ay = mvy[idx - 1]
  let mut px = 0
  let mut py = 0
  if self.first_slice_line && block < 3 {
    if block == 0 {
      if self.mb_x == self.resync_mb_x {
        px = 0
        py = 0
      } else {
        px = ax
        py = ay
      }
    } else if block == 1 {
      px = ax
      py = ay
    } else {
      let bx = mvx[idx - wrap]
      let by = mvy[idx - wrap]
      let cx = mvx[idx + offs[block] - wrap]
      let cy = mvy[idx + offs[block] - wrap]
      if self.mb_x == self.resync_mb_x {
        ax = 0
        ay = 0
      }
      px = rv_mid_pred(ax, bx, cx)
      py = rv_mid_pred(ay, by, cy)
    }
  } else {
    let bx = mvx[idx - wrap]
    let by = mvy[idx - wrap]
    let cx = mvx[idx + offs[block] - wrap]
    let cy = mvy[idx + offs[block] - wrap]
    px = rv_mid_pred(ax, bx, cx)
    py = rv_mid_pred(ay, by, cy)
  }
  (px, py)
}

///|
/// `ff_h263_decode_motion` with `f_code == 1`.
fn RvDecoder::decode_motion(
  self : RvDecoder,
  gb : RvBits,
  pred : Int,
  f_code : Int,
) -> Int {
  let code = gb.vlc(self.v_mv)
  if code == 0 {
    return pred
  }
  if code < 0 {
    return 0xFFFF
  }
  let sign = gb.bit()
  let shift = f_code - 1
  let mut val = code
  if shift != 0 {
    val = ((val - 1) << shift) | gb.bits(shift)
    val += 1
  }
  if sign != 0 {
    val = -val
  }
  val += pred
  if !self.s.long_vectors {
    let n = 5 + f_code
    val = (val << (32 - n)) >> (32 - n)
  } else {
    if pred < -31 && val < -63 {
      val += 64
    }
    if pred > 32 && val > 63 {
      val -= 64
    }
  }
  val
}

///|
/// Store one motion vector in the four luma block cells of a macroblock.
fn RvState::store_mv_dir(
  self : RvState,
  dir : Int,
  mb_x : Int,
  mb_y : Int,
  mx : Int,
  my : Int,
) -> Unit {
  match self.cur {
    Some(p) => {
      let xs = if dir == 0 { p.mv0_x } else { p.mv1_x }
      let ys = if dir == 0 { p.mv0_y } else { p.mv1_y }
      for b in 0..<4 {
        let idx = self.luma_block_index(mb_x, mb_y, b)
        xs[idx] = mx
        ys[idx] = my
      }
    }
    None => ()
  }
}

///|
/// `ff_h263_update_motion_val` for 16x16 (and intra/skip) macroblocks.
fn RvState::update_motion_val(self : RvState) -> Unit {
  let mut mx = 0
  let mut my = 0
  if !self.mb_intra {
    mx = self.mv0x
    my = self.mv0y
  }
  self.store_mv_dir(0, self.mb_x, self.mb_y, mx, my)
}

///|
/// `set_one_direct_mv` / `ff_mpeg4_init_direct_mv` scaling.
fn RvState::scale_direct(self : RvState, p_mv : Int) -> (Int, Int) {
  let pp = self.pp_time
  let pb = self.pb_time
  if pp == 0 {
    return (0, 0)
  }
  if p_mv >= -32 && p_mv < 32 {
    let idx = p_mv + 32
    (self.direct_scale[idx], self.direct_scale[64 + idx])
  } else {
    (p_mv * pb / pp, p_mv * (pb - pp) / pp)
  }
}

///|
/// `ff_h263_decode_mb`: parse one macroblock (P skip, P inter/intra, B
/// direct/forward/backward/bidir/intra or RV10/RV20 I intra). Returns 0 on
/// success, -1 for slice errors, -2 for a slice end marker and -3 when the
/// unchecked reader ran past the slice buffer.
fn RvDecoder::decode_mb(self : RvDecoder, gb : RvBits) -> Int {
  let s = self.s
  for b in 0..<6 {
    let blk = s.blocks[b]
    for k in 0..<64 {
      blk[k] = 0
    }
    s.coded[b] = false
  }
  s.mb_intra = false
  s.ac_pred = false
  s.aic_dir = 0
  let mut cbp = 0
  let mut dquant = false
  let mut do_blocks = true
  let mut cbpc = 0
  if s.pict_type == 1 {
    s.mb_intra = true
    while true {
      cbpc = gb.vlc(self.v_intra_mcbpc)
      if cbpc < 0 {
        return -1
      }
      if cbpc != 8 {
        break
      }
    }
    dquant = (cbpc & 4) != 0
    cbp = self.decode_intra_header(gb, cbpc, dquant)
    if cbp < 0 {
      return -1
    }
  } else if s.pict_type == 2 {
    let mut skip = false
    while true {
      if gb.bit() == 1 {
        skip = true
        break
      }
      cbpc = gb.vlc(self.v_inter_mcbpc)
      if cbpc < 0 {
        return -1
      }
      if cbpc == 20 {
        continue
      }
      break
    }
    if skip {
      s.mb_intra = false
      s.mv_dir = 1
      s.mv0x = 0
      s.mv0y = 0
      do_blocks = false
    } else {
      dquant = (cbpc & 8) != 0
      if (cbpc & 4) != 0 {
        s.mb_intra = true
        cbp = self.decode_intra_header(gb, cbpc, dquant)
        if cbp < 0 {
          return -1
        }
      } else {
        s.mb_intra = false
        let cbpy = gb.vlc(self.v_cbpy)
        if cbpy < 0 {
          return -1
        }
        cbp = (cbpc & 3) | ((cbpy ^ 0xF) << 2)
        if dquant {
          self.decode_dquant(gb)
        }
        s.mv_dir = 1
        if (cbpc & 16) != 0 {
          // H.263 4MV / advanced prediction is not ported.
          return -1
        }
        let pred = s.pred_motion(0, 0)
        let mx = self.decode_motion(gb, pred.0, 1)
        if mx >= 0xFFFF {
          return -1
        }
        let my = self.decode_motion(gb, pred.1, 1)
        if my >= 0xFFFF {
          return -1
        }
        s.mv0x = mx
        s.mv0y = my
      }
    }
  } else {
    // B frame
    s.zero_mv_block(0, s.mb_x, s.mb_y)
    s.zero_mv_block(1, s.mb_x, s.mb_y)
    let mut type_idx = 12
    while type_idx == 12 {
      type_idx = gb.vlc(self.v_mbtype_b)
      if type_idx < 0 {
        return -1
      }
    }
    let flags = rv_b_type_flags[type_idx]
    let is_intra = (flags & 1) != 0
    let has_cbp = (flags & 2) != 0
    let quant = (flags & 4) != 0
    let direct = (flags & 8) != 0
    let fwd = (flags & 16) != 0
    let bwd = (flags & 32) != 0
    if is_intra {
      s.mb_intra = true
      let cbpc2 = gb.vlc(self.v_cbpc_b)
      if cbpc2 < 0 {
        return -1
      }
      cbp = self.decode_intra_header(gb, cbpc2, quant)
      if cbp < 0 {
        return -1
      }
    } else {
      if has_cbp {
        let cbpc2 = gb.vlc(self.v_cbpc_b)
        if cbpc2 < 0 {
          return -1
        }
        let cbpy = gb.vlc(self.v_cbpy)
        if cbpy < 0 {
          return -1
        }
        cbp = (cbpc2 & 3) | ((cbpy ^ 0xF) << 2)
      } else {
        cbp = 0
      }
      if quant {
        self.decode_dquant(gb)
      }
      if direct {
        s.mv_dir = 3
        let next_p = match s.next {
          Some(p) => p
          None => return -1
        }
        let mb_xy = s.mb_y * s.mb_width + s.mb_x
        if next_p.is8x8[mb_xy] {
          return -1
        }
        let idx0 = s.luma_block_index(s.mb_x, s.mb_y, 0)
        let (fx, bx) = s.scale_direct(next_p.mv0_x[idx0])
        let (fy, by) = s.scale_direct(next_p.mv0_y[idx0])
        s.mv0x = fx
        s.mv0y = fy
        s.mv1x = bx
        s.mv1y = by
      } else {
        s.mv_dir = 0
        if fwd {
          s.mv_dir = s.mv_dir | 1
          let pred = s.pred_motion(0, 0)
          let mx = self.decode_motion(gb, pred.0, 1)
          if mx >= 0xFFFF {
            return -1
          }
          let my = self.decode_motion(gb, pred.1, 1)
          if my >= 0xFFFF {
            return -1
          }
          s.mv0x = mx
          s.mv0y = my
          s.store_mv_dir(0, s.mb_x, s.mb_y, mx, my)
        }
        if bwd {
          s.mv_dir = s.mv_dir | 2
          let pred = s.pred_motion(0, 1)
          let mx = self.decode_motion(gb, pred.0, 1)
          if mx >= 0xFFFF {
            return -1
          }
          let my = self.decode_motion(gb, pred.1, 1)
          if my >= 0xFFFF {
            return -1
          }
          s.mv1x = mx
          s.mv1y = my
          s.store_mv_dir(1, s.mb_x, s.mb_y, mx, my)
        }
      }
    }
  }
  if do_blocks {
    let mut cbp_shift = cbp
    for b in 0..<6 {
      let coded = (cbp_shift & 32) != 0
      s.coded[b] = coded
      let ok = if s.mb_intra && s.h263_aic {
        self.decode_block_aic(gb, s.blocks[b], b, coded)
      } else {
        self.decode_block_std(gb, s.blocks[b], b, coded, s.mb_intra)
      }
      if !ok {
        return -1
      }
      cbp_shift = cbp_shift << 1
    }
  }
  if gb.bits_left() < 0 {
    return -3
  }
  let mut v = gb.peek(16)
  if gb.bits_left() < 16 {
    v = v >> (16 - gb.bits_left())
  }
  if v == 0 {
    return -2
  }
  0
}

///|
fn RvState::zero_mv_block(
  self : RvState,
  dir : Int,
  mb_x : Int,
  mb_y : Int,
) -> Unit {
  self.store_mv_dir(dir, mb_x, mb_y, 0, 0)
}

///|
fn rv_unquant_intra(
  blk : Array[Int32],
  qscale : Int,
  dc_scale : Int,
  aic : Bool,
) -> Unit {
  let qmul = qscale << 1
  if !aic {
    blk[0] = rv_i16(blk[0].to_int() * dc_scale)
  }
  let qadd = if aic { 0 } else { (qscale - 1) | 1 }
  for i in 1..<64 {
    let level = blk[i].to_int()
    if level != 0 {
      let v = if level < 0 {
        level * qmul - qadd
      } else {
        level * qmul + qadd
      }
      blk[i] = rv_i16(v)
    }
  }
}

///|
fn rv_unquant_inter(blk : Array[Int32], qscale : Int) -> Unit {
  let qmul = qscale << 1
  let qadd = (qscale - 1) | 1
  for i in 0..<64 {
    let level = blk[i].to_int()
    if level != 0 {
      let v = if level < 0 {
        level * qmul - qadd
      } else {
        level * qmul + qadd
      }
      blk[i] = rv_i16(v)
    }
  }
}

///|
/// `ff_mpv_reconstruct_mb`: motion compensation plus IDCT for the current
/// macroblock (intra put, inter add with coded blocks).
fn RvDecoder::reconstruct_mb(self : RvDecoder) -> Unit {
  let s = self.s
  let cur = match s.cur {
    Some(p) => p
    None => return
  }
  let mb_x = s.mb_x
  let mb_y = s.mb_y
  s.mb_qscale[mb_y * s.mb_width + mb_x] = s.qscale
  let ys = s.y_stride
  let cs = s.c_stride
  let yoff = mb_y * 16 * ys + mb_x * 16
  let coff = mb_y * 8 * cs + mb_x * 8
  if s.mb_intra {
    for b in 0..<4 {
      rv_unquant_intra(s.blocks[b], s.qscale, s.y_dc_scale, s.h263_aic)
    }
    rv_unquant_intra(s.blocks[4], s.chroma_qscale, s.c_dc_scale, s.h263_aic)
    rv_unquant_intra(s.blocks[5], s.chroma_qscale, s.c_dc_scale, s.h263_aic)
    rv_idct_put_at(cur.y, yoff, ys, s.blocks[0])
    rv_idct_put_at(cur.y, yoff + 8, ys, s.blocks[1])
    rv_idct_put_at(cur.y, yoff + 8 * ys, ys, s.blocks[2])
    rv_idct_put_at(cur.y, yoff + 8 * ys + 8, ys, s.blocks[3])
    rv_idct_put_at(cur.u, coff, cs, s.blocks[4])
    rv_idct_put_at(cur.v, coff, cs, s.blocks[5])
  } else {
    if (s.mv_dir & 1) != 0 {
      let mode = if s.pict_type == 3 {
        0
      } else if s.no_rounding {
        1
      } else {
        0
      }
      match s.last {
        Some(lp) => s.mc_into(lp, s.mv0x, s.mv0y, mode)
        None => ()
      }
    }
    if (s.mv_dir & 2) != 0 {
      let mode = if (s.mv_dir & 1) != 0 { 2 } else { 0 }
      match s.next {
        Some(np) => s.mc_into(np, s.mv1x, s.mv1y, mode)
        None => ()
      }
    }
    for b in 0..<6 {
      if s.coded[b] {
        let q = if b < 4 { s.qscale } else { s.chroma_qscale }
        rv_unquant_inter(s.blocks[b], q)
        if b == 0 {
          rv_idct_add_at(cur.y, yoff, ys, s.blocks[b])
        } else if b == 1 {
          rv_idct_add_at(cur.y, yoff + 8, ys, s.blocks[b])
        } else if b == 2 {
          rv_idct_add_at(cur.y, yoff + 8 * ys, ys, s.blocks[b])
        } else if b == 3 {
          rv_idct_add_at(cur.y, yoff + 8 * ys + 8, ys, s.blocks[b])
        } else if b == 4 {
          rv_idct_add_at(cur.u, coff, cs, s.blocks[b])
        } else {
          rv_idct_add_at(cur.v, coff, cs, s.blocks[b])
        }
      }
    }
  }
}
