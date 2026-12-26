///|
/// SIMD (`@v128`) kernels for AV1 post-decoding filters:
///   - `av1_cdef_filter_core_v128`: CDEF directional constrained filter
///     (4 pixels/step in `i32x4`, 8/10/12-bit, all 3 strength combinations),
///     against dav1d `src/x86/cdef.asm`.
/// Copyright © 2018, VideoLAN and dav1d authors
/// Copyright © 2018, Two Orioles, LLC
/// dav1d is BSD-2-Clause; this port keeps the same algorithm with LGPL-2.1-or-later packaging. See LICENSE.md.
///   - `av1_lr_wiener_h_v128`, `av1_lr_wiener_v_v128`,
///     `av1_lr_wiener_hv_combine_v128`: 7-tap separable Wiener loop
///     restoration (4 pixels/step in `i32x4`, 8/10/12-bit), against dav1d
///     `src/x86/looprestoration.asm`.
///
/// Bit-exact against `libavcodec/av1_cdef.mbt` and
/// `libavcodec/av1_lr_filter.mbt`. Gated to `native`/`wasm`.

///|
#cfg(any(target="native", target="wasm"))
let av1v_cdef_dirs : FixedArray[Int32] = [
  12, 24, 12, 23, -11, -22, 1, -10, 1, 2, 1, 14, 13, 26, 12, 25, 12, 24, 12, 23,
  -11, -22, 1, -10,
]

