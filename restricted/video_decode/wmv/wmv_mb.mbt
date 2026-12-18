///|
/// Macroblock parsing, prediction and coefficient decoding for the MSMPEG4 /
/// WMV decoder port. Follows FFmpeg 9.0.3 `libavcodec/msmpeg4dec.c`,
/// `libavcodec/msmpeg4.c`, `libavcodec/wmv2dec.c`, `libavcodec/h263.c`,
/// `libavcodec/mpegvideo.c` and `libavcodec/mpegvideo_dec.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2001 Fabrice Bellard,
/// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>,
/// Copyright (c) 2002 The FFmpeg Project.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
fn wmv_abs(x : Int) -> Int {
  if x < 0 {
    -x
  } else {
    x
  }
}

///|
fn WmvDecoder::luma_dc_index(self : WmvDecoder, block : Int) -> Int {
  let x = self.mb_x * 2 + (block & 1)
  let y = self.mb_y * 2 + (block >> 1)
  self.luma_wrap + 1 + y * self.luma_wrap + x
}

///|
fn WmvDecoder::chroma_dc_index(self : WmvDecoder) -> Int {
  self.chroma_wrap + 1 + self.mb_y * self.chroma_wrap + self.mb_x
}

///|
fn WmvDecoder::motion_index(self : WmvDecoder, block : Int) -> Int {
  let x = self.mb_x * 2 + (block & 1)
  let y = self.mb_y * 2 + (block >> 1)
  self.luma_wrap + y * self.luma_wrap + x
}

///|
fn wmv2_get_cbp_table_index(qscale : Int, cbp_index : Int) -> Int {
  let map : Array[Int] = [0, 2, 1, 1, 0, 2, 2, 1, 0]
  let mut row = 0
  if qscale > 10 {
    row += 1
  }
  if qscale > 20 {
    row += 1
  }
  map[row * 3 + cbp_index]
}

///|
fn WmvDecoder::clear_blocks(self : WmvDecoder) -> Unit {
  for i in 0..<6 {
    let b = self.blocks[i]
    for j in 0..<64 {
      b[j] = 0
    }
  }
}

///|
fn WmvDecoder::pred_motion(self : WmvDecoder, block : Int) -> (Int, Int) {
  let wrap = self.luma_wrap
  let idx = self.motion_index(block)
  let off = if block == 0 {
    2
  } else if block == 1 || block == 2 {
    1
  } else {
    -1
  }
  let a = idx - 1
  if self.first_slice_line && block < 3 {
    if block == 0 {
      if self.mb_x == 0 {
        (0, 0)
      } else {
        (self.mv_x[a], self.mv_y[a])
      }
    } else if block == 1 {
      (self.mv_x[a], self.mv_y[a])
    } else {
      let b = idx - wrap
      let c = idx + off - wrap
      let ax = if self.mb_x == 0 { 0 } else { self.mv_x[a] }
      let ay = if self.mb_x == 0 { 0 } else { self.mv_y[a] }
      (
        wmv_mid_pred(ax, self.mv_x[b], self.mv_x[c]),
        wmv_mid_pred(ay, self.mv_y[b], self.mv_y[c]),
      )
    }
  } else {
    let b = idx - wrap
    let c = idx + off - wrap
    (
      wmv_mid_pred(self.mv_x[a], self.mv_x[b], self.mv_x[c]),
      wmv_mid_pred(self.mv_y[a], self.mv_y[b], self.mv_y[c]),
    )
  }
}

///|
fn WmvDecoder::wmv2_pred_motion(self : WmvDecoder) -> (Int, Int) {
  let wrap = self.luma_wrap
  let idx = self.motion_index(0)
  let a = idx - 1
  let b = idx - wrap
  let c = idx + 2 - wrap
  let mut diff = 0
  if self.mb_x != 0 &&
    !self.first_slice_line &&
    !self.mspel &&
    self.top_left_mv_flag {
    let dx = wmv_abs(self.mv_x[a] - self.mv_x[b])
    let dy = wmv_abs(self.mv_y[a] - self.mv_y[b])
    diff = if dx > dy { dx } else { dy }
  }
  let typ = if diff >= 8 { self.gb.bit() } else { 2 }
  if typ == 0 {
    (self.mv_x[a], self.mv_y[a])
  } else if typ == 1 {
    (self.mv_x[b], self.mv_y[b])
  } else if self.first_slice_line {
    (self.mv_x[a], self.mv_y[a])
  } else {
    (
      wmv_mid_pred(self.mv_x[a], self.mv_x[b], self.mv_x[c]),
      wmv_mid_pred(self.mv_y[a], self.mv_y[b], self.mv_y[c]),
    )
  }
}

