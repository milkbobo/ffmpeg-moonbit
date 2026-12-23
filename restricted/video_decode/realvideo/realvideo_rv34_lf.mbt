///|
/// Loop filters of the RealVideo RV30 / RV40 decoder port: RV30 weak loop
/// filter and RV40 adaptive deblocking (strength detection, weak and strong
/// filters, macroblock/edge selection).
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv30.c` (`rv30_weak_loop_filter`,
/// `rv30_loop_filter`), `libavcodec/rv40.c` (`rv40_adaptive_loop_filter`,
/// `rv40_loop_filter`) and `libavcodec/rv40dsp.c` (weak/strong loop
/// filters and strength).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Konstantin Shishkov,
/// Copyright (c) 2008 Konstantin Shishkov.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
fn rv34_abs(x : Int) -> Int {
  if x < 0 {
    -x
  } else {
    x
  }
}

///|
fn rv_not(x : Int) -> Int {
  x ^ -1
}

///|
fn rv34_clip_sym(x : Int, lim : Int) -> Int {
  if x < -lim {
    -lim
  } else if x > lim {
    lim
  } else {
    x
  }
}

///|
fn rv34_clip(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// `rv30_weak_loop_filter`.
fn rv30_weak_lf(
  buf : Array[Int],
  off : Int,
  step : Int,
  stride : Int,
  lim : Int,
) -> Unit {
  let mut p = off
  for _i in 0..<4 {
    let diff0 = ((buf[p - 2 * step] - buf[p + step]) -
      4 * (buf[p - step] - buf[p])) >>
      3
    let diff = rv34_clip(diff0, -lim, lim)
    buf[p - step] = rv34_clip8(buf[p - step] + diff)
    buf[p] = rv34_clip8(buf[p] - diff)
    p += stride
  }
}

///|
/// RV40 loop filter strength detection. Returns `(strong, filter_p1,
/// filter_q1)`.
fn rv40_lf_strength(
  buf : Array[Int],
  off : Int,
  step : Int,
  strsp : Int,
  beta : Int,
  beta2 : Int,
  edge : Int,
) -> (Int, Int, Int) {
  let mut sum_p1p0 = 0
  let mut sum_q1q0 = 0
  for i in 0..<4 {
    let p = off + i * strsp
    sum_p1p0 += buf[p - 2 * step] - buf[p - step]
    sum_q1q0 += buf[p + step] - buf[p]
  }
  let p1 = if rv34_abs(sum_p1p0) < (beta << 2) { 1 } else { 0 }
  let q1 = if rv34_abs(sum_q1q0) < (beta << 2) { 1 } else { 0 }
  if p1 == 0 && q1 == 0 {
    return (0, p1, q1)
  }
  if edge == 0 {
    return (0, p1, q1)
  }
  let mut sum_p1p2 = 0
  let mut sum_q1q2 = 0
  for i in 0..<4 {
    let p = off + i * strsp
    sum_p1p2 += buf[p - 2 * step] - buf[p - 3 * step]
    sum_q1q2 += buf[p + step] - buf[p + 2 * step]
  }
  let strong0 = p1 != 0 && rv34_abs(sum_p1p2) < beta2
  let strong1 = q1 != 0 && rv34_abs(sum_q1q2) < beta2
  let strong = if strong0 && strong1 { 1 } else { 0 }
  (strong, p1, q1)
}

///|
/// `rv40_weak_loop_filter`.
fn rv40_lf_weak(
  buf : Array[Int],
  off : Int,
  step : Int,
  strsp : Int,
  filter_p1 : Int,
  filter_q1 : Int,
  alpha : Int,
  beta : Int,
  lim_p0q0 : Int,
  lim_q1 : Int,
  lim_p1 : Int,
) -> Unit {
  for i in 0..<4 {
    let p = off + i * strsp
    let p1p0 = buf[p - 2 * step] - buf[p - step]
    let q1q0 = buf[p + step] - buf[p]
    let p1p2 = buf[p - 2 * step] - buf[p - 3 * step]
    let q1q2 = buf[p + step] - buf[p + 2 * step]
    let t = buf[p] - buf[p - step]
    if t == 0 {
      continue
    }
    let u = (alpha * rv34_abs(t)) >> 7
    let lim_u = 3 - (if filter_p1 != 0 && filter_q1 != 0 { 1 } else { 0 })
    if u > lim_u {
      continue
    }
    let mut tt = t << 2
    if filter_p1 != 0 && filter_q1 != 0 {
      tt += buf[p - 2 * step] - buf[p + step]
    }
    let diff = rv34_clip_sym((tt + 4) >> 3, lim_p0q0)
    buf[p - step] = rv34_clip8(buf[p - step] + diff)
    buf[p] = rv34_clip8(buf[p] - diff)
    if filter_p1 != 0 && rv34_abs(p1p2) <= beta {
      let t2 = (p1p0 + p1p2 - diff) >> 1
      buf[p - 2 * step] = rv34_clip8(
        buf[p - 2 * step] - rv34_clip_sym(t2, lim_p1),
      )
    }
    if filter_q1 != 0 && rv34_abs(q1q2) <= beta {
      let t2 = (q1q0 + q1q2 + diff) >> 1
      buf[p + step] = rv34_clip8(
        buf[p + step] - rv34_clip_sym(t2, lim_q1),
      )
    }
  }
}

///|
/// `rv40_strong_loop_filter`.
fn rv40_lf_strong(
  buf : Array[Int],
  off : Int,
  step : Int,
  strsp : Int,
  alpha : Int,
  lims : Int,
  dmode : Int,
  chroma : Int,
) -> Unit {
  for i in 0..<4 {
    let p = off + i * strsp
    let t = buf[p] - buf[p - step]
    if t == 0 {
      continue
    }
    let sflag = (alpha * rv34_abs(t)) >> 7
    if sflag > 1 {
      continue
    }
    let dith_l = rv40_dither_l[dmode + i]
    let dith_r = rv40_dither_r[dmode + i]
    let mut p0 = (25 * buf[p - 3 * step] +
      26 * buf[p - 2 * step] +
      26 * buf[p - step] +
      26 * buf[p] +
      25 * buf[p + step] +
      dith_l) >>
      7
    let mut q0 = (25 * buf[p - 2 * step] +
      26 * buf[p - step] +
      26 * buf[p] +
      26 * buf[p + step] +
      25 * buf[p + 2 * step] +
      dith_r) >>
      7
    if sflag != 0 {
      p0 = rv34_clip(p0, buf[p - step] - lims, buf[p - step] + lims)
      q0 = rv34_clip(q0, buf[p] - lims, buf[p] + lims)
    }
    let mut p1 = (25 * buf[p - 4 * step] +
      26 * buf[p - 3 * step] +
      26 * buf[p - 2 * step] +
      26 * p0 +
      25 * buf[p] +
      dith_l) >>
      7
    let mut q1 = (25 * buf[p - step] +
      26 * q0 +
      26 * buf[p + step] +
      26 * buf[p + 2 * step] +
      25 * buf[p + 3 * step] +
      dith_r) >>
      7
    if sflag != 0 {
      p1 = rv34_clip(p1, buf[p - 2 * step] - lims, buf[p - 2 * step] + lims)
      q1 = rv34_clip(q1, buf[p + step] - lims, buf[p + step] + lims)
    }
    buf[p - 2 * step] = p1
    buf[p - step] = p0
    buf[p] = q0
    buf[p + step] = q1
    if chroma == 0 {
      buf[p - 3 * step] = (25 * buf[p - step] +
        26 * buf[p - 2 * step] +
        51 * buf[p - 3 * step] +
        26 * buf[p - 4 * step] +
        64) >>
        7
      buf[p + 2 * step] = (25 * buf[p] +
        26 * buf[p + step] +
        51 * buf[p + 2 * step] +
        26 * buf[p + 3 * step] +
        64) >>
        7
    }
  }
}

///|
/// `rv40_adaptive_loop_filter`.
fn rv40_adaptive_lf(
  buf : Array[Int],
  off : Int,
  stride : Int,
  dmode : Int,
  lim_q1 : Int,
  lim_p1 : Int,
  alpha : Int,
  beta : Int,
  beta2 : Int,
  chroma : Int,
  edge : Int,
  dir : Int,
) -> Unit {
  let step = if dir == 0 { stride } else { 1 }
  let strsp = if dir == 0 { 1 } else { stride }
  let (strong, fp1, fq1) = rv40_lf_strength(
    buf, off, step, strsp, beta, beta2, edge,
  )
  let lims = fp1 + fq1 + ((lim_q1 + lim_p1) >> 1) + 1
  if strong != 0 {
    rv40_lf_strong(buf, off, step, strsp, alpha, lims, dmode, chroma)
  } else if fp1 != 0 && fq1 != 0 {
    rv40_lf_weak(buf, off, step, strsp, 1, 1, alpha, beta, lims, lim_q1, lim_p1)
  } else if fp1 != 0 || fq1 != 0 {
    rv40_lf_weak(
      buf, off, step, strsp, fp1, fq1, alpha, beta, lims >> 1, lim_q1 >> 1,
      lim_p1 >> 1,
    )
  }
}

///|
/// `rv30_loop_filter`.
fn Rv34State::rv30_loop_filter(self : Rv34State, row : Int) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let mb_w = self.mb_width
  let ys = self.y_stride
  let uvs = self.uv_stride
  let mut mb_pos = self.mb_border + row * self.mb_stride
  for _x in 0..<mb_w {
    let mbtype = cur.mb_type[mb_pos]
    if rv34_is_intra(mbtype) || rv34_is_separate_dc(mbtype) {
      self.deblock_coefs[mb_pos] = 0xFFFF
    }
    if rv34_is_intra(mbtype) {
      self.cbp_chroma[mb_pos] = 0xFF
    }
    mb_pos += 1
  }
  // vertical edges
  mb_pos = self.mb_border + row * self.mb_stride
  for mb_x in 0..<mb_w {
    let cur_lim = rv30_loop_filt_lim[cur.qscale_table[mb_pos]]
    let mut left_lim = 0
    if mb_x != 0 {
      left_lim = rv30_loop_filt_lim[cur.qscale_table[mb_pos - 1]]
    }
    let i_start = if mb_x == 0 { 1 } else { 0 }
    for jj in 0..<4 {
      let j = jj * 4
      for i in i_start..<4 {
        let ij = i + j
        let mut loc_lim = 0
        if (self.deblock_coefs[mb_pos] & (1 << ij)) != 0 {
          loc_lim = cur_lim
        } else if i == 0 &&
          (self.deblock_coefs[mb_pos - 1] & (1 << (ij + 3))) != 0 {
          loc_lim = left_lim
        } else if i != 0 &&
          (self.deblock_coefs[mb_pos] & (1 << (ij - 1))) != 0 {
          loc_lim = cur_lim
        }
        if loc_lim != 0 {
          let yoff = self.y_origin + (row * 16 + j) * ys + mb_x * 16 + i * 4
          rv30_weak_lf(cur.y, yoff, 1, ys, loc_lim)
        }
      }
    }
    for k in 0..<2 {
      let cur_cbp = (self.cbp_chroma[mb_pos] >> (k * 4)) & 0xF
      let left_cbp = if mb_x != 0 {
        (self.cbp_chroma[mb_pos - 1] >> (k * 4)) & 0xF
      } else {
        0
      }
      let plane = if k == 0 { cur.u } else { cur.v }
      for jj in 0..<2 {
        let j = jj * 4
        for i in i_start..<2 {
          let ij = i + (j >> 1)
          let mut loc_lim = 0
          if (cur_cbp & (1 << ij)) != 0 {
            loc_lim = cur_lim
          } else if i == 0 && (left_cbp & (1 << (ij + 1))) != 0 {
            loc_lim = left_lim
          } else if i != 0 && (cur_cbp & (1 << (ij - 1))) != 0 {
            loc_lim = cur_lim
          }
          if loc_lim != 0 {
            let coff = self.uv_origin + (row * 8 + j) * uvs + mb_x * 8 + i * 4
            rv30_weak_lf(plane, coff, 1, uvs, loc_lim)
          }
        }
      }
    }
    mb_pos += 1
  }
  // horizontal edges
  mb_pos = self.mb_border + row * self.mb_stride
  for mb_x in 0..<mb_w {
    let cur_lim = rv30_loop_filt_lim[cur.qscale_table[mb_pos]]
    let mut top_lim = 0
    if row != 0 {
      top_lim = rv30_loop_filt_lim[cur.qscale_table[mb_pos - self.mb_stride]]
    }
    let jb_start = if row == 0 { 1 } else { 0 }
    for jb in jb_start..<4 {
      let j = jb * 4
      for i in 0..<4 {
        let ij = i + j
        let mut loc_lim = 0
        if (self.deblock_coefs[mb_pos] & (1 << ij)) != 0 {
          loc_lim = cur_lim
        } else if j == 0 &&
          (self.deblock_coefs[mb_pos - self.mb_stride] & (1 << (ij + 12))) !=
          0 {
          loc_lim = top_lim
        } else if j != 0 &&
          (self.deblock_coefs[mb_pos] & (1 << (ij - 4))) != 0 {
          loc_lim = cur_lim
        }
        if loc_lim != 0 {
          let yoff = self.y_origin + (row * 16 + j) * ys + mb_x * 16 + i * 4
          rv30_weak_lf(cur.y, yoff, ys, 1, loc_lim)
        }
      }
    }
    for k in 0..<2 {
      let cur_cbp = (self.cbp_chroma[mb_pos] >> (k * 4)) & 0xF
      let top_cbp = if row != 0 {
        (self.cbp_chroma[mb_pos - self.mb_stride] >> (k * 4)) & 0xF
      } else {
        0
      }
      let plane = if k == 0 { cur.u } else { cur.v }
      for jj in jb_start..<2 {
        let j = jj * 4
        for i in 0..<2 {
          let ij = i + (j >> 1)
          let mut loc_lim = 0
          if (self.cbp_chroma[mb_pos] & (1 << ij)) != 0 {
            loc_lim = cur_lim
          } else if j == 0 && (top_cbp & (1 << (ij + 2))) != 0 {
            loc_lim = top_lim
          } else if j != 0 && (cur_cbp & (1 << (ij - 2))) != 0 {
            loc_lim = cur_lim
          }
          if loc_lim != 0 {
            let coff = self.uv_origin + (row * 8 + j) * uvs + mb_x * 8 + i * 4
            rv30_weak_lf(plane, coff, uvs, 1, loc_lim)
          }
        }
      }
    }
    mb_pos += 1
  }
}