///|
#cfg(any(target="native", target="wasm"))
fn av1v_load4(a : FixedArray[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_store4(a : FixedArray[Int32], at : Int32, v : V128) -> Unit {
  a[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_cdef_constrain(diff : V128, vthresh : V128, shift : Int32) -> V128 {
  let zero = @simd.i32x4_splat(0U)
  let adiff = @simd.i32x4_abs(diff)
  let capped = @simd.i32x4_max_s(
    zero,
    @simd.i32x4_sub(vthresh, @simd.i32x4_shr_s(adiff, shift)),
  )
  let mag = @simd.i32x4_min_s(adiff, capped)
  let neg_mask = @simd.i32x4_lt_s(diff, zero)
  @simd.v128_bitselect(@simd.i32x4_neg(mag), mag, neg_mask)
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_cdef_round(sum : V128) -> V128 {
  let eight = @simd.i32x4_splat(8U)
  @simd.i32x4_shr_s(
    @simd.i32x4_add(@simd.i32x4_add(sum, @simd.i32x4_shr_s(sum, 31)), eight),
    4,
  )
}

///|
/// Core filtering pass of `av1_cdef_filter_block` over the padded 12x12 `tmp`
/// neighborhood, processing 4 pixels per step in `i32x4` (`w` is 4 or 8).
#cfg(any(target="native", target="wasm"))
pub fn av1_cdef_filter_core_v128(
  tmp : FixedArray[Int32],
  snap : FixedArray[Int32],
  dst : FixedArray[Int32],
  x0 : Int32,
  y0 : Int32,
  stride : Int32,
  w : Int32,
  h : Int32,
  pri_strength : Int32,
  sec_strength : Int32,
  pri_tap : Int32,
  pri_shift : Int32,
  sec_shift : Int32,
  dir : Int32,
  pixel_max : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let vmax_lim = @simd.i32x4_splat(pixel_max.reinterpret_as_uint())
  let vpri_th = @simd.i32x4_splat(pri_strength.reinterpret_as_uint())
  let vsec_th = @simd.i32x4_splat(sec_strength.reinterpret_as_uint())
  for y in 0..<h {
    let mut x = 0
    while x + 4 <= w {
      let sbase = (y0 + y) * stride + x0 + x
      let px = av1v_load4(snap, sbase)
      let tb = (y + 2) * 12 + (x + 2)
      let mut sum = zero
      if pri_strength != 0 && sec_strength != 0 {
        let mut vmin = px
        let mut vmax = px
        let mut pri_tap_k = pri_tap
        for k in 0..<2 {
          let off1 = av1v_cdef_dirs[(dir + 2) * 2 + k]
          let off2 = av1v_cdef_dirs[(dir + 4) * 2 + k]
          let off3 = av1v_cdef_dirs[dir * 2 + k]
          let vp = @simd.i32x4_splat(pri_tap_k.reinterpret_as_uint())
          let p0 = av1v_load4(tmp, tb + off1)
          let p1 = av1v_load4(tmp, tb - off1)
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vp,
              av1v_cdef_constrain(@simd.i32x4_sub(p0, px), vpri_th, pri_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vp,
              av1v_cdef_constrain(@simd.i32x4_sub(p1, px), vpri_th, pri_shift),
            ),
          )
          pri_tap_k = (pri_tap_k & 3) | 2
          vmin = @simd.i32x4_min_u(@simd.i32x4_min_u(vmin, p0), p1)
          vmax = @simd.i32x4_max_s(@simd.i32x4_max_s(vmax, p0), p1)
          let s0 = av1v_load4(tmp, tb + off2)
          let s1 = av1v_load4(tmp, tb - off2)
          let s2 = av1v_load4(tmp, tb + off3)
          let s3 = av1v_load4(tmp, tb - off3)
          let vs = @simd.i32x4_splat((2 - k).reinterpret_as_uint())
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s0, px), vsec_th, sec_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s1, px), vsec_th, sec_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s2, px), vsec_th, sec_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s3, px), vsec_th, sec_shift),
            ),
          )
          vmin = @simd.i32x4_min_u(
            @simd.i32x4_min_u(vmin, @simd.i32x4_min_u(s0, s1)),
            @simd.i32x4_min_u(s2, s3),
          )
          vmax = @simd.i32x4_max_s(
            @simd.i32x4_max_s(vmax, @simd.i32x4_max_s(s0, s1)),
            @simd.i32x4_max_s(s2, s3),
          )
        }
        let v = @simd.i32x4_min_s(
          @simd.i32x4_max_s(@simd.i32x4_add(px, av1v_cdef_round(sum)), vmin),
          vmax,
        )
        av1v_store4(dst, sbase, v)
      } else if pri_strength != 0 {
        let mut pri_tap_k = pri_tap
        for k in 0..<2 {
          let off = av1v_cdef_dirs[(dir + 2) * 2 + k]
          let vp = @simd.i32x4_splat(pri_tap_k.reinterpret_as_uint())
          let p0 = av1v_load4(tmp, tb + off)
          let p1 = av1v_load4(tmp, tb - off)
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vp,
              av1v_cdef_constrain(@simd.i32x4_sub(p0, px), vpri_th, pri_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vp,
              av1v_cdef_constrain(@simd.i32x4_sub(p1, px), vpri_th, pri_shift),
            ),
          )
          pri_tap_k = (pri_tap_k & 3) | 2
        }
        let v = @simd.i32x4_min_s(
          @simd.i32x4_max_s(@simd.i32x4_add(px, av1v_cdef_round(sum)), zero),
          vmax_lim,
        )
        av1v_store4(dst, sbase, v)
      } else {
        for k in 0..<2 {
          let off1 = av1v_cdef_dirs[(dir + 4) * 2 + k]
          let off2 = av1v_cdef_dirs[dir * 2 + k]
          let s0 = av1v_load4(tmp, tb + off1)
          let s1 = av1v_load4(tmp, tb - off1)
          let s2 = av1v_load4(tmp, tb + off2)
          let s3 = av1v_load4(tmp, tb - off2)
          let vs = @simd.i32x4_splat((2 - k).reinterpret_as_uint())
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s0, px), vsec_th, sec_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s1, px), vsec_th, sec_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s2, px), vsec_th, sec_shift),
            ),
          )
          sum = @simd.i32x4_add(
            sum,
            @simd.i32x4_mul(
              vs,
              av1v_cdef_constrain(@simd.i32x4_sub(s3, px), vsec_th, sec_shift),
            ),
          )
        }
        let v = @simd.i32x4_min_s(
          @simd.i32x4_max_s(@simd.i32x4_add(px, av1v_cdef_round(sum)), zero),
          vmax_lim,
        )
        av1v_store4(dst, sbase, v)
      }
      x += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_iclip(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// `wiener_filter_h` (7-tap horizontal Wiener pass, `i32x4` on interior).
#cfg(any(target="native", target="wasm"))
pub fn av1_lr_wiener_h_v128(
  hor : FixedArray[Int32],
  dst_base : Int32,
  left : FixedArray[Int32]?,
  left_off : Int32,
  src : FixedArray[Int32],
  src_off : Int32,
  fh : FixedArray[Int32],
  w : Int32,
  edges : Int32,
  bd : Int32,
) -> Unit {
  let round_bits_h = if bd == 12 { 5 } else { 3 }
  let rounding_off_h = 1 << (round_bits_h - 1)
  let clip_max = (1 << (bd + 1 + 7 - round_bits_h)) - 1
  let base_sum = 1 << (bd + 6)
  // Left border: x = 0..min(3, w)
  let head = if w < 3 { w } else { 3 }
  for x in 0..<head {
    let mut sum = base_sum
    if bd == 8 {
      sum = sum + src[src_off + x] * 128
    }
    for i in 0..<7 {
      let idx = x + i - 3
      let v = if idx < 0 {
        if (edges & 1) == 0 {
          src[src_off]
        } else {
          match left {
            Some(l) => l[left_off + 4 + idx]
            None => src[src_off + idx]
          }
        }
      } else if idx >= w && (edges & 2) == 0 {
        src[src_off + w - 1]
      } else {
        src[src_off + idx]
      }
      sum = sum + v * fh[i]
    }
    hor[dst_base + x] = av1v_iclip(
      (sum + rounding_off_h) >> round_bits_h,
      0,
      clip_max,
    )
  }
  // Interior: x in 3..(w - 3), 4 pixels/step in i32x4 (zero edge branching)
  let interior_end = w - 3
  let mut x = head
  if x + 4 <= interior_end {
    let vbase = @simd.i32x4_splat(
      (base_sum + rounding_off_h).reinterpret_as_uint(),
    )
    let vzero = @simd.i32x4_splat(0U)
    let vhi = @simd.i32x4_splat(clip_max.reinterpret_as_uint())
    let vf0 = @simd.i32x4_splat(fh[0].reinterpret_as_uint())
    let vf1 = @simd.i32x4_splat(fh[1].reinterpret_as_uint())
    let vf2 = @simd.i32x4_splat(fh[2].reinterpret_as_uint())
    let vf3 = @simd.i32x4_splat(
      (fh[3] + (if bd == 8 { 128 } else { 0 })).reinterpret_as_uint(),
    )
    let vf4 = @simd.i32x4_splat(fh[4].reinterpret_as_uint())
    let vf5 = @simd.i32x4_splat(fh[5].reinterpret_as_uint())
    let vf6 = @simd.i32x4_splat(fh[6].reinterpret_as_uint())
    while x + 4 <= interior_end {
      let p = src_off + x
      let mut s = @simd.i32x4_add(
        vbase,
        @simd.i32x4_mul(av1v_load4(src, p - 3), vf0),
      )
      s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(src, p - 2), vf1))
      s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(src, p - 1), vf2))
      s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(src, p), vf3))
      s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(src, p + 1), vf4))
      s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(src, p + 2), vf5))
      s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(src, p + 3), vf6))
      let res = @simd.i32x4_min_s(
        @simd.i32x4_max_s(@simd.i32x4_shr_s(s, round_bits_h), vzero),
        vhi,
      )
      av1v_store4(hor, dst_base + x, res)
      x += 4
    }
  }
  // Right border tail
  while x < w {
    let mut sum = base_sum
    if bd == 8 {
      sum = sum + src[src_off + x] * 128
    }
    for i in 0..<7 {
      let idx = x + i - 3
      let v = if idx < 0 {
        if (edges & 1) == 0 {
          src[src_off]
        } else {
          match left {
            Some(l) => l[left_off + 4 + idx]
            None => src[src_off + idx]
          }
        }
      } else if idx >= w && (edges & 2) == 0 {
        src[src_off + w - 1]
      } else {
        src[src_off + idx]
      }
      sum = sum + v * fh[i]
    }
    hor[dst_base + x] = av1v_iclip(
      (sum + rounding_off_h) >> round_bits_h,
      0,
      clip_max,
    )
    x += 1
  }
}

