///|
/// Motion compensation, IDCT placement and loop filter for the RealVideo
/// RV10 / RV20 decoder port.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/mpegvideo_motion.c`,
/// `libavcodec/hpeldsp.c`, `libavcodec/hpel_template.c`,
/// `libavcodec/h263.c`, `libavcodec/h263dsp.c` and `libavcodec/rv10.c`
/// (the RV10/RV20 paths of `libavcodec/mpegvideo_dec.c` and
/// `libavcodec/mpegvideo_unquantize.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001, 2002 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
fn rv_idct_put_at(
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  @shared.ff_simple_idct_put_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = tmp[r * 8 + x]
    }
  }
}

///|
fn rv_idct_add_at(
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  for r in 0..<8 {
    for x in 0..<8 {
      tmp[r * 8 + x] = plane[off + r * stride + x]
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = tmp[r * 8 + x]
    }
  }
}

///|
fn rv_get_clamped(
  src : Array[Int32],
  stride : Int,
  w : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Int {
  let cx = rv_clip_int(x, 0, w - 1)
  let cy = rv_clip_int(y, 0, h - 1)
  src[cy * stride + cx].to_int()
}

///|
/// Half-pel motion compensation block. `mode`: 0 = put with rounding,
/// 1 = put without rounding, 2 = average with the destination (`avg_pixels`
/// always interpolates with rounding first).
fn rv_mc_block(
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
  mode : Int,
) -> Unit {
  let rnd_half = if mode == 1 { 0 } else { 1 }
  let rnd_diag = if mode == 1 { 1 } else { 2 }
  for r in 0..<h {
    for c in 0..<w {
      let x0 = sx + c
      let y0 = sy + r
      let v = match dxy {
        0 => rv_get_clamped(src, src_stride, src_w, src_h, x0, y0)
        1 =>
          (
            rv_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            rv_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0) +
            rnd_half
          ) >>
          1
        2 =>
          (
            rv_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            rv_get_clamped(src, src_stride, src_w, src_h, x0, y0 + 1) +
            rnd_half
          ) >>
          1
        _ =>
          (
            rv_get_clamped(src, src_stride, src_w, src_h, x0, y0) +
            rv_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0) +
            rv_get_clamped(src, src_stride, src_w, src_h, x0, y0 + 1) +
            rv_get_clamped(src, src_stride, src_w, src_h, x0 + 1, y0 + 1) +
            rnd_diag
          ) >>
          2
      }
      let idx = (dy + r) * dst_stride + dx + c
      if mode == 2 {
        let old = dst[idx].to_int()
        dst[idx] = (old + v + 1) >> 1
      } else {
        dst[idx] = v
      }
    }
  }
}

///|
fn RvState::mc_into(
  self : RvState,
  ref_pic : RvPic,
  mv_x : Int,
  mv_y : Int,
  mode : Int,
) -> Unit {
  let cur = match self.cur {
    Some(p) => p
    None => return
  }
  let src_x = self.mb_x * 16 + (mv_x >> 1)
  let src_y = self.mb_y * 16 + (mv_y >> 1)
  let dxy = ((mv_y & 1) << 1) | (mv_x & 1)
  let uvsrc_x = src_x >> 1
  let uvsrc_y = src_y >> 1
  let uvdxy = dxy | (mv_y & 2) | ((mv_x & 2) >> 1)
  rv_mc_block(
    ref_pic.y, self.y_stride, self.y_stride, self.mb_height * 16, cur.y,
    self.y_stride, self.mb_x * 16, self.mb_y * 16, src_x, src_y, 16, 16, dxy,
    mode,
  )
  rv_mc_block(
    ref_pic.u, self.c_stride, self.c_stride, self.mb_height * 8, cur.u,
    self.c_stride, self.mb_x * 8, self.mb_y * 8, uvsrc_x, uvsrc_y, 8, 8, uvdxy,
    mode,
  )
  rv_mc_block(
    ref_pic.v, self.c_stride, self.c_stride, self.mb_height * 8, cur.v,
    self.c_stride, self.mb_x * 8, self.mb_y * 8, uvsrc_x, uvsrc_y, 8, 8, uvdxy,
    mode,
  )
}

///|
fn rv_h_loop_filter(
  src : Array[Int32],
  base : Int,
  stride : Int,
  qscale : Int,
) -> Unit {
  let strength = rv_loop_filter_strength[qscale]
  for y in 0..<8 {
    let off = base + y * stride
    let p0 = src[off - 2].to_int()
    let mut p1 = src[off - 1].to_int()
    let mut p2 = src[off].to_int()
    let p3 = src[off + 1].to_int()
    let d = (p0 - p3 + 4 * (p2 - p1)) / 8
    let d1 = if d < -2 * strength {
      0
    } else if d < -strength {
      -2 * strength - d
    } else if d < strength {
      d
    } else if d < 2 * strength {
      2 * strength - d
    } else {
      0
    }
    p1 += d1
    p2 -= d1
    if (p1 & 256) != 0 {
      p1 = if p1 < 0 { 0 } else { 255 }
    }
    if (p2 & 256) != 0 {
      p2 = if p2 < 0 { 0 } else { 255 }
    }
    src[off - 1] = p1
    src[off] = p2
    let ad1 = (if d1 < 0 { -d1 } else { d1 }) >> 1
    let d2 = rv_clip_int((p0 - p3) / 4, -ad1, ad1)
    src[off - 2] = p0 - d2
    src[off + 1] = p3 + d2
  }
}

