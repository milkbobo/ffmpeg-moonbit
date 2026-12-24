///|
/// Macroblock, block, prediction and reconstruction logic of the MPEG-4
/// Part 2 Visual decoder port. Ported from the MPEG-4 paths of FFmpeg 9.0.3
/// `libavcodec/mpeg4videodec.c`, `libavcodec/mpeg4video.c`,
/// `libavcodec/ituh263dec.c`, `libavcodec/h263.c`,
/// `libavcodec/mpegvideo_dec.c`, `libavcodec/mpegvideo_motion.c` and
/// `libavcodec/mpegvideo_unquantize.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2010 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-16.
/// See `mpeg4.mbt` for scope details.

///|
fn m4_i16(x : Int) -> Int32 {
  (x << 16) >> 16
}

///|
fn m4_clip_int(x : Int, lo : Int, hi : Int) -> Int {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn m4_mid_pred(a : Int, b : Int, c : Int) -> Int {
  if a > b {
    if b > c {
      b
    } else if a > c {
      c
    } else {
      a
    }
  } else if a > c {
    a
  } else if b > c {
    c
  } else {
    b
  }
}

///|
fn m4_rounded_div(a : Int, b : Int) -> Int {
  if a >= 0 {
    (a + (b >> 1)) / b
  } else {
    (a - (b >> 1)) / b
  }
}

///|
fn m4_round_chroma(x : Int) -> Int {
  m4_chroma_roundtab[x & 0xF] + (x >> 3)
}

///|
fn M4Pic::luma_block_index(
  self : M4Pic,
  mb_x : Int,
  mb_y : Int,
  block : Int,
) -> Int {
  let bx = mb_x * 2 + (block & 1) + 1
  let by = mb_y * 2 + (block >> 1) + 1
  by * self.grid_w + bx
}

///|
fn M4Pic::chroma_block_index(self : M4Pic, mb_x : Int, mb_y : Int) -> Int {
  (mb_y + 1) * self.cw + (mb_x + 1)
}

///|
fn M4Pic::set_mv_block(
  self : M4Pic,
  mb_x : Int,
  mb_y : Int,
  block : Int,
  mx : Int,
  my : Int,
) -> Unit {
  let idx = self.luma_block_index(mb_x, mb_y, block)
  self.mv_x[idx] = mx
  self.mv_y[idx] = my
}

///|
fn M4Pic::get_mv_block(
  self : M4Pic,
  mb_x : Int,
  mb_y : Int,
  block : Int,
) -> (Int, Int) {
  let idx = self.luma_block_index(mb_x, mb_y, block)
  (self.mv_x[idx], self.mv_y[idx])
}

///|
fn M4Pic::clean_intra_tables(self : M4Pic, mb_x : Int, mb_y : Int) -> Unit {
  for b in 0..<4 {
    let idx = self.luma_block_index(mb_x, mb_y, b)
    self.dc_y[idx] = 1024
    let base = idx * 16
    for j in 0..<16 {
      self.ac_y[base + j] = 0
    }
  }
  let cidx = self.chroma_block_index(mb_x, mb_y)
  self.dc_u[cidx] = 1024
  self.dc_v[cidx] = 1024
  let cbase = cidx * 16
  for j in 0..<16 {
    self.ac_u[cbase + j] = 0
    self.ac_v[cbase + j] = 0
  }
}

///|
fn Mpeg4Decoder::pred_motion(
  self : Mpeg4Decoder,
  pic : M4Pic,
  block : Int32,
) -> (Int32, Int32) {
  let gw = pic.grid_w
  let x0 = self.mb_x * 2 + (block & 1)
  let y0 = self.mb_y * 2 + (block >> 1)
  let off = if block == 0 {
    2
  } else if block == 1 || block == 2 {
    1
  } else {
    -1
  }
  let mut px = 0
  let mut py = 0
  let a_idx = (y0 + 1) * gw + x0
  let b_idx = y0 * gw + (x0 + 1)
  let c_idx = y0 * gw + (x0 + off + 1)
  let ax = pic.mv_x[a_idx]
  let ay = pic.mv_y[a_idx]
  let cx = pic.mv_x[c_idx]
  let cy = pic.mv_y[c_idx]
  if self.first_slice_line && block < 3 {
    if block == 2 {
      let at_slice_start = self.mb_x == self.slice_mb_x
      px = m4_mid_pred(if at_slice_start { 0 } else { ax }, pic.mv_x[b_idx], cx)
      py = m4_mid_pred(if at_slice_start { 0 } else { ay }, pic.mv_y[b_idx], cy)
    } else if block == 0 && self.mb_x == self.slice_mb_x {
      px = 0
      py = 0
    } else if self.mb_x + 1 == self.slice_mb_x {
      px = if block == 0 && self.mb_x == 0 {
        cx
      } else {
        m4_mid_pred(ax, 0, cx)
      }
      py = if block == 0 && self.mb_x == 0 {
        cy
      } else {
        m4_mid_pred(ay, 0, cy)
      }
    } else {
      px = ax
      py = ay
    }
  } else {
    px = m4_mid_pred(ax, pic.mv_x[b_idx], cx)
    py = m4_mid_pred(ay, pic.mv_y[b_idx], cy)
  }
  (px, py)
}

///|
fn Mpeg4Decoder::decode_motion(
  self : Mpeg4Decoder,
  pred : Int,
  f_code : Int,
) -> Int {
  let code = self.v_mv.decode(self.gb)
  if code < 0 {
    return 0xFFFF
  }
  if code == 0 {
    return pred
  }
  let shift = f_code - 1
  if self.gb.left() < 1 + shift {
    return 0xFFFF
  }
  let sign = self.gb.bit()
  let mut val = code
  if shift != 0 {
    val = (val - 1) << shift
    val = val | self.gb.bits(shift)
    val += 1
  }
  if sign != 0 {
    val = -val
  }
  val += pred
  m4_sign_extend(val, 5 + f_code)
}

///|
fn Mpeg4Decoder::pred_dc(
  self : Mpeg4Decoder,
  pic : M4Pic,
  n : Int32,
) -> (Int32, Int32) {
  let mut a = 1024
  let mut b = 1024
  let mut c = 1024
  if n < 4 {
    let idx = pic.luma_block_index(self.mb_x, self.mb_y, n)
    a = pic.dc_y[idx - 1]
    b = pic.dc_y[idx - 1 - pic.grid_w]
    c = pic.dc_y[idx - pic.grid_w]
  } else {
    let idx = pic.chroma_block_index(self.mb_x, self.mb_y)
    let arr = if n == 4 { pic.dc_u } else { pic.dc_v }
    a = arr[idx - 1]
    b = arr[idx - 1 - pic.cw]
    c = arr[idx - pic.cw]
  }
  if self.first_slice_line && n != 3 {
    if n != 2 {
      b = 1024
      c = 1024
    }
    if n != 1 && self.mb_x == self.slice_mb_x {
      b = 1024
      a = 1024
    }
  }
  if self.mb_x == self.slice_mb_x &&
    self.mb_y == self.slice_mb_y + 1 &&
    (n == 0 || n == 4 || n == 5) {
    b = 1024
  }
  let ab = if a - b < 0 { b - a } else { a - b }
  let bc = if b - c < 0 { c - b } else { b - c }
  if ab < bc {
    (c, 1)
  } else {
    (a, 0)
  }
}

///|
fn Mpeg4Decoder::store_dc(
  self : Mpeg4Decoder,
  pic : M4Pic,
  n : Int,
  value : Int,
) -> Unit {
  if n < 4 {
    let idx = pic.luma_block_index(self.mb_x, self.mb_y, n)
    pic.dc_y[idx] = value
  } else {
    let idx = pic.chroma_block_index(self.mb_x, self.mb_y)
    if n == 4 {
      pic.dc_u[idx] = value
    } else {
      pic.dc_v[idx] = value
    }
  }
}

///|
fn Mpeg4Decoder::get_level_dc(
  self : Mpeg4Decoder,
  pic : M4Pic,
  n : Int,
  pred : Int,
  level : Int,
) -> Int {
  let scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
  let pred_div = (pred + (scale >> 1)) / scale
  let lv = level + pred_div
  let ret = lv
  let stored0 = lv * scale
  let stored = if stored0 < 0 {
    0
  } else if stored0 > 2047 {
    2047
  } else {
    stored0
  }
  self.store_dc(pic, n, stored)
  ret
}

///|
fn Mpeg4Decoder::decode_dc_vlc(
  self : Mpeg4Decoder,
  pic : M4Pic,
  n : Int,
) -> (Int, Int)? {
  let code = if n < 4 {
    self.v_dc_lum.decode(self.gb)
  } else {
    self.v_dc_chrom.decode(self.gb)
  }
  if code < 0 {
    return None
  }
  let mut level = 0
  if code != 0 {
    if self.gb.left() < code {
      return None
    }
    level = m4_get_xbits(self.gb, code)
    if code > 8 {
      if self.gb.left() < 1 {
        return None
      }
      ignore(self.gb.bit())
    }
  }
  let (pred, dir) = self.pred_dc(pic, n)
  Some((self.get_level_dc(pic, n, pred, level), dir))
}

///|
fn Mpeg4Decoder::pred_ac(
  self : Mpeg4Decoder,
  pic : M4Pic,
  blk : Array[Int32],
  n : Int,
  dir : Int,
) -> Unit {
  let mut arr : Array[Int32] = pic.ac_y
  let mut base = 0
  let mut wrap = pic.grid_w
  if n < 4 {
    let idx = pic.luma_block_index(self.mb_x, self.mb_y, n)
    base = idx * 16
  } else {
    let idx = pic.chroma_block_index(self.mb_x, self.mb_y)
    base = idx * 16
    if n == 4 {
      arr = pic.ac_u
    } else {
      arr = pic.ac_v
    }
    wrap = pic.cw
  }
  if self.ac_pred {
    if dir == 0 {
      if self.mb_x != 0 {
        let nb = base - 16
        let nb_q = pic.qscale[self.mb_y * self.mb_width + (self.mb_x - 1)]
        let same = self.qscale == nb_q || n == 1 || n == 3
        for i in 1..<8 {
          let pred = arr[nb + i].to_int()
          let v = if same {
            pred
          } else {
            m4_rounded_div(pred * nb_q, self.qscale)
          }
          blk[i * 8] = blk[i * 8] + v
        }
      }
    } else {
      if self.mb_y != 0 {
        let nb = base - wrap * 16
        let nb_q = pic.qscale[(self.mb_y - 1) * self.mb_width + self.mb_x]
        let same = self.qscale == nb_q || n == 2 || n == 3
        for i in 1..<8 {
          let pred = arr[nb + 8 + i].to_int()
          let v = if same {
            pred
          } else {
            m4_rounded_div(pred * nb_q, self.qscale)
          }
          blk[i] = blk[i] + v
        }
      }
    }
  }
  for i in 1..<8 {
    arr[base + i] = blk[i * 8]
    arr[base + 8 + i] = blk[i]
  }
}

///|
fn Mpeg4Decoder::decode_ac_coeffs(
  self : Mpeg4Decoder,
  rl : M4Rl,
  blk : Array[Int32],
  scan : Array[Int],
  start_i : Int,
  qmul : Int,
  qadd : Int,
) -> Bool {
  let gb = self.gb
  let mut i = start_i
  while true {
    if gb.left() <= 0 {
      return false
    }
    let idx = gb.peek(rl.width)
    let tvlen = rl.len[idx]
    if tvlen == 0 {
      return false
    }
    let is_esc = rl.flag[idx] != 0
    if gb.pos + tvlen > gb.size {
      return false
    }
    gb.skip(tvlen)
    let mut level = 0
    if is_esc {
      if gb.left() < 2 {
        return false
      }
      let prefix = gb.peek(2)
      if (prefix & 2) != 0 {
        if (prefix & 1) != 0 {
          // third escape: 11 last run[6] marker level[12] marker
          if gb.left() < 23 {
            return false
          }
          gb.skip(2)
          let last = gb.bit()
          let run_field = gb.bits(6)
          ignore(gb.bit())
          let mut lev = gb.sbits(12)
          ignore(gb.bit())
          if lev > 0 {
            lev = lev * qmul + qadd
          } else {
            lev = lev * qmul - qadd
          }
          if lev < -2048 {
            lev = -2048
          } else if lev > 2047 {
            lev = 2047
          }
          i += run_field + 1
          if last != 0 {
            i += 192
          }
          level = lev
        } else {
          // second escape: 10, then a VLC symbol
          gb.skip(2)
          if gb.left() <= 0 {
            return false
          }
          let idx2 = gb.peek(rl.width)
          let len2 = rl.len[idx2]
          if len2 == 0 || rl.flag[idx2] != 0 || gb.pos + len2 > gb.size {
            return false
          }
          let run2 = rl.run[idx2]
          let raw_level = rl.level[idx2]
          gb.skip(len2)
          if gb.left() < 1 {
            return false
          }
          let last2 = run2 >> 7
          let maxr = rl.max_run[last2 * 64 + raw_level]
          i += run2 + maxr + 1
          level = raw_level * qmul + qadd
          if gb.bit() != 0 {
            level = -level
          }
        }
      } else {
        // first escape: 0, then a VLC symbol
        gb.skip(1)
        if gb.left() <= 0 {
          return false
        }
        let idx2 = gb.peek(rl.width)
        let len2 = rl.len[idx2]
        if len2 == 0 || rl.flag[idx2] != 0 || gb.pos + len2 > gb.size {
          return false
        }
        let run2 = rl.run[idx2]
        let raw_level = rl.level[idx2]
        gb.skip(len2)
        if gb.left() < 1 {
          return false
        }
        let last2 = run2 >> 7
        let run_idx2 = (run2 - 1) & 63
        let maxl = rl.max_level[last2 * 64 + run_idx2]
        i += run2
        level = (raw_level + maxl) * qmul + qadd
        if gb.bit() != 0 {
          level = -level
        }
      }
    } else {
      let run = rl.run[idx]
      let raw_level = rl.level[idx]
      if gb.left() <= 0 {
        return false
      }
      let sign = gb.bit()
      i += run
      level = raw_level * qmul + qadd
      if sign != 0 {
        level = -level
      }
    }
    if i > 62 {
      i -= 192
      if i < 0 || i >= 64 {
        return false
      }
      blk[scan[i]] = m4_i16(level)
      return true
    }
    if i < 0 || i >= 64 {
      return false
    }
    blk[scan[i]] = m4_i16(level)
  }
  true
}

///|
fn Mpeg4Decoder::decode_block(
  self : Mpeg4Decoder,
  pic : M4Pic,
  blk : Array[Int32],
  n : Int,
  coded : Bool,
  intra : Bool,
  use_intra_dc_vlc : Bool,
) -> Bool {
  let mut dc_dir = 0
  let mut dc_pred = 1024
  if intra {
    let mut start_i = 0
    if use_intra_dc_vlc {
      match self.decode_dc_vlc(pic, n) {
        Some((level, dir)) => {
          blk[0] = m4_i16(level)
          dc_dir = dir
        }
        None => return false
      }
      start_i = 0
    } else {
      let (pred, dir) = self.pred_dc(pic, n)
      dc_pred = pred
      dc_dir = dir
      start_i = -1
    }
    if coded {
      let scan = if self.ac_pred {
        if dc_dir == 0 {
          m4_v_scan
        } else {
          m4_h_scan
        }
      } else {
        m4_zigzag
      }
      if !self.decode_ac_coeffs(
        self.rl_intra,
        blk,
        scan,
        start_i,
        1,
        0,
      ) {
        return false
      }
    }
    if !use_intra_dc_vlc {
      let diff = blk[0].to_int()
      let level = self.get_level_dc(pic, n, dc_pred, diff)
      blk[0] = m4_i16(level)
    }
    self.pred_ac(pic, blk, n, dc_dir)
  } else {
    if !coded {
      return true
    }
    let qmul = if self.mpeg_quant {
      1
    } else {
      self.qscale << 1
    }
    let qadd = if self.mpeg_quant {
      0
    } else {
      (self.qscale - 1) | 1
    }
    if !self.decode_ac_coeffs(
      self.rl_inter,
      blk,
      m4_zigzag,
      -1,
      qmul,
      qadd,
    ) {
      return false
    }
  }
  true
}

///|
fn Mpeg4Decoder::clear_blocks(self : Mpeg4Decoder) -> Unit {
  for i in 0..<6 {
    self.block_coded[i] = false
    let b = self.blocks[i]
    for j in 0..<64 {
      b[j] = 0
    }
  }
}

///|
fn Mpeg4Decoder::decode_intra_mb(
  self : Mpeg4Decoder,
  pic : M4Pic,
  cbpc : Int,
  dquant : Bool,
) -> Bool {
  self.mb_intra = true
  self.ac_pred = self.gb.bit() != 0
  let cbpy = self.v_cbpy.decode(self.gb)
  if cbpy < 0 {
    return false
  }
  let mut cbp = (cbpc & 3) | (cbpy << 2)
  let use_dc = self.qscale < self.intra_dc_threshold
  if dquant {
    let dq = m4_quant_tab[self.gb.bits(2)]
    let q = self.qscale + dq
    self.set_qscale(q)
  }
  for b in 0..<6 {
    let coded = (cbp & 32) != 0
    self.block_coded[b] = coded
    if !self.decode_block(pic, self.blocks[b], b, coded, true, use_dc) {
      return false
    }
    cbp = cbp << 1
  }
  true
}

///|
fn Mpeg4Decoder::decode_inter_blocks(
  self : Mpeg4Decoder,
  pic : M4Pic,
  cbp0 : Int,
) -> Bool {
  let mut cbp = cbp0
  for b in 0..<6 {
    let coded = (cbp & 32) != 0
    self.block_coded[b] = coded
    if coded {
      if !self.decode_block(pic, self.blocks[b], b, true, false, false) {
        return false
      }
    }
    cbp = cbp << 1
  }
  true
}

///|
fn Mpeg4Decoder::set_direct_mv(
  self : Mpeg4Decoder,
  mx : Int,
  my : Int,
) -> Bool {
  let np = match self.next_pic {
    Some(p) => p
    None => return false
  }
  let time_pp = self.pp_time.to_int() & 0xFFFF
  let time_pb = self.pb_time.to_int() & 0xFFFF
  if time_pp == 0 {
    return false
  }
  let xy = self.mb_y * self.mb_width + self.mb_x
  let is8 = np.mb_8x8[xy]
  let mut blocks = 1
  if is8 {
    self.mv_is_8x8 = true
    blocks = 4
  } else {
    // FFmpeg ff_mpeg4_set_direct_mv uses MV_TYPE_8X8 for direct blocks
    // with quarter-pel motion so the chroma vector uses the 8x8 rule.
    self.mv_is_8x8 = self.quarter_sample
  }
  for i in 0..<blocks {
    let (p_mx, p_my) = np.get_mv_block(self.mb_x, self.mb_y, i)
    let fx = p_mx * time_pb / time_pp + mx
    let bx = if mx != 0 {
      fx - p_mx
    } else {
      p_mx * (time_pb - time_pp) / time_pp
    }
    let fy = p_my * time_pb / time_pp + my
    let by = if my != 0 {
      fy - p_my
    } else {
      p_my * (time_pb - time_pp) / time_pp
    }
    self.mv0x[i] = fx
    self.mv0y[i] = fy
    self.mv1x[i] = bx
    self.mv1y[i] = by
  }
  if !is8 {
    for i in 1..<4 {
      self.mv0x[i] = self.mv0x[0]
      self.mv0y[i] = self.mv0y[0]
      self.mv1x[i] = self.mv1x[0]
      self.mv1y[i] = self.mv1y[0]
    }
  }
  self.mv_dir_fwd = true
  self.mv_dir_bwd = true
  true
}

///|
fn Mpeg4Decoder::decode_mb(
  self : Mpeg4Decoder,
  pic : M4Pic,
) -> Bool {
  let mb_x = self.mb_x
  let mb_y = self.mb_y
  let xy = mb_y * self.mb_width + mb_x
  let gb = self.gb
  self.mb_intra = false
  self.ac_pred = false
  self.mv_is_8x8 = false
  self.mv_dir_fwd = false
  self.mv_dir_bwd = false
  self.mcsel = false
  for i in 0..<4 {
    self.mv0x[i] = 0
    self.mv0y[i] = 0
    self.mv1x[i] = 0
    self.mv1y[i] = 0
  }
  pic.mb_8x8[xy] = false
  pic.mb_skip[xy] = false
  self.clear_blocks()
  if self.pict_type == 2 || self.pict_type == 4 {
    while true {
      if gb.bit() != 0 {
        self.mb_intra = false
        self.mv_dir_fwd = true
        self.mv_is_8x8 = false
        if self.pict_type == 4 && self.vol_sprite_usage == 2 {
          self.mcsel = true
          let mx = self.get_amv(0)
          let my = self.get_amv(1)
          for i in 0..<4 {
            self.mv0x[i] = mx
            self.mv0y[i] = my
          }
        } else {
          pic.mb_skip[xy] = true
        }
        return true
      }
      let cbpc = self.v_inter_mcbpc.decode(gb)
      if cbpc < 0 {
        return false
      }
      if cbpc == 20 {
        continue
      }
      let dquant = (cbpc & 8) != 0
      self.mb_intra = (cbpc & 4) != 0
      if self.mb_intra {
        return self.decode_intra_mb(pic, cbpc, dquant)
      }
      if self.pict_type == 4 && self.vol_sprite_usage == 2 && (cbpc & 16) == 0 {
        self.mcsel = gb.bit() != 0
      }
      let cbpy_raw = self.v_cbpy.decode(gb)
      if cbpy_raw < 0 {
        return false
      }
      let cbpy = cbpy_raw ^ 0x0F
      let cbp = (cbpc & 3) | (cbpy << 2)
      if dquant {
        let dq = m4_quant_tab[gb.bits(2)]
        let q = self.qscale + dq
        self.set_qscale(q)
      }
      self.mv_dir_fwd = true
      if (cbpc & 16) == 0 {
        if self.mcsel {
          let mx = self.get_amv(0)
          let my = self.get_amv(1)
          for i in 0..<4 {
            self.mv0x[i] = mx
            self.mv0y[i] = my
          }
        } else {
          let (pred_x, pred_y) = self.pred_motion(pic, 0)
          let mx = self.decode_motion(pred_x, self.f_code)
          if mx >= 0xFFFF {
            return false
          }
          let my = self.decode_motion(pred_y, self.f_code)
          if my >= 0xFFFF {
            return false
          }
          for i in 0..<4 {
            self.mv0x[i] = mx
            self.mv0y[i] = my
          }
        }
        self.mv_is_8x8 = false
      } else {
        pic.mb_8x8[xy] = true
        self.mv_is_8x8 = true
        for i in 0..<4 {
          let (pred_x, pred_y) = self.pred_motion(pic, i)
          let mx = self.decode_motion(pred_x, self.f_code)
          if mx >= 0xFFFF {
            return false
          }
          let my = self.decode_motion(pred_y, self.f_code)
          if my >= 0xFFFF {
            return false
          }
          self.mv0x[i] = mx
          self.mv0y[i] = my
          pic.set_mv_block(mb_x, mb_y, i, mx, my)
        }
      }
      return self.decode_inter_blocks(pic, cbp)
    }
    return false
  } else if self.pict_type == 3 {
    if mb_x == 0 {
      for i in 0..<4 {
        self.b_last[i] = 0
      }
    }
    let mut next_skip = false
    match self.next_pic {
      Some(np) => next_skip = np.mb_skip[xy]
      None => ()
    }
    if next_skip {
      self.mv_dir_fwd = true
      self.mv_is_8x8 = false
      return true
    }
    let modb1 = gb.bit()
    if modb1 != 0 {
      if !self.set_direct_mv(0, 0) {
        return false
      }
      return true
    }
    let modb2 = gb.bit()
    let type_idx = self.v_mb_b.decode(gb)
    if type_idx < 0 {
      return false
    }
    let is_direct = type_idx == 0
    let has_fwd = type_idx == 1 || type_idx == 3
    let has_bwd = type_idx == 1 || type_idx == 2
    let mut cbp = 0
    if modb2 == 0 {
      cbp = gb.bits(6)
    }
    if !is_direct && cbp != 0 {
      if gb.bit() != 0 {
        let dq = gb.bit()
        self.set_qscale(self.qscale + dq * 4 - 2)
      }
    }
    if !is_direct {
      if has_fwd {
        self.mv_dir_fwd = true
        let mx = self.decode_motion(self.b_last[0], self.f_code)
        if mx >= 0xFFFF {
          return false
        }
        let my = self.decode_motion(self.b_last[1], self.f_code)
        if my >= 0xFFFF {
          return false
        }
        self.b_last[0] = mx
        self.b_last[1] = my
        for i in 0..<4 {
          self.mv0x[i] = mx
          self.mv0y[i] = my
        }
      }
      if has_bwd {
        self.mv_dir_bwd = true
        let mx = self.decode_motion(self.b_last[2], self.b_code)
        if mx >= 0xFFFF {
          return false
        }
        let my = self.decode_motion(self.b_last[3], self.b_code)
        if my >= 0xFFFF {
          return false
        }
        self.b_last[2] = mx
        self.b_last[3] = my
        for i in 0..<4 {
          self.mv1x[i] = mx
          self.mv1y[i] = my
        }
      }
    } else {
      let mx = self.decode_motion(0, 1)
      if mx >= 0xFFFF {
        return false
      }
      let my = self.decode_motion(0, 1)
      if my >= 0xFFFF {
        return false
      }
      if !self.set_direct_mv(mx, my) {
        return false
      }
    }
    return self.decode_inter_blocks(pic, cbp)
  } else {
    let mut cbpc = 0
    while true {
      cbpc = self.v_intra_mcbpc.decode(gb)
      if cbpc < 0 {
        return false
      }
      if cbpc != 8 {
        break
      }
    }
    let dquant = (cbpc & 4) != 0
    return self.decode_intra_mb(pic, cbpc, dquant)
  }
}

///|
fn m4_get_clamped(
  src : Array[Int32],
  stride : Int,
  w : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Int {
  let cx = m4_clip_int(x, 0, w - 1)
  let cy = m4_clip_int(y, 0, h - 1)
  src[cy * stride + cx].to_int()
}

///|
fn m4_mc_put(
  src : Array[Int32],
  src_stride : Int,
  src_w : Int,
  src_h : Int,
  dst : Array[Int32],
  dst_stride : Int,
  dx : Int,
  dy : Int,
  sx : Int,
  sy : Int,
  w : Int,
  h : Int,
  dxy : Int,
  avg : Bool,
  no_rounding : Bool,
) -> Unit {
  let rnd_half = if no_rounding { 0 } else { 1 }
  let rnd_diag = if no_rounding { 1 } else { 2 }
  for r in 0..<h {
    for c in 0..<w {
      let x0 = sx + c
      let y0 = sy + r
      let v = match dxy & 3 {
        0 => m4_get_clamped(src, src_stride, src_w, src_h, x0, y0)
        1 =>
          (
            m4_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            m4_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0) +
            rnd_half
          ) >>
          1
        2 =>
          (
            m4_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            m4_get_clamped(src, src_stride, src_w, src_h, x0, y0 + 1) +
            rnd_half
          ) >>
          1
        _ =>
          (
            m4_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            m4_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0) +
            m4_get_clamped(src, src_stride, src_w, src_h, x0, y0 + 1) +
            m4_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0 + 1) +
            rnd_diag
          ) >>
          2
      }
      let di = (dy + r) * dst_stride + dx + c
      dst[di] = if avg {
        (dst[di].to_int() + v + 1) >> 1
      } else {
        v
      }
    }
  }
}