///|
/// `wiener_filter_v` / `wiener_filter_hv` vertical combine:
/// combines 6 stored horizontal rows `hor[ptrs[0..5] * 390 + i]` plus a 7th
/// row `row6[row6_off + i]` with `fv[0..6]`, 4 pixels/step in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn av1_lr_wiener_v_row_v128(
  plane : FixedArray[Int32],
  p_off : Int32,
  hor : FixedArray[Int32],
  ptrs : FixedArray[Int32],
  row6 : FixedArray[Int32],
  row6_off : Int32,
  fv : FixedArray[Int32],
  w : Int32,
  bd : Int32,
) -> Unit {
  let round_bits_v = if bd == 12 { 9 } else { 11 }
  let rounding_off_v = 1 << (round_bits_v - 1)
  let round_offset = 1 << (bd + round_bits_v - 1)
  let pixel_max = (1 << bd) - 1
  let r0 = ptrs[0] * 390
  let r1 = ptrs[1] * 390
  let r2 = ptrs[2] * 390
  let r3 = ptrs[3] * 390
  let r4 = ptrs[4] * 390
  let r5 = ptrs[5] * 390
  let vbase = @simd.i32x4_splat(
    (-round_offset + rounding_off_v).reinterpret_as_uint(),
  )
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(pixel_max.reinterpret_as_uint())
  let vf0 = @simd.i32x4_splat(fv[0].reinterpret_as_uint())
  let vf1 = @simd.i32x4_splat(fv[1].reinterpret_as_uint())
  let vf2 = @simd.i32x4_splat(fv[2].reinterpret_as_uint())
  let vf3 = @simd.i32x4_splat(fv[3].reinterpret_as_uint())
  let vf4 = @simd.i32x4_splat(fv[4].reinterpret_as_uint())
  let vf5 = @simd.i32x4_splat(fv[5].reinterpret_as_uint())
  let vf6 = @simd.i32x4_splat(fv[6].reinterpret_as_uint())
  let mut i = 0
  while i + 4 <= w {
    let mut s = @simd.i32x4_add(
      vbase,
      @simd.i32x4_mul(av1v_load4(hor, r0 + i), vf0),
    )
    s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(hor, r1 + i), vf1))
    s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(hor, r2 + i), vf2))
    s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(hor, r3 + i), vf3))
    s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(hor, r4 + i), vf4))
    s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(hor, r5 + i), vf5))
    s = @simd.i32x4_add(s, @simd.i32x4_mul(av1v_load4(row6, row6_off + i), vf6))
    let res = @simd.i32x4_min_s(
      @simd.i32x4_max_s(@simd.i32x4_shr_s(s, round_bits_v), vzero),
      vhi,
    )
    av1v_store4(plane, p_off + i, res)
    i += 4
  }
  while i < w {
    let sum = -round_offset +
      hor[r0 + i] * fv[0] +
      hor[r1 + i] * fv[1] +
      hor[r2 + i] * fv[2] +
      hor[r3 + i] * fv[3] +
      hor[r4 + i] * fv[4] +
      hor[r5 + i] * fv[5] +
      row6[row6_off + i] * fv[6]
    plane[p_off + i] = av1v_iclip(
      (sum + rounding_off_v) >> round_bits_v,
      0,
      pixel_max,
    )
    i += 1
  }
}

