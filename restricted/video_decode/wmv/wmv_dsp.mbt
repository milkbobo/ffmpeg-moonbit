///|
/// Reconstruction, motion compensation, partial IDCT and loop filter for the
/// MSMPEG4 / WMV decoder port. Follows FFmpeg 9.0.3 `libavcodec/wmv2dec.c`,
/// `libavcodec/mpegvideo_dec.c`, `libavcodec/mpegvideo_motion.c`,
/// `libavcodec/h263.c`, `libavcodec/h263dsp.c`,
/// `libavcodec/simple_idct.c`, `libavcodec/simple_idct_template.c` and
/// `libavcodec/hpel_template.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard,
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// and Copyright (c) 2002 The FFmpeg Project.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let wmv_loop_filter_strength : Array[Int] = [
  0, 1, 1, 2, 2, 3, 3, 4, 4, 4, 5, 5, 6, 6, 7, 7, 7, 8, 8, 8, 9, 9, 9, 10, 10,
  10, 11, 11, 11, 12, 12, 12,
]

///|
let wmv_idct_w1 : Int32 = 22725

///|
let wmv_idct_w2 : Int32 = 21407

///|
let wmv_idct_w3 : Int32 = 19266

///|
let wmv_idct_w4 : Int32 = 16383

///|
let wmv_idct_w5 : Int32 = 12873

///|
let wmv_idct_w6 : Int32 = 8867

///|
let wmv_idct_w7 : Int32 = 4520

///|
fn wmv_i16b(x : Int32) -> Int32 {
  (x << 16) >> 16
}

///|
fn wmv_u32(x : Int32) -> UInt32 {
  x.reinterpret_as_uint()
}

///|
fn wmv_s32(x : UInt32) -> Int32 {
  x.reinterpret_as_int()
}

///|
fn wmv_clip_pixel(x : Int) -> Int32 {
  if x < 0 {
    0
  } else if x > 255 {
    255
  } else {
    x
  }
}

