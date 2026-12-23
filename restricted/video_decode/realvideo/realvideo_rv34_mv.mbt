///|
/// Motion vector prediction, motion compensation, weighted prediction and
/// deblock coefficient computation of the RealVideo RV30 / RV40 decoder
/// port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv34.c` (motion vector prediction,
/// `rv34_mc`, `rv34_mc_1mv`, `rv34_mc_2mv`, `rv34_mc_2mv_skip`,
/// `rv4_weight`, `rv34_decode_mv`, `rv34_set_deblock_coef`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Mike Melanson, Konstantin Shishkov.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let rv34_part_sizes_w : Array[Int] = [2, 2, 2, 1, 2, 2, 2, 2, 2, 1, 2, 2]

///|
let rv34_part_sizes_h : Array[Int] = [2, 2, 2, 1, 2, 2, 2, 2, 1, 2, 2, 2]

///|
let rv34_avail_indexes : Array[Int] = [6, 7, 10, 11]

///|
let rv34_num_mvs : Array[Int] = [0, 0, 1, 4, 1, 1, 0, 0, 2, 2, 2, 1]

///|
let rv30_chroma_coeffs : Array[Int] = [0, 3, 5]

///|
fn rv34_is_intra(mbtype : Int) -> Bool {
  (mbtype & 7) != 0
}

///|
fn rv34_is_separate_dc(mbtype : Int) -> Bool {
  (mbtype & 0x1000000) != 0
}

///|
/// Absolute index into the motion vector arrays (the four-entry prefix
/// border matches FFmpeg's `motion_val + 4`).
fn Rv34State::mv_pos0(self : Rv34State) -> Int {
  4 + self.mb_x * 2 + self.mb_y * 2 * self.b8_stride
}

///|
fn rv34_zero8x2(
  mvx : Array[Int],
  mvy : Array[Int],
  pos : Int,
  b8 : Int,
) -> Unit {
  mvx[pos] = 0
  mvy[pos] = 0
  mvx[pos + 1] = 0
  mvy[pos + 1] = 0
  mvx[pos + b8] = 0
  mvy[pos + b8] = 0
  mvx[pos + b8 + 1] = 0
  mvy[pos + b8 + 1] = 0
}

///|
/// `rv34_pred_mv`.
fn Rv34State::pred_mv(
  self : Rv34State,
  block_type : Int,
  subblock_no : Int,
  dmv_no : Int,
) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let b8 = self.b8_stride
  let mv_pos = self.mv_pos0() + (subblock_no & 1) + (subblock_no >> 1) * b8
  let mut c_off = rv34_part_sizes_w[block_type]
  if subblock_no == 3 {
    c_off = -1
  }
  let avi = rv34_avail_indexes[subblock_no]
  let mut ax = 0
  let mut ay = 0
  if self.avail_cache[avi - 1] != 0 {
    ax = cur.mv0x[mv_pos - 1]
    ay = cur.mv0y[mv_pos - 1]
  }
  let mut bx = ax
  let mut by = ay
  if self.avail_cache[avi - 4] != 0 {
    bx = cur.mv0x[mv_pos - b8]
    by = cur.mv0y[mv_pos - b8]
  }
  let mut cx = ax
  let mut cy = ay
  if self.avail_cache[avi + c_off - 4] == 0 {
    if self.avail_cache[avi - 4] != 0 &&
      (self.avail_cache[avi - 1] != 0 || self.rv30) {
      cx = cur.mv0x[mv_pos - b8 - 1]
      cy = cur.mv0y[mv_pos - b8 - 1]
    }
  } else {
    cx = cur.mv0x[mv_pos - b8 + c_off]
    cy = cur.mv0y[mv_pos - b8 + c_off]
  }
  let mx = rv_mid_pred(ax, bx, cx) + self.dmvx[dmv_no]
  let my = rv_mid_pred(ay, by, cy) + self.dmvy[dmv_no]
  let sw = rv34_part_sizes_w[block_type]
  let sh = rv34_part_sizes_h[block_type]
  for j in 0..<sh {
    for i in 0..<sw {
      let idx = mv_pos + i + j * b8
      cur.mv0x[idx] = rv_i16(mx)
      cur.mv0y[idx] = rv_i16(my)
    }
  }
}

