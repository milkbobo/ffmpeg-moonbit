///|
/// DSP routines of the RealVideo RV30 / RV40 decoder port: inverse
/// transforms, luma and chroma motion compensation (RV30 third-pel, RV40
/// quarter-pel and chroma bias), weighted prediction and edge emulation.
///
/// Ported from FFmpeg 9.0.3 `libavcodec/rv34dsp.c`,
/// `libavcodec/rv30dsp.c`, `libavcodec/rv40dsp.c`,
/// `libavcodec/h264qpel_template.c` (mc00/mc20/mc02),
/// `libavcodec/h264chroma_template.c` and
/// `libavcodec/videodsp_template.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2007 Mike Melanson, Konstantin Shishkov,
/// Copyright (c) 2007 Konstantin Shishkov,
/// Copyright (c) 2008 Konstantin Shishkov,
/// Copyright (c) 2011 Janne Grunau,
/// Copyright (c) 2003-2010 Michael Niedermayer <michaelni@gmx.at>,
/// Copyright (c) 2000, 2001 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>,
/// Copyright (c) 2002-2012 Michael Niedermayer,
/// Copyright (C) 2012 Ronald S. Bultje.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
/// `rv34_row_transform`: 1D row transform shared by all RV34 transform
/// variants.
fn rv34_row_transform(temp : Array[Int], block : Array[Int]) -> Unit {
  for i in 0..<4 {
    let z0 = 13 * (block[i] + block[i + 8])
    let z1 = 13 * (block[i] - block[i + 8])
    let z2 = 7 * block[i + 4] - 17 * block[i + 12]
    let z3 = 17 * block[i + 4] + 7 * block[i + 12]
    temp[4 * i] = z0 + z3
    temp[4 * i + 1] = z1 + z2
    temp[4 * i + 2] = z1 - z2
    temp[4 * i + 3] = z0 - z3
  }
}

///|
/// `rv34_idct_add_c`: inverse transform plus sample reconstruction; clears
/// the block afterwards.
fn rv34_idct_add(
  buf : Array[Int],
  dst : Int,
  stride : Int,
  block : Array[Int],
) -> Unit {
  let temp = Array::make(16, 0)
  rv34_row_transform(temp, block)
  for i in 0..<16 {
    block[i] = 0
  }
  for i in 0..<4 {
    let z0 = 13 * (temp[i] + temp[8 + i]) + 0x200
    let z1 = 13 * (temp[i] - temp[8 + i]) + 0x200
    let z2 = 7 * temp[4 + i] - 17 * temp[12 + i]
    let z3 = 17 * temp[4 + i] + 7 * temp[12 + i]
    let r = dst + i * stride
    buf[r] = rv34_clip8(buf[r] + ((z0 + z3) >> 10))
    buf[r + 1] = rv34_clip8(buf[r + 1] + ((z1 + z2) >> 10))
    buf[r + 2] = rv34_clip8(buf[r + 2] + ((z1 - z2) >> 10))
    buf[r + 3] = rv34_clip8(buf[r + 3] + ((z0 - z3) >> 10))
  }
}

///|
/// `rv34_inv_transform_noround_c`: transform used for the separately coded
/// DC block of 16x16 intra / mix macroblocks.
fn rv34_inv_transform_noround(block : Array[Int]) -> Unit {
  let temp = Array::make(16, 0)
  rv34_row_transform(temp, block)
  for i in 0..<4 {
    let z0 = 39 * (temp[i] + temp[8 + i])
    let z1 = 39 * (temp[i] - temp[8 + i])
    let z2 = 21 * temp[4 + i] - 51 * temp[12 + i]
    let z3 = 51 * temp[4 + i] + 21 * temp[12 + i]
    block[i * 4] = rv_i16((z0 + z3) >> 11)
    block[i * 4 + 1] = rv_i16((z1 + z2) >> 11)
    block[i * 4 + 2] = rv_i16((z1 - z2) >> 11)
    block[i * 4 + 3] = rv_i16((z0 - z3) >> 11)
  }
}

///|
/// `rv34_idct_dc_add_c`: add a DC-only block to the destination.
fn rv34_idct_dc_add(
  buf : Array[Int],
  dst : Int,
  stride : Int,
  dc : Int,
) -> Unit {
  let d = (13 * 13 * dc + 0x200) >> 10
  for y in 0..<4 {
    let r = dst + y * stride
    for x in 0..<4 {
      buf[r + x] = rv34_clip8(buf[r + x] + d)
    }
  }
}