///|
/// `rv40_loop_filter`.
fn Rv34State::rv40_loop_filter(self : Rv34State, row : Int) -> Unit {
  let cur = match self.cur_pic {
    Some(p) => p
    None => return
  }
  let mb_w = self.mb_width
  let mb_h = self.mb_height
  let ys = self.y_stride
  let uvs = self.uv_stride
  let mut mb_pos = self.mb_border + row * self.mb_stride
  for _x in 0..<mb_w {
    let mbtype = cur.mb_type[mb_pos]
    if rv34_is_intra(mbtype) || rv34_is_separate_dc(mbtype) {
      self.cbp_luma[mb_pos] = 0xFFFF
      self.deblock_coefs[mb_pos] = 0xFFFF
    }
    if rv34_is_intra(mbtype) {
      self.cbp_chroma[mb_pos] = 0xFF
    }
    mb_pos += 1
  }
  let nb_x = [0, 0, -1, 0]
  let nb_y = [0, -1, 0, 1]
  let mask_cur = 0x0001
  let mask_right = 0x0008
  let mask_bottom = 0x0010
  let mask_top = 0x1000
  let mask_y_top_row = 0x000F
  let mask_y_last_row = 0xF000
  let mask_y_left_col = 0x1111
  let mask_y_right_col = 0x8888
  let mask_c_top_row = 0x0003
  let mask_c_last_row = 0x000C
  let mask_c_left_col = 0x0005
  let mask_c_right_col = 0x000A
  mb_pos = self.mb_border + row * self.mb_stride
  for mb_x in 0..<mb_w {
    let q = cur.qscale_table[mb_pos]
    let alpha = rv40_alpha_tab[q]
    let beta = rv40_beta_tab[q]
    let beta_c = beta * 3
    let beta_y = beta * 3 +
      (if self.width * self.height <= 176 * 144 { beta } else { 0 })
    let avail = [
      1,
      if row != 0 { 1 } else { 0 },
      if mb_x != 0 { 1 } else { 0 },
      if row < mb_h - 1 { 1 } else { 0 },
    ]
    let mvmasks = Array::make(4, 0)
    let mbtype = Array::make(4, 0)
    let cbp = Array::make(4, 0)
    let uvcbp = Array::make(8, 0)
    let mb_strong = Array::make(4, 0)
    let clip = Array::make(4, 0)
    for i in 0..<4 {
      if avail[i] != 0 {
        let pos = mb_pos + nb_x[i] + nb_y[i] * self.mb_stride
        mvmasks[i] = self.deblock_coefs[pos]
        mbtype[i] = cur.mb_type[pos]
        cbp[i] = self.cbp_luma[pos]
        uvcbp[i * 2] = self.cbp_chroma[pos] & 0xF
        uvcbp[i * 2 + 1] = (self.cbp_chroma[pos] >> 4) & 0xF
      } else {
        mvmasks[i] = 0
        mbtype[i] = mbtype[0]
        cbp[i] = 0
        uvcbp[i * 2] = 0
        uvcbp[i * 2 + 1] = 0
      }
      mb_strong[i] = if rv34_is_intra(mbtype[i]) ||
        rv34_is_separate_dc(mbtype[i]) {
        1
      } else {
        0
      }
      clip[i] = rv40_filter_clip_tbl[(mb_strong[i] + 1) * 32 + q]
    }
    let y_to_deblock = mvmasks[0] | (mvmasks[3] << 16)
    let mut y_h_deblock = y_to_deblock |
      ((cbp[0] << 4) & rv_not(mask_y_top_row)) |
      ((cbp[1] & mask_y_last_row) >> 12)
    let mut y_v_deblock = y_to_deblock |
      ((cbp[0] << 1) & rv_not(mask_y_left_col)) |
      ((cbp[2] & mask_y_right_col) >> 3)
    if mb_x == 0 {
      y_v_deblock = y_v_deblock & rv_not(mask_y_left_col)
    }
    if row == 0 {
      y_h_deblock = y_h_deblock & rv_not(mask_y_top_row)
    }
    if row == mb_h - 1 || (mb_strong[0] | mb_strong[3]) != 0 {
      y_h_deblock = y_h_deblock & rv_not(mask_y_top_row << 16)
    }
    let c_to_deblock = Array::make(2, 0)
    let c_v_deblock = Array::make(2, 0)
    let c_h_deblock = Array::make(2, 0)
    for i in 0..<2 {
      c_to_deblock[i] = (uvcbp[3 * 2 + i] << 4) | uvcbp[i]
      c_v_deblock[i] = c_to_deblock[i] |
        ((uvcbp[i] << 1) & rv_not(mask_c_left_col)) |
        ((uvcbp[2 * 2 + i] & mask_c_right_col) >> 1)
      c_h_deblock[i] = c_to_deblock[i] |
        ((uvcbp[1 * 2 + i] & mask_c_last_row) >> 2) |
        (uvcbp[i] << 2)
      if mb_x == 0 {
        c_v_deblock[i] = c_v_deblock[i] & rv_not(mask_c_left_col)
      }
      if row == 0 {
        c_h_deblock[i] = c_h_deblock[i] & rv_not(mask_c_top_row)
      }
      if row == mb_h - 1 || (mb_strong[0] | mb_strong[3]) != 0 {
        c_h_deblock[i] = c_h_deblock[i] & rv_not(mask_c_top_row << 4)
      }
    }
    for jj in 0..<4 {
      let j = jj * 4
      for i in 0..<4 {
        let ij = i + j
        let clip_cur = if (y_to_deblock & (mask_cur << ij)) != 0 {
          clip[0]
        } else {
          0
        }
        let dither = if j != 0 { ij } else { i * 4 }
        let yoff = self.y_origin + (row * 16 + j) * ys + mb_x * 16 + i * 4
        if (y_h_deblock & (mask_bottom << ij)) != 0 {
          let clip_bot = if (y_to_deblock & (mask_bottom << ij)) != 0 {
            clip[0]
          } else {
            0
          }
          rv40_adaptive_lf(
            cur.y, yoff + 4 * ys, ys, dither, clip_bot, clip_cur, alpha, beta,
            beta_y, 0, 0, 0,
          )
        }
        if (y_v_deblock & (mask_cur << ij)) != 0 &&
          (i != 0 || (mb_strong[0] | mb_strong[2]) == 0) {
          let clip_left = if i == 0 {
            if (mvmasks[2] & (mask_right << j)) != 0 {
              clip[2]
            } else {
              0
            }
          } else {
            if (y_to_deblock & (mask_cur << (ij - 1))) != 0 {
              clip[0]
            } else {
              0
            }
          }
          rv40_adaptive_lf(
            cur.y, yoff, ys, dither, clip_cur, clip_left, alpha, beta, beta_y, 0,
            0, 1,
          )
        }
        if j == 0 && (y_h_deblock & (mask_cur << i)) != 0 &&
          (mb_strong[0] | mb_strong[1]) != 0 {
          let clip_top = if (mvmasks[1] & (mask_top << i)) != 0 {
            clip[1]
          } else {
            0
          }
          rv40_adaptive_lf(
            cur.y, yoff, ys, dither, clip_cur, clip_top, alpha, beta, beta_y, 0,
            1, 0,
          )
        }
        if (y_v_deblock & (mask_cur << ij)) != 0 && i == 0 &&
          (mb_strong[0] | mb_strong[2]) != 0 {
          let clip_left = if (mvmasks[2] & (mask_right << j)) != 0 {
            clip[2]
          } else {
            0
          }
          rv40_adaptive_lf(
            cur.y, yoff, ys, dither, clip_cur, clip_left, alpha, beta, beta_y, 0,
            1, 1,
          )
        }
      }
    }
    for k in 0..<2 {
      let plane = if k == 0 { cur.u } else { cur.v }
      for jj in 0..<2 {
        for i in 0..<2 {
          let ij = i + jj * 2
          let coff = self.uv_origin +
            (row * 8 + jj * 4) * uvs +
            mb_x * 8 +
            i * 4
          let clip_cur = if (c_to_deblock[k] & (mask_cur << ij)) != 0 {
            clip[0]
          } else {
            0
          }
          if (c_h_deblock[k] & (mask_cur << (ij + 2))) != 0 {
            let clip_bot = if (c_to_deblock[k] & (mask_cur << (ij + 2))) != 0 {
              clip[0]
            } else {
              0
            }
            rv40_adaptive_lf(
              plane, coff + 4 * uvs, uvs, i * 8, clip_bot, clip_cur, alpha, beta,
              beta_c, 1, 0, 0,
            )
          }
          if (c_v_deblock[k] & (mask_cur << ij)) != 0 &&
            (i != 0 || (mb_strong[0] | mb_strong[2]) == 0) {
            let clip_left = if i == 0 {
              if (uvcbp[2 * 2 + k] & (mask_cur << (2 * jj + 1))) != 0 {
                clip[2]
              } else {
                0
              }
            } else {
              if (c_to_deblock[k] & (mask_cur << (ij - 1))) != 0 {
                clip[0]
              } else {
                0
              }
            }
            rv40_adaptive_lf(
              plane, coff, uvs, jj * 8, clip_cur, clip_left, alpha, beta, beta_c,
              1, 0, 1,
            )
          }
          if jj == 0 && (c_h_deblock[k] & (mask_cur << ij)) != 0 &&
            (mb_strong[0] | mb_strong[1]) != 0 {
            let clip_top = if (uvcbp[1 * 2 + k] & (mask_cur << (ij + 2))) != 0 {
              clip[1]
            } else {
              0
            }
            rv40_adaptive_lf(
              plane, coff, uvs, i * 8, clip_cur, clip_top, alpha, beta, beta_c,
              1, 1, 0,
            )
          }
          if (c_v_deblock[k] & (mask_cur << ij)) != 0 && i == 0 &&
            (mb_strong[0] | mb_strong[2]) != 0 {
            let clip_left = if (uvcbp[2 * 2 + k] &
              (mask_cur << (2 * jj + 1))) !=
              0 {
              clip[2]
            } else {
              0
            }
            rv40_adaptive_lf(
              plane, coff, uvs, jj * 8, clip_cur, clip_left, alpha, beta, beta_c,
              1, 1, 1,
            )
          }
        }
      }
    }
    mb_pos += 1
  }
}

///|
/// Dispatch to the RV30 or RV40 loop filter for one macroblock row.
fn Rv34State::apply_loop_filter(self : Rv34State, row : Int) -> Unit {
  if self.rv30 {
    self.rv30_loop_filter(row)
  } else {
    self.rv40_loop_filter(row)
  }
}