///|
fn Mpeg4Decoder::mc_dir(
  self : Mpeg4Decoder,
  pic : M4Pic,
  dir : Int,
  avg : Bool,
  no_rounding : Bool,
) -> Unit {
  let ref_src = if dir == 0 { self.last_pic } else { self.next_pic }
  let srcpic = match ref_src {
    Some(p) => p
    None => M4Pic::new(self.width, self.height, 1, true)
  }
  if self.quarter_sample {
    self.mc_dir_qpel(pic, dir, avg, no_rounding)
    return
  }
  let yw = srcpic.y_stride
  let yh = srcpic.mb_height * 16
  let cw = srcpic.c_stride
  let ch = srcpic.mb_height * 8
  if self.mv_is_8x8 {
    let mx_arr = if dir == 0 { self.mv0x } else { self.mv1x }
    let my_arr = if dir == 0 { self.mv0y } else { self.mv1y }
    let mut sum_x = 0
    let mut sum_y = 0
    for i in 0..<4 {
      let mx = mx_arr[i]
      let my = my_arr[i]
      sum_x += mx
      sum_y += my
      let dxy = ((my & 1) << 1) | (mx & 1)
      let src_x = self.mb_x * 16 + (mx >> 1) + (i & 1) * 8
      let src_y = self.mb_y * 16 + (my >> 1) + (i >> 1) * 8
      let dx = self.mb_x * 16 + (i & 1) * 8
      let dy = self.mb_y * 16 + (i >> 1) * 8
      m4_mc_put(
        srcpic.y, srcpic.y_stride, yw, yh, pic.y, pic.y_stride, dx, dy,
        src_x, src_y, 8, 8, dxy, avg, no_rounding,
      )
    }
    let mx = m4_round_chroma(sum_x)
    let my = m4_round_chroma(sum_y)
    let dxy = ((my & 1) << 1) | (mx & 1)
    let src_x = self.mb_x * 8 + (mx >> 1)
    let src_y = self.mb_y * 8 + (my >> 1)
    let dx = self.mb_x * 8
    let dy = self.mb_y * 8
    m4_mc_put(
      srcpic.u, srcpic.c_stride, cw, ch, pic.u, pic.c_stride, dx, dy,
      src_x, src_y, 8, 8, dxy, avg, no_rounding,
    )
    m4_mc_put(
      srcpic.v, srcpic.c_stride, cw, ch, pic.v, pic.c_stride, dx, dy,
      src_x, src_y, 8, 8, dxy, avg, no_rounding,
    )
  } else {
    let mx = if dir == 0 { self.mv0x[0] } else { self.mv1x[0] }
    let my = if dir == 0 { self.mv0y[0] } else { self.mv1y[0] }
    let dxy = ((my & 1) << 1) | (mx & 1)
    let src_x = self.mb_x * 16 + (mx >> 1)
    let src_y = self.mb_y * 16 + (my >> 1)
    let dx = self.mb_x * 16
    let dy = self.mb_y * 16
    m4_mc_put(
      srcpic.y, srcpic.y_stride, yw, yh, pic.y, pic.y_stride, dx, dy,
      src_x, src_y, 16, 16, dxy, avg, no_rounding,
    )
    let uvdxy = dxy | (my & 2) | ((mx & 2) >> 1)
    let uvsrc_x = src_x >> 1
    let uvsrc_y = src_y >> 1
    let cdx = self.mb_x * 8
    let cdy = self.mb_y * 8
    m4_mc_put(
      srcpic.u, srcpic.c_stride, cw, ch, pic.u, pic.c_stride, cdx, cdy,
      uvsrc_x, uvsrc_y, 8, 8, uvdxy, avg, no_rounding,
    )
    m4_mc_put(
      srcpic.v, srcpic.c_stride, cw, ch, pic.v, pic.c_stride, cdx, cdy,
      uvsrc_x, uvsrc_y, 8, 8, uvdxy, avg, no_rounding,
    )
  }
}

