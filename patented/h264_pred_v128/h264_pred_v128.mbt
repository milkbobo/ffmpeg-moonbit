///|
/// SIMD (`@v128`) versions of the H.264 intra prediction kernels for the
/// 16x16 luma and 8x8 chroma block sizes
/// (`libavcodec/h264pred_template.c`: `pred16x16_*` / `pred8x8_*`; the
/// scalar ports are `h264_pred16x16` and `h264_pred8x8` in
/// `libavcodec/h264_pred.mbt`).
/// Copyright (c) 2003-2011 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2010 Fiona Glaser
/// Copyright (c) 2010 Holger Lubitz
/// Copyright (c) 2010 Loren Merritt
/// Copyright (c) 2010 Ronald S. Bultje
///
/// Port of the vectorised formulation used by FFmpeg's x86 SIMD path
/// (`libavcodec/x86/h264_intrapred.asm`: `pred16x16_vertical_8`,
/// `pred16x16_horizontal_8`, `pred16x16_dc_8`, `pred16x16_plane_*_8`,
/// `pred8x8_vertical_8`, `pred8x8_horizontal_8`, `pred8x8_top_dc_8`,
/// `pred8x8_dc_8`, `pred8x8_left_dc_8`, `pred8x8_plane_8`).
///
/// The asm's structure is faithfully kept, with the row-replication loads
/// (`movq`/`mova` of the top row broadcast into 16 registers) becoming
/// `i32x4` broadcasts and the plane-mode ramp
///
///   out[j][i] = clip_pixel((b + i*h) >> 5),  b += v after each row
///
/// becoming a four-lane `i32x4` add-of-constant-steps plus a
/// `min_s`/`max_s` clip. DC modes sum the edges with the scalar port's own
/// accumulation order and splat the result (the asm's `psadbw` horizontal
/// sums are an implementation detail of getting the same integer).
///
/// Deviations (documented):
///   - the asm has fixed 16x16 / 8x8 entry points; here one kernel each
///     takes the block size through separate `_v128` functions per size,
///     matching the two scalar ports;
///   - the plane-mode predictor coefficients (`h`, `v`, `a`) are computed
///     with the scalar port's integer arithmetic, not the asm's fixed-point
///     `pmulhw` path, so the recomputed ramp cannot drift by a rounding
///     step (the asm itself notes the two differ in the spec corner cases).
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels. Equal
/// outputs are asserted in `h264_pred_v128_wbtest.mbt`.

///|
/// Mode codes, mirroring `libavcodec/h264_pred.mbt`'s `h264_pred8_*`. */
#cfg(any(target="native", target="wasm"))
let h264pv_dc : Int32 = 0

///|
#cfg(any(target="native", target="wasm"))
let h264pv_hor : Int32 = 1

///|
#cfg(any(target="native", target="wasm"))
let h264pv_vert : Int32 = 2

///|
#cfg(any(target="native", target="wasm"))
let h264pv_plane : Int32 = 3

///|
#cfg(any(target="native", target="wasm"))
let h264pv_left_dc : Int32 = 4

///|
#cfg(any(target="native", target="wasm"))
let h264pv_top_dc : Int32 = 5

///|
#cfg(any(target="native", target="wasm"))
let h264pv_128_dc : Int32 = 6

///|
/// `av_clip_pixel` lane-wise. */
#cfg(any(target="native", target="wasm"))
fn h264pv_clip_lanes(v : V128, bit_depth : Int32) -> V128 {
  @simd.i32x4_min_s(
    @simd.i32x4_max_s(v, @simd.i32x4_splat(0)),
    @simd.i32x4_splat(((1 << bit_depth) - 1).reinterpret_as_uint()),
  )
}

///|
/// Broadcast the four samples `src[at..at+4)` into an `i32x4`. */
#cfg(any(target="native", target="wasm"))
fn h264pv_load4(src : Array[Int32], at : Int32) -> V128 {
  let mut v = @simd.i32x4_splat(0)
  let mut i = 0
  while i < 4 {
    v = @simd.i32x4_replace_lane(v, src[at + i].reinterpret_as_uint(), i)
    i = i + 1
  }
  v
}