///|
/// `sgr_box3_row_v`: vertical sum of 3 rows of `sq` and `sum` (`i32x4`).
#cfg(any(target="native", target="wasm"))
pub fn av1_sgr_box3_row_v_v128(
  sq : FixedArray[Int32],
  sqp : FixedArray[Int32],
  sq_out : FixedArray[Int32],
  sq_out_row : Int32,
  sum : FixedArray[Int32],
  smp : FixedArray[Int32],
  sum_out : FixedArray[Int32],
  sum_out_row : Int32,
  w : Int32,
) -> Unit {
  let n = w + 2
  let o1 = sq_out_row * 400
  let o2 = sum_out_row * 400
  let a0 = sqp[0] * 400
  let a1 = sqp[1] * 400
  let a2 = sqp[2] * 400
  let b0 = smp[0] * 400
  let b1 = smp[1] * 400
  let b2 = smp[2] * 400
  let mut x = 0
  while x + 4 <= n {
    let vsq = @simd.i32x4_add(
      @simd.i32x4_add(av1v_load4(sq, a0 + x), av1v_load4(sq, a1 + x)),
      av1v_load4(sq, a2 + x),
    )
    let vsm = @simd.i32x4_add(
      @simd.i32x4_add(av1v_load4(sum, b0 + x), av1v_load4(sum, b1 + x)),
      av1v_load4(sum, b2 + x),
    )
    av1v_store4(sq_out, o1 + x, vsq)
    av1v_store4(sum_out, o2 + x, vsm)
    x += 4
  }
  while x < n {
    sq_out[o1 + x] = sq[a0 + x] + sq[a1 + x] + sq[a2 + x]
    sum_out[o2 + x] = sum[b0 + x] + sum[b1 + x] + sum[b2 + x]
    x += 1
  }
}

///|
/// `sgr_box5_row_v`: vertical sum of 5 rows of `sq` and `sum` (`i32x4`).
#cfg(any(target="native", target="wasm"))
pub fn av1_sgr_box5_row_v_v128(
  sq : FixedArray[Int32],
  sqp : FixedArray[Int32],
  sq_out : FixedArray[Int32],
  sq_out_row : Int32,
  sum : FixedArray[Int32],
  smp : FixedArray[Int32],
  sum_out : FixedArray[Int32],
  sum_out_row : Int32,
  w : Int32,
) -> Unit {
  let n = w + 2
  let o1 = sq_out_row * 400
  let o2 = sum_out_row * 400
  let a0 = sqp[0] * 400
  let a1 = sqp[1] * 400
  let a2 = sqp[2] * 400
  let a3 = sqp[3] * 400
  let a4 = sqp[4] * 400
  let b0 = smp[0] * 400
  let b1 = smp[1] * 400
  let b2 = smp[2] * 400
  let b3 = smp[3] * 400
  let b4 = smp[4] * 400
  let mut x = 0
  while x + 4 <= n {
    let vsq = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_add(av1v_load4(sq, a0 + x), av1v_load4(sq, a1 + x)),
        @simd.i32x4_add(av1v_load4(sq, a2 + x), av1v_load4(sq, a3 + x)),
      ),
      av1v_load4(sq, a4 + x),
    )
    let vsm = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_add(av1v_load4(sum, b0 + x), av1v_load4(sum, b1 + x)),
        @simd.i32x4_add(av1v_load4(sum, b2 + x), av1v_load4(sum, b3 + x)),
      ),
      av1v_load4(sum, b4 + x),
    )
    av1v_store4(sq_out, o1 + x, vsq)
    av1v_store4(sum_out, o2 + x, vsm)
    x += 4
  }
  while x < n {
    sq_out[o1 + x] = sq[a0 + x] +
      sq[a1 + x] +
      sq[a2 + x] +
      sq[a3 + x] +
      sq[a4 + x]
    sum_out[o2 + x] = sum[b0 + x] +
      sum[b1 + x] +
      sum[b2 + x] +
      sum[b3 + x] +
      sum[b4 + x]
    x += 1
  }
}