///|
fn rv34_pred_b_vector(
  ax : Int,
  bx : Int,
  cx : Int,
  ay : Int,
  by : Int,
  cy : Int,
  a_av : Int,
  b_av : Int,
  c_av : Int,
) -> (Int, Int) {
  let n = a_av + b_av + c_av
  if n != 3 {
    let mut mx = ax + bx + cx
    let mut my = ay + by + cy
    if n == 2 {
      mx = mx / 2
      my = my / 2
    }
    (mx, my)
  } else {
    (rv_mid_pred(ax, bx, cx), rv_mid_pred(ay, by, cy))
  }
}

///|
/// `rv34_pred_mv_b`.
fn Rv34State::pred_mv_b(self : Rv34State, block_type : Int, dir : Int) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let b8 = self.b8_stride
  let mb_pos = self.mb_pos()
  let mv_pos = self.mv_pos0()
  let mask = if dir != 0 { 8192 } else { 4096 }
  let type_ = cur.mb_type[mb_pos]
  let mvx = if dir != 0 { cur.mv1x } else { cur.mv0x }
  let mvy = if dir != 0 { cur.mv1y } else { cur.mv0y }
  let mut ax = 0
  let mut ay = 0
  let mut bx = 0
  let mut by = 0
  let mut cx = 0
  let mut cy = 0
  let mut has_a = 0
  let mut has_b = 0
  let mut has_c = 0
  if ((self.avail_cache[5] & type_) & mask) != 0 {
    ax = mvx[mv_pos - 1]
    ay = mvy[mv_pos - 1]
    has_a = 1
  }
  if ((self.avail_cache[2] & type_) & mask) != 0 {
    bx = mvx[mv_pos - b8]
    by = mvy[mv_pos - b8]
    has_b = 1
  }
  if self.avail_cache[2] != 0 && ((self.avail_cache[4] & type_) & mask) != 0 {
    cx = mvx[mv_pos - b8 + 2]
    cy = mvy[mv_pos - b8 + 2]
    has_c = 1
  } else if self.mb_x + 1 == self.mb_width &&
    ((self.avail_cache[1] & type_) & mask) != 0 {
    cx = mvx[mv_pos - b8 - 1]
    cy = mvy[mv_pos - b8 - 1]
    has_c = 1
  }
  let (mx0, my0) = rv34_pred_b_vector(
    ax, bx, cx, ay, by, cy, has_a, has_b, has_c,
  )
  let mx = mx0 + self.dmvx[dir]
  let my = my0 + self.dmvy[dir]
  for j in 0..<2 {
    for i in 0..<2 {
      let idx = mv_pos + i + j * b8
      mvx[idx] = rv_i16(mx)
      mvy[idx] = rv_i16(my)
    }
  }
  if block_type == 5 || block_type == 4 {
    if dir != 0 {
      rv34_zero8x2(cur.mv0x, cur.mv0y, mv_pos, b8)
    } else {
      rv34_zero8x2(cur.mv1x, cur.mv1y, mv_pos, b8)
    }
  }
}

///|
/// `rv34_pred_mv_rv3`.
fn Rv34State::pred_mv_rv3(
  self : Rv34State,
  _block_type : Int,
  _dir : Int,
) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let b8 = self.b8_stride
  let mv_pos = self.mv_pos0()
  let mut ax = 0
  let mut ay = 0
  if self.avail_cache[5] != 0 {
    ax = cur.mv0x[mv_pos - 1]
    ay = cur.mv0y[mv_pos - 1]
  }
  let mut bx = ax
  let mut by = ay
  if self.avail_cache[2] != 0 {
    bx = cur.mv0x[mv_pos - b8]
    by = cur.mv0y[mv_pos - b8]
  }
  let mut cx = ax
  let mut cy = ay
  if self.avail_cache[4] == 0 {
    if self.avail_cache[2] != 0 && self.avail_cache[5] != 0 {
      cx = cur.mv0x[mv_pos - b8 - 1]
      cy = cur.mv0y[mv_pos - b8 - 1]
    }
  } else {
    cx = cur.mv0x[mv_pos - b8 + 2]
    cy = cur.mv0y[mv_pos - b8 + 2]
  }
  let mx = rv_mid_pred(ax, bx, cx) + self.dmvx[0]
  let my = rv_mid_pred(ay, by, cy) + self.dmvy[0]
  for j in 0..<2 {
    for i in 0..<2 {
      let idx = mv_pos + i + j * b8
      cur.mv0x[idx] = rv_i16(mx)
      cur.mv0y[idx] = rv_i16(my)
      cur.mv1x[idx] = rv_i16(mx)
      cur.mv1y[idx] = rv_i16(my)
    }
  }
}