///|
fn WmvDecoder::idct_put_at(
  self : WmvDecoder,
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
fn WmvDecoder::idct_add_at(
  self : WmvDecoder,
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

// ---------------------------------------------------------------------------
// WMV2 8x4 / 4x8 partial IDCTs (simple_idct.c: ff_simple_idct84_add,
// ff_simple_idct48_add)
// ---------------------------------------------------------------------------

///|
/// `idctRowCondDC` for the 8-bit int16 simple IDCT (extra_shift = 0).
fn wmv_abt_idct_row(blk : Array[Int32], base : Int) -> Unit {
  let mut dc_only = true
  for k in 1..<8 {
    if wmv_i16b(blk[base + k]) != 0 {
      dc_only = false
    }
  }
  if dc_only {
    let temp = wmv_i16b(wmv_i16b(blk[base]) << 3)
    for k in 0..<8 {
      blk[base + k] = temp
    }
    return
  }
  let r0 = wmv_i16b(blk[base])
  let r1 = wmv_i16b(blk[base + 1])
  let r2 = wmv_i16b(blk[base + 2])
  let r3 = wmv_i16b(blk[base + 3])
  let r4 = wmv_i16b(blk[base + 4])
  let r5 = wmv_i16b(blk[base + 5])
  let r6 = wmv_i16b(blk[base + 6])
  let r7 = wmv_i16b(blk[base + 7])
  let w1 = wmv_u32(wmv_idct_w1)
  let w2 = wmv_u32(wmv_idct_w2)
  let w3 = wmv_u32(wmv_idct_w3)
  let w4 = wmv_u32(wmv_idct_w4)
  let w5 = wmv_u32(wmv_idct_w5)
  let w6 = wmv_u32(wmv_idct_w6)
  let w7 = wmv_u32(wmv_idct_w7)
  let mw1 = wmv_u32(0 - wmv_idct_w1)
  let mw2 = wmv_u32(0 - wmv_idct_w2)
  let mw4 = wmv_u32(0 - wmv_idct_w4)
  let mw5 = wmv_u32(0 - wmv_idct_w5)
  let mw6 = wmv_u32(0 - wmv_idct_w6)
  let mw7 = wmv_u32(0 - wmv_idct_w7)
  let rnd = wmv_u32(1 << 10)
  let mut a0 = w4 * wmv_u32(r0) + rnd
  let mut a1 = a0
  let mut a2 = a0
  let mut a3 = a0
  a0 = a0 + w2 * wmv_u32(r2)
  a1 = a1 + w6 * wmv_u32(r2)
  a2 = a2 + mw6 * wmv_u32(r2)
  a3 = a3 + mw2 * wmv_u32(r2)
  let mut b0 = w1 * wmv_u32(r1)
  let mut b1 = w3 * wmv_u32(r1)
  let mut b2 = w5 * wmv_u32(r1)
  let mut b3 = w7 * wmv_u32(r1)
  b0 = b0 + w3 * wmv_u32(r3)
  b1 = b1 + mw7 * wmv_u32(r3)
  b2 = b2 + mw1 * wmv_u32(r3)
  b3 = b3 + mw5 * wmv_u32(r3)
  if (r4 | r5 | r6 | r7) != 0 {
    a0 = a0 + w4 * wmv_u32(r4) + w6 * wmv_u32(r6)
    a1 = a1 + mw4 * wmv_u32(r4) - w2 * wmv_u32(r6)
    a2 = a2 + mw4 * wmv_u32(r4) + w2 * wmv_u32(r6)
    a3 = a3 + w4 * wmv_u32(r4) - w6 * wmv_u32(r6)
    b0 = b0 + w5 * wmv_u32(r5) + w7 * wmv_u32(r7)
    b1 = b1 + mw1 * wmv_u32(r5) + mw5 * wmv_u32(r7)
    b2 = b2 + w7 * wmv_u32(r5) + w3 * wmv_u32(r7)
    b3 = b3 + w3 * wmv_u32(r5) + mw1 * wmv_u32(r7)
  }
  blk[base + 0] = wmv_i16b(wmv_s32(a0 + b0) >> 11)
  blk[base + 7] = wmv_i16b(wmv_s32(a0 - b0) >> 11)
  blk[base + 1] = wmv_i16b(wmv_s32(a1 + b1) >> 11)
  blk[base + 6] = wmv_i16b(wmv_s32(a1 - b1) >> 11)
  blk[base + 2] = wmv_i16b(wmv_s32(a2 + b2) >> 11)
  blk[base + 5] = wmv_i16b(wmv_s32(a2 - b2) >> 11)
  blk[base + 3] = wmv_i16b(wmv_s32(a3 + b3) >> 11)
  blk[base + 4] = wmv_i16b(wmv_s32(a3 - b3) >> 11)
}

///|
/// Full 8-point column pass adding onto `dest` (`idctSparseColAdd_int16_8bit`).
fn wmv_abt_idct_col_add(
  blk : Array[Int32],
  ci : Int,
  dest : Array[Int32],
  dest_off : Int,
  stride : Int,
) -> Unit {
  let c0 = wmv_i16b(blk[ci])
  let c1 = wmv_i16b(blk[ci + 8])
  let c2 = wmv_i16b(blk[ci + 16])
  let c3 = wmv_i16b(blk[ci + 24])
  let c4 = wmv_i16b(blk[ci + 32])
  let c5 = wmv_i16b(blk[ci + 40])
  let c6 = wmv_i16b(blk[ci + 48])
  let c7 = wmv_i16b(blk[ci + 56])
  let w1 = wmv_u32(wmv_idct_w1)
  let w2 = wmv_u32(wmv_idct_w2)
  let w3 = wmv_u32(wmv_idct_w3)
  let w4 = wmv_u32(wmv_idct_w4)
  let w5 = wmv_u32(wmv_idct_w5)
  let w6 = wmv_u32(wmv_idct_w6)
  let w7 = wmv_u32(wmv_idct_w7)
  let mw1 = wmv_u32(0 - wmv_idct_w1)
  let mw2 = wmv_u32(0 - wmv_idct_w2)
  let mw4 = wmv_u32(0 - wmv_idct_w4)
  let mw5 = wmv_u32(0 - wmv_idct_w5)
  let mw6 = wmv_u32(0 - wmv_idct_w6)
  let mw7 = wmv_u32(0 - wmv_idct_w7)
  let mut a0 = w4 * wmv_u32(c0 + 32)
  let mut a1 = a0
  let mut a2 = a0
  let mut a3 = a0
  a0 = a0 + w2 * wmv_u32(c2)
  a1 = a1 + w6 * wmv_u32(c2)
  a2 = a2 + mw6 * wmv_u32(c2)
  a3 = a3 + mw2 * wmv_u32(c2)
  let mut b0 = w1 * wmv_u32(c1)
  let mut b1 = w3 * wmv_u32(c1)
  let mut b2 = w5 * wmv_u32(c1)
  let mut b3 = w7 * wmv_u32(c1)
  b0 = b0 + w3 * wmv_u32(c3)
  b1 = b1 + mw7 * wmv_u32(c3)
  b2 = b2 + mw1 * wmv_u32(c3)
  b3 = b3 + mw5 * wmv_u32(c3)
  if c4 != 0 {
    a0 = a0 + w4 * wmv_u32(c4)
    a1 = a1 + mw4 * wmv_u32(c4)
    a2 = a2 + mw4 * wmv_u32(c4)
    a3 = a3 + w4 * wmv_u32(c4)
  }
  if c5 != 0 {
    b0 = b0 + w5 * wmv_u32(c5)
    b1 = b1 + mw1 * wmv_u32(c5)
    b2 = b2 + w7 * wmv_u32(c5)
    b3 = b3 + w3 * wmv_u32(c5)
  }
  if c6 != 0 {
    a0 = a0 + w6 * wmv_u32(c6)
    a1 = a1 + mw2 * wmv_u32(c6)
    a2 = a2 + w2 * wmv_u32(c6)
    a3 = a3 + mw6 * wmv_u32(c6)
  }
  if c7 != 0 {
    b0 = b0 + w7 * wmv_u32(c7)
    b1 = b1 + mw5 * wmv_u32(c7)
    b2 = b2 + w3 * wmv_u32(c7)
    b3 = b3 + mw1 * wmv_u32(c7)
  }
  let vals : Array[Int] = [
    wmv_s32(a0 + b0) >> 20,
    wmv_s32(a1 + b1) >> 20,
    wmv_s32(a2 + b2) >> 20,
    wmv_s32(a3 + b3) >> 20,
    wmv_s32(a3 - b3) >> 20,
    wmv_s32(a2 - b2) >> 20,
    wmv_s32(a1 - b1) >> 20,
    wmv_s32(a0 - b0) >> 20,
  ]
  for r in 0..<8 {
    let idx = dest_off + r * stride
    dest[idx] = wmv_clip_pixel(dest[idx].to_int() + vals[r])
  }
}

///|
/// `idct4row`: four-point row transform (R_SHIFT = 11).
fn wmv_abt_idct4row(blk : Array[Int32], base : Int) -> Unit {
  let a0 = blk[base].to_int()
  let a1 = blk[base + 1].to_int()
  let a2 = blk[base + 2].to_int()
  let a3 = blk[base + 3].to_int()
  let c0 = (a0 + a2) * 23170 + (1 << 10)
  let c2 = (a0 - a2) * 23170 + (1 << 10)
  let c1 = a1 * 30274 + a3 * 12540
  let c3 = a1 * 12540 - a3 * 30274
  blk[base + 0] = wmv_i16b((c0 + c1) >> 11)
  blk[base + 1] = wmv_i16b((c2 + c3) >> 11)
  blk[base + 2] = wmv_i16b((c2 - c3) >> 11)
  blk[base + 3] = wmv_i16b((c0 - c1) >> 11)
}

///|
/// `idct4col_add`: four-point column transform adding onto `dest`.
fn wmv_abt_idct4col_add(
  blk : Array[Int32],
  ci : Int,
  dest : Array[Int32],
  dest_off : Int,
  stride : Int,
) -> Unit {
  let a0 = blk[ci].to_int()
  let a1 = blk[ci + 8].to_int()
  let a2 = blk[ci + 16].to_int()
  let a3 = blk[ci + 24].to_int()
  let c0 = (a0 + a2) * 2896 + (1 << 16)
  let c2 = (a0 - a2) * 2896 + (1 << 16)
  let c1 = a1 * 3784 + a3 * 1567
  let c3 = a1 * 1567 - a3 * 3784
  dest[dest_off] = wmv_clip_pixel(
    dest[dest_off].to_int() + ((c0 + c1) >> 17),
  )
  dest[dest_off + stride] = wmv_clip_pixel(
    dest[dest_off + stride].to_int() + ((c2 + c3) >> 17),
  )
  dest[dest_off + 2 * stride] = wmv_clip_pixel(
    dest[dest_off + 2 * stride].to_int() + ((c2 - c3) >> 17),
  )
  dest[dest_off + 3 * stride] = wmv_clip_pixel(
    dest[dest_off + 3 * stride].to_int() + ((c0 - c1) >> 17),
  )
}

///|
fn WmvDecoder::idct84_add_at(
  self : WmvDecoder,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  ignore(self)
  for i in 0..<4 {
    wmv_abt_idct_row(blk, i * 8)
  }
  for i in 0..<8 {
    wmv_abt_idct4col_add(blk, i, plane, off + i, stride)
  }
}

///|
fn WmvDecoder::idct48_add_at(
  self : WmvDecoder,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  ignore(self)
  for i in 0..<8 {
    wmv_abt_idct4row(blk, i * 8)
  }
  for i in 0..<4 {
    wmv_abt_idct_col_add(blk, i, plane, off + i, stride)
  }
}

// ---------------------------------------------------------------------------
// Unquantization and macroblock reconstruction
// ---------------------------------------------------------------------------

///|
fn WmvDecoder::unquant_intra(self : WmvDecoder, blk : Array[Int32], n : Int) -> Unit {
  let dc_scale = if n < 4 { self.y_dc_scale } else { self.c_dc_scale }
  blk[0] = wmv_i16(blk[0].to_int() * dc_scale)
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
      blk[i] = wmv_i16(v)
    }
  }
}