///|
/// `msmpeg4v2_decode_motion`: H.263 MV VLC with doubled range (f_code = 1).
fn WmvDecoder::decode_motion_v2(self : WmvDecoder, pred : Int) -> Int? {
  let code = self.gb.vlc(self.v_mv)
  if code < 0 {
    return None
  }
  if code == 0 {
    return Some(pred)
  }
  let sign = self.gb.bit()
  let mut val = code
  if sign != 0 {
    val = -val
  }
  val += pred
  if val <= -64 {
    val += 64
  } else if val >= 64 {
    val -= 64
  }
  Some(val)
}

///|
fn WmvDecoder::decode_motion_msmp4(
  self : WmvDecoder,
  pred_x : Int,
  pred_y : Int,
) -> (Int, Int)? {
  let sym = if self.mv_table_index == 0 {
    self.gb.vlc(self.v_mv0)
  } else {
    self.gb.vlc(self.v_mv1)
  }
  if sym < 0 {
    return None
  }
  let mut mx = 0
  let mut my = 0
  if sym != 0 {
    mx = sym >> 8
    my = sym & 0xFF
  } else {
    mx = self.gb.bits(6)
    my = self.gb.bits(6)
  }
  mx += pred_x - 32
  my += pred_y - 32
  if mx <= -64 {
    mx += 64
  } else if mx >= 64 {
    mx -= 64
  }
  if my <= -64 {
    my += 64
  } else if my >= 64 {
    my -= 64
  }
  Some((mx, my))
}

///|
fn WmvDecoder::store_dc(self : WmvDecoder, n : Int, value : Int) -> Unit {
  if n < 4 {
    let idx = self.luma_dc_index(n)
    self.dc_y[idx] = value
  } else {
    let idx = self.chroma_dc_index()
    if n == 4 {
      self.dc_u[idx] = value
    } else {
      self.dc_v[idx] = value
    }
  }
}

///|
/// `get_dc`: rounded average of one 8x8 pixel block times DC scale.
fn WmvDecoder::get_dc_pixels(
  self : WmvDecoder,
  plane : Array[Int32],
  stride : Int,
  x0 : Int,
  y0 : Int,
  scale : Int,
) -> Int {
  ignore(self)
  let mut sum = 0
  for y in 0..<8 {
    for x in 0..<8 {
      sum += plane[(y0 + y) * stride + (x0 + x)].to_int()
    }
  }
  (sum + (scale >> 1)) / scale
}