///|
/// `rv34_inv_transform_dc_noround_c`: DC-only inverse transform filling a
/// 4x4 block with the scaled DC value.
fn rv34_inv_transform_dc_noround(block : Array[Int]) -> Unit {
  let dc = rv_i16((13 * 13 * 3 * block[0]) >> 11)
  for i in 0..<16 {
    block[i] = dc
  }
}

///|
/// Straight copy or rounded average of a `w` x `h` block.
fn rv_mc_copy(
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  w : Int,
  h : Int,
  put : Bool,
) -> Unit {
  for y in 0..<h {
    let srow = soff + y * stride
    let drow = doff + y * stride
    if put {
      for x in 0..<w {
        dst[drow + x] = src[srow + x]
      }
    } else {
      for x in 0..<w {
        dst[drow + x] = (dst[drow + x] + src[srow + x] + 1) >> 1
      }
    }
  }
}

///|
/// H.264 quarter-pel horizontal 6-tap filter (`put/avg_h264_qpel*_h_lowpass`).
fn rv_h264_h_lowpass(
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  w : Int,
  h : Int,
  put : Bool,
) -> Unit {
  for y in 0..<h {
    let srow = soff + y * stride
    let drow = doff + y * stride
    for x in 0..<w {
      let v = 20 * (src[srow + x] + src[srow + x + 1]) -
        5 * (src[srow + x - 1] + src[srow + x + 2]) +
        (src[srow + x - 2] + src[srow + x + 3])
      let val = rv34_clip8((v + 16) >> 5)
      dst[drow + x] = if put { val } else { (dst[drow + x] + val + 1) >> 1 }
    }
  }
}

///|
/// H.264 quarter-pel vertical 6-tap filter.
fn rv_h264_v_lowpass(
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  w : Int,
  h : Int,
  put : Bool,
) -> Unit {
  for y in 0..<h {
    let srow = soff + y * stride
    let drow = doff + y * stride
    for x in 0..<w {
      let p = srow + x
      let v = 20 * (src[p] + src[p + stride]) -
        5 * (src[p - stride] + src[p + 2 * stride]) +
        (src[p - 2 * stride] + src[p + 3 * stride])
      let val = rv34_clip8((v + 16) >> 5)
      dst[drow + x] = if put { val } else { (dst[drow + x] + val + 1) >> 1 }
    }
  }
}

///|
/// RV40 horizontal quarter-pel filter.
fn rv40_h_lowpass(
  dst : Array[Int],
  doff : Int,
  dstride : Int,
  src : Array[Int],
  soff : Int,
  sstride : Int,
  w : Int,
  h : Int,
  c1 : Int,
  c2 : Int,
  shift : Int,
  put : Bool,
) -> Unit {
  let rnd = 1 << (shift - 1)
  for y in 0..<h {
    let srow = soff + y * sstride
    let drow = doff + y * dstride
    for x in 0..<w {
      let v = src[srow + x - 2] + src[srow + x + 3] -
        5 * (src[srow + x - 1] + src[srow + x + 2]) +
        src[srow + x] * c1 + src[srow + x + 1] * c2
      let val = rv34_clip8((v + rnd) >> shift)
      dst[drow + x] = if put { val } else { (dst[drow + x] + val + 1) >> 1 }
    }
  }
}

///|
/// RV40 vertical quarter-pel filter.
fn rv40_v_lowpass(
  dst : Array[Int],
  doff : Int,
  dstride : Int,
  src : Array[Int],
  soff : Int,
  sstride : Int,
  w : Int,
  h : Int,
  c1 : Int,
  c2 : Int,
  shift : Int,
  put : Bool,
) -> Unit {
  let rnd = 1 << (shift - 1)
  for y in 0..<h {
    let srow = soff + y * sstride
    let drow = doff + y * dstride
    for x in 0..<w {
      let p = srow + x
      let v = src[p - 2 * sstride] + src[p + 3 * sstride] -
        5 * (src[p - sstride] + src[p + 2 * sstride]) +
        src[p] * c1 + src[p + sstride] * c2
      let val = rv34_clip8((v + rnd) >> shift)
      dst[drow + x] = if put { val } else { (dst[drow + x] + val + 1) >> 1 }
    }
  }
}