///|
/// Store four lanes of `v` to `dst[at..at+4)`. */
#cfg(any(target="native", target="wasm"))
fn h264pv_store4(dst : Array[Int32], at : Int32, v : V128) -> Unit {
  let mut i = 0
  while i < 4 {
    dst[at + i] = @simd.i32x4_extract_lane(v, i).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// Write `n` rows of a constant row vector (`n` = 8 or 16). */
/// `pred16x16_*`: 16x16 luma prediction with the rows filled by `@v128`.
#cfg(any(target="native", target="wasm"))
pub fn h264_pred16x16_v128(
  dst : Array[Int32],
  off : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  bit_depth~ : Int32 = 8,
) -> Result[Unit, String] {
  if mode == h264pv_vert {
    if !top {
      return Err("16x16 vertical prediction without top samples")
    }
    // stage the 16 top samples so the row copies never read a row that the
    // first writes already overwrote (rows 1..15 read row 0's original)
    let trow : Array[Int32] = Array::make(16, 0)
    for i = 0; i < 16; i = i + 1 {
      trow[i] = dst[off - stride + i]
    }
    for j = 0; j < 16; j = j + 1 {
      let p = off + j * stride
      for g = 0; g < 4; g = g + 1 {
        h264pv_store4(dst, p + 4 * g, h264pv_load4(trow, 4 * g))
      }
    }
  } else if mode == h264pv_hor {
    if !left {
      return Err("16x16 horizontal prediction without left samples")
    }
    for j = 0; j < 16; j = j + 1 {
      let v = dst[off - 1 + j * stride]
      let rowv = @simd.i32x4_splat(v.reinterpret_as_uint())
      let p = off + j * stride
      let mut i = 0
      while i + 4 <= 16 {
        h264pv_store4(dst, p + i, rowv)
        i = i + 4
      }
    }
  } else if mode == h264pv_dc ||
    mode == h264pv_left_dc ||
    mode == h264pv_top_dc ||
    mode == h264pv_128_dc {
    let mut dc = 1 << (bit_depth - 1)
    if mode == h264pv_dc {
      let mut sum = 0
      if top {
        for i = 0; i < 16; i = i + 1 {
          sum = sum + dst[off - stride + i]
        }
      }
      if left {
        for i = 0; i < 16; i = i + 1 {
          sum = sum + dst[off - 1 + i * stride]
        }
      }
      dc = if top && left {
        (sum + 16) >> 5
      } else if top || left {
        (sum + 8) >> 4
      } else {
        1 << (bit_depth - 1)
      }
    } else if mode == h264pv_left_dc {
      if !left {
        return Err("16x16 left DC without left samples")
      }
      let mut sum = 0
      for i = 0; i < 16; i = i + 1 {
        sum = sum + dst[off - 1 + i * stride]
      }
      dc = (sum + 8) >> 4
    } else if mode == h264pv_top_dc {
      if !top {
        return Err("16x16 top DC without top samples")
      }
      let mut sum = 0
      for i = 0; i < 16; i = i + 1 {
        sum = sum + dst[off - stride + i]
      }
      dc = (sum + 8) >> 4
    }
    let rowv = @simd.i32x4_splat(dc.reinterpret_as_uint())
    for j = 0; j < 16; j = j + 1 {
      let p = off + j * stride
      let mut i = 0
      while i + 4 <= 16 {
        h264pv_store4(dst, p + i, rowv)
        i = i + 4
      }
    }
  } else if mode == h264pv_plane {
    if !top || !left {
      return Err("16x16 plane prediction without both edges")
    }
    let mut h = dst[off - stride + 8] - dst[off - stride + 6]
    let mut v = dst[off + 8 * stride - 1] - dst[off + 6 * stride - 1]
    for k = 2; k <= 8; k = k + 1 {
      h = h + k * (dst[off - stride + 7 + k] - dst[off - stride + 7 - k])
      v = v +
        k * (dst[off + (7 + k) * stride - 1] - dst[off + (7 - k) * stride - 1])
    }
    h = (5 * h + 32) >> 6
    v = (5 * v + 32) >> 6
    let mut a = 16 * (dst[off + 15 * stride - 1] + dst[off - stride + 15] + 1) -
      7 * (v + h)
    // per row: lanes hold b, b+h, b+2h, b+3h then advance b by 4h (the
    // scalar port's `i4` unrolling advances the running b, so the lane
    // offsets are always 0..3 — advancing b *and* shifting the offsets
    // would count the 4h step twice)
    let hv = @simd.i32x4_splat(h.reinterpret_as_uint())
    let steps = @simd.i32x4_const(0, 1, 2, 3)
    let four_h = 4 * h
    for j = 0; j < 16; j = j + 1 {
      let p = off + j * stride
      let mut b = a
      a = a + v
      for quad = 0; quad < 4; quad = quad + 1 {
        let bq = @simd.i32x4_splat(b.reinterpret_as_uint())
        let vals = @simd.i32x4_add(bq, @simd.i32x4_mul(hv, steps))
        h264pv_store4(
          dst,
          p + 4 * quad,
          h264pv_clip_lanes(@simd.i32x4_shr_s(vals, 5), bit_depth),
        )
        b = b + four_h
      }
    }
  } else {
    return Err("unsupported 16x16 prediction mode")
  }
  Ok(())
}

///|
/// `pred8x8_*`: 8x8 prediction (chroma for 4:2:0).
#cfg(any(target="native", target="wasm"))
pub fn h264_pred8x8_v128(
  dst : Array[Int32],
  off : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  bit_depth~ : Int32 = 8,
) -> Result[Unit, String] {
  if mode == h264pv_vert {
    if !top {
      return Err("8x8 vertical prediction without top samples")
    }
    let trow : Array[Int32] = Array::make(8, 0)
    for i = 0; i < 8; i = i + 1 {
      trow[i] = dst[off - stride + i]
    }
    for j = 0; j < 8; j = j + 1 {
      let p = off + j * stride
      h264pv_store4(dst, p, h264pv_load4(trow, 0))
      h264pv_store4(dst, p + 4, h264pv_load4(trow, 4))
    }
  } else if mode == h264pv_hor {
    if !left {
      return Err("8x8 horizontal prediction without left samples")
    }
    for j = 0; j < 8; j = j + 1 {
      let v = dst[off - 1 + j * stride]
      let rowv = @simd.i32x4_splat(v.reinterpret_as_uint())
      let p = off + j * stride
      h264pv_store4(dst, p, rowv)
      h264pv_store4(dst, p + 4, rowv)
    }
  } else if mode == h264pv_dc {
    if !top || !left {
      return Err("8x8 DC prediction without both edges")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    let mut dc2 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - 1 + i * stride] + dst[off - stride + i]
      dc1 = dc1 + dst[off - stride + 4 + i]
      dc2 = dc2 + dst[off - 1 + (i + 4) * stride]
    }
    let v0 = (dc0 + 4) >> 3
    let v1 = (dc1 + 2) >> 2
    let v2 = (dc2 + 2) >> 2
    let v3 = (dc1 + dc2 + 4) >> 3
    for j = 0; j < 8; j = j + 1 {
      let lv = if j < 4 { v0 } else { v2 }
      let rv = if j < 4 { v1 } else { v3 }
      let p = off + j * stride
      h264pv_store4(dst, p, @simd.i32x4_splat(lv.reinterpret_as_uint()))
      h264pv_store4(dst, p + 4, @simd.i32x4_splat(rv.reinterpret_as_uint()))
    }
  } else if mode == h264pv_left_dc {
    if !left {
      return Err("8x8 left DC without left samples")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - 1 + i * stride]
      dc1 = dc1 + dst[off - 1 + (i + 4) * stride]
    }
    let v0 = (dc0 + 2) >> 2
    let v1 = (dc1 + 2) >> 2
    for j = 0; j < 8; j = j + 1 {
      let v = if j < 4 { v0 } else { v1 }
      let rowv = @simd.i32x4_splat(v.reinterpret_as_uint())
      let p = off + j * stride
      h264pv_store4(dst, p, rowv)
      h264pv_store4(dst, p + 4, rowv)
    }
  } else if mode == h264pv_top_dc {
    if !top {
      return Err("8x8 top DC without top samples")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - stride + i]
      dc1 = dc1 + dst[off - stride + 4 + i]
    }
    let v0 = (dc0 + 2) >> 2
    let v1 = (dc1 + 2) >> 2
    for j = 0; j < 8; j = j + 1 {
      let p = off + j * stride
      h264pv_store4(dst, p, @simd.i32x4_splat(v0.reinterpret_as_uint()))
      h264pv_store4(dst, p + 4, @simd.i32x4_splat(v1.reinterpret_as_uint()))
    }
  } else if mode == h264pv_128_dc {
    let rowv = @simd.i32x4_splat((1 << (bit_depth - 1)).reinterpret_as_uint())
    for j = 0; j < 8; j = j + 1 {
      let p = off + j * stride
      h264pv_store4(dst, p, rowv)
      h264pv_store4(dst, p + 4, rowv)
    }
  } else if mode == h264pv_plane {
    if !top || !left {
      return Err("8x8 plane prediction without both edges")
    }
    let mut h = dst[off - stride + 4] - dst[off - stride + 2]
    let mut v = dst[off + 4 * stride - 1] - dst[off + 2 * stride - 1]
    for k = 2; k <= 4; k = k + 1 {
      h = h + k * (dst[off - stride + 3 + k] - dst[off - stride + 3 - k])
      v = v +
        k * (dst[off + (3 + k) * stride - 1] - dst[off + (3 - k) * stride - 1])
    }
    h = (17 * h + 16) >> 5
    v = (17 * v + 16) >> 5
    let mut a = 16 * (dst[off + 7 * stride - 1] + dst[off - stride + 7] + 1) -
      3 * (v + h)
    let hv = @simd.i32x4_splat(h.reinterpret_as_uint())
    let steps = @simd.i32x4_const(0, 1, 2, 3)
    for j = 0; j < 8; j = j + 1 {
      let p = off + j * stride
      let b = a
      a = a + v
      let bq = @simd.i32x4_splat(b.reinterpret_as_uint())
      let lo = h264pv_clip_lanes(
        @simd.i32x4_shr_s(@simd.i32x4_add(bq, @simd.i32x4_mul(hv, steps)), 5),
        bit_depth,
      )
      let hi = h264pv_clip_lanes(
        @simd.i32x4_shr_s(
          @simd.i32x4_add(
            bq,
            @simd.i32x4_mul(hv, @simd.i32x4_add(steps, @simd.i32x4_splat(4))),
          ),
          5,
        ),
        bit_depth,
      )
      h264pv_store4(dst, p, lo)
      h264pv_store4(dst, p + 4, hi)
    }
  } else {
    return Err("unsupported 8x8 prediction mode")
  }
  Ok(())
}