///|
/// `sgr_finish_filter_row1`: 3x3 weighted filter in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn av1_sgr_finish_filter_row1_v128(
  tmp : FixedArray[Int32],
  tmp_off : Int32,
  src : FixedArray[Int32],
  src_off : Int32,
  aa : FixedArray[Int32],
  a_p : FixedArray[Int32],
  bb : FixedArray[Int32],
  b_p : FixedArray[Int32],
  p_base : Int32,
  w : Int32,
) -> Unit {
  let pa0 = a_p[p_base] * 400
  let pa1 = a_p[p_base + 1] * 400
  let pa2 = a_p[p_base + 2] * 400
  let pb0 = b_p[p_base] * 400
  let pb1 = b_p[p_base + 1] * 400
  let pb2 = b_p[p_base + 2] * 400
  let v3 = @simd.i32x4_splat(3U)
  let v4 = @simd.i32x4_splat(4U)
  let vrnd = @simd.i32x4_splat(256U)
  let mut i = 0
  while i + 4 <= w {
    let b_cross = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_add(av1v_load4(bb, pb1 + i + 1), av1v_load4(bb, pb1 + i)),
        @simd.i32x4_add(
          av1v_load4(bb, pb1 + i + 2),
          av1v_load4(bb, pb0 + i + 1),
        ),
      ),
      av1v_load4(bb, pb2 + i + 1),
    )
    let b_diag = @simd.i32x4_add(
      @simd.i32x4_add(av1v_load4(bb, pb0 + i), av1v_load4(bb, pb2 + i)),
      @simd.i32x4_add(av1v_load4(bb, pb0 + i + 2), av1v_load4(bb, pb2 + i + 2)),
    )
    let bv = @simd.i32x4_add(
      @simd.i32x4_mul(b_cross, v4),
      @simd.i32x4_mul(b_diag, v3),
    )

    let a_cross = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_add(av1v_load4(aa, pa1 + i + 1), av1v_load4(aa, pa1 + i)),
        @simd.i32x4_add(
          av1v_load4(aa, pa1 + i + 2),
          av1v_load4(aa, pa0 + i + 1),
        ),
      ),
      av1v_load4(aa, pa2 + i + 1),
    )
    let a_diag = @simd.i32x4_add(
      @simd.i32x4_add(av1v_load4(aa, pa0 + i), av1v_load4(aa, pa2 + i)),
      @simd.i32x4_add(av1v_load4(aa, pa0 + i + 2), av1v_load4(aa, pa2 + i + 2)),
    )
    let av = @simd.i32x4_add(
      @simd.i32x4_mul(a_cross, v4),
      @simd.i32x4_mul(a_diag, v3),
    )
    let res = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(av, @simd.i32x4_mul(bv, av1v_load4(src, src_off + i))),
        vrnd,
      ),
      9,
    )
    av1v_store4(tmp, tmp_off + i, res)
    i += 4
  }
  while i < w {
    let bv = (
        bb[pb1 + i + 1] +
        bb[pb1 + i] +
        bb[pb1 + i + 2] +
        bb[pb0 + i + 1] +
        bb[pb2 + i + 1]
      ) *
      4 +
      (bb[pb0 + i] + bb[pb2 + i] + bb[pb0 + i + 2] + bb[pb2 + i + 2]) * 3
    let av = (
        aa[pa1 + i + 1] +
        aa[pa1 + i] +
        aa[pa1 + i + 2] +
        aa[pa0 + i + 1] +
        aa[pa2 + i + 1]
      ) *
      4 +
      (aa[pa0 + i] + aa[pa2 + i] + aa[pa0 + i + 2] + aa[pa2 + i + 2]) * 3
    tmp[tmp_off + i] = (av - bv * src[src_off + i] + 256) >> 9
    i += 1
  }
}