///|
fn Mpeg4Decoder::idct_put_at(
  self : Mpeg4Decoder,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  @shared.ff_simple_idct_put_int16_8bit(self.idct_tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = self.idct_tmp[r * 8 + x]
    }
  }
}

///|
fn Mpeg4Decoder::idct_add_at(
  self : Mpeg4Decoder,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  for r in 0..<8 {
    for x in 0..<8 {
      self.idct_tmp[r * 8 + x] = plane[off + r * stride + x]
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(self.idct_tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = self.idct_tmp[r * 8 + x]
    }
  }
}

///|
fn Mpeg4Decoder::unquant_intra(
  self : Mpeg4Decoder,
  blk : Array[Int32],
  n : Int,
) -> Unit {
  let dc_scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
  blk[0] = m4_i16(blk[0].to_int() * dc_scale)
  if !self.mpeg_quant {
    let qmul = self.qscale << 1
    let qadd = (self.qscale - 1) | 1
    for i in 1..<64 {
      let level = blk[i].to_int()
      if level != 0 {
        let v = if level < 0 {
          level * qmul - qadd
        } else {
          level * qmul + qadd
        }
        blk[i] = m4_i16(v)
      }
    }
  } else {
    let q = self.qscale << 1
    for i in 1..<64 {
      let level = blk[i].to_int()
      if level != 0 {
        let mag = if level < 0 { -level } else { level }
        let v = (mag * q * self.intra_matrix[i]) >> 4
        blk[i] = m4_i16(if level < 0 { -v } else { v })
      }
    }
  }
}

///|
fn Mpeg4Decoder::unquant_inter(
  self : Mpeg4Decoder,
  blk : Array[Int32],
  n : Int,
) -> Unit {
  ignore(n)
  if !self.mpeg_quant {
    return
  }
  let q = self.qscale << 1
  let mut sum = -1
  for i in 0..<64 {
    let level = blk[i].to_int()
    if level != 0 {
      let mag = if level < 0 { -level } else { level }
      let v = (((mag << 1) + 1) * q * self.inter_matrix[i]) >> 5
      let val = if level < 0 { -v } else { v }
      blk[i] = m4_i16(val)
      sum += val
    }
  }
  blk[63] = m4_i16(blk[63].to_int() ^ (sum & 1))
}

///|
fn Mpeg4Decoder::reconstruct_mb(
  self : Mpeg4Decoder,
  pic : M4Pic,
) -> Bool {
  let xy = self.mb_y * self.mb_width + self.mb_x
  pic.qscale[xy] = self.qscale
  let yoff = self.mb_y * 16 * pic.y_stride + self.mb_x * 16
  let coff = self.mb_y * 8 * pic.c_stride + self.mb_x * 8
  let ys = pic.y_stride
  let cs = pic.c_stride
  if !self.mb_intra {
    let mut wrote = false
    if self.mcsel {
      match self.last_pic {
        Some(refp) => self.mcsel_motion(refp, pic)
        None => ()
      }
      wrote = true
    } else if self.mv_dir_fwd {
      let nr = self.no_rounding && (self.pict_type == 2 || self.pict_type == 4)
      self.mc_dir(pic, 0, false, nr)
      wrote = true
    }
    if self.mv_dir_bwd {
      self.mc_dir(pic, 1, wrote, false)
    }
    for i in 0..<6 {
      if self.block_coded[i] {
        self.unquant_inter(self.blocks[i], i)
        if i == 0 {
          self.idct_add_at(pic.y, yoff, ys, self.blocks[i])
        } else if i == 1 {
          self.idct_add_at(pic.y, yoff + 8, ys, self.blocks[i])
        } else if i == 2 {
          self.idct_add_at(pic.y, yoff + 8 * ys, ys, self.blocks[i])
        } else if i == 3 {
          self.idct_add_at(pic.y, yoff + 8 * ys + 8, ys, self.blocks[i])
        } else if i == 4 {
          self.idct_add_at(pic.u, coff, cs, self.blocks[i])
        } else {
          self.idct_add_at(pic.v, coff, cs, self.blocks[i])
        }
      }
    }
  } else {
    for i in 0..<6 {
      self.unquant_intra(self.blocks[i], i)
    }
    self.idct_put_at(pic.y, yoff, ys, self.blocks[0])
    self.idct_put_at(pic.y, yoff + 8, ys, self.blocks[1])
    self.idct_put_at(pic.y, yoff + 8 * ys, ys, self.blocks[2])
    self.idct_put_at(pic.y, yoff + 8 * ys + 8, ys, self.blocks[3])
    self.idct_put_at(pic.u, coff, cs, self.blocks[4])
    self.idct_put_at(pic.v, coff, cs, self.blocks[5])
  }
  true
}

///|
/// Read a rectangular MPEG-4 video packet header at the next macroblock.
/// Based on mpeg4_is_resync and ff_mpeg4_decode_video_packet_header.
fn Mpeg4Decoder::read_video_packet(
  self : Mpeg4Decoder,
  mb_bits : Int32,
) -> Bool {
  let gb = self.gb
  let stuffing = 8 - (gb.pos & 7)
  let zeros = match self.pict_type {
    1 => 16
    2 => 15 + self.f_code
    _ => 15 + self.f_code.max(self.b_code).max(2)
  }
  let prefix_bits = stuffing + zeros + 1
  let prefix = (((1 << (stuffing - 1)) - 1) << (zeros + 1)) | 1
  if gb.left() < prefix_bits + mb_bits + self.quant_precision + 1 ||
    gb.peek(prefix_bits) != prefix {
    return true
  }
  let start = gb.pos
  gb.skip(prefix_bits)
  let mb = gb.bits(mb_bits)
  if mb != self.mb_y * self.mb_width + self.mb_x {
    gb.set_pos(start)
    return true
  }
  let qscale = gb.bits(self.quant_precision)
  if gb.bit() != 0 {
    while gb.left() > 0 && gb.bit() != 0 {

    }
    let timing_bits = self.time_increment_bits + 2
    let motion_bits = (if self.pict_type != 1 { 3 } else { 0 }) +
      (if self.pict_type == 3 { 3 } else { 0 })
    if gb.left() < timing_bits + 5 + motion_bits {
      return false
    }
    gb.skip(timing_bits + 5 + motion_bits)
  }
  if qscale != 0 {
    self.set_qscale(qscale)
  }
  self.slice_mb_x = self.mb_x
  self.slice_mb_y = self.mb_y
  true
}

///|
fn Mpeg4Decoder::decode_mbs(self : Mpeg4Decoder, pic : M4Pic) -> Bool {
  let mut mb_bits = 0
  let mut last_mb = self.mb_width * self.mb_height - 1
  while last_mb > 0 {
    mb_bits += 1
    last_mb = last_mb >> 1
  }
  self.slice_mb_x = 0
  self.slice_mb_y = 0
  for mb_y in 0..<self.mb_height {
    self.mb_y = mb_y
    for mb_x in 0..<self.mb_width {
      self.mb_x = mb_x
      if self.resync_markers &&
        (mb_x != 0 || mb_y != 0) &&
        !self.read_video_packet(mb_bits) {
        return false
      }
      self.first_slice_line = mb_y == self.slice_mb_y ||
        (mb_y == self.slice_mb_y + 1 && mb_x < self.slice_mb_x)
      if !self.decode_mb(pic) {
        return false
      }
      if !self.mb_intra {
        pic.clean_intra_tables(mb_x, mb_y)
      }
      if self.pict_type != 3 {
        for b in 0..<4 {
          pic.set_mv_block(mb_x, mb_y, b, self.mv0x[b], self.mv0y[b])
        }
      }
      if !self.reconstruct_mb(pic) {
        return false
      }
    }
  }
  true
}