///|
/// `pred4x4_*` (`libavcodec/x86/h264_intrapred.asm`): all 9 modes plus the 3
/// DC edge variants in `i32x4`, bit-exact against `libavcodec/h264_pred.mbt`.
#cfg(any(target="native", target="wasm"))
pub fn h264_pred4x4_v128(
  dst : Array[Int32],
  off : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  topright : Bool,
  bit_depth~ : Int32 = 8,
) -> Result[Unit, String] {
  if mode == 0 {
    if !top {
      return Err("vertical prediction without top samples")
    }
    let row = h264pv_load4(dst, off - stride)
    for j = 0; j < 4; j = j + 1 {
      h264pv_store4(dst, off + j * stride, row)
    }
  } else if mode == 1 {
    if !left {
      return Err("horizontal prediction without left samples")
    }
    for j = 0; j < 4; j = j + 1 {
      h264pv_store4(
        dst,
        off + j * stride,
        @simd.i32x4_splat(dst[off - 1 + j * stride].reinterpret_as_uint()),
      )
    }
  } else if mode == 2 || mode == 9 || mode == 10 || mode == 11 {
    let dc = if mode == 11 {
      1 << (bit_depth - 1)
    } else if mode == 9 {
      if !left {
        return Err("left DC without left samples")
      }
      (
        dst[off - 1] +
        dst[off - 1 + stride] +
        dst[off - 1 + 2 * stride] +
        dst[off - 1 + 3 * stride] +
        2
      ) >>
      2
    } else if mode == 10 {
      if !top {
        return Err("top DC without top samples")
      }
      (
        dst[off - stride] +
        dst[off - stride + 1] +
        dst[off - stride + 2] +
        dst[off - stride + 3] +
        2
      ) >>
      2
    } else {
      let mut sum = 0
      if top {
        sum += dst[off - stride] +
          dst[off - stride + 1] +
          dst[off - stride + 2] +
          dst[off - stride + 3]
      }
      if left {
        sum += dst[off - 1] +
          dst[off - 1 + stride] +
          dst[off - 1 + 2 * stride] +
          dst[off - 1 + 3 * stride]
      }
      if top && left {
        (sum + 4) >> 3
      } else if top || left {
        (sum + 2) >> 2
      } else {
        1 << (bit_depth - 1)
      }
    }
    let v = @simd.i32x4_splat(dc.reinterpret_as_uint())
    for j = 0; j < 4; j = j + 1 {
      h264pv_store4(dst, off + j * stride, v)
    }
  } else {
    let t : Array[Int32] = Array::make(8, 0)
    let l : Array[Int32] = Array::make(4, 0)
    if mode == 3 || mode == 7 || mode == 4 || mode == 5 || mode == 6 {
      if !top {
        return Err("prediction mode needs top samples")
      }
      for i = 0; i < 4; i = i + 1 {
        t[i] = dst[off - stride + i]
      }
      if topright {
        for i = 4; i < 8; i = i + 1 {
          t[i] = dst[off - stride + i]
        }
      } else {
        for i = 4; i < 8; i = i + 1 {
          t[i] = t[3]
        }
      }
    }
    if mode == 4 || mode == 5 || mode == 6 || mode == 8 {
      if !left {
        return Err("prediction mode needs left samples")
      }
      for i = 0; i < 4; i = i + 1 {
        l[i] = dst[off - 1 + i * stride]
      }
    }
    let mut lt = 0
    if mode == 4 || mode == 5 || mode == 6 {
      if !top || !left {
        return Err("prediction mode needs both edges")
      }
      lt = dst[off - stride - 1]
    }
    let two = @simd.i32x4_splat(2U)
    let one = @simd.i32x4_splat(1U)
    let avg3 = fn(a : V128, b : V128, c : V128) -> V128 {
      h264pv_clip_lanes(
        @simd.i32x4_shr_s(
          @simd.i32x4_add(
            @simd.i32x4_add(a, c),
            @simd.i32x4_add(@simd.i32x4_add(b, b), two),
          ),
          2,
        ),
        bit_depth,
      )
    }
    let avg2 = fn(a : V128, b : V128) -> V128 {
      h264pv_clip_lanes(
        @simd.i32x4_shr_s(@simd.i32x4_add(@simd.i32x4_add(a, b), one), 1),
        bit_depth,
      )
    }
    if mode == 3 {
      // DIAG_DOWN_LEFT
      let r0 = avg3(h264pv_load4(t, 0), h264pv_load4(t, 1), h264pv_load4(t, 2))
      let r1 = avg3(h264pv_load4(t, 1), h264pv_load4(t, 2), h264pv_load4(t, 3))
      let r2 = avg3(h264pv_load4(t, 2), h264pv_load4(t, 3), h264pv_load4(t, 4))
      let r3 = avg3(
        h264pv_load4(t, 3),
        h264pv_load4(t, 4),
        @simd.i32x4_const(
          t[5].reinterpret_as_uint(),
          t[6].reinterpret_as_uint(),
          t[7].reinterpret_as_uint(),
          t[7].reinterpret_as_uint(),
        ),
      )
      h264pv_store4(dst, off, r0)
      h264pv_store4(dst, off + stride, r1)
      h264pv_store4(dst, off + 2 * stride, r2)
      h264pv_store4(dst, off + 3 * stride, r3)
    } else if mode == 4 {
      // DIAG_DOWN_RIGHT
      let e : Array[Int32] = [
        l[3],
        l[2],
        l[1],
        l[0],
        lt,
        t[0],
        t[1],
        t[2],
        t[3],
      ]
      let r3 = avg3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2))
      let r2 = avg3(h264pv_load4(e, 1), h264pv_load4(e, 2), h264pv_load4(e, 3))
      let r1 = avg3(h264pv_load4(e, 2), h264pv_load4(e, 3), h264pv_load4(e, 4))
      let r0 = avg3(h264pv_load4(e, 3), h264pv_load4(e, 4), h264pv_load4(e, 5))
      h264pv_store4(dst, off, r0)
      h264pv_store4(dst, off + stride, r1)
      h264pv_store4(dst, off + 2 * stride, r2)
      h264pv_store4(dst, off + 3 * stride, r3)
    } else if mode == 5 {
      // VERT_RIGHT
      let e : Array[Int32] = [l[2], l[1], l[0], lt, t[0], t[1], t[2], t[3]]
      let r0 = avg2(h264pv_load4(e, 3), h264pv_load4(e, 4))
      let r1 = avg3(h264pv_load4(e, 2), h264pv_load4(e, 3), h264pv_load4(e, 4))
      let a2 = @simd.i32x4_extract_lane(
        avg3(
          @simd.i32x4_const(
            lt.reinterpret_as_uint(),
            l[0].reinterpret_as_uint(),
            0U,
            0U,
          ),
          @simd.i32x4_const(
            l[0].reinterpret_as_uint(),
            l[1].reinterpret_as_uint(),
            0U,
            0U,
          ),
          @simd.i32x4_const(
            l[1].reinterpret_as_uint(),
            l[2].reinterpret_as_uint(),
            0U,
            0U,
          ),
        ),
        0,
      )
      let a3 = @simd.i32x4_extract_lane(
        avg3(
          @simd.i32x4_const(
            lt.reinterpret_as_uint(),
            l[0].reinterpret_as_uint(),
            0U,
            0U,
          ),
          @simd.i32x4_const(
            l[0].reinterpret_as_uint(),
            l[1].reinterpret_as_uint(),
            0U,
            0U,
          ),
          @simd.i32x4_const(
            l[1].reinterpret_as_uint(),
            l[2].reinterpret_as_uint(),
            0U,
            0U,
          ),
        ),
        1,
      )
      let r2 = @simd.i32x4_const(
        a2,
        @simd.i32x4_extract_lane(r0, 0),
        @simd.i32x4_extract_lane(r0, 1),
        @simd.i32x4_extract_lane(r0, 2),
      )
      let r3 = @simd.i32x4_const(
        a3,
        @simd.i32x4_extract_lane(r1, 0),
        @simd.i32x4_extract_lane(r1, 1),
        @simd.i32x4_extract_lane(r1, 2),
      )
      h264pv_store4(dst, off, r0)
      h264pv_store4(dst, off + stride, r1)
      h264pv_store4(dst, off + 2 * stride, r2)
      h264pv_store4(dst, off + 3 * stride, r3)
    } else if mode == 6 {
      // HOR_DOWN
      let e : Array[Int32] = [l[3], l[2], l[1], l[0], lt, t[0], t[1], t[2]]
      let d2 = avg2(h264pv_load4(e, 1), h264pv_load4(e, 0))
      let d3 = avg3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2))
      let t3 = avg3(
        @simd.i32x4_const(
          l[0].reinterpret_as_uint(),
          lt.reinterpret_as_uint(),
          t[0].reinterpret_as_uint(),
          0U,
        ),
        @simd.i32x4_const(
          lt.reinterpret_as_uint(),
          t[0].reinterpret_as_uint(),
          t[1].reinterpret_as_uint(),
          0U,
        ),
        @simd.i32x4_const(
          t[0].reinterpret_as_uint(),
          t[1].reinterpret_as_uint(),
          t[2].reinterpret_as_uint(),
          0U,
        ),
      )
      let r0 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 3),
        @simd.i32x4_extract_lane(t3, 0),
        @simd.i32x4_extract_lane(t3, 1),
        @simd.i32x4_extract_lane(t3, 2),
      )
      let r1 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 2),
        @simd.i32x4_extract_lane(d3, 2),
        @simd.i32x4_extract_lane(d2, 3),
        @simd.i32x4_extract_lane(t3, 0),
      )
      let r2 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 1),
        @simd.i32x4_extract_lane(d3, 1),
        @simd.i32x4_extract_lane(d2, 2),
        @simd.i32x4_extract_lane(d3, 2),
      )
      let r3 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 0),
        @simd.i32x4_extract_lane(d3, 0),
        @simd.i32x4_extract_lane(d2, 1),
        @simd.i32x4_extract_lane(d3, 1),
      )
      h264pv_store4(dst, off, r0)
      h264pv_store4(dst, off + stride, r1)
      h264pv_store4(dst, off + 2 * stride, r2)
      h264pv_store4(dst, off + 3 * stride, r3)
    } else if mode == 7 {
      // VERT_LEFT
      let r0 = avg2(h264pv_load4(t, 0), h264pv_load4(t, 1))
      let r1 = avg3(h264pv_load4(t, 0), h264pv_load4(t, 1), h264pv_load4(t, 2))
      let r2 = avg2(h264pv_load4(t, 1), h264pv_load4(t, 2))
      let r3 = avg3(h264pv_load4(t, 1), h264pv_load4(t, 2), h264pv_load4(t, 3))
      h264pv_store4(dst, off, r0)
      h264pv_store4(dst, off + stride, r1)
      h264pv_store4(dst, off + 2 * stride, r2)
      h264pv_store4(dst, off + 3 * stride, r3)
    } else if mode == 8 {
      // HOR_UP
      let e : Array[Int32] = [l[0], l[1], l[2], l[3], l[3], l[3]]
      let d2 = avg2(h264pv_load4(e, 0), h264pv_load4(e, 1))
      let d3 = avg3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2))
      let l3u = l[3].reinterpret_as_uint()
      let r0 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 0),
        @simd.i32x4_extract_lane(d3, 0),
        @simd.i32x4_extract_lane(d2, 1),
        @simd.i32x4_extract_lane(d3, 1),
      )
      let r1 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 1),
        @simd.i32x4_extract_lane(d3, 1),
        @simd.i32x4_extract_lane(d2, 2),
        @simd.i32x4_extract_lane(d3, 2),
      )
      let r2 = @simd.i32x4_const(
        @simd.i32x4_extract_lane(d2, 2),
        @simd.i32x4_extract_lane(d3, 2),
        l3u,
        l3u,
      )
      let r3 = @simd.i32x4_splat(l3u)
      h264pv_store4(dst, off, r0)
      h264pv_store4(dst, off + stride, r1)
      h264pv_store4(dst, off + 2 * stride, r2)
      h264pv_store4(dst, off + 3 * stride, r3)
    } else {
      return Err("unsupported 4x4 prediction mode")
    }
  }
  Ok(())
}

