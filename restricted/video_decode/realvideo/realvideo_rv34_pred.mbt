///|
/// Intra prediction for the RealVideo RV30 / RV40 decoder port: the H.264
/// prediction subset used by FFmpeg's `rv34.c`, including the RV40 specific
/// modes.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/h264pred.c`,
/// `libavcodec/h264pred_template.c` (4x4, 8x8 and 16x16 predictors;
/// 4x4 modes 0..14, 8x8 modes DC/HOR/VERT/PLANE/DC edge and 16x16 modes
/// including the RV40 plane and RV40 8x8 DC variants) and the adjusted
/// `rv34_pred_4x4_block` / `adjust_pred16` helpers of
/// `libavcodec/rv34.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2003 Michael Niedermayer <michaelni@gmx.at>,
/// Copyright (c) 2003-2011 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
fn rv34_clip8(v : Int) -> Int {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
/// Write one 4x4 predicted block. `tr` holds the four top-right samples
/// (t4..t7), either read from the frame or replicated from t3.
fn rv34_pred_4x4(
  buf : Array[Int],
  dst : Int,
  stride : Int,
  mode : Int,
  tr : Array[Int],
) -> Unit {
  let lt = buf[dst - stride - 1]
  let t0 = buf[dst - stride]
  let t1 = buf[dst - stride + 1]
  let t2 = buf[dst - stride + 2]
  let t3 = buf[dst - stride + 3]
  let t4 = tr[0]
  let t5 = tr[1]
  let t6 = tr[2]
  let t7 = tr[3]
  let l0 = buf[dst - 1]
  let l1 = buf[dst - 1 + stride]
  let l2 = buf[dst - 1 + 2 * stride]
  let l3 = buf[dst - 1 + 3 * stride]
  if mode == 0 {
    // VERT_PRED
    for y in 0..<4 {
      let r = dst + y * stride
      buf[r] = t0
      buf[r + 1] = t1
      buf[r + 2] = t2
      buf[r + 3] = t3
    }
  } else if mode == 1 {
    // HOR_PRED
    let ls = [l0, l1, l2, l3]
    for y in 0..<4 {
      let r = dst + y * stride
      let v = ls[y]
      buf[r] = v
      buf[r + 1] = v
      buf[r + 2] = v
      buf[r + 3] = v
    }
  } else if mode == 2 {
    // DC_PRED
    let dc = (t0 + t1 + t2 + t3 + l0 + l1 + l2 + l3 + 4) >> 3
    for y in 0..<4 {
      let r = dst + y * stride
      buf[r] = dc
      buf[r + 1] = dc
      buf[r + 2] = dc
      buf[r + 3] = dc
    }
  } else if mode == 3 || mode == 12 {
    // DIAG_DOWN_LEFT_PRED (RV40) and its nodown variant
    let m4 = if mode == 12 { l3 } else { buf[dst - 1 + 4 * stride] }
    let m5 = if mode == 12 { l3 } else { buf[dst - 1 + 5 * stride] }
    let m6 = if mode == 12 { l3 } else { buf[dst - 1 + 6 * stride] }
    let m7 = if mode == 12 { l3 } else { buf[dst - 1 + 7 * stride] }
    let a0 = (t0 + t2 + 2 * t1 + 2 + l0 + l2 + 2 * l1 + 2) >> 3
    let a1 = (t1 + t3 + 2 * t2 + 2 + l1 + l3 + 2 * l2 + 2) >> 3
    let a2 = (t2 + t4 + 2 * t3 + 2 + l2 + m4 + 2 * l3 + 2) >> 3
    let a3 = (t3 + t5 + 2 * t4 + 2 + l3 + m5 + 2 * m4 + 2) >> 3
    let a4 = (t4 + t6 + 2 * t5 + 2 + m4 + m6 + 2 * m5 + 2) >> 3
    let a5 = (t5 + t7 + 2 * t6 + 2 + m5 + m7 + 2 * m6 + 2) >> 3
    let a6 = (t6 + t7 + 1 + m6 + m7 + 1) >> 2
    buf[dst] = a0
    buf[dst + 1] = a1
    buf[dst + stride] = a1
    buf[dst + 2] = a2
    buf[dst + stride + 1] = a2
    buf[dst + 2 * stride] = a2
    buf[dst + 3] = a3
    buf[dst + stride + 2] = a3
    buf[dst + 2 * stride + 1] = a3
    buf[dst + 3 * stride] = a3
    buf[dst + stride + 3] = a4
    buf[dst + 2 * stride + 2] = a4
    buf[dst + 3 * stride + 1] = a4
    buf[dst + 2 * stride + 3] = a5
    buf[dst + 3 * stride + 2] = a5
    buf[dst + 3 * stride + 3] = a6
  } else if mode == 4 {
    // DIAG_DOWN_RIGHT_PRED
    let b0 = (l3 + 2 * l2 + l1 + 2) >> 2
    let b1 = (l2 + 2 * l1 + l0 + 2) >> 2
    let b2 = (l1 + 2 * l0 + lt + 2) >> 2
    let b3 = (l0 + 2 * lt + t0 + 2) >> 2
    let b4 = (lt + 2 * t0 + t1 + 2) >> 2
    let b5 = (t0 + 2 * t1 + t2 + 2) >> 2
    let b6 = (t1 + 2 * t2 + t3 + 2) >> 2
    buf[dst + 3 * stride] = b0
    buf[dst + 2 * stride] = b1
    buf[dst + 3 * stride + 1] = b1
    buf[dst + stride] = b2
    buf[dst + 2 * stride + 1] = b2
    buf[dst + 3 * stride + 2] = b2
    buf[dst] = b3
    buf[dst + stride + 1] = b3
    buf[dst + 2 * stride + 2] = b3
    buf[dst + 3 * stride + 3] = b3
    buf[dst + 1] = b4
    buf[dst + stride + 2] = b4
    buf[dst + 2 * stride + 3] = b4
    buf[dst + 2] = b5
    buf[dst + stride + 3] = b5
    buf[dst + 3] = b6
  } else if mode == 5 {
    // VERT_RIGHT_PRED
    let c0 = (lt + t0 + 1) >> 1
    let c1 = (t0 + t1 + 1) >> 1
    let c2 = (t1 + t2 + 1) >> 1
    let c3 = (t2 + t3 + 1) >> 1
    let d0 = (l0 + 2 * lt + t0 + 2) >> 2
    let d1 = (lt + 2 * t0 + t1 + 2) >> 2
    let d2 = (t0 + 2 * t1 + t2 + 2) >> 2
    let d3 = (t1 + 2 * t2 + t3 + 2) >> 2
    buf[dst] = c0
    buf[dst + 2 * stride + 1] = c0
    buf[dst + 1] = c1
    buf[dst + 2 * stride + 2] = c1
    buf[dst + 2] = c2
    buf[dst + 2 * stride + 3] = c2
    buf[dst + 3] = c3
    buf[dst + stride] = d0
    buf[dst + 3 * stride + 1] = d0
    buf[dst + stride + 1] = d1
    buf[dst + 3 * stride + 2] = d1
    buf[dst + stride + 2] = d2
    buf[dst + 3 * stride + 3] = d2
    buf[dst + stride + 3] = d3
    buf[dst + 2 * stride] = (lt + 2 * l0 + l1 + 2) >> 2
    buf[dst + 3 * stride] = (l0 + 2 * l1 + l2 + 2) >> 2
  } else if mode == 6 {
    // HOR_DOWN_PRED
    buf[dst] = (lt + l0 + 1) >> 1
    buf[dst + stride + 2] = (lt + l0 + 1) >> 1
    buf[dst + 1] = (l0 + 2 * lt + t0 + 2) >> 2
    buf[dst + stride + 3] = (l0 + 2 * lt + t0 + 2) >> 2
    buf[dst + 2] = (lt + 2 * t0 + t1 + 2) >> 2
    buf[dst + 3] = (t0 + 2 * t1 + t2 + 2) >> 2
    buf[dst + stride] = (l0 + l1 + 1) >> 1
    buf[dst + 2 * stride + 2] = (l0 + l1 + 1) >> 1
    buf[dst + stride + 1] = (lt + 2 * l0 + l1 + 2) >> 2
    buf[dst + 2 * stride + 3] = (lt + 2 * l0 + l1 + 2) >> 2
    buf[dst + 2 * stride] = (l1 + l2 + 1) >> 1
    buf[dst + 3 * stride + 2] = (l1 + l2 + 1) >> 1
    buf[dst + 2 * stride + 1] = (l0 + 2 * l1 + l2 + 2) >> 2
    buf[dst + 3 * stride + 3] = (l0 + 2 * l1 + l2 + 2) >> 2
    buf[dst + 3 * stride] = (l2 + l3 + 1) >> 1
    buf[dst + 3 * stride + 1] = (l1 + 2 * l2 + l3 + 2) >> 2
  } else if mode == 7 || mode == 14 {
    // VERT_LEFT_PRED (RV40) and its nodown variant
    let l4m = if mode == 14 { l3 } else { buf[dst - 1 + 4 * stride] }
    let g0 = (2 * t0 + 2 * t1 + l1 + 2 * l2 + l3 + 4) >> 3
    let g5 = (t0 + 2 * t1 + t2 + l2 + 2 * l3 + l4m + 4) >> 3
    buf[dst] = g0
    buf[dst + 1] = (t1 + t2 + 1) >> 1
    buf[dst + 2 * stride] = (t1 + t2 + 1) >> 1
    buf[dst + 2] = (t2 + t3 + 1) >> 1
    buf[dst + 2 * stride + 1] = (t2 + t3 + 1) >> 1
    buf[dst + 3] = (t3 + t4 + 1) >> 1
    buf[dst + 2 * stride + 2] = (t3 + t4 + 1) >> 1
    buf[dst + 2 * stride + 3] = (t4 + t5 + 1) >> 1
    buf[dst + stride] = g5
    buf[dst + stride + 1] = (t1 + 2 * t2 + t3 + 2) >> 2
    buf[dst + 3 * stride] = (t1 + 2 * t2 + t3 + 2) >> 2
    buf[dst + stride + 2] = (t2 + 2 * t3 + t4 + 2) >> 2
    buf[dst + 3 * stride + 1] = (t2 + 2 * t3 + t4 + 2) >> 2
    buf[dst + stride + 3] = (t3 + 2 * t4 + t5 + 2) >> 2
    buf[dst + 3 * stride + 2] = (t3 + 2 * t4 + t5 + 2) >> 2
    buf[dst + 3 * stride + 3] = (t4 + 2 * t5 + t6 + 2) >> 2
  } else if mode == 8 || mode == 13 {
    // HOR_UP_PRED (RV40) and its nodown variant
    let l4m = if mode == 13 { l3 } else { buf[dst - 1 + 4 * stride] }
    let l5m = if mode == 13 { l3 } else { buf[dst - 1 + 5 * stride] }
    let l6m = if mode == 13 { l3 } else { buf[dst - 1 + 6 * stride] }
    buf[dst] = (t1 + 2 * t2 + t3 + 2 * l0 + 2 * l1 + 4) >> 3
    buf[dst + 1] = (t2 + 2 * t3 + t4 + l0 + 2 * l1 + l2 + 4) >> 3
    buf[dst + 2] = (t3 + 2 * t4 + t5 + 2 * l1 + 2 * l2 + 4) >> 3
    buf[dst + stride] = (t3 + 2 * t4 + t5 + 2 * l1 + 2 * l2 + 4) >> 3
    buf[dst + 3] = (t4 + 2 * t5 + t6 + l1 + 2 * l2 + l3 + 4) >> 3
    buf[dst + stride + 1] = (t4 + 2 * t5 + t6 + l1 + 2 * l2 + l3 + 4) >> 3
    buf[dst + 2 * stride] = (t5 + 2 * t6 + t7 + 2 * l2 + 2 * l3 + 4) >> 3
    buf[dst + stride + 2] = (t5 + 2 * t6 + t7 + 2 * l2 + 2 * l3 + 4) >> 3
    buf[dst + 3 * stride] = (t6 + 3 * t7 + l2 + 3 * l3 + 4) >> 3
    buf[dst + stride + 3] = (t6 + 3 * t7 + l2 + 3 * l3 + 4) >> 3
    buf[dst + 2 * stride + 3] = (l3 + 2 * l4m + l5m + 2) >> 2
    buf[dst + 3 * stride + 1] = (l3 + 2 * l4m + l5m + 2) >> 2
    buf[dst + 3 * stride] = (t6 + t7 + l3 + l4m + 2) >> 2
    buf[dst + 2 * stride + 2] = (t6 + t7 + l3 + l4m + 2) >> 2
    buf[dst + 3 * stride + 2] = (l4m + l5m + 1) >> 1
    buf[dst + 3 * stride + 3] = (l4m + 2 * l5m + l6m + 2) >> 2
  } else if mode == 9 {
    // LEFT_DC_PRED
    let dc = (l0 + l1 + l2 + l3 + 2) >> 2
    for y in 0..<4 {
      let r = dst + y * stride
      buf[r] = dc
      buf[r + 1] = dc
      buf[r + 2] = dc
      buf[r + 3] = dc
    }
  } else if mode == 10 {
    // TOP_DC_PRED
    let dc = (t0 + t1 + t2 + t3 + 2) >> 2
    for y in 0..<4 {
      let r = dst + y * stride
      buf[r] = dc
      buf[r + 1] = dc
      buf[r + 2] = dc
      buf[r + 3] = dc
    }
  } else {
    // DC_128_PRED
    for y in 0..<4 {
      let r = dst + y * stride
      buf[r] = 128
      buf[r + 1] = 128
      buf[r + 2] = 128
      buf[r + 3] = 128
    }
  }
}

///|
/// `rv34_pred_4x4_block`: adjust the intra type for missing neighbours and
/// run the 4x4 predictor.
fn rv34_pred_4x4_block(
  buf : Array[Int],
  dst : Int,
  stride : Int,
  itype : Int,
  up : Int,
  left : Int,
  down : Int,
  right : Int,
) -> Unit {
  let up_b = up != 0
  let left_b = left != 0
  let down_b = down != 0
  let right_b = right != 0
  let mut t = itype
  if !up_b && !left_b {
    t = 11
  } else if !up_b {
    if t == 0 {
      t = 1
    }
    if t == 2 {
      t = 9
    }
  } else if !left_b {
    if t == 1 {
      t = 0
    }
    if t == 2 {
      t = 10
    }
    if t == 3 {
      t = 12
    }
  }
  if !down_b {
    if t == 3 {
      t = 12
    }
    if t == 8 {
      t = 13
    }
    if t == 7 {
      t = 14
    }
  }
  let tr = Array::make(4, 0)
  if !right_b && up_b {
    let v = buf[dst - stride + 3]
    tr[0] = v
    tr[1] = v
    tr[2] = v
    tr[3] = v
  } else {
    tr[0] = buf[dst - stride + 4]
    tr[1] = buf[dst - stride + 5]
    tr[2] = buf[dst - stride + 6]
    tr[3] = buf[dst - stride + 7]
  }
  rv34_pred_4x4(buf, dst, stride, t, tr)
}

///|
/// `adjust_pred16`: adjust a 16x16 intra type for missing neighbours.
fn rv34_adjust_pred16_mbr(itype : Int, up : Int, left : Int) -> Int {
  let up_b = up != 0
  let left_b = left != 0
  let mut t = itype
  if !up_b && !left_b {
    t = 6
  } else if !up_b {
    if t == 3 {
      t = 1
    }
    if t == 2 {
      t = 1
    }
    if t == 0 {
      t = 4
    }
  } else if !left_b {
    if t == 3 {
      t = 2
    }
    if t == 1 {
      t = 2
    }
    if t == 0 {
      t = 5
    }
  }
  t
}

///|
/// 8x8 chroma prediction (RV40 variants: all DC modes average the whole
/// 8x8 edge).
fn rv34_pred8x8(
  buf : Array[Int],
  dst : Int,
  stride : Int,
  mode : Int,
) -> Unit {
  if mode == 0 {
    // DC_PRED8x8 (RV40)
    let mut sum = 0
    for i in 0..<4 {
      sum = sum +
        buf[dst - 1 + i * stride] +
        buf[dst + i - stride] +
        buf[dst + 4 + i - stride] +
        buf[dst - 1 + (i + 4) * stride]
    }
    let dc = (sum + 8) >> 4
    for y in 0..<8 {
      let r = dst + y * stride
      for x in 0..<8 {
        buf[r + x] = dc
      }
    }
  } else if mode == 1 {
    // HOR_PRED8x8
    for y in 0..<8 {
      let r = dst + y * stride
      let v = buf[dst - 1 + y * stride]
      for x in 0..<8 {
        buf[r + x] = v
      }
    }
  } else if mode == 2 {
    // VERT_PRED8x8
    for y in 0..<8 {
      let r = dst + y * stride
      for x in 0..<8 {
        buf[r + x] = buf[dst - stride + x]
      }
    }
  } else if mode == 3 {
    // PLANE_PRED8x8 (generic H.264 8x8 plane)
    let src0 = dst - stride + 3
    let mut h = buf[src0 + 1] - buf[src0 - 1]
    let mut v = buf[dst + 4 * stride - 1] - buf[dst + 2 * stride - 1]
    let mut s1 = 4
    let mut s2 = 2
    for k in 2..=4 {
      s1 += 1
      s2 -= 1
      h = h + k * (buf[src0 + k] - buf[src0 - k])
      v = v + k * (buf[dst + s1 * stride - 1] - buf[dst + s2 * stride - 1])
    }
    let hh = (17 * h + 16) >> 5
    let vv = (17 * v + 16) >> 5
    let mut a = 16 * (buf[dst + 7 * stride - 1] + buf[dst - stride + 7] + 1) -
      3 * (vv + hh)
    for y in 0..<8 {
      let b = a
      let r = dst + y * stride
      for x in 0..<8 {
        buf[r + x] = rv34_clip8((b + x * hh) >> 5)
      }
      a += vv
    }
  } else if mode == 4 {
    // LEFT_DC_PRED8x8 (RV40)
    let mut sum = 0
    for i in 0..<8 {
      sum += buf[dst - 1 + i * stride]
    }
    let dc = (sum + 4) >> 3
    for y in 0..<8 {
      let r = dst + y * stride
      for x in 0..<8 {
        buf[r + x] = dc
      }
    }
  } else if mode == 5 {
    // TOP_DC_PRED8x8 (RV40)
    let mut sum = 0
    for i in 0..<8 {
      sum += buf[dst + i - stride]
    }
    let dc = (sum + 4) >> 3
    for y in 0..<8 {
      let r = dst + y * stride
      for x in 0..<8 {
        buf[r + x] = dc
      }
    }
  } else {
    // DC_128_PRED8x8
    for y in 0..<8 {
      let r = dst + y * stride
      for x in 0..<8 {
        buf[r + x] = 128
      }
    }
  }
}

///|
/// 16x16 luma prediction with the RV40 plane rounding.
fn rv34_pred16x16(
  buf : Array[Int],
  dst : Int,
  stride : Int,
  mode : Int,
) -> Unit {
  if mode == 0 {
    // DC_PRED8x8
    let mut dc = 0
    for i in 0..<16 {
      dc += buf[dst - 1 + i * stride]
    }
    for i in 0..<16 {
      dc += buf[dst + i - stride]
    }
    let v = (dc + 16) >> 5
    for y in 0..<16 {
      let r = dst + y * stride
      for x in 0..<16 {
        buf[r + x] = v
      }
    }
  } else if mode == 1 {
    // HOR_PRED8x8
    for y in 0..<16 {
      let r = dst + y * stride
      let v = buf[dst - 1 + y * stride]
      for x in 0..<16 {
        buf[r + x] = v
      }
    }
  } else if mode == 2 {
    // VERT_PRED8x8
    for y in 0..<16 {
      let r = dst + y * stride
      for x in 0..<16 {
        buf[r + x] = buf[dst - stride + x]
      }
    }
  } else if mode == 3 {
    // PLANE_PRED8x8 (RV40)
    let mut h = buf[dst - stride + 8] - buf[dst - stride + 6]
    let mut v = buf[dst + 8 * stride - 1] - buf[dst + 6 * stride - 1]
    for k in 2..=8 {
      h = h +
        k * (buf[dst - stride + 7 + k] - buf[dst - stride + 7 - k])
      v = v +
        k *
        (buf[dst + (7 + k) * stride - 1] - buf[dst + (7 - k) * stride - 1])
    }
    let hh = (h + (h >> 2)) >> 4
    let vv = (v + (v >> 2)) >> 4
    let mut a = 16 * (buf[dst + 15 * stride - 1] + buf[dst - stride + 15] + 1) -
      7 * (vv + hh)
    for y in 0..<16 {
      let b = a
      let r = dst + y * stride
      for x in 0..<16 {
        buf[r + x] = rv34_clip8((b + x * hh) >> 5)
      }
      a += vv
    }
  } else if mode == 4 {
    // LEFT_DC_PRED8x8
    let mut dc = 0
    for i in 0..<16 {
      dc += buf[dst - 1 + i * stride]
    }
    let v = (dc + 8) >> 4
    for y in 0..<16 {
      let r = dst + y * stride
      for x in 0..<16 {
        buf[r + x] = v
      }
    }
  } else if mode == 5 {
    // TOP_DC_PRED8x8
    let mut dc = 0
    for i in 0..<16 {
      dc += buf[dst + i - stride]
    }
    let v = (dc + 8) >> 4
    for y in 0..<16 {
      let r = dst + y * stride
      for x in 0..<16 {
        buf[r + x] = v
      }
    }
  } else {
    // DC_128_PRED8x8
    for y in 0..<16 {
      let r = dst + y * stride
      for x in 0..<16 {
        buf[r + x] = 128
      }
    }
  }
}