///|
/// `sgr_finish_filter2`: 5x5 subsampled filter (2 rows) in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn av1_sgr_finish_filter2_v128(
  tmp : FixedArray[Int32],
  tmp_off : Int32,
  src : FixedArray[Int32],
  src_off : Int32,
  src_stride : Int32,
  aa : FixedArray[Int32],
  a_p : FixedArray[Int32],
  bb : FixedArray[Int32],
  b_p : FixedArray[Int32],
  w : Int32,
  h : Int32,
) -> Unit {
  let pa0 = a_p[0] * 400
  let pa1 = a_p[1] * 400
  let pb0 = b_p[0] * 400
  let pb1 = b_p[1] * 400
  let v5 = @simd.i32x4_splat(5U)
  let v6 = @simd.i32x4_splat(6U)
  let vr9 = @simd.i32x4_splat(256U)
  let mut i = 0
  while i + 4 <= w {
    let bv = @simd.i32x4_add(
      @simd.i32x4_mul(
        @simd.i32x4_add(
          av1v_load4(bb, pb0 + i + 1),
          av1v_load4(bb, pb1 + i + 1),
        ),
        v6,
      ),
      @simd.i32x4_mul(
        @simd.i32x4_add(
          @simd.i32x4_add(av1v_load4(bb, pb0 + i), av1v_load4(bb, pb1 + i)),
          @simd.i32x4_add(
            av1v_load4(bb, pb0 + i + 2),
            av1v_load4(bb, pb1 + i + 2),
          ),
        ),
        v5,
      ),
    )
    let av = @simd.i32x4_add(
      @simd.i32x4_mul(
        @simd.i32x4_add(
          av1v_load4(aa, pa0 + i + 1),
          av1v_load4(aa, pa1 + i + 1),
        ),
        v6,
      ),
      @simd.i32x4_mul(
        @simd.i32x4_add(
          @simd.i32x4_add(av1v_load4(aa, pa0 + i), av1v_load4(aa, pa1 + i)),
          @simd.i32x4_add(
            av1v_load4(aa, pa0 + i + 2),
            av1v_load4(aa, pa1 + i + 2),
          ),
        ),
        v5,
      ),
    )
    let res = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(av, @simd.i32x4_mul(bv, av1v_load4(src, src_off + i))),
        vr9,
      ),
      9,
    )
    av1v_store4(tmp, tmp_off + i, res)
    i += 4
  }
  while i < w {
    let bv = (bb[pb0 + i + 1] + bb[pb1 + i + 1]) * 6 +
      (bb[pb0 + i] + bb[pb1 + i] + bb[pb0 + i + 2] + bb[pb1 + i + 2]) * 5
    let av = (aa[pa0 + i + 1] + aa[pa1 + i + 1]) * 6 +
      (aa[pa0 + i] + aa[pa1 + i] + aa[pa0 + i + 2] + aa[pa1 + i + 2]) * 5
    tmp[tmp_off + i] = (av - bv * src[src_off + i] + 256) >> 9
    i += 1
  }
  if h <= 1 {
    return
  }
  let t2 = tmp_off + 384
  let s2 = src_off + src_stride
  let vr8 = @simd.i32x4_splat(128U)
  i = 0
  while i + 4 <= w {
    let bv = @simd.i32x4_add(
      @simd.i32x4_mul(av1v_load4(bb, pb1 + i + 1), v6),
      @simd.i32x4_mul(
        @simd.i32x4_add(av1v_load4(bb, pb1 + i), av1v_load4(bb, pb1 + i + 2)),
        v5,
      ),
    )
    let av = @simd.i32x4_add(
      @simd.i32x4_mul(av1v_load4(aa, pa1 + i + 1), v6),
      @simd.i32x4_mul(
        @simd.i32x4_add(av1v_load4(aa, pa1 + i), av1v_load4(aa, pa1 + i + 2)),
        v5,
      ),
    )
    let res = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(av, @simd.i32x4_mul(bv, av1v_load4(src, s2 + i))),
        vr8,
      ),
      8,
    )
    av1v_store4(tmp, t2 + i, res)
    i += 4
  }
  while i < w {
    let bv = bb[pb1 + i + 1] * 6 + (bb[pb1 + i] + bb[pb1 + i + 2]) * 5
    let av = aa[pa1 + i + 1] * 6 + (aa[pa1 + i] + aa[pa1 + i + 2]) * 5
    tmp[t2 + i] = (av - bv * src[s2 + i] + 128) >> 8
    i += 1
  }
}