///|
/// `pred8x16_*`: 8x16 chroma prediction for 4:2:2 (`h264_intrapred.asm`),
/// 2x `i32x4` per row, bit-exact against `libavcodec/h264_pred.mbt:h264_pred8x16`.
#cfg(any(target="native", target="wasm"))
pub fn h264_pred8x16_v128(
  dst : Array[Int32],
  off : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  bit_depth~ : Int32 = 8,
) -> Result[Unit, String] {
  if mode == 2 {
    if !top {
      return Err("8x16 vertical prediction without top samples")
    }
    let lo = h264pv_load4(dst, off - stride)
    let hi = h264pv_load4(dst, off - stride + 4)
    for j = 0; j < 16; j = j + 1 {
      let p = off + j * stride
      h264pv_store4(dst, p, lo)
      h264pv_store4(dst, p + 4, hi)
    }
  } else if mode == 1 {
    if !left {
      return Err("8x16 horizontal prediction without left samples")
    }
    for j = 0; j < 16; j = j + 1 {
      let v = @simd.i32x4_splat(dst[off - 1 + j * stride].reinterpret_as_uint())
      let p = off + j * stride
      h264pv_store4(dst, p, v)
      h264pv_store4(dst, p + 4, v)
    }
  } else if mode == 0 {
    if !top || !left {
      return Err("8x16 DC prediction without both edges")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    let mut dc2 = 0
    let mut dc3 = 0
    let mut dc4 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - 1 + i * stride] + dst[off - stride + i]
      dc1 = dc1 + dst[off - stride + 4 + i]
      dc2 = dc2 + dst[off - 1 + (i + 4) * stride]
      dc3 = dc3 + dst[off - 1 + (i + 8) * stride]
      dc4 = dc4 + dst[off - 1 + (i + 12) * stride]
    }
    let lvals = [(dc0 + 4) >> 3, (dc2 + 2) >> 2, (dc3 + 2) >> 2, (dc4 + 2) >> 2]
    let rvals = [
      (dc1 + 2) >> 2,
      (dc1 + dc2 + 4) >> 3,
      (dc1 + dc3 + 4) >> 3,
      (dc1 + dc4 + 4) >> 3,
    ]
    for band = 0; band < 4; band = band + 1 {
      let vl = @simd.i32x4_splat(lvals[band].reinterpret_as_uint())
      let vr = @simd.i32x4_splat(rvals[band].reinterpret_as_uint())
      for j = 0; j < 4; j = j + 1 {
        let p = off + (band * 4 + j) * stride
        h264pv_store4(dst, p, vl)
        h264pv_store4(dst, p + 4, vr)
      }
    }
  } else if mode == 4 {
    if !left {
      return Err("8x16 left DC without left samples")
    }
    for quad = 0; quad < 4; quad = quad + 1 {
      let mut dc = 0
      for i = 0; i < 4; i = i + 1 {
        dc = dc + dst[off - 1 + (quad * 4 + i) * stride]
      }
      let v = @simd.i32x4_splat(((dc + 2) >> 2).reinterpret_as_uint())
      for j = 0; j < 4; j = j + 1 {
        let p = off + (quad * 4 + j) * stride
        h264pv_store4(dst, p, v)
        h264pv_store4(dst, p + 4, v)
      }
    }
  } else if mode == 5 {
    if !top {
      return Err("8x16 top DC without top samples")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - stride + i]
      dc1 = dc1 + dst[off - stride + 4 + i]
    }
    let v0 = @simd.i32x4_splat(((dc0 + 2) >> 2).reinterpret_as_uint())
    let v1 = @simd.i32x4_splat(((dc1 + 2) >> 2).reinterpret_as_uint())
    for j = 0; j < 16; j = j + 1 {
      let p = off + j * stride
      h264pv_store4(dst, p, v0)
      h264pv_store4(dst, p + 4, v1)
    }
  } else if mode == 6 {
    let v = @simd.i32x4_splat((1 << (bit_depth - 1)).reinterpret_as_uint())
    for j = 0; j < 16; j = j + 1 {
      let p = off + j * stride
      h264pv_store4(dst, p, v)
      h264pv_store4(dst, p + 4, v)
    }
  } else if mode == 3 {
    if !top || !left {
      return Err("8x16 plane prediction without both edges")
    }
    let tl = dst[off - stride - 1]
    let top_at = fn(i : Int32) -> Int32 {
      if i < 0 {
        tl
      } else {
        dst[off - stride + i]
      }
    }
    let left_at = fn(y : Int32) -> Int32 {
      if y < 0 {
        tl
      } else {
        dst[off + y * stride - 1]
      }
    }
    let mut h = top_at(4) - top_at(2)
    let mut v = left_at(8) - left_at(6)
    for k = 2; k <= 4; k = k + 1 {
      h = h + k * (top_at(3 + k) - top_at(3 - k))
      v = v + k * (left_at(7 + k) - left_at(7 - k))
    }
    for k = 5; k <= 8; k = k + 1 {
      v = v + k * (left_at(7 + k) - left_at(7 - k))
    }
    h = (17 * h + 16) >> 5
    v = (5 * v + 32) >> 6
    let a0 = 16 * (left_at(15) + top_at(7) + 1) - 7 * v - 3 * h
    let hv = @simd.i32x4_splat(h.reinterpret_as_uint())
    let s0 = @simd.i32x4_const(0U, 1U, 2U, 3U)
    let s1 = @simd.i32x4_const(4U, 5U, 6U, 7U)
    let h0 = @simd.i32x4_mul(hv, s0)
    let h1 = @simd.i32x4_mul(hv, s1)
    for j = 0; j < 16; j = j + 1 {
      let b = @simd.i32x4_splat((a0 + j * v).reinterpret_as_uint())
      let p = off + j * stride
      h264pv_store4(
        dst,
        p,
        h264pv_clip_lanes(
          @simd.i32x4_shr_s(@simd.i32x4_add(b, h0), 5),
          bit_depth,
        ),
      )
      h264pv_store4(
        dst,
        p + 4,
        h264pv_clip_lanes(
          @simd.i32x4_shr_s(@simd.i32x4_add(b, h1), 5),
          bit_depth,
        ),
      )
    }
  } else {
    return Err("unsupported 8x16 prediction mode")
  }
  Ok(())
}