///|
fn WmvDecoder::pred_dc(self : WmvDecoder, n : Int) -> (Int, Int) {
  let scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
  let mut a = 1024
  let mut b = 1024
  let mut c = 1024
  let wrap = if n < 4 { self.luma_wrap } else { self.chroma_wrap }
  let idx = if n < 4 {
    self.luma_dc_index(n)
  } else {
    self.chroma_dc_index()
  }
  if n < 4 {
    a = self.dc_y[idx - 1]
    b = self.dc_y[idx - 1 - wrap]
    c = self.dc_y[idx - wrap]
  } else if n == 4 {
    a = self.dc_u[idx - 1]
    b = self.dc_u[idx - 1 - wrap]
    c = self.dc_u[idx - wrap]
  } else {
    a = self.dc_v[idx - 1]
    b = self.dc_v[idx - 1 - wrap]
    c = self.dc_v[idx - wrap]
  }
  if self.first_slice_line && (n & 2) == 0 && self.version < wmv_ver_wmv1 {
    b = 1024
    c = 1024
  }
  if scale == 8 {
    a = (a + 4) / 8
    b = (b + 4) / 8
    c = (c + 4) / 8
  } else {
    a = (a + (scale >> 1)) / scale
    b = (b + (scale >> 1)) / scale
    c = (c + (scale >> 1)) / scale
  }
  let mut pred = 0
  let mut dir = 0
  if self.version > wmv_ver_v3 {
    if self.inter_intra_pred {
      if n == 1 {
        pred = a
        dir = 0
      } else if n == 2 {
        pred = c
        dir = 1
      } else if n == 3 {
        if wmv_abs(a - b) < wmv_abs(b - c) {
          pred = c
          dir = 1
        } else {
          pred = a
          dir = 0
        }
      } else {
        let bs = 8
        let pl_stride = if n < 4 { self.y_stride } else { self.c_stride }
        let px = if n < 4 {
          self.mb_x * 16 + (n & 1) * 8
        } else {
          self.mb_x * 8
        }
        let py = if n < 4 {
          self.mb_y * 16 + (n >> 1) * 8
        } else {
          self.mb_y * 8
        }
        let plane = if n < 4 {
          self.cur_y
        } else if n == 4 {
          self.cur_u
        } else {
          self.cur_v
        }
        let ax = if self.mb_x == 0 {
          (1024 + (scale >> 1)) / scale
        } else {
          self.get_dc_pixels(plane, pl_stride, px - bs, py, scale * 8)
        }
        let cx = if self.mb_y == 0 {
          (1024 + (scale >> 1)) / scale
        } else {
          self.get_dc_pixels(plane, pl_stride, px, py - bs, scale * 8)
        }
        if self.h263_aic_dir == 0 {
          pred = ax
          dir = 0
        } else if self.h263_aic_dir == 1 {
          if n == 0 {
            pred = cx
            dir = 1
          } else {
            pred = ax
            dir = 0
          }
        } else if self.h263_aic_dir == 2 {
          if n == 0 {
            pred = ax
            dir = 0
          } else {
            pred = cx
            dir = 1
          }
        } else {
          pred = cx
          dir = 1
        }
      }
    } else if wmv_abs(a - b) < wmv_abs(b - c) {
      pred = c
      dir = 1
    } else {
      pred = a
      dir = 0
    }
  } else if wmv_abs(a - b) <= wmv_abs(b - c) {
    pred = c
    dir = 1
  } else {
    pred = a
    dir = 0
  }
  (pred, dir)
}

///|
fn WmvDecoder::decode_dc(self : WmvDecoder, n : Int) -> (Int, Int)? {
  let gb = self.gb
  let mut level = 0
  if self.version <= wmv_ver_v2 {
    let code = if n < 4 {
      gb.vlc(self.v_v2_dc_lum)
    } else {
      gb.vlc(self.v_v2_dc_chrom)
    }
    if code < 0 {
      return None
    }
    level = code - 256
    if self.version == wmv_ver_v1 {
      let i = if n < 4 { 0 } else { n - 3 }
      let pred = self.last_dc[i]
      level += pred
      self.last_dc[i] = level
      return Some((level, -1))
    }
  } else {
    let idx = self.dc_table_index * 2 + (if n < 4 { 0 } else { 1 })
    let code = gb.vlc(self.v_dc[idx])
    if code < 0 {
      return None
    }
    level = code
    if level == wmv_dc_max {
      level = gb.bits(8)
      if gb.bit() != 0 {
        level = -level
      }
    } else if level != 0 {
      if gb.bit() != 0 {
        level = -level
      }
    }
  }
  let (pred, dir) = self.pred_dc(n)
  level += pred
  let scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
  self.store_dc(n, ((level * scale) << 16) >> 16)
  Some((level, dir))
}

///|
fn WmvDecoder::coded_block_pred(self : WmvDecoder, n : Int) -> (Int, Int) {
  let wrap = self.luma_wrap
  let idx = self.luma_dc_index(n)
  let a = self.coded_block[idx - 1]
  let b = self.coded_block[idx - 1 - wrap]
  let c = self.coded_block[idx - wrap]
  let pred = if b == c { a } else { c }
  (pred, idx)
}