///|
/// Two-stage RV40 quarter-pel filter: horizontal (always put) into a
/// temporary buffer, then vertical with the requested put/avg operation.
fn rv40_mc_twostage(
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  size : Int,
  put : Bool,
  c1h : Int,
  c2h : Int,
  shifth : Int,
  c1v : Int,
  c2v : Int,
  shiftv : Int,
) -> Unit {
  let tmp = Array::make((size + 5) * size, 0)
  rv40_h_lowpass(
    tmp, 0, size, src, soff - 2 * stride, stride, size, size + 5, c1h, c2h, shifth,
    true,
  )
  rv40_v_lowpass(
    dst, doff, stride, tmp, 2 * size, size, size, size, c1v, c2v, shiftv, put,
  )
}

///|
/// RV40 diagonal quarter-pel `mc33`: average of the 2x2 pixel square
/// (`put/avg_pixels*_xy2_8_c`).
fn rv40_mc_xy2(
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  size : Int,
  put : Bool,
) -> Unit {
  for y in 0..<size {
    let srow = soff + y * stride
    let drow = doff + y * stride
    for x in 0..<size {
      let v = (src[srow + x] +
        src[srow + x + 1] +
        src[srow + stride + x] +
        src[srow + stride + x + 1] +
        2) >> 2
      dst[drow + x] = if put { v } else { (dst[drow + x] + v + 1) >> 1 }
    }
  }
}

///|
/// RV40 luma motion compensation dispatch (`put/avg_h264_qpel_pixels_tab`
/// combined with the RV40 filters).
fn rv40_mc_luma(
  put : Bool,
  size : Int,
  dxy : Int,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
) -> Unit {
  if dxy == 0 {
    rv_mc_copy(dst, doff, src, soff, stride, size, size, put)
  } else if dxy == 1 {
    rv40_h_lowpass(dst, doff, stride, src, soff, stride, size, size, 52, 20, 6, put)
  } else if dxy == 2 {
    rv_h264_h_lowpass(dst, doff, src, soff, stride, size, size, put)
  } else if dxy == 3 {
    rv40_h_lowpass(dst, doff, stride, src, soff, stride, size, size, 20, 52, 6, put)
  } else if dxy == 4 {
    rv40_v_lowpass(dst, doff, stride, src, soff, stride, size, size, 52, 20, 6, put)
  } else if dxy == 5 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 52, 20, 6, 52, 20, 6,
    )
  } else if dxy == 6 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 20, 20, 5, 52, 20, 6,
    )
  } else if dxy == 7 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 20, 52, 6, 52, 20, 6,
    )
  } else if dxy == 8 {
    rv_h264_v_lowpass(dst, doff, src, soff, stride, size, size, put)
  } else if dxy == 9 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 52, 20, 6, 20, 20, 5,
    )
  } else if dxy == 10 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 20, 20, 5, 20, 20, 5,
    )
  } else if dxy == 11 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 20, 52, 6, 20, 20, 5,
    )
  } else if dxy == 12 {
    rv40_v_lowpass(dst, doff, stride, src, soff, stride, size, size, 20, 52, 6, put)
  } else if dxy == 13 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 52, 20, 6, 20, 52, 6,
    )
  } else if dxy == 14 {
    rv40_mc_twostage(
      dst, doff, src, soff, stride, size, put, 20, 20, 5, 20, 52, 6,
    )
  } else {
    rv40_mc_xy2(dst, doff, src, soff, stride, size, put)
  }
}

///|
/// RV30 third-pel horizontal lowpass filter.
fn rv30_h_lowpass(
  put : Bool,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  w : Int,
  h : Int,
  c1 : Int,
  c2 : Int,
) -> Unit {
  for y in 0..<h {
    let srow = soff + y * stride
    let drow = doff + y * stride
    for x in 0..<w {
      let v = -(src[srow + x - 1] + src[srow + x + 2]) +
        src[srow + x] * c1 +
        src[srow + x + 1] * c2
      let val = rv34_clip8((v + 8) >> 4)
      dst[drow + x] = if put { val } else { (dst[drow + x] + val + 1) >> 1 }
    }
  }
}

///|
/// RV30 third-pel vertical lowpass filter.
fn rv30_v_lowpass(
  put : Bool,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  w : Int,
  h : Int,
  c1 : Int,
  c2 : Int,
) -> Unit {
  for y in 0..<h {
    let srow = soff + y * stride
    let drow = doff + y * stride
    for x in 0..<w {
      let p = srow + x
      let v = -(src[p - stride] + src[p + 2 * stride]) +
        src[p] * c1 +
        src[p + stride] * c2
      let val = rv34_clip8((v + 8) >> 4)
      dst[drow + x] = if put { val } else { (dst[drow + x] + val + 1) >> 1 }
    }
  }
}