///|
/// `pred8x8l_*`: 8x8 luma intra prediction (`h264_intrapred.asm`), 2x `i32x4`
/// per row for reference smoothing + all 12 modes, bit-exact against
/// `libavcodec/h264_pred8x8l.mbt`.
#cfg(any(target="native", target="wasm"))
pub fn h264_pred8x8l_v128(
  plane : Array[Int32],
  base : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  topright : Bool,
  topleft~ : Bool = top && left,
  bit_depth~ : Int32 = 8,
) -> Result[Unit, String] {
  let mid = 1 << (bit_depth - 1)
  let top_raw : Array[Int32] = Array::make(16, mid)
  let left_raw : Array[Int32] = Array::make(8, mid)
  let has_topleft = topleft
  let has_topright = top && topright
  let lt = if has_topleft { plane[base - stride - 1] } else { mid }
  if top {
    h264pv_store4(top_raw, 0, h264pv_load4(plane, base - stride))
    h264pv_store4(top_raw, 4, h264pv_load4(plane, base - stride + 4))
    if has_topright {
      h264pv_store4(top_raw, 8, h264pv_load4(plane, base - stride + 8))
      h264pv_store4(top_raw, 12, h264pv_load4(plane, base - stride + 12))
    } else {
      let vt7 = @simd.i32x4_splat(top_raw[7].reinterpret_as_uint())
      h264pv_store4(top_raw, 8, vt7)
      h264pv_store4(top_raw, 12, vt7)
    }
  }
  if left {
    for i = 0; i < 8; i = i + 1 {
      left_raw[i] = plane[base - 1 + i * stride]
    }
  }
  let two = @simd.i32x4_splat(2U)
  let one = @simd.i32x4_splat(1U)
  let filt3 = fn(a : V128, b : V128, c : V128) -> V128 {
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(a, c),
        @simd.i32x4_add(@simd.i32x4_add(b, b), two),
      ),
      2,
    )
  }
  let filt2 = fn(a : V128, b : V128) -> V128 {
    @simd.i32x4_shr_s(@simd.i32x4_add(@simd.i32x4_add(a, b), one), 1)
  }
  let t : Array[Int32] = Array::make(18, 0)
  let l : Array[Int32] = Array::make(10, 0)
  let t_pad : Array[Int32] = Array::make(18, 0)
  t_pad[0] = if has_topleft { lt } else { top_raw[0] }
  for i = 0; i < 16; i = i + 1 {
    t_pad[i + 1] = top_raw[i]
  }
  t_pad[17] = top_raw[15]
  // Filter t[0..7] in two i32x4 steps
  h264pv_store4(
    t,
    0,
    filt3(
      h264pv_load4(t_pad, 0),
      h264pv_load4(t_pad, 1),
      h264pv_load4(t_pad, 2),
    ),
  )
  h264pv_store4(
    t,
    4,
    filt3(
      h264pv_load4(t_pad, 4),
      h264pv_load4(t_pad, 5),
      h264pv_load4(t_pad, 6),
    ),
  )
  t[7] = (
      (if has_topright { top_raw[8] } else { top_raw[7] }) +
      2 * top_raw[7] +
      top_raw[6] +
      2
    ) >>
    2

  let l_pad : Array[Int32] = Array::make(10, 0)
  l_pad[0] = if has_topleft { lt } else { left_raw[0] }
  for i = 0; i < 8; i = i + 1 {
    l_pad[i + 1] = left_raw[i]
  }
  l_pad[9] = left_raw[7]
  h264pv_store4(
    l,
    0,
    filt3(
      h264pv_load4(l_pad, 0),
      h264pv_load4(l_pad, 1),
      h264pv_load4(l_pad, 2),
    ),
  )
  h264pv_store4(
    l,
    4,
    filt3(
      h264pv_load4(l_pad, 4),
      h264pv_load4(l_pad, 5),
      h264pv_load4(l_pad, 6),
    ),
  )
  let ltf = (left_raw[0] + 2 * lt + top_raw[0] + 2) >> 2
  if mode == 3 || mode == 7 {
    if has_topright {
      h264pv_store4(
        t,
        8,
        filt3(
          h264pv_load4(t_pad, 8),
          h264pv_load4(t_pad, 9),
          h264pv_load4(t_pad, 10),
        ),
      )
      h264pv_store4(
        t,
        12,
        filt3(
          h264pv_load4(t_pad, 12),
          h264pv_load4(t_pad, 13),
          h264pv_load4(t_pad, 14),
        ),
      )
    } else {
      let vt7 = @simd.i32x4_splat(top_raw[7].reinterpret_as_uint())
      h264pv_store4(t, 8, vt7)
      h264pv_store4(t, 12, vt7)
    }
    t[16] = t[15]
  }
  if mode == 0 {
    if !top {
      return Err("8x8 vertical prediction without top samples")
    }
    let lo = h264pv_load4(t, 0)
    let hi = h264pv_load4(t, 4)
    for j = 0; j < 8; j = j + 1 {
      let p = base + j * stride
      h264pv_store4(plane, p, lo)
      h264pv_store4(plane, p + 4, hi)
    }
  } else if mode == 1 {
    if !left {
      return Err("8x8 horizontal prediction without left samples")
    }
    for j = 0; j < 8; j = j + 1 {
      let v = @simd.i32x4_splat(l[j].reinterpret_as_uint())
      let p = base + j * stride
      h264pv_store4(plane, p, v)
      h264pv_store4(plane, p + 4, v)
    }
  } else if mode == 2 || mode == 9 || mode == 10 || mode == 11 {
    let vt = @simd.i32x4_add(h264pv_load4(t, 0), h264pv_load4(t, 4))
    let vl = @simd.i32x4_add(h264pv_load4(l, 0), h264pv_load4(l, 4))
    let sum_t = @simd.i32x4_extract_lane(vt, 0).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vt, 1).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vt, 2).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vt, 3).reinterpret_as_int()
    let sum_l = @simd.i32x4_extract_lane(vl, 0).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vl, 1).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vl, 2).reinterpret_as_int() +
      @simd.i32x4_extract_lane(vl, 3).reinterpret_as_int()
    let dc = if mode == 11 {
      mid
    } else if mode == 9 {
      (sum_l + 4) >> 3
    } else if mode == 10 {
      (sum_t + 4) >> 3
    } else if top && left {
      (sum_t + sum_l + 8) >> 4
    } else if top {
      (sum_t + 4) >> 3
    } else if left {
      (sum_l + 4) >> 3
    } else {
      mid
    }
    let v = @simd.i32x4_splat(dc.reinterpret_as_uint())
    for j = 0; j < 8; j = j + 1 {
      let p = base + j * stride
      h264pv_store4(plane, p, v)
      h264pv_store4(plane, p + 4, v)
    }
  } else if mode == 3 {
    // DIAG_DOWN_LEFT: row j has `filt3(t[j+x], t[j+x+1], t[j+x+2])` with t[16]=t[15]
    let d : Array[Int32] = Array::make(16, 0)
    h264pv_store4(
      d,
      0,
      filt3(h264pv_load4(t, 0), h264pv_load4(t, 1), h264pv_load4(t, 2)),
    )
    h264pv_store4(
      d,
      4,
      filt3(h264pv_load4(t, 4), h264pv_load4(t, 5), h264pv_load4(t, 6)),
    )
    h264pv_store4(
      d,
      8,
      filt3(h264pv_load4(t, 8), h264pv_load4(t, 9), h264pv_load4(t, 10)),
    )
    h264pv_store4(
      d,
      12,
      filt3(h264pv_load4(t, 12), h264pv_load4(t, 13), h264pv_load4(t, 14)),
    )
    for j = 0; j < 8; j = j + 1 {
      let p = base + j * stride
      h264pv_store4(plane, p, h264pv_load4(d, j))
      h264pv_store4(plane, p + 4, h264pv_load4(d, j + 4))
    }
  } else if mode == 4 {
    // DIAG_DOWN_RIGHT
    let e : Array[Int32] = [
      l[7],
      l[6],
      l[5],
      l[4],
      l[3],
      l[2],
      l[1],
      l[0],
      ltf,
      t[0],
      t[1],
      t[2],
      t[3],
      t[4],
      t[5],
      t[6],
      t[7],
    ]
    let d : Array[Int32] = Array::make(16, 0)
    h264pv_store4(
      d,
      0,
      filt3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2)),
    )
    h264pv_store4(
      d,
      4,
      filt3(h264pv_load4(e, 4), h264pv_load4(e, 5), h264pv_load4(e, 6)),
    )
    h264pv_store4(
      d,
      8,
      filt3(h264pv_load4(e, 8), h264pv_load4(e, 9), h264pv_load4(e, 10)),
    )
    h264pv_store4(
      d,
      12,
      filt3(
        @simd.i32x4_const(
          e[12].reinterpret_as_uint(),
          e[13].reinterpret_as_uint(),
          e[14].reinterpret_as_uint(),
          0U,
        ),
        @simd.i32x4_const(
          e[13].reinterpret_as_uint(),
          e[14].reinterpret_as_uint(),
          e[15].reinterpret_as_uint(),
          0U,
        ),
        @simd.i32x4_const(
          e[14].reinterpret_as_uint(),
          e[15].reinterpret_as_uint(),
          e[16].reinterpret_as_uint(),
          0U,
        ),
      ),
    )
    for j = 0; j < 8; j = j + 1 {
      let p = base + j * stride
      let s = 7 - j
      h264pv_store4(plane, p, h264pv_load4(d, s))
      h264pv_store4(plane, p + 4, h264pv_load4(d, s + 4))
    }
  } else if mode == 5 {
    // VERT_RIGHT
    let e : Array[Int32] = [
      l[6],
      l[5],
      l[4],
      l[3],
      l[2],
      l[1],
      l[0],
      ltf,
      t[0],
      t[1],
      t[2],
      t[3],
      t[4],
      t[5],
      t[6],
      t[7],
    ]
    let ve : Array[Int32] = Array::make(12, 0)
    let vo : Array[Int32] = Array::make(12, 0)
    // Left part (indices 0..2 of ve, 0..3 of vo from left edge)
    let ld = filt3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2))
    let ld2 = filt3(h264pv_load4(e, 4), h264pv_load4(e, 5), h264pv_load4(e, 6))
    // ve[0..2] = ld2[1..3]?? Wait: for y=2..7, x=0..2:
    // y=2: x=0 => (ltf+2*l0+l1+2)>>2 = e[7]+2*e[6]+e[5] = ld2[1]!
    // y=4: x=0 => (l1+2*l2+l3+2)>>2 = e[5]+2*e[4]+e[3] = filt3(e[3],e[4],e[5])
    // y=6: x=0 => (l3+2*l4+l5+2)>>2 = e[3]+2*e[2]+e[1] = ld[1]
    // Even simpler: compute all 6 left-diagonal 3-taps from e[0..7] directly:
    let la = filt3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2)) // e0..e5: indices 0,1,2,3 => l5,l4,l3,l2 centered
    let lb = filt3(h264pv_load4(e, 4), h264pv_load4(e, 5), h264pv_load4(e, 6)) // e4..e9: indices 0,1,2,3 => l1,l0,ltf,t0 centered
    let _ = ld
    let _ = ld2
    ve[0] = @simd.i32x4_extract_lane(la, 1).reinterpret_as_int() // l3+2*l4+l5 (y=6,x=0)
    ve[1] = @simd.i32x4_extract_lane(la, 3).reinterpret_as_int() // l1+2*l2+l3 (y=4,x=0)
    ve[2] = @simd.i32x4_extract_lane(lb, 1).reinterpret_as_int() // ltf+2*l0+l1 (y=2,x=0)
    vo[0] = @simd.i32x4_extract_lane(la, 0).reinterpret_as_int() // l4+2*l5+l6 (y=7,x=0)
    vo[1] = @simd.i32x4_extract_lane(la, 2).reinterpret_as_int() // l2+2*l3+l4 (y=5,x=0)
    vo[2] = @simd.i32x4_extract_lane(lb, 0).reinterpret_as_int() // l0+2*l1+l2 (y=3,x=0)
    // ve[3..10] = filt2(e[7..14], e[8..15])
    h264pv_store4(ve, 3, filt2(h264pv_load4(e, 7), h264pv_load4(e, 8)))
    h264pv_store4(ve, 7, filt2(h264pv_load4(e, 11), h264pv_load4(e, 12)))
    // vo[3..10] = filt3(e[6..13], e[7..14], e[8..15])
    h264pv_store4(
      vo,
      3,
      filt3(h264pv_load4(e, 6), h264pv_load4(e, 7), h264pv_load4(e, 8)),
    )
    h264pv_store4(
      vo,
      7,
      filt3(h264pv_load4(e, 10), h264pv_load4(e, 11), h264pv_load4(e, 12)),
    )
    for j = 0; j < 4; j = j + 1 {
      let pe = base + j * 2 * stride
      let po = base + (j * 2 + 1) * stride
      let s = 3 - j
      h264pv_store4(plane, pe, h264pv_load4(ve, s))
      h264pv_store4(plane, pe + 4, h264pv_load4(ve, s + 4))
      h264pv_store4(plane, po, h264pv_load4(vo, s))
      h264pv_store4(plane, po + 4, h264pv_load4(vo, s + 4))
    }
  } else if mode == 6 {
    // HOR_DOWN
    let e : Array[Int32] = [
      l[7],
      l[6],
      l[5],
      l[4],
      l[3],
      l[2],
      l[1],
      l[0],
      ltf,
      t[0],
      t[1],
      t[2],
      t[3],
      t[4],
      t[5],
      t[6],
    ]
    let v : Array[Int32] = Array::make(24, 0)
    let a2_0 = filt2(h264pv_load4(e, 0), h264pv_load4(e, 1))
    let a2_1 = filt2(h264pv_load4(e, 4), h264pv_load4(e, 5))
    let a3_0 = filt3(h264pv_load4(e, 0), h264pv_load4(e, 1), h264pv_load4(e, 2))
    let a3_1 = filt3(h264pv_load4(e, 4), h264pv_load4(e, 5), h264pv_load4(e, 6))
    for k = 0; k < 4; k = k + 1 {
      v[2 * k] = @simd.i32x4_extract_lane(a2_0, k).reinterpret_as_int()
      v[2 * k + 1] = @simd.i32x4_extract_lane(a3_0, k).reinterpret_as_int()
      v[8 + 2 * k] = @simd.i32x4_extract_lane(a2_1, k).reinterpret_as_int()
      v[8 + 2 * k + 1] = @simd.i32x4_extract_lane(a3_1, k).reinterpret_as_int()
    }
    // Top extension: v[16..21] = filt3(e[8..13], e[9..14], e[10..15])
    h264pv_store4(
      v,
      16,
      filt3(h264pv_load4(e, 8), h264pv_load4(e, 9), h264pv_load4(e, 10)),
    )
    let t_tail = filt3(
      @simd.i32x4_const(
        e[12].reinterpret_as_uint(),
        e[13].reinterpret_as_uint(),
        0U,
        0U,
      ),
      @simd.i32x4_const(
        e[13].reinterpret_as_uint(),
        e[14].reinterpret_as_uint(),
        0U,
        0U,
      ),
      @simd.i32x4_const(
        e[14].reinterpret_as_uint(),
        e[15].reinterpret_as_uint(),
        0U,
        0U,
      ),
    )
    v[20] = @simd.i32x4_extract_lane(t_tail, 0).reinterpret_as_int()
    v[21] = @simd.i32x4_extract_lane(t_tail, 1).reinterpret_as_int()
    for j = 0; j < 8; j = j + 1 {
      let p = base + j * stride
      let s = 14 - 2 * j
      h264pv_store4(plane, p, h264pv_load4(v, s))
      h264pv_store4(plane, p + 4, h264pv_load4(v, s + 4))
    }
  } else if mode == 7 {
    // VERT_LEFT
    let ve : Array[Int32] = Array::make(12, 0)
    let vo : Array[Int32] = Array::make(12, 0)
    h264pv_store4(ve, 0, filt2(h264pv_load4(t, 0), h264pv_load4(t, 1)))
    h264pv_store4(ve, 4, filt2(h264pv_load4(t, 4), h264pv_load4(t, 5)))
    h264pv_store4(ve, 8, filt2(h264pv_load4(t, 8), h264pv_load4(t, 9)))
    h264pv_store4(
      vo,
      0,
      filt3(h264pv_load4(t, 0), h264pv_load4(t, 1), h264pv_load4(t, 2)),
    )
    h264pv_store4(
      vo,
      4,
      filt3(h264pv_load4(t, 4), h264pv_load4(t, 5), h264pv_load4(t, 6)),
    )
    h264pv_store4(
      vo,
      8,
      filt3(h264pv_load4(t, 8), h264pv_load4(t, 9), h264pv_load4(t, 10)),
    )
    for j = 0; j < 4; j = j + 1 {
      let pe = base + j * 2 * stride
      let po = base + (j * 2 + 1) * stride
      h264pv_store4(plane, pe, h264pv_load4(ve, j))
      h264pv_store4(plane, pe + 4, h264pv_load4(ve, j + 4))
      h264pv_store4(plane, po, h264pv_load4(vo, j))
      h264pv_store4(plane, po + 4, h264pv_load4(vo, j + 4))
    }
  } else if mode == 8 {
    // HOR_UP
    let l7 = l[7]
    l[8] = l7
    l[9] = l7
    let v : Array[Int32] = Array::make(24, l7)
    let a2_0 = filt2(h264pv_load4(l, 0), h264pv_load4(l, 1))
    let a2_1 = filt2(h264pv_load4(l, 4), h264pv_load4(l, 5))
    let a3_0 = filt3(h264pv_load4(l, 0), h264pv_load4(l, 1), h264pv_load4(l, 2))
    let a3_1 = filt3(h264pv_load4(l, 4), h264pv_load4(l, 5), h264pv_load4(l, 6))
    for k = 0; k < 4; k = k + 1 {
      v[2 * k] = @simd.i32x4_extract_lane(a2_0, k).reinterpret_as_int()
      v[2 * k + 1] = @simd.i32x4_extract_lane(a3_0, k).reinterpret_as_int()
    }
    for k = 0; k < 3; k = k + 1 {
      v[8 + 2 * k] = @simd.i32x4_extract_lane(a2_1, k).reinterpret_as_int()
      v[8 + 2 * k + 1] = @simd.i32x4_extract_lane(a3_1, k).reinterpret_as_int()
    }
    for j = 0; j < 8; j = j + 1 {
      let p = base + j * stride
      let s = 2 * j
      h264pv_store4(plane, p, h264pv_load4(v, s))
      h264pv_store4(plane, p + 4, h264pv_load4(v, s + 4))
    }
  } else {
    return Err("invalid 8x8 intra mode")
  }
  Ok(())
}