///|
/// `sgr_weighted_row1`: `plane[i] = clip(plane[i] + ((w1*t1[i] + 1024) >> 11))` (`i32x4`).
#cfg(any(target="native", target="wasm"))
pub fn av1_sgr_weighted_row1_v128(
  plane : FixedArray[Int32],
  p_off : Int32,
  t1 : FixedArray[Int32],
  t1_off : Int32,
  w : Int32,
  w1 : Int32,
  bd : Int32,
) -> Unit {
  let mx = (1 << bd) - 1
  let vw1 = @simd.i32x4_splat(w1.reinterpret_as_uint())
  let vrnd = @simd.i32x4_splat(1024U)
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(mx.reinterpret_as_uint())
  let mut i = 0
  while i + 4 <= w {
    let v = @simd.i32x4_shr_s(
      @simd.i32x4_add(@simd.i32x4_mul(vw1, av1v_load4(t1, t1_off + i)), vrnd),
      11,
    )
    let res = @simd.i32x4_min_s(
      @simd.i32x4_max_s(@simd.i32x4_add(av1v_load4(plane, p_off + i), v), vzero),
      vhi,
    )
    av1v_store4(plane, p_off + i, res)
    i += 4
  }
  while i < w {
    let v = w1 * t1[t1_off + i]
    plane[p_off + i] = av1v_iclip(plane[p_off + i] + ((v + 1024) >> 11), 0, mx)
    i += 1
  }
}

///|
/// `sgr_weighted2`: dual-filter SGR blend in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn av1_sgr_weighted2_v128(
  plane : FixedArray[Int32],
  p_off : Int32,
  stride : Int32,
  t1 : FixedArray[Int32],
  t1_off : Int32,
  t2 : FixedArray[Int32],
  t2_off : Int32,
  w : Int32,
  h : Int32,
  w0 : Int32,
  w1 : Int32,
  bd : Int32,
) -> Unit {
  let mx = (1 << bd) - 1
  let vw0 = @simd.i32x4_splat(w0.reinterpret_as_uint())
  let vw1 = @simd.i32x4_splat(w1.reinterpret_as_uint())
  let vrnd = @simd.i32x4_splat(1024U)
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(mx.reinterpret_as_uint())
  for j in 0..<h {
    let pr = p_off + j * stride
    let r1 = t1_off + j * 384
    let r2 = t2_off + j * 384
    let mut i = 0
    while i + 4 <= w {
      let v = @simd.i32x4_add(
        @simd.i32x4_mul(vw0, av1v_load4(t1, r1 + i)),
        @simd.i32x4_mul(vw1, av1v_load4(t2, r2 + i)),
      )
      let delta = @simd.i32x4_shr_s(@simd.i32x4_add(v, vrnd), 11)
      let res = @simd.i32x4_min_s(
        @simd.i32x4_max_s(
          @simd.i32x4_add(av1v_load4(plane, pr + i), delta),
          vzero,
        ),
        vhi,
      )
      av1v_store4(plane, pr + i, res)
      i += 4
    }
    while i < w {
      let v = w0 * t1[r1 + i] + w1 * t2[r2 + i]
      plane[pr + i] = av1v_iclip(plane[pr + i] + ((v + 1024) >> 11), 0, mx)
      i += 1
    }
  }
}