fn wmv_mc_put(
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
  no_rounding : Bool,
) -> Unit {
  let rnd_half = if no_rounding { 0 } else { 1 }
  let rnd_diag = if no_rounding { 1 } else { 2 }
  for r in 0..<h {
    for c in 0..<w {
      let x0 = sx + c
      let y0 = sy + r
      let v = match dxy & 3 {
        0 => wmv_pix(src, src_stride, src_w, src_h, x0, y0)
        1 =>
          (
            wmv_pix(src, src_stride, src_w, src_h, x0, y0) +
            wmv_pix(src, src_stride, src_w, src_h, x0 + 1, y0) +
            rnd_half
          ) >>
          1
        2 =>
          (
            wmv_pix(src, src_stride, src_w, src_h, x0, y0) +
            wmv_pix(src, src_stride, src_w, src_h, x0, y0 + 1) +
            rnd_half
          ) >>
          1
        _ =>
          (
            wmv_pix(src, src_stride, src_w, src_h, x0, y0) +
            wmv_pix(src, src_stride, src_w, src_h, x0 + 1, y0) +
            wmv_pix(src, src_stride, src_w, src_h, x0, y0 + 1) +
            wmv_pix(src, src_stride, src_w, src_h, x0 + 1, y0 + 1) +
            rnd_diag
          ) >>
          2
      }
      dst[(dy + r) * dst_stride + dx + c] = v
    }
  }
}