///|
fn rv_v_loop_filter(
  src : Array[Int32],
  base : Int,
  stride : Int,
  qscale : Int,
) -> Unit {
  let strength = rv_loop_filter_strength[qscale]
  for x in 0..<8 {
    let off = base + x
    let p0 = src[off - 2 * stride].to_int()
    let mut p1 = src[off - stride].to_int()
    let mut p2 = src[off].to_int()
    let p3 = src[off + stride].to_int()
    let d = (p0 - p3 + 4 * (p2 - p1)) / 8
    let d1 = if d < -2 * strength {
      0
    } else if d < -strength {
      -2 * strength - d
    } else if d < strength {
      d
    } else if d < 2 * strength {
      2 * strength - d
    } else {
      0
    }
    p1 += d1
    p2 -= d1
    if (p1 & 256) != 0 {
      p1 = if p1 < 0 { 0 } else { 255 }
    }
    if (p2 & 256) != 0 {
      p2 = if p2 < 0 { 0 } else { 255 }
    }
    src[off - stride] = p1
    src[off] = p2
    let ad1 = (if d1 < 0 { -d1 } else { d1 }) >> 1
    let d2 = rv_clip_int((p0 - p3) / 4, -ad1, ad1)
    src[off - 2 * stride] = p0 - d2
    src[off + stride] = p3 + d2
  }
}

///|
fn RvState::loop_filter_mb(self : RvState) -> Unit {
  let cur = match self.cur {
    Some(p) => p
    None => return
  }
  let mb_x = self.mb_x
  let mb_y = self.mb_y
  let stride = self.y_stride
  let uvstride = self.c_stride
  let dest_y = mb_y * 16 * stride + mb_x * 16
  let dest_cb = mb_y * 8 * uvstride + mb_x * 8
  let dest_cr = mb_y * 8 * uvstride + mb_x * 8
  let mb_stride = self.mb_width
  let xy = mb_y * mb_stride + mb_x
  let skip = self.mb_skip
  let qtab = self.mb_qscale
  let qp_c = if !skip[xy] {
    let q = self.qscale
    rv_v_loop_filter(cur.y, dest_y + 8 * stride, stride, q)
    rv_v_loop_filter(cur.y, dest_y + 8 * stride + 8, stride, q)
    q
  } else {
    0
  }
  if mb_y > 0 {
    let qp_tt = if skip[xy - mb_stride] {
      0
    } else {
      qtab[xy - mb_stride]
    }
    let qp_tc = if qp_c != 0 { qp_c } else { qp_tt }
    if qp_tc != 0 {
      let chroma_qp = rv_chroma_qscale_table[qp_tc]
      rv_v_loop_filter(cur.y, dest_y, stride, qp_tc)
      rv_v_loop_filter(cur.y, dest_y + 8, stride, qp_tc)
      rv_v_loop_filter(cur.u, dest_cb, uvstride, chroma_qp)
      rv_v_loop_filter(cur.v, dest_cr, uvstride, chroma_qp)
    }
    if qp_tt != 0 {
      rv_h_loop_filter(cur.y, dest_y - 8 * stride + 8, stride, qp_tt)
    }
    if mb_x > 0 {
      let qp_dt = if qp_tt != 0 || skip[xy - 1 - mb_stride] {
        qp_tt
      } else {
        qtab[xy - 1 - mb_stride]
      }
      if qp_dt != 0 {
        let chroma_qp = rv_chroma_qscale_table[qp_dt]
        rv_h_loop_filter(cur.y, dest_y - 8 * stride, stride, qp_dt)
        rv_h_loop_filter(cur.u, dest_cb - 8 * uvstride, uvstride, chroma_qp)
        rv_h_loop_filter(cur.v, dest_cr - 8 * uvstride, uvstride, chroma_qp)
      }
    }
  }
  if qp_c != 0 {
    rv_h_loop_filter(cur.y, dest_y + 8, stride, qp_c)
    if mb_y + 1 == self.mb_height {
      rv_h_loop_filter(cur.y, dest_y + 8 * stride + 8, stride, qp_c)
    }
  }
  if mb_x > 0 {
    let qp_lc = if qp_c != 0 || skip[xy - 1] {
      qp_c
    } else {
      qtab[xy - 1]
    }
    if qp_lc != 0 {
      rv_h_loop_filter(cur.y, dest_y, stride, qp_lc)
      if mb_y + 1 == self.mb_height {
        let chroma_qp = rv_chroma_qscale_table[qp_lc]
        rv_h_loop_filter(cur.y, dest_y + 8 * stride, stride, qp_lc)
        rv_h_loop_filter(cur.u, dest_cb, uvstride, chroma_qp)
        rv_h_loop_filter(cur.v, dest_cr, uvstride, chroma_qp)
      }
    }
  }
}