///|
/// AV1 intra prediction: V, H, Paeth, Smooth, Smooth-V, Smooth-H in `i32x4`
/// (against dav1d `src/x86/ipred.asm`).
#cfg(any(target="native", target="wasm"))
pub fn av1_ipred_v_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  stride : Int32,
  edge_buf : FixedArray[Int32],
  topleft : Int32,
  width : Int32,
  height : Int32,
) -> Unit {
  let mut x = 0
  while x + 4 <= width {
    let v = av1v_load4(edge_buf, topleft + 1 + x)
    for y in 0..<height {
      av1v_store4(dst, dst_off + y * stride + x, v)
    }
    x += 4
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_ipred_h_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  stride : Int32,
  edge_buf : FixedArray[Int32],
  topleft : Int32,
  width : Int32,
  height : Int32,
) -> Unit {
  for y in 0..<height {
    let v = @simd.i32x4_splat(edge_buf[topleft - (1 + y)].reinterpret_as_uint())
    let row = dst_off + y * stride
    let mut x = 0
    while x + 4 <= width {
      av1v_store4(dst, row + x, v)
      x += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_ipred_paeth_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  stride : Int32,
  edge_buf : FixedArray[Int32],
  topleft : Int32,
  width : Int32,
  height : Int32,
) -> Unit {
  let vtl = @simd.i32x4_splat(edge_buf[topleft].reinterpret_as_uint())
  for y in 0..<height {
    let vleft = @simd.i32x4_splat(
      edge_buf[topleft - (y + 1)].reinterpret_as_uint(),
    )
    let row = dst_off + y * stride
    let mut x = 0
    while x + 4 <= width {
      let vtop = av1v_load4(edge_buf, topleft + 1 + x)
      let base = @simd.i32x4_sub(@simd.i32x4_add(vleft, vtop), vtl)
      let ldiff = @simd.i32x4_abs(@simd.i32x4_sub(vleft, base))
      let tdiff = @simd.i32x4_abs(@simd.i32x4_sub(vtop, base))
      let tldiff = @simd.i32x4_abs(@simd.i32x4_sub(vtl, base))
      let use_l = @simd.v128_and_(
        @simd.i32x4_le_s(ldiff, tdiff),
        @simd.i32x4_le_s(ldiff, tldiff),
      )
      let use_t = @simd.i32x4_le_s(tdiff, tldiff)
      let pred = @simd.v128_bitselect(
        vleft,
        @simd.v128_bitselect(vtop, vtl, use_t),
        use_l,
      )
      av1v_store4(dst, row + x, pred)
      x += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_ipred_smooth_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  stride : Int32,
  edge_buf : FixedArray[Int32],
  topleft : Int32,
  sm_weights : FixedArray[Byte],
  width : Int32,
  height : Int32,
) -> Unit {
  let right = edge_buf[topleft + width]
  let bottom = edge_buf[topleft - height]
  let v256 = @simd.i32x4_splat(256U)
  let vright = @simd.i32x4_splat(right.reinterpret_as_uint())
  for y in 0..<height {
    let wv = sm_weights[height + y].to_int()
    let left_y = edge_buf[topleft - (1 + y)]
    let vwv = @simd.i32x4_splat(wv.reinterpret_as_uint())
    let vbot_term = @simd.i32x4_splat(
      ((256 - wv) * bottom + 256).reinterpret_as_uint(),
    )
    let vly = @simd.i32x4_splat(left_y.reinterpret_as_uint())
    let row = dst_off + y * stride
    let mut x = 0
    while x + 4 <= width {
      let vwh = @simd.i32x4_const(
        sm_weights[width + x].to_int().reinterpret_as_uint(),
        sm_weights[width + x + 1].to_int().reinterpret_as_uint(),
        sm_weights[width + x + 2].to_int().reinterpret_as_uint(),
        sm_weights[width + x + 3].to_int().reinterpret_as_uint(),
      )
      let vtop = av1v_load4(edge_buf, topleft + 1 + x)
      let pred = @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_mul(vwv, vtop), vbot_term),
        @simd.i32x4_add(
          @simd.i32x4_mul(vwh, vly),
          @simd.i32x4_mul(@simd.i32x4_sub(v256, vwh), vright),
        ),
      )
      av1v_store4(dst, row + x, @simd.i32x4_shr_s(pred, 9))
      x += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_ipred_smooth_v_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  stride : Int32,
  edge_buf : FixedArray[Int32],
  topleft : Int32,
  sm_weights : FixedArray[Byte],
  width : Int32,
  height : Int32,
) -> Unit {
  let bottom = edge_buf[topleft - height]
  for y in 0..<height {
    let wv = sm_weights[height + y].to_int()
    let vwv = @simd.i32x4_splat(wv.reinterpret_as_uint())
    let vc = @simd.i32x4_splat(
      ((256 - wv) * bottom + 128).reinterpret_as_uint(),
    )
    let row = dst_off + y * stride
    let mut x = 0
    while x + 4 <= width {
      let pred = @simd.i32x4_add(
        @simd.i32x4_mul(vwv, av1v_load4(edge_buf, topleft + 1 + x)),
        vc,
      )
      av1v_store4(dst, row + x, @simd.i32x4_shr_s(pred, 8))
      x += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_ipred_smooth_h_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  stride : Int32,
  edge_buf : FixedArray[Int32],
  topleft : Int32,
  sm_weights : FixedArray[Byte],
  width : Int32,
  height : Int32,
) -> Unit {
  let right = edge_buf[topleft + width]
  let v256 = @simd.i32x4_splat(256U)
  let v128 = @simd.i32x4_splat(128U)
  let vright = @simd.i32x4_splat(right.reinterpret_as_uint())
  for y in 0..<height {
    let vly = @simd.i32x4_splat(
      edge_buf[topleft - (y + 1)].reinterpret_as_uint(),
    )
    let row = dst_off + y * stride
    let mut x = 0
    while x + 4 <= width {
      let vwh = @simd.i32x4_const(
        sm_weights[width + x].to_int().reinterpret_as_uint(),
        sm_weights[width + x + 1].to_int().reinterpret_as_uint(),
        sm_weights[width + x + 2].to_int().reinterpret_as_uint(),
        sm_weights[width + x + 3].to_int().reinterpret_as_uint(),
      )
      let pred = @simd.i32x4_add(
        @simd.i32x4_add(
          @simd.i32x4_mul(vwh, vly),
          @simd.i32x4_mul(@simd.i32x4_sub(v256, vwh), vright),
        ),
        v128,
      )
      av1v_store4(dst, row + x, @simd.i32x4_shr_s(pred, 8))
      x += 4
    }
  }
}