///|
/// `calc_add_mv`.
fn Rv34State::calc_add_mv(self : Rv34State, dir : Int, val : Int) -> Int {
  let mul = if dir != 0 { -self.mv_weight2 } else { self.mv_weight1 }
  (val * mul + 0x2000) >> 14
}

///|
/// `rv34_mc`: generic motion compensation for one partition.
fn Rv34State::mc(
  self : Rv34State,
  block_type : Int,
  xoff : Int,
  yoff : Int,
  mv_off : Int,
  width : Int,
  height : Int,
  dir : Int,
  weighted : Bool,
  put : Bool,
) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let mb_x = self.mb_x
  let mb_y = self.mb_y
  let ys = self.y_stride
  let uvs = self.uv_stride
  let mv_pos = self.mv_pos0() + mv_off
  let mvx = if dir != 0 { cur.mv1x[mv_pos] } else { cur.mv0x[mv_pos] }
  let mvy = if dir != 0 { cur.mv1y[mv_pos] } else { cur.mv0y[mv_pos] }
  let mut mx = 0
  let mut my = 0
  let mut lx = 0
  let mut ly = 0
  let mut umx = 0
  let mut umy = 0
  let mut uvmx = 0
  let mut uvmy = 0
  if self.rv30 {
    mx = (mvx + 50331648) / 3 - 16777216
    my = (mvy + 50331648) / 3 - 16777216
    lx = (mvx + 50331648) % 3
    ly = (mvy + 50331648) % 3
    let cmx = mvx / 2
    let cmy = mvy / 2
    umx = (cmx + 50331648) / 3 - 16777216
    umy = (cmy + 50331648) / 3 - 16777216
    uvmx = rv30_chroma_coeffs[(cmx + 50331648) % 3]
    uvmy = rv30_chroma_coeffs[(cmy + 50331648) % 3]
  } else {
    mx = mvx >> 2
    my = mvy >> 2
    lx = mvx & 3
    ly = mvy & 3
    let cx = mvx / 2
    let cy = mvy / 2
    umx = cx >> 2
    umy = cy >> 2
    uvmx = (cx & 3) << 1
    uvmy = (cy & 3) << 1
    if uvmx == 6 && uvmy == 6 {
      uvmx = 4
      uvmy = 4
    }
  }
  let dxy = ly * 4 + lx
  let ref_pic = match (if dir != 0 { self.next_pic } else { self.last_pic }) {
    Some(p) => p
    None => return
  }
  let h_edge_pos = self.mb_width * 16
  let v_edge_pos = self.mb_height * 16
  let src_x = mb_x * 16 + xoff + mx
  let src_y = mb_y * 16 + yoff + my
  let uvsrc_x = mb_x * 8 + (xoff >> 1) + umx
  let uvsrc_y = mb_y * 8 + (yoff >> 1) + umy
  let w8 = width * 8
  let h8 = height * 8
  let lx2 = if lx != 0 { 2 } else { 0 }
  let ly2 = if ly != 0 { 2 } else { 0 }
  let mut emu = false
  if h_edge_pos - w8 < 6 || v_edge_pos - h8 < 6 {
    emu = true
  } else {
    let x = src_x - lx2
    let y = src_y - ly2
    if x < 0 || x > h_edge_pos - lx2 - w8 - 4 || y < 0 ||
      y > v_edge_pos - ly2 - h8 - 4 {
      emu = true
    }
  }
  // Luma source
  let src_y_arr : Array[Int] = if emu {
    rv34_emulated_edge(
      self.emu_y, 0, ys, ref_pic.y, self.y_origin, ys, w8 + 6, h8 + 5,
      src_x - 2, src_y - 2, h_edge_pos, v_edge_pos,
    )
    self.emu_y
  } else {
    ref_pic.y
  }
  let mut sy_off = if emu {
    2 + 2 * ys
  } else {
    self.y_origin + src_y * ys + src_x
  }
  // Destination luma
  let dst_y_arr = if weighted {
    if dir != 0 {
      self.tmp_y1
    } else {
      self.tmp_y0
    }
  } else {
    cur.y
  }
  let mut dy_off = if weighted {
    xoff + yoff * ys
  } else {
    self.y_origin + mb_y * 16 * ys + mb_x * 16 + xoff + yoff * ys
  }
  if block_type == 8 {
    self.mc_luma(put, 8, dxy, dst_y_arr, dy_off, src_y_arr, sy_off, ys)
    dy_off += 8
    sy_off += 8
  } else if block_type == 9 {
    self.mc_luma(put, 8, dxy, dst_y_arr, dy_off, src_y_arr, sy_off, ys)
    dy_off += 8 * ys
    sy_off += 8 * ys
  }
  let is16x16 = block_type != 3 && block_type != 8 && block_type != 9
  let size = if is16x16 { 16 } else { 8 }
  self.mc_luma(put, size, dxy, dst_y_arr, dy_off, src_y_arr, sy_off, ys)
  // Chroma source
  let (src_u_arr, src_v_arr, src_u_off, src_v_off) = if emu {
    let hw = width * 4 + 1
    let hh = height * 4 + 1
    rv34_emulated_edge(
      self.emu_uv, 0, uvs, ref_pic.u, self.uv_origin, uvs, hw, hh, uvsrc_x,
      uvsrc_y, h_edge_pos >> 1, v_edge_pos >> 1,
    )
    rv34_emulated_edge(
      self.emu_uv, 9 * uvs, uvs, ref_pic.v, self.uv_origin, uvs, hw, hh,
      uvsrc_x, uvsrc_y, h_edge_pos >> 1, v_edge_pos >> 1,
    )
    (self.emu_uv, self.emu_uv, 0, 9 * uvs)
  } else {
    let off = self.uv_origin + uvsrc_y * uvs + uvsrc_x
    (ref_pic.u, ref_pic.v, off, off)
  }
  // Chroma destination
  let (dst_u_arr, dst_v_arr, dst_c_off) = if weighted {
    let off = (xoff >> 1) + (yoff >> 1) * uvs
    if dir != 0 {
      (self.tmp_u1, self.tmp_v1, off)
    } else {
      (self.tmp_u0, self.tmp_v0, off)
    }
  } else {
    let off = self.uv_origin +
      mb_y * 8 * uvs +
      mb_x * 8 +
      (xoff >> 1) +
      (yoff >> 1) * uvs
    (cur.u, cur.v, off)
  }
  let width8 = width == 2
  let h_chroma = height * 4
  if self.rv30 {
    rv_h264_chroma_mc(
      put, width8, dst_u_arr, dst_c_off, src_u_arr, src_u_off, uvs, h_chroma,
      uvmx, uvmy,
    )
    rv_h264_chroma_mc(
      put, width8, dst_v_arr, dst_c_off, src_v_arr, src_v_off, uvs, h_chroma,
      uvmx, uvmy,
    )
  } else {
    rv40_chroma_mc(
      put, width8, dst_u_arr, dst_c_off, src_u_arr, src_u_off, uvs, h_chroma,
      uvmx, uvmy,
    )
    rv40_chroma_mc(
      put, width8, dst_v_arr, dst_c_off, src_v_arr, src_v_off, uvs, h_chroma,
      uvmx, uvmy,
    )
  }
}