fn wmv_pix(
  src : Array[Int32],
  stride : Int,
  w : Int,
  h : Int,
  x : Int,
  y : Int,
) -> Int {
  let cx = wmv_clip_int(x, 0, w - 1)
  let cy = wmv_clip_int(y, 0, h - 1)
  src[cy * stride + cx].to_int()
}

///|
fn WmvDecoder::mc_standard(
  self : WmvDecoder,
  mb_x : Int,
  mb_y : Int,
  mv_x : Int,
  mv_y : Int,
) -> Unit {
  let src_x = mb_x * 16 + (mv_x >> 1)
  let src_y = mb_y * 16 + (mv_y >> 1)
  let dxy = ((mv_y & 1) << 1) | (mv_x & 1)
  let uvsrc_x = src_x >> 1
  let uvsrc_y = src_y >> 1
  let uvdxy = dxy | (mv_y & 2) | ((mv_x & 2) >> 1)
  let yw = self.y_stride
  let yh = self.mb_height * 16
  let cw = self.c_stride
  let ch = self.mb_height * 8
  wmv_mc_put(
    self.ref_y, self.y_stride, yw, yh, self.cur_y, self.y_stride, mb_x * 16,
    mb_y * 16, src_x, src_y, 16, 16, dxy, self.no_rounding,
  )
  wmv_mc_put(
    self.ref_u, self.c_stride, cw, ch, self.cur_u, self.c_stride, mb_x * 8,
    mb_y * 8, uvsrc_x, uvsrc_y, 8, 8, uvdxy, self.no_rounding,
  )
  wmv_mc_put(
    self.ref_v, self.c_stride, cw, ch, self.cur_v, self.c_stride, mb_x * 8,
    mb_y * 8, uvsrc_x, uvsrc_y, 8, 8, uvdxy, self.no_rounding,
  )
}

