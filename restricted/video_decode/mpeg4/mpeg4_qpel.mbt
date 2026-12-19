///|
/// Quarter-pel motion compensation DSP of MPEG-4 Part 2 Visual, ported from
/// FFmpeg 9.0.3 `libavcodec/qpeldsp.c` (`mpeg4_qpel{8,16}_{h,v}_lowpass`
/// and the `QPEL_MC` templates) and `libavcodec/mpegvideo_motion.c`
/// (`qpel_motion`, `apply_8x8` and the qpel chroma derivation).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-18.

///|
/// Reflect a filter tap index into the valid 0..w range of a w+1 pixel
/// source patch, matching the boundary handling of FFmpeg's
/// `mpeg4_qpel*_lowpass` macros (reflection about -0.5 and w+0.5).
fn m4_qpel_reflect(k : Int, w : Int) -> Int {
  if k < 0 {
    -1 - k
  } else if k > w {
    2 * w + 1 - k
  } else {
    k
  }
}

///|
fn m4_qpel_clip(v : Int) -> Int {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
fn m4_qpel_h_sum(
  patch : Array[Int],
  pw : Int,
  w : Int,
  row : Int,
  x : Int,
) -> Int {
  let base = row * pw
  let s0 = patch[base + m4_qpel_reflect(x, w)]
  let s1 = patch[base + m4_qpel_reflect(x + 1, w)]
  let s2 = patch[base + m4_qpel_reflect(x - 1, w)]
  let s3 = patch[base + m4_qpel_reflect(x + 2, w)]
  let s4 = patch[base + m4_qpel_reflect(x - 2, w)]
  let s5 = patch[base + m4_qpel_reflect(x + 3, w)]
  let s6 = patch[base + m4_qpel_reflect(x - 3, w)]
  let s7 = patch[base + m4_qpel_reflect(x + 4, w)]
  (s0 + s1) * 20 - (s2 + s3) * 6 + (s4 + s5) * 3 - (s6 + s7)
}

///|
fn m4_qpel_v_sum(
  rows : Array[Int],
  w : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Int {
  let s0 = rows[m4_qpel_reflect(y, h) * w + x]
  let s1 = rows[m4_qpel_reflect(y + 1, h) * w + x]
  let s2 = rows[m4_qpel_reflect(y - 1, h) * w + x]
  let s3 = rows[m4_qpel_reflect(y + 2, h) * w + x]
  let s4 = rows[m4_qpel_reflect(y - 2, h) * w + x]
  let s5 = rows[m4_qpel_reflect(y + 3, h) * w + x]
  let s6 = rows[m4_qpel_reflect(y - 3, h) * w + x]
  let s7 = rows[m4_qpel_reflect(y + 4, h) * w + x]
  (s0 + s1) * 20 - (s2 + s3) * 6 + (s4 + s5) * 3 - (s6 + s7)
}

///|
/// Quarter-pel compensate one w x h block (w == h == 8 or 16). `dxy` is
/// `((dy_frac) << 2) | dx_frac` with each fraction in 0..3, matching the
/// FFmpeg `qpix_op[w == 8][dxy]` lookup. `avg` averages into the existing
/// destination (bidirectional prediction); `no_rounding` selects the
/// `put_no_rnd_qpel` rounding rules.
fn m4_qpel_mc(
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
  let pw = w + 1
  let ph = h + 1
  let patch = Array::make(pw * ph, 0)
  for j in 0..<ph {
    for i in 0..<pw {
      patch[j * pw + i] = m4_get_clamped(
        src, src_stride, src_w, src_h, sx + i, sy + j,
      )
    }
  }
  let rnd = if no_rounding { 15 } else { 16 }
  let l2 = if no_rounding { 0 } else { 1 }
  let xf = dxy & 3
  let yf = (dxy >> 2) & 3

  let xb = Array::make(w * ph, 0)
  if xf == 0 {
    for j in 0..<ph {
      for i in 0..<w {
        xb[j * w + i] = patch[j * pw + i]
      }
    }
  } else {
    for j in 0..<ph {
      for i in 0..<w {
        let hv = m4_qpel_clip((m4_qpel_h_sum(patch, pw, w, j, i) + rnd) >> 5)
        let v = if xf == 2 {
          hv
        } else if xf == 1 {
          (patch[j * pw + i] + hv + l2) >> 1
        } else {
          (patch[j * pw + i + 1] + hv + l2) >> 1
        }
        xb[j * w + i] = v
      }
    }
  }
  if yf == 0 {
    for j in 0..<h {
      for i in 0..<w {
        let v = xb[j * w + i]
        let di = (dy + j) * dst_stride + dx + i
        dst[di] = if avg {
          (dst[di].to_int() + v + 1) >> 1
        } else {
          v
        }
      }
    }
  } else {
    for j in 0..<h {
      for i in 0..<w {
        let vv = m4_qpel_clip((m4_qpel_v_sum(xb, w, h, i, j) + rnd) >> 5)
        let v = if yf == 2 {
          vv
        } else if yf == 1 {
          (xb[j * w + i] + vv + l2) >> 1
        } else {
          (xb[(j + 1) * w + i] + vv + l2) >> 1
        }
        let di = (dy + j) * dst_stride + dx + i
        dst[di] = if avg {
          (dst[di].to_int() + v + 1) >> 1
        } else {
          v
        }
      }
    }
  }
}

///|
/// Quarter-pel motion compensation for one macroblock, mirroring FFmpeg's
/// `qpel_motion` (16x16) and `apply_8x8` (8x8) including the chroma vector
/// derivation. Called from `Mpeg4Decoder::mc_dir` when the VOL has
/// `quarter_sample` set.
fn Mpeg4Decoder::mc_dir_qpel(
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
      let dxy = ((my & 3) << 2) | (mx & 3)
      let src_x = self.mb_x * 16 + (mx >> 2) + (i & 1) * 8
      let src_y = self.mb_y * 16 + (my >> 2) + (i >> 1) * 8
      let dx = self.mb_x * 16 + (i & 1) * 8
      let dy = self.mb_y * 16 + (i >> 1) * 8
      m4_qpel_mc(
        srcpic.y, srcpic.y_stride, yw, yh, pic.y, pic.y_stride, dx, dy,
        src_x, src_y, 8, 8, dxy, avg, no_rounding,
      )
      sum_x += mx / 2
      sum_y += my / 2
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
    let dxy = ((my & 3) << 2) | (mx & 3)
    let src_x = self.mb_x * 16 + (mx >> 2)
    let src_y = self.mb_y * 16 + (my >> 2)
    let dx = self.mb_x * 16
    let dy = self.mb_y * 16
    m4_qpel_mc(
      srcpic.y, srcpic.y_stride, yw, yh, pic.y, pic.y_stride, dx, dy,
      src_x, src_y, 16, 16, dxy, avg, no_rounding,
    )
    let cmx0 = mx / 2
    let cmy0 = my / 2
    let cmx = (cmx0 >> 1) | (cmx0 & 1)
    let cmy = (cmy0 >> 1) | (cmy0 & 1)
    let uvdxy = (cmx & 1) | ((cmy & 1) << 1)
    let uvsrc_x = self.mb_x * 8 + (cmx >> 1)
    let uvsrc_y = self.mb_y * 8 + (cmy >> 1)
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