///|
/// RV30 third-pel 2D filters (hv, hhv, hvv, hhvv) selected by `kind`.
fn rv30_hv_lowpass(
  put : Bool,
  kind : Int,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  w : Int,
  h : Int,
) -> Unit {
  for y in 0..<h {
    for x in 0..<w {
      let p = soff + y * stride + x
      let r0 = p - 1
      let rm = r0 - stride
      let r1 = r0 + stride
      let r2 = r0 + 2 * stride
      let v = if kind == 0 {
        // hv
        src[rm] - 12 * src[rm + 1] - 6 * src[rm + 2] + src[rm + 3] +
        -12 * src[r0] + 144 * src[r0 + 1] + 72 * src[r0 + 2] -
        12 * src[r0 + 3] +
        -6 * src[r1] + 72 * src[r1 + 1] + 36 * src[r1 + 2] -
        6 * src[r1 + 3] +
        src[r2] - 12 * src[r2 + 1] - 6 * src[r2 + 2] + src[r2 + 3]
      } else if kind == 1 {
        // hhv
        src[rm] - 6 * src[rm + 1] - 12 * src[rm + 2] + src[rm + 3] +
        -12 * src[r0] + 72 * src[r0 + 1] + 144 * src[r0 + 2] -
        12 * src[r0 + 3] +
        -6 * src[r1] + 36 * src[r1 + 1] + 72 * src[r1 + 2] -
        6 * src[r1 + 3] +
        src[r2] - 6 * src[r2 + 1] - 12 * src[r2 + 2] + src[r2 + 3]
      } else if kind == 2 {
        // hvv
        src[rm] - 12 * src[rm + 1] - 6 * src[rm + 2] + src[rm + 3] +
        -6 * src[r0] + 72 * src[r0 + 1] + 36 * src[r0 + 2] -
        6 * src[r0 + 3] +
        -12 * src[r1] + 144 * src[r1 + 1] + 72 * src[r1 + 2] -
        12 * src[r1 + 3] +
        src[r2] - 12 * src[r2 + 1] - 6 * src[r2 + 2] + src[r2 + 3]
      } else {
        // hhvv
        36 * src[p] + 54 * src[p + 1] + 6 * src[p + 2] +
        54 * src[p + stride] + 81 * src[p + stride + 1] +
        9 * src[p + stride + 2] +
        6 * src[p + 2 * stride] + 9 * src[p + 2 * stride + 1] +
        src[p + 2 * stride + 2]
      }
      let val = rv34_clip8((v + 128) >> 8)
      let d = doff + y * stride + x
      dst[d] = if put { val } else { (dst[d] + val + 1) >> 1 }
    }
  }
}

///|
/// RV30 luma motion compensation dispatch (`put/avg_rv30_tpel*` plus the
/// H.264 copy for dxy 0).
fn rv30_mc_luma(
  put : Bool,
  size : Int,
  dxy : Int,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
) -> Unit {
  if dxy == 0 {
    rv_mc_copy(dst, doff, src, soff, stride, size, size, put)
  } else if dxy == 1 {
    rv30_h_lowpass(put, dst, doff, src, soff, stride, size, size, 12, 6)
  } else if dxy == 2 {
    rv30_h_lowpass(put, dst, doff, src, soff, stride, size, size, 6, 12)
  } else if dxy == 4 {
    rv30_v_lowpass(put, dst, doff, src, soff, stride, size, size, 12, 6)
  } else if dxy == 5 {
    rv30_hv_lowpass(put, 0, dst, doff, src, soff, stride, size, size)
  } else if dxy == 6 {
    rv30_hv_lowpass(put, 1, dst, doff, src, soff, stride, size, size)
  } else if dxy == 8 {
    rv30_v_lowpass(put, dst, doff, src, soff, stride, size, size, 6, 12)
  } else if dxy == 9 {
    rv30_hv_lowpass(put, 2, dst, doff, src, soff, stride, size, size)
  } else if dxy == 10 {
    rv30_hv_lowpass(put, 3, dst, doff, src, soff, stride, size, size)
  } else {
    rv_mc_copy(dst, doff, src, soff, stride, size, size, put)
  }
}