// ---------------------------------------------------------------------------
// WMV2 mspel (quarter-pel interpolation) motion compensation
// ---------------------------------------------------------------------------

///|
fn wmv_mspel_h_lowpass(
  dst : Array[Int],
  dst_off : Int,
  dst_stride : Int,
  src : Array[Int],
  src_stride : Int,
  sr : Int,
  sc : Int,
  h : Int,
) -> Unit {
  for i in 0..<h {
    let srow = (sr + i) * src_stride + sc
    let drow = dst_off + i * dst_stride
    for j in 0..<8 {
      let v = (9 * (src[srow + j] + src[srow + j + 1]) -
      (src[srow + j - 1] + src[srow + j + 2]) + 8) >>
      4
      dst[drow + j] = wmv_clip_int(v, 0, 255)
    }
  }
}

///|
fn wmv_mspel_v_lowpass(
  dst : Array[Int],
  dst_off : Int,
  dst_stride : Int,
  src : Array[Int],
  src_stride : Int,
  sr : Int,
  sc : Int,
  w : Int,
) -> Unit {
  for j in 0..<w {
    for i in 0..<8 {
      let r0 = (sr + i - 1) * src_stride + sc + j
      let s_1 = src[r0]
      let s0 = src[r0 + src_stride]
      let s1 = src[r0 + 2 * src_stride]
      let s2 = src[r0 + 3 * src_stride]
      let v = (9 * (s0 + s1) - (s_1 + s2) + 8) >> 4
      dst[dst_off + i * dst_stride + j] = wmv_clip_int(v, 0, 255)
    }
  }
}

///|
/// Apply one of the 8 `put_mspel8_*` WMV2 filters to an 8x8 block using a
/// 19x19 clamped source patch (patch logical origin is (src_x-1, src_y-1)).
fn WmvDecoder::mspel_block(
  self : WmvDecoder,
  patch : Array[Int],
  base_r : Int,
  base_c : Int,
  dxy : Int,
  dst : Array[Int32],
  dst_off : Int,
  dst_stride : Int,
) -> Unit {
  ignore(self)
  let pstride = 19
  if dxy == 0 {
    for r in 0..<8 {
      for c in 0..<8 {
        dst[dst_off + r * dst_stride + c] = patch[(base_r + r) * pstride + base_c + c]
      }
    }
  } else if dxy == 1 || dxy == 3 {
    let half = Array::make(64, 0)
    wmv_mspel_h_lowpass(half, 0, 8, patch, pstride, base_r, base_c, 8)
    let shift = if dxy == 3 { 1 } else { 0 }
    for r in 0..<8 {
      for c in 0..<8 {
        let s = patch[(base_r + r) * pstride + base_c + shift + c]
        let v = (s + half[r * 8 + c] + 1) >> 1
        dst[dst_off + r * dst_stride + c] = v
      }
    }
  } else if dxy == 2 {
    let half = Array::make(64, 0)
    wmv_mspel_h_lowpass(half, 0, 8, patch, pstride, base_r, base_c, 8)
    for r in 0..<8 {
      for c in 0..<8 {
        dst[dst_off + r * dst_stride + c] = half[r * 8 + c]
      }
    }
  } else if dxy == 4 {
    let out = Array::make(64, 0)
    wmv_mspel_v_lowpass(out, 0, 8, patch, pstride, base_r, base_c, 8)
    for r in 0..<8 {
      for c in 0..<8 {
        dst[dst_off + r * dst_stride + c] = out[r * 8 + c]
      }
    }
  } else if dxy == 5 || dxy == 7 {
    let half_h = Array::make(88, 0)
    let half_v = Array::make(64, 0)
    let half_hv = Array::make(64, 0)
    wmv_mspel_h_lowpass(half_h, 0, 8, patch, pstride, base_r - 1, base_c, 11)
    if dxy == 5 {
      wmv_mspel_v_lowpass(half_v, 0, 8, patch, pstride, base_r, base_c, 8)
    } else {
      wmv_mspel_v_lowpass(half_v, 0, 8, patch, pstride, base_r, base_c + 1, 8)
    }
    wmv_mspel_v_lowpass(half_hv, 0, 8, half_h, 8, 1, 0, 8)
    for r in 0..<8 {
      for c in 0..<8 {
        let v = (half_v[r * 8 + c] + half_hv[r * 8 + c] + 1) >> 1
        dst[dst_off + r * dst_stride + c] = v
      }
    }
  } else {
    // dxy == 6 (mc22)
    let half_h = Array::make(88, 0)
    let out = Array::make(64, 0)
    wmv_mspel_h_lowpass(half_h, 0, 8, patch, pstride, base_r - 1, base_c, 11)
    wmv_mspel_v_lowpass(out, 0, 8, half_h, 8, 1, 0, 8)
    for r in 0..<8 {
      for c in 0..<8 {
        dst[dst_off + r * dst_stride + c] = out[r * 8 + c]
      }
    }
  }
}