///|
fn WmvDecoder::pred_ac(
  self : WmvDecoder,
  blk : Array[Int32],
  n : Int,
  dir : Int,
) -> Unit {
  let (arr, wrap, cell) = if n < 4 {
    (self.ac_y, self.luma_wrap, self.luma_dc_index(n))
  } else if n == 4 {
    (self.ac_u, self.chroma_wrap, self.chroma_dc_index())
  } else {
    (self.ac_v, self.chroma_wrap, self.chroma_dc_index())
  }
  let base = cell * 16
  if self.ac_pred {
    if dir == 0 {
      if self.mb_x != 0 {
        let nb = base - 16
        let nb_q = self.qscale_tab[self.mb_y * self.mb_width + self.mb_x - 1]
        let same = self.qscale == nb_q || n == 1 || n == 3
        for i in 1..<8 {
          let pred = arr[nb + i].to_int()
          let v = if same {
            pred
          } else {
            wmv_rounded_div(pred * nb_q, self.qscale)
          }
          blk[i * 8] = wmv_i16(blk[i * 8].to_int() + v)
        }
      }
    } else {
      if self.mb_y != 0 {
        let nb = base - wrap * 16
        let nb_q = self.qscale_tab[(self.mb_y - 1) * self.mb_width + self.mb_x]
        let same = self.qscale == nb_q || n == 2 || n == 3
        for i in 1..<8 {
          let pred = arr[nb + 8 + i].to_int()
          let v = if same {
            pred
          } else {
            wmv_rounded_div(pred * nb_q, self.qscale)
          }
          blk[i] = wmv_i16(blk[i].to_int() + v)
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
fn WmvDecoder::decode_ac_coeffs(
  self : WmvDecoder,
  rl : WmvRl,
  blk : Array[Int32],
  scan : Array[Int],
  start_i : Int,
  qmul : Int,
  qadd : Int,
  run_diff : Int,
) -> Bool {
  let gb = self.gb
  let mut i = start_i
  while true {
    if gb.left() <= 0 {
      return false
    }
    let sym = gb.vlc(rl.vlc)
    if sym < 0 {
      return false
    }
    let mut level = 0
    if sym == rl.n {
      if gb.left() <= 0 {
        return false
      }
      let mut kind = 0
      if self.version == wmv_ver_v1 {
        kind = 3
      } else if gb.peek(1) == 0 {
        if gb.left() < 2 {
          return false
        }
        if (gb.peek(2) & 1) == 0 {
          gb.skip(2)
          kind = 3
        } else {
          gb.skip(2)
          kind = 2
        }
      } else {
        gb.skip(1)
        kind = 1
      }
      if kind == 3 {
        let mut last = 0
        let mut run = 0
        let mut lev = 0
        if self.version <= wmv_ver_v3 {
          last = gb.bit()
          run = gb.bits(6)
          lev = gb.sbits(8)
        } else {
          last = gb.bit()
          if self.esc3_level_length == 0 {
            if self.qscale < 8 {
              let mut ll = gb.bits(3)
              if ll == 0 {
                ll = 8 + gb.bit()
              }
              self.esc3_level_length = ll
            } else {
              let mut ll = 2
              while ll < 8 && gb.left() > 0 && gb.peek(1) == 0 {
                ll += 1
                gb.skip(1)
              }
              if ll < 8 && gb.left() > 0 {
                gb.skip(1)
              }
              self.esc3_level_length = ll
            }
            self.esc3_run_length = gb.bits(2) + 3
          }
          run = gb.bits(self.esc3_run_length)
          let sign = gb.bit()
          lev = gb.bits(self.esc3_level_length)
          if sign != 0 {
            lev = -lev
          }
        }
        if lev > 0 {
          level = lev * qmul + qadd
        } else {
          level = lev * qmul - qadd
        }
        i += run + 1
        if last != 0 {
          i += 192
        }
      } else if kind == 2 {
        let sym2 = gb.vlc(rl.vlc)
        if sym2 < 0 || sym2 == rl.n {
          return false
        }
        let run_raw = rl.runs[sym2]
        let lvl_raw = rl.levels[sym2]
        let last_flag = if sym2 >= rl.last { 1 } else { 0 }
        let mut run = run_raw + 1
        if last_flag == 1 {
          run += 192
        }
        let maxr = rl.max_run[last_flag * 64 + lvl_raw]
        i += run + maxr + run_diff
        level = lvl_raw * qmul + qadd
        let sign = gb.bit()
        if sign != 0 {
          level = -level
        }
      } else {
        let sym2 = gb.vlc(rl.vlc)
        if sym2 < 0 || sym2 == rl.n {
          return false
        }
        let run_raw = rl.runs[sym2]
        let lvl_raw = rl.levels[sym2]
        let last_flag = if sym2 >= rl.last { 1 } else { 0 }
        let mut run = run_raw + 1
        if last_flag == 1 {
          run += 192
        }
        i += run
        let maxl = rl.max_level[last_flag * 64 + (run_raw & 63)]
        level = lvl_raw * qmul + qadd + maxl * qmul
        let sign = gb.bit()
        if sign != 0 {
          level = -level
        }
      }
    } else {
      let run_raw = rl.runs[sym]
      let lvl_raw = rl.levels[sym]
      let last_flag = if sym >= rl.last { 1 } else { 0 }
      let mut run = run_raw + 1
      if last_flag == 1 {
        run += 192
      }
      i += run
      level = lvl_raw * qmul + qadd
      let sign = gb.bit()
      if sign != 0 {
        level = -level
      }
    }
    if i > 62 {
      i -= 192
      if i < 0 || i >= 64 {
        if gb.left() >= 0 {
          return true
        }
        return false
      }
      blk[scan[i]] = wmv_i16(level)
      return true
    }
    if i < 0 || i >= 64 {
      return false
    }
    blk[scan[i]] = wmv_i16(level)
  }
  true
}

///|
fn WmvDecoder::decode_block(
  self : WmvDecoder,
  blk : Array[Int32],
  n : Int,
  coded : Bool,
  scan_override : Array[Int]?,
) -> Bool {
  if self.mb_intra {
    let mut dc_dir = -1
    let level = match self.decode_dc(n) {
      Some((lv, dir)) => {
        dc_dir = dir
        lv
      }
      None => return false
    }
    let mut lev = level
    if lev < 0 && self.inter_intra_pred {
      lev = 0
    }
    let dc_scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
    if lev > 256 * dc_scale {
      if !self.inter_intra_pred {
        return false
      }
    }
    blk[0] = wmv_i16(lev)
    if coded {
      let default_scan = if self.version >= wmv_ver_wmv1 {
        wmv1_scan1
      } else {
        wmv_zigzag
      }
      let scan = if self.ac_pred {
        if dc_dir == 0 {
          if self.version >= wmv_ver_wmv1 {
            wmv1_scan3
          } else {
            wmv_alt_v_scan
          }
        } else if self.version >= wmv_ver_wmv1 {
          wmv1_scan2
        } else {
          wmv_alt_h_scan
        }
      } else {
        default_scan
      }
      let rl = if n < 4 {
        self.rl[self.rl_table_index]
      } else {
        self.rl[3 + self.rl_chroma_table_index]
      }
      let run_diff = if self.version >= wmv_ver_wmv1 { 1 } else { 0 }
      if !self.decode_ac_coeffs(rl, blk, scan, 0, 1, 0, run_diff) {
        return false
      }
    }
    self.block_last_index[n] = if coded { 63 } else { 0 }
    self.pred_ac(blk, n, dc_dir)
    true
  } else {
    if !coded {
      self.block_last_index[n] = -1
      return true
    }
    let qmul = self.qscale << 1
    let qadd = (self.qscale - 1) | 1
    let run_diff = if self.version == wmv_ver_v2 { 0 } else { 1 }
    let scan = match scan_override {
      Some(s) => s
      None =>
        if self.version >= wmv_ver_wmv1 {
          wmv1_scan0
        } else {
          wmv_zigzag
        }
    }
    let rl = self.rl[3 + self.rl_table_index]
    if !self.decode_ac_coeffs(rl, blk, scan, -1, qmul, qadd, run_diff) {
      return false
    }
    self.block_last_index[n] = 63
    true
  }
}

///|
fn WmvDecoder::decode_mb_v12(self : WmvDecoder) -> Bool {
  let gb = self.gb
  let xy = self.mb_y * self.mb_width + self.mb_x
  self.mb_intra = false
  self.ac_pred = false
  let mut cbp = 0
  if self.pict_type == 2 {
    if self.use_skip_mb_code && gb.bit() != 0 {
      self.mb_intra = false
      for i in 0..<6 {
        self.block_last_index[i] = -1
      }
      self.mv_x_cur = 0
      self.mv_y_cur = 0
      self.skip_tab[xy] = true
      return true
    }
    let code = if self.version == wmv_ver_v2 {
      gb.vlc(self.v_v2_mb_type)
    } else {
      gb.vlc(self.v_inter_mcbpc)
    }
    if code < 0 || code > 7 {
      return false
    }
    self.mb_intra = (code >> 2) != 0
    cbp = code & 3
  } else {
    self.mb_intra = true
    let code = if self.version == wmv_ver_v2 {
      gb.vlc(self.v_v2_cbpc)
    } else {
      gb.vlc(self.v_intra_mcbpc)
    }
    if code < 0 || code > 3 {
      return false
    }
    cbp = code
  }
  self.skip_tab[xy] = false
  if !self.mb_intra {
    let cbpy = gb.vlc(self.v_cbpy)
    if cbpy < 0 {
      return false
    }
    cbp = cbp | (cbpy << 2)
    if self.version == wmv_ver_v1 || (cbp & 3) != 3 {
      cbp = cbp ^ 0x3C
    }
    let (px, py) = self.pred_motion(0)
    let mx = match self.decode_motion_v2(px) {
      Some(v) => v
      None => return false
    }
    let my = match self.decode_motion_v2(py) {
      Some(v) => v
      None => return false
    }
    self.mv_x_cur = mx
    self.mv_y_cur = my
  } else {
    if self.version == wmv_ver_v2 {
      self.ac_pred = gb.bit() != 0
      let v = gb.vlc(self.v_cbpy)
      if v < 0 {
        return false
      }
      cbp = cbp | (v << 2)
    } else {
      self.ac_pred = false
      let v = gb.vlc(self.v_cbpy)
      if v < 0 {
        return false
      }
      cbp = cbp | (v << 2)
      if self.pict_type == 2 {
        cbp = cbp ^ 0x3C
      }
    }
  }
  self.clear_blocks()
  for i in 0..<6 {
    let coded = ((cbp >> (5 - i)) & 1) != 0
    if !self.decode_block(self.blocks[i], i, coded, None) {
      return false
    }
  }
  true
}

///|
fn WmvDecoder::decode_mb_v34(self : WmvDecoder) -> Bool {
  let gb = self.gb
  if gb.left() <= 0 {
    return false
  }
  let xy = self.mb_y * self.mb_width + self.mb_x
  self.mb_intra = false
  self.ac_pred = false
  let mut cbp = 0
  if self.pict_type == 2 {
    if self.use_skip_mb_code && gb.bit() != 0 {
      self.mb_intra = false
      for i in 0..<6 {
        self.block_last_index[i] = -1
      }
      self.mv_x_cur = 0
      self.mv_y_cur = 0
      self.skip_tab[xy] = true
      return true
    }
    let code = gb.vlc(self.v_non_intra[3])
    if code < 0 {
      return false
    }
    self.mb_intra = (code & 0x40) == 0
    cbp = code & 0x3F
  } else {
    self.mb_intra = true
    let code = gb.vlc(self.v_mb_i)
    if code < 0 {
      return false
    }
    cbp = 0
    for i in 0..<6 {
      let mut val = (code >> (5 - i)) & 1
      if i < 4 {
        let (pred, idx) = self.coded_block_pred(i)
        val = val ^ pred
        self.coded_block[idx] = val
      }
      cbp = cbp | (val << (5 - i))
    }
  }
  self.skip_tab[xy] = false
  if self.mb_intra {
    self.ac_pred = gb.bit() != 0
    if self.inter_intra_pred {
      let d = gb.vlc(self.v_inter_intra)
      if d < 0 {
        return false
      }
      self.h263_aic_dir = d
    } else {
      self.h263_aic_dir = 0
    }
    if self.per_mb_rl_table && cbp != 0 {
      self.rl_table_index = gb.decode012()
      self.rl_chroma_table_index = self.rl_table_index
    }
  } else {
    if self.per_mb_rl_table && cbp != 0 {
      self.rl_table_index = gb.decode012()
      self.rl_chroma_table_index = self.rl_table_index
    }
    let (px, py) = self.pred_motion(0)
    let (mx, my) = match self.decode_motion_msmp4(px, py) {
      Some(v) => v
      None => return false
    }
    self.mv_x_cur = mx
    self.mv_y_cur = my
  }
  self.clear_blocks()
  for i in 0..<6 {
    let coded = ((cbp >> (5 - i)) & 1) != 0
    if !self.decode_block(self.blocks[i], i, coded, None) {
      return false
    }
  }
  true
}

///|
fn WmvDecoder::wmv2_decode_inter_block(
  self : WmvDecoder,
  blk : Array[Int32],
  n : Int,
  coded : Bool,
) -> Bool {
  if !coded {
    self.block_last_index[n] = -1
    return true
  }
  let gb = self.gb
  if self.per_block_abt {
    self.abt_type = gb.decode012()
  }
  self.abt_type_table[n] = self.abt_type
  if self.abt_type != 0 {
    let scan = if self.abt_type == 1 { wmv2_scan_a } else { wmv2_scan_b }
    let d = gb.decode012()
    let sub = if d == 0 {
      2
    } else if d == 1 {
      3
    } else {
      1
    }
    if (sub & 1) != 0 {
      if !self.decode_block(blk, n, true, Some(scan)) {
        return false
      }
    }
    if (sub & 2) != 0 {
      if !self.decode_block(self.abt_block2[n], n, true, Some(scan)) {
        return false
      }
    }
    self.block_last_index[n] = 63
    true
  } else {
    self.decode_block(blk, n, true, None)
  }
}

///|
fn WmvDecoder::decode_mb_wmv2(self : WmvDecoder) -> Bool {
  let gb = self.gb
  if self.j_type {
    return true
  }
  let xy = self.mb_y * self.mb_width + self.mb_x
  self.mb_intra = false
  self.ac_pred = false
  let mut cbp = 0
  if self.pict_type == 2 {
    if self.skip_tab[xy] {
      self.mb_intra = false
      for i in 0..<6 {
        self.block_last_index[i] = -1
      }
      self.mv_x_cur = 0
      self.mv_y_cur = 0
      self.hshift = 0
      return true
    }
    if gb.left() <= 0 {
      return false
    }
    let code = gb.vlc(self.v_non_intra[self.cbp_table_index])
    if code < 0 {
      return false
    }
    self.mb_intra = (code & 0x40) == 0
    cbp = code & 0x3F
  } else {
    self.mb_intra = true
    if gb.left() <= 0 {
      return false
    }
    let code = gb.vlc(self.v_mb_i)
    if code < 0 {
      return false
    }
    cbp = 0
    for i in 0..<6 {
      let mut val = (code >> (5 - i)) & 1
      if i < 4 {
        let (pred, idx) = self.coded_block_pred(i)
        val = val ^ pred
        self.coded_block[idx] = val
      }
      cbp = cbp | (val << (5 - i))
    }
  }
  if !self.mb_intra {
    let (px, py) = self.wmv2_pred_motion()
    if cbp != 0 {
      self.clear_blocks()
      if self.per_mb_rl_table {
        self.rl_table_index = gb.decode012()
        self.rl_chroma_table_index = self.rl_table_index
      }
      if self.abt_flag && self.per_mb_abt {
        self.per_block_abt = gb.bit() != 0
        if !self.per_block_abt {
          self.abt_type = gb.decode012()
        }
      } else {
        self.per_block_abt = false
      }
    }
    let (mx, my) = match self.decode_motion_msmp4(px, py) {
      Some(v) => v
      None => return false
    }
    if ((mx | my) & 1) != 0 && self.mspel {
      self.hshift = gb.bit()
    } else {
      self.hshift = 0
    }
    self.mv_x_cur = mx
    self.mv_y_cur = my
    for i in 0..<6 {
      let coded = ((cbp >> (5 - i)) & 1) != 0
      if !self.wmv2_decode_inter_block(self.blocks[i], i, coded) {
        return false
      }
    }
  } else {
    self.ac_pred = gb.bit() != 0
    self.h263_aic_dir = 0
    if self.per_mb_rl_table && cbp != 0 {
      self.rl_table_index = gb.decode012()
      self.rl_chroma_table_index = self.rl_table_index
    }
    self.clear_blocks()
    for i in 0..<6 {
      let coded = ((cbp >> (5 - i)) & 1) != 0
      if !self.decode_block(self.blocks[i], i, coded, None) {
        return false
      }
    }
  }
  true
}

///|
fn WmvDecoder::decode_mb(self : WmvDecoder) -> Bool {
  if self.version == wmv_ver_v1 || self.version == wmv_ver_v2 {
    self.decode_mb_v12()
  } else if self.version == wmv_ver_v3 || self.version == wmv_ver_wmv1 {
    self.decode_mb_v34()
  } else {
    self.decode_mb_wmv2()
  }
}

///|
/// `ff_clean_intra_table_entries`: reset DC/AC predictors of a non-intra MB.
fn WmvDecoder::clean_intra_tables(self : WmvDecoder) -> Unit {
  let wrap = self.luma_wrap
  let y0 = self.luma_dc_index(0)
  self.dc_y[y0] = 1024
  self.dc_y[y0 + 1] = 1024
  self.dc_y[y0 + wrap] = 1024
  self.dc_y[y0 + wrap + 1] = 1024
  let cidx = self.chroma_dc_index()
  self.dc_u[cidx] = 1024
  self.dc_v[cidx] = 1024
  let b1 = (y0 + 1) * 16
  for j in 0..<16 {
    self.ac_y[b1 + j] = 0
  }
  let b2 = (y0 + wrap) * 16
  for j in 0..<32 {
    self.ac_y[b2 + j] = 0
  }
  let cb = cidx * 16
  for j in 0..<16 {
    self.ac_u[cb + j] = 0
    self.ac_v[cb + j] = 0
  }
}

///|
/// Clear AC prediction rows above a slice boundary (`ff_mpeg4_clean_buffers`).
fn WmvDecoder::clean_buffers_slice(self : WmvDecoder) -> Unit {
  if self.mb_y == 0 {
    return
  }
  let row = 2 * self.mb_y - 1
  if row >= 0 && row < self.mb_height * 2 {
    let cell_row = (row + 1) * self.luma_wrap
    for x in 0..<(self.mb_width * 2) {
      let base = (cell_row + x + 1) * 16
      if base + 16 <= self.ac_y.length() {
        for j in 0..<16 {
          self.ac_y[base + j] = 0
        }
      }
    }
  }
  let crow = self.mb_y - 1
  if crow >= 0 && crow < self.mb_height {
    let cell_row = (crow + 1) * self.chroma_wrap
    for x in 0..<self.mb_width {
      let base = (cell_row + x + 1) * 16
      if base + 16 <= self.ac_u.length() {
        for j in 0..<16 {
          self.ac_u[base + j] = 0
          self.ac_v[base + j] = 0
        }
      }
    }
  }
}

///|
/// `ff_h263_update_motion_val`: store the MB motion vector in the 2x2 grid.
fn WmvDecoder::update_motion_val(self : WmvDecoder) -> Unit {
  let wrap = self.luma_wrap
  let idx = self.motion_index(0)
  let mut mx = 0
  let mut my = 0
  if !self.mb_intra {
    mx = self.mv_x_cur
    my = self.mv_y_cur
  }
  self.mv_x[idx] = mx
  self.mv_y[idx] = my
  self.mv_x[idx + 1] = mx
  self.mv_y[idx + 1] = my
  self.mv_x[idx + wrap] = mx
  self.mv_y[idx + wrap] = my
  self.mv_x[idx + 1 + wrap] = mx
  self.mv_y[idx + 1 + wrap] = my
}