///|
/// H.264 8-bit chroma motion compensation (used by RV30).
fn rv_h264_chroma_mc(
  put : Bool,
  width8 : Bool,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Unit {
  let w = if width8 { 8 } else { 4 }
  let a = (8 - x) * (8 - y)
  let b = x * (8 - y)
  let c = (8 - x) * y
  let d = x * y
  for r in 0..<h {
    let srow = soff + r * stride
    let drow = doff + r * stride
    for i in 0..<w {
      let raw = if d != 0 {
        a * src[srow + i] +
        b * src[srow + i + 1] +
        c * src[srow + stride + i] +
        d * src[srow + stride + i + 1]
      } else if b + c != 0 {
        let e = b + c
        let step = if c != 0 { stride } else { 1 }
        a * src[srow + i] + e * src[srow + step + i]
      } else {
        a * src[srow + i]
      }
      let val = (raw + 32) >> 6
      dst[drow + i] = if put { val } else { (dst[drow + i] + val + 1) >> 1 }
    }
  }
}

///|
/// RV40 chroma motion compensation with the RV40 rounding bias table.
fn rv40_chroma_mc(
  put : Bool,
  width8 : Bool,
  dst : Array[Int],
  doff : Int,
  src : Array[Int],
  soff : Int,
  stride : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Unit {
  let w = if width8 { 8 } else { 4 }
  let a = (8 - x) * (8 - y)
  let b = x * (8 - y)
  let c = (8 - x) * y
  let d = x * y
  let bias = rv40_bias[(y >> 1) * 4 + (x >> 1)]
  for r in 0..<h {
    let srow = soff + r * stride
    let drow = doff + r * stride
    for i in 0..<w {
      let raw = if d != 0 {
        a * src[srow + i] +
        b * src[srow + i + 1] +
        c * src[srow + stride + i] +
        d * src[srow + stride + i + 1] +
        bias
      } else {
        let e = b + c
        let step = if c != 0 { stride } else { 1 }
        a * src[srow + i] + e * src[srow + step + i] + bias
      }
      let val = raw >> 6
      dst[drow + i] = if put { val } else { (dst[drow + i] + val + 1) >> 1 }
    }
  }
}

///|
/// RV40 weighted prediction (`RV40_WEIGHT_FUNC`): blend two temporary
/// predictions into the destination.
fn rv40_weight(
  dst : Array[Int],
  doff : Int,
  src1 : Array[Int],
  off1 : Int,
  src2 : Array[Int],
  off2 : Int,
  w1 : Int,
  w2 : Int,
  stride : Int,
  size : Int,
  scaled : Int,
) -> Unit {
  for y in 0..<size {
    let r1 = off1 + y * stride
    let r2 = off2 + y * stride
    let rd = doff + y * stride
    for x in 0..<size {
      dst[rd + x] = if scaled != 0 {
        (w2 * src1[r1 + x] + w1 * src2[r2 + x] + 0x10) >> 5
      } else {
        (((w2 * src1[r1 + x]) >> 9) +
          ((w1 * src2[r2 + x]) >> 9) +
          0x10) >>
        5
      }
    }
  }
}

///|
/// `emulated_edge_mc`: copy a `block_w` x `block_h` window starting at
/// (src_x, src_y) inside a `w` x `h` frame, clamping out-of-frame samples
/// to the nearest edge pixel.
fn rv34_emulated_edge(
  dst : Array[Int],
  doff : Int,
  dstride : Int,
  src : Array[Int],
  soff : Int,
  sstride : Int,
  block_w : Int,
  block_h : Int,
  src_x : Int,
  src_y : Int,
  w : Int,
  h : Int,
) -> Unit {
  if w == 0 || h == 0 {
    return
  }
  let mut sx = src_x
  let mut sy = src_y
  if sy >= h {
    sy = h - 1
  } else if sy <= -block_h {
    sy = 1 - block_h
  }
  if sx >= w {
    sx = w - 1
  } else if sx <= -block_w {
    sx = 1 - block_w
  }
  let start_y = if -sy > 0 { -sy } else { 0 }
  let start_x = if -sx > 0 { -sx } else { 0 }
  let end_y = if block_h < h - sy { block_h } else { h - sy }
  let end_x = if block_w < w - sx { block_w } else { w - sx }
  for y in 0..<block_h {
    let yy = if y < start_y {
      start_y
    } else if y >= end_y {
      end_y - 1
    } else {
      y
    }
    let srow = soff + (sy + yy) * sstride
    let drow = doff + y * dstride
    for x in 0..<block_w {
      let xx = if x < start_x {
        start_x
      } else if x >= end_x {
        end_x - 1
      } else {
        x
      }
      dst[drow + x] = src[srow + sx + xx]
    }
  }
}