///|
fn WmvDecoder::mspel_mc(
  self : WmvDecoder,
  mb_x : Int,
  mb_y : Int,
  mv_x : Int,
  mv_y : Int,
  hshift : Int,
) -> Unit {
  // Luma: 1/4-pixel mspel filters on a clamped 19x19 reference patch.
  let src_x = mb_x * 16 + (mv_x >> 1)
  let src_y = mb_y * 16 + (mv_y >> 1)
  let yw = self.y_stride
  let yh = self.mb_height * 16
  let sx = wmv_clip_int(src_x, -16, self.width)
  let sy = wmv_clip_int(src_y, -16, self.height)
  let mut dxy = 2 * (((mv_y & 1) << 1) | (mv_x & 1)) + hshift
  if sx <= -16 || sx >= self.width {
    dxy = dxy & 4
  }
  if sy <= -16 || sy >= self.height {
    dxy = dxy & 3
  }
  let patch = Array::make(19 * 19, 0)
  for r in 0..<19 {
    for c in 0..<19 {
      let x = wmv_clip_int(sx - 1 + c, 0, yw - 1)
      let y = wmv_clip_int(sy - 1 + r, 0, yh - 1)
      patch[r * 19 + c] = self.ref_y[y * yw + x].to_int()
    }
  }
  for q in 0..<4 {
    let qx = (q & 1) * 8
    let qy = (q >> 1) * 8
    let dst_off = (mb_y * 16 + qy) * self.y_stride + mb_x * 16 + qx
    self.mspel_block(
      patch, 1 + qy, 1 + qx, dxy, self.cur_y, dst_off, self.y_stride,
    )
  }
  // Chroma: standard bilinear from the quarter-luma motion vector.
  let mut dxyc = 0
  if (mv_x & 3) != 0 {
    dxyc = dxyc | 1
  }
  if (mv_y & 3) != 0 {
    dxyc = dxyc | 2
  }
  let mx = mv_x >> 2
  let my = mv_y >> 2
  let cw = self.c_stride
  let ch = self.mb_height * 8
  let mut csrc_x = mb_x * 8 + mx
  let mut csrc_y = mb_y * 8 + my
  csrc_x = wmv_clip_int(csrc_x, -8, self.width >> 1)
  if csrc_x == (self.width >> 1) {
    dxyc = dxyc & 2
  }
  csrc_y = wmv_clip_int(csrc_y, -8, self.height >> 1)
  if csrc_y == (self.height >> 1) {
    dxyc = dxyc & 1
  }
  wmv_mc_put(
    self.ref_u, self.c_stride, cw, ch, self.cur_u, self.c_stride, mb_x * 8,
    mb_y * 8, csrc_x, csrc_y, 8, 8, dxyc, self.no_rounding,
  )
  wmv_mc_put(
    self.ref_v, self.c_stride, cw, ch, self.cur_v, self.c_stride, mb_x * 8,
    mb_y * 8, csrc_x, csrc_y, 8, 8, dxyc, self.no_rounding,
  )
}