///|
fn Rv34State::mc_luma(
  self : Rv34State,
  put : Bool,
  size : Int,
  dxy : Int,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
) -> Unit {
  if self.rv30 {
    rv30_mc_luma(put, size, dxy, dst, doff, src, soff, stride)
  } else {
    rv40_mc_luma(put, size, dxy, dst, doff, src, soff, stride)
  }
}

///|
/// `rv34_mc_1mv`.
fn Rv34State::mc_1mv(
  self : Rv34State,
  block_type : Int,
  xoff : Int,
  yoff : Int,
  mv_off : Int,
  width : Int,
  height : Int,
  dir : Int,
) -> Unit {
  self.mc(block_type, xoff, yoff, mv_off, width, height, dir, false, true)
}

///|
/// `rv4_weight`.
fn Rv34State::rv4_weight(self : Rv34State) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let ys = self.y_stride
  let uvs = self.uv_stride
  let ybase = self.y_origin + self.mb_y * 16 * ys + self.mb_x * 16
  let ubase = self.uv_origin + self.mb_y * 8 * uvs + self.mb_x * 8
  rv40_weight(
    cur.y, ybase, self.tmp_y0, 0, self.tmp_y1, 0, self.weight1, self.weight2,
    ys, 16, self.scaled_weight,
  )
  rv40_weight(
    cur.u, ubase, self.tmp_u0, 0, self.tmp_u1, 0, self.weight1, self.weight2,
    uvs, 8, self.scaled_weight,
  )
  rv40_weight(
    cur.v, ubase, self.tmp_v0, 0, self.tmp_v1, 0, self.weight1, self.weight2,
    uvs, 8, self.scaled_weight,
  )
}