// ---------------------------------------------------------------------------
// H.263 loop filter (used when WMV2 extradata enables loop_filter)
// ---------------------------------------------------------------------------

///|
fn wmv_h_loop_filter(
  src : Array[Int32],
  base : Int,
  stride : Int,
  qscale : Int,
) -> Unit {
  let strength = wmv_loop_filter_strength[qscale]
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
    let ad1 = wmv_abs(d1) >> 1
    let d2 = wmv_clip_int((p0 - p3) / 4, -ad1, ad1)
    src[off - 2] = p0 - d2
    src[off + 1] = p3 + d2
  }
}

///|
fn wmv_v_loop_filter(
  src : Array[Int32],
  base : Int,
  stride : Int,
  qscale : Int,
) -> Unit {
  let strength = wmv_loop_filter_strength[qscale]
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
    let ad1 = wmv_abs(d1) >> 1
    let d2 = wmv_clip_int((p0 - p3) / 4, -ad1, ad1)
    src[off - 2 * stride] = p0 - d2
    src[off + stride] = p3 + d2
  }
}

///|
fn WmvDecoder::loop_filter_mb(self : WmvDecoder) -> Unit {
  let mb_x = self.mb_x
  let mb_y = self.mb_y
  let stride = self.y_stride
  let uvstride = self.c_stride
  let dest_y = mb_y * 16 * stride + mb_x * 16
  let dest_cb = mb_y * 8 * uvstride + mb_x * 8
  let dest_cr = mb_y * 8 * uvstride + mb_x * 8
  let mb_stride = self.mb_width
  let xy = mb_y * mb_stride + mb_x
  let skip = self.skip_tab
  let qtab = self.qscale_tab
  let qp_c = if !skip[xy] {
    let q = self.qscale
    wmv_v_loop_filter(self.cur_y, dest_y + 8 * stride, stride, q)
    wmv_v_loop_filter(self.cur_y, dest_y + 8 * stride + 8, stride, q)
    q
  } else {
    0
  }
  if mb_y > 0 {
    let qp_tt = if skip[xy - mb_stride] { 0 } else { qtab[xy - mb_stride] }
    let qp_tc = if qp_c != 0 { qp_c } else { qp_tt }
    if qp_tc != 0 {
      let chroma_qp = qp_tc
      wmv_v_loop_filter(self.cur_y, dest_y, stride, qp_tc)
      wmv_v_loop_filter(self.cur_y, dest_y + 8, stride, qp_tc)
      wmv_v_loop_filter(self.cur_u, dest_cb, uvstride, chroma_qp)
      wmv_v_loop_filter(self.cur_v, dest_cr, uvstride, chroma_qp)
    }
    if qp_tt != 0 {
      wmv_h_loop_filter(self.cur_y, dest_y - 8 * stride + 8, stride, qp_tt)
    }
    if mb_x > 0 {
      let qp_dt = if qp_tt != 0 || skip[xy - 1 - mb_stride] {
        qp_tt
      } else {
        qtab[xy - 1 - mb_stride]
      }
      if qp_dt != 0 {
        let chroma_qp = qp_dt
        wmv_h_loop_filter(self.cur_y, dest_y - 8 * stride, stride, qp_dt)
        wmv_h_loop_filter(
          self.cur_u, dest_cb - 8 * uvstride, uvstride, chroma_qp,
        )
        wmv_h_loop_filter(
          self.cur_v, dest_cr - 8 * uvstride, uvstride, chroma_qp,
        )
      }
    }
  }
  if qp_c != 0 {
    wmv_h_loop_filter(self.cur_y, dest_y + 8, stride, qp_c)
    if mb_y + 1 == self.mb_height {
      wmv_h_loop_filter(self.cur_y, dest_y + 8 * stride + 8, stride, qp_c)
    }
  }
  if mb_x > 0 {
    let qp_lc = if qp_c != 0 || skip[xy - 1] {
      qp_c
    } else {
      qtab[xy - 1]
    }
    if qp_lc != 0 {
      wmv_h_loop_filter(self.cur_y, dest_y, stride, qp_lc)
      if mb_y + 1 == self.mb_height {
        let chroma_qp = qp_lc
        wmv_h_loop_filter(self.cur_y, dest_y + 8 * stride, stride, qp_lc)
        wmv_h_loop_filter(self.cur_u, dest_cb, uvstride, chroma_qp)
        wmv_h_loop_filter(self.cur_v, dest_cr, uvstride, chroma_qp)
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Macroblock reconstruction
// ---------------------------------------------------------------------------

///|
fn WmvDecoder::wmv2_add_block(
  self : WmvDecoder,
  n : Int,
  yoff : Int,
  coff : Int,
) -> Unit {
  if self.block_last_index[n] < 0 {
    return
  }
  let plane = if n < 4 {
    self.cur_y
  } else if n == 4 {
    self.cur_u
  } else {
    self.cur_v
  }
  let stride = if n < 4 { self.y_stride } else { self.c_stride }
  let off = if n == 0 {
    yoff
  } else if n == 1 {
    yoff + 8
  } else if n == 2 {
    yoff + 8 * self.y_stride
  } else if n == 3 {
    yoff + 8 * self.y_stride + 8
  } else {
    coff
  }
  let abt = self.abt_type_table[n]
  if abt == 0 {
    self.idct_add_at(plane, off, stride, self.blocks[n])
  } else if abt == 1 {
    self.idct84_add_at(plane, off, stride, self.blocks[n])
    self.idct84_add_at(plane, off + 4 * stride, stride, self.abt_block2[n])
    for j in 0..<64 {
      self.abt_block2[n][j] = 0
    }
  } else {
    self.idct48_add_at(plane, off, stride, self.blocks[n])
    self.idct48_add_at(plane, off + 4, stride, self.abt_block2[n])
    for j in 0..<64 {
      self.abt_block2[n][j] = 0
    }
  }
}

///|
fn WmvDecoder::reconstruct_mb(self : WmvDecoder) -> Bool {
  let mb_x = self.mb_x
  let mb_y = self.mb_y
  let xy = mb_y * self.mb_width + mb_x
  self.qscale_tab[xy] = self.qscale
  let yoff = mb_y * 16 * self.y_stride + mb_x * 16
  let coff = mb_y * 8 * self.c_stride + mb_x * 8
  if !self.mb_intra {
    if self.version == wmv_ver_wmv2 && self.mspel {
      self.mspel_mc(
        mb_x, mb_y, self.mv_x_cur, self.mv_y_cur, self.hshift,
      )
    } else {
      self.mc_standard(mb_x, mb_y, self.mv_x_cur, self.mv_y_cur)
    }
    if self.version == wmv_ver_wmv2 {
      for n in 0..<6 {
        self.wmv2_add_block(n, yoff, coff)
      }
    } else {
      for n in 0..<6 {
        if self.block_last_index[n] >= 0 {
          let plane = if n < 4 {
            self.cur_y
          } else if n == 4 {
            self.cur_u
          } else {
            self.cur_v
          }
          let stride = if n < 4 { self.y_stride } else { self.c_stride }
          let off = if n == 0 {
            yoff
          } else if n == 1 {
            yoff + 8
          } else if n == 2 {
            yoff + 8 * self.y_stride
          } else if n == 3 {
            yoff + 8 * self.y_stride + 8
          } else {
            coff
          }
          self.idct_add_at(plane, off, stride, self.blocks[n])
        }
      }
    }
  } else {
    for n in 0..<6 {
      self.unquant_intra(self.blocks[n], n)
    }
    self.idct_put_at(self.cur_y, yoff, self.y_stride, self.blocks[0])
    self.idct_put_at(self.cur_y, yoff + 8, self.y_stride, self.blocks[1])
    self.idct_put_at(
      self.cur_y, yoff + 8 * self.y_stride, self.y_stride, self.blocks[2],
    )
    self.idct_put_at(
      self.cur_y, yoff + 8 * self.y_stride + 8, self.y_stride, self.blocks[3],
    )
    self.idct_put_at(self.cur_u, coff, self.c_stride, self.blocks[4])
    self.idct_put_at(self.cur_v, coff, self.c_stride, self.blocks[5])
  }
  true
}