///|
/// `rv34_mc_2mv`.
fn Rv34State::mc_2mv(self : Rv34State, block_type : Int) -> Unit {
  let weighted = !self.rv30 && block_type != 10 && self.weight1 != 8192
  self.mc(block_type, 0, 0, 0, 2, 2, 0, weighted, true)
  if !weighted {
    self.mc(block_type, 0, 0, 0, 2, 2, 1, false, false)
  } else {
    self.mc(block_type, 0, 0, 0, 2, 2, 1, true, true)
    self.rv4_weight()
  }
}

///|
/// `rv34_mc_2mv_skip`.
fn Rv34State::mc_2mv_skip(self : Rv34State) -> Unit {
  let weighted = !self.rv30 && self.weight1 != 8192
  for j in 0..<2 {
    for i in 0..<2 {
      let mv_off = i + j * self.b8_stride
      self.mc(3, i * 8, j * 8, mv_off, 1, 1, 0, weighted, true)
      if weighted {
        self.mc(3, i * 8, j * 8, mv_off, 1, 1, 1, true, true)
      } else {
        self.mc(3, i * 8, j * 8, mv_off, 1, 1, 1, false, false)
      }
    }
  }
  if weighted {
    self.rv4_weight()
  }
}

///|
/// `rv34_decode_mv`.
fn Rv34State::decode_mv(self : Rv34State, block_type : Int) -> Bool {
  for i in 0..<4 {
    self.dmvx[i] = 0
    self.dmvy[i] = 0
  }
  let n = rv34_num_mvs[block_type]
  for i in 0..<n {
    let dx = rv_interleaved_se(self.gb)
    let dy = rv_interleaved_se(self.gb)
    if dx == -2147483648 || dy == -2147483648 {
      self.dmvx[i] = 0
      self.dmvy[i] = 0
      return false
    }
    self.dmvx[i] = dx
    self.dmvy[i] = dy
  }
  let cur = match self.cur_pic {
    Some(p) => p
    None => return false
  }
  let b8 = self.b8_stride
  let mv_pos = self.mv_pos0()
  if block_type == 0 || block_type == 1 {
    rv34_zero8x2(cur.mv0x, cur.mv0y, mv_pos, b8)
    return true
  }
  if block_type == 6 && self.pict_type == 2 {
    rv34_zero8x2(cur.mv0x, cur.mv0y, mv_pos, b8)
    self.mc_1mv(block_type, 0, 0, 0, 2, 2, 0)
    return true
  }
  if block_type == 6 || block_type == 7 {
    // RV34_MB_B_DIRECT (also the B-frame part of RV34_MB_SKIP)
    let next_p = match self.next_pic {
      Some(p) => p
      None => return false
    }
    let mb_pos = self.mb_pos()
    let next_bt = next_p.mb_type[mb_pos]
    if rv34_is_intra(next_bt) || (next_bt & (1 << 17)) != 0 {
      rv34_zero8x2(cur.mv0x, cur.mv0y, mv_pos, b8)
      rv34_zero8x2(cur.mv1x, cur.mv1y, mv_pos, b8)
    } else {
      for j in 0..<2 {
        for i in 0..<2 {
          let idx = mv_pos + i + j * b8
          let vx = next_p.mv0x[idx]
          let vy = next_p.mv0y[idx]
          cur.mv0x[idx] = rv_i16(self.calc_add_mv(0, vx))
          cur.mv0y[idx] = rv_i16(self.calc_add_mv(0, vy))
          cur.mv1x[idx] = rv_i16(self.calc_add_mv(1, vx))
          cur.mv1y[idx] = rv_i16(self.calc_add_mv(1, vy))
        }
      }
    }
    if (next_bt & (16 | 32 | 64)) == 0 {
      self.mc_2mv(block_type)
    } else {
      self.mc_2mv_skip()
    }
    rv34_zero8x2(cur.mv0x, cur.mv0y, mv_pos, b8)
    return true
  }
  if block_type == 2 || block_type == 11 {
    self.pred_mv(block_type, 0, 0)
    self.mc_1mv(block_type, 0, 0, 0, 2, 2, 0)
    return true
  }
  if block_type == 4 || block_type == 5 {
    self.dmvx[1] = self.dmvx[0]
    self.dmvy[1] = self.dmvy[0]
    let dir = if block_type == 5 { 1 } else { 0 }
    if self.rv30 {
      self.pred_mv_rv3(block_type, dir)
    } else {
      self.pred_mv_b(block_type, dir)
    }
    self.mc_1mv(block_type, 0, 0, 0, 2, 2, dir)
    return true
  }
  if block_type == 8 || block_type == 9 {
    self.pred_mv(block_type, 0, 0)
    let second = 1 + (if block_type == 8 { 1 } else { 0 })
    self.pred_mv(block_type, second, 1)
    if block_type == 8 {
      self.mc_1mv(block_type, 0, 0, 0, 2, 1, 0)
      self.mc_1mv(block_type, 0, 8, b8, 2, 1, 0)
    }
    if block_type == 9 {
      self.mc_1mv(block_type, 0, 0, 0, 1, 2, 0)
      self.mc_1mv(block_type, 8, 0, 1, 1, 2, 0)
    }
    return true
  }
  if block_type == 10 {
    self.pred_mv_b(block_type, 0)
    self.pred_mv_b(block_type, 1)
    self.mc_2mv(block_type)
    return true
  }
  if block_type == 3 {
    for i in 0..<4 {
      self.pred_mv(block_type, i, i)
      self.mc_1mv(
        block_type,
        (i & 1) << 3,
        (i & 2) << 2,
        (i & 1) + (i >> 1) * b8,
        1,
        1,
        0,
      )
    }
    return true
  }
  true
}

///|
fn rv34_mv_diff_gt3(
  mvx : Array[Int],
  mvy : Array[Int],
  pos : Int,
  step : Int,
) -> Bool {
  let dx = mvx[pos] - mvx[pos - step]
  if dx < -3 || dx > 3 {
    return true
  }
  let dy = mvy[pos] - mvy[pos - step]
  dy < -3 || dy > 3
}

///|
/// `rv34_set_deblock_coef`.
fn Rv34State::set_deblock_coef(self : Rv34State) -> Int {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return 0
  }
  let b8 = self.b8_stride
  let midx = self.mv_pos0()
  let mut hmvmask = 0
  let mut vmvmask = 0
  for jj in 0..<2 {
    for i in 0..<2 {
      let p = midx + jj * b8 + i
      if rv34_mv_diff_gt3(cur.mv0x, cur.mv0y, p, 1) {
        vmvmask = vmvmask | (0x11 << (jj * 8 + i * 2))
      }
      if (jj != 0 || self.mb_y != 0) &&
        rv34_mv_diff_gt3(cur.mv0x, cur.mv0y, p, b8) {
        hmvmask = hmvmask | (0x03 << (jj * 8 + i * 2))
      }
    }
  }
  if self.first_slice_line {
    hmvmask = hmvmask & 0xFFF0
  }
  if self.mb_x == 0 {
    vmvmask = vmvmask & 0xEEEE
  }
  if self.rv30 {
    vmvmask = vmvmask | ((vmvmask & 0x4444) >> 1)
    hmvmask = hmvmask | ((hmvmask & 0x0F00) >> 4)
    let mb_pos = self.mb_pos()
    if self.mb_x != 0 {
      self.deblock_coefs[mb_pos - 1] = self.deblock_coefs[mb_pos - 1] |
        ((vmvmask & 0x1111) << 3)
    }
    if !self.first_slice_line {
      self.deblock_coefs[mb_pos - self.mb_stride] = self.deblock_coefs[mb_pos -
      self.mb_stride] |
        ((hmvmask & 0xF) << 12)
    }
  }
  (hmvmask | vmvmask) & 0xFFFF
}
