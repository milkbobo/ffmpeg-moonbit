///|
/// SIMD (`@v128`) kernels for AV1 unscaled motion compensation and compound
/// blending (against dav1d `src/x86/mc.asm`).
/// Copyright © 2018, VideoLAN and dav1d authors
/// Copyright © 2018, Two Orioles, LLC
/// dav1d is BSD-2-Clause; this port keeps the same algorithm with LGPL-2.1-or-later packaging. See LICENSE.md.
///
/// For interior blocks (no edge clamping), replaces the 2D 8-tap nested filter
/// with a two-pass separable `i32x4` pipeline (4 pixels/step horizontal into a
/// `(h+7)*w` scratch, then 4 pixels/step vertical), bit-exact against the
/// scalar `av1_mc_put_unscaled` / `av1_mc_prep_unscaled` / `av1_mc_avg` /
/// `av1_mc_w_avg` across 8/10/12-bit. Gated to `native`/`wasm`.

///|
#cfg(any(target="native", target="wasm"))
fn amv_load4(a : FixedArray[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn amv_store4(a : FixedArray[Int32], at : Int32, v : V128) -> Unit {
  a[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn amv_dot8_row(
  src : FixedArray[Int32],
  base : Int32,
  tstride : Int32,
  f0 : V128,
  f1 : V128,
  f2 : V128,
  f3 : V128,
  f4 : V128,
  f5 : V128,
  f6 : V128,
  f7 : V128,
) -> V128 {
  let mut s = @simd.i32x4_mul(amv_load4(src, base - 3 * tstride), f0)
  s = @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base - 2 * tstride), f1))
  s = @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base - tstride), f2))
  s = @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base), f3))
  s = @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base + tstride), f4))
  s = @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base + 2 * tstride), f5))
  s = @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base + 3 * tstride), f6))
  @simd.i32x4_add(s, @simd.i32x4_mul(amv_load4(src, base + 4 * tstride), f7))
}

///|
/// Interior 8-tap `put` (`src_x >= 3`, `src_x + w + 4 <= width`,
/// `src_y >= 3`, `src_y + h + 4 <= height`, `w >= 4`, `w % 4 == 0`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_put_8tap_interior_v128(
  src : FixedArray[Int32],
  stride : Int32,
  src_x : Int32,
  src_y : Int32,
  w : Int32,
  h : Int32,
  mx : Int32,
  my : Int32,
  hf : Int32,
  vf : Int32,
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let dst = FixedArray::make(w * h, 0)
  let max_pixel = (1 << bitdepth) - 1
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(max_pixel.reinterpret_as_uint())
  if mx != 0 && my != 0 {
    let hoff = (hf * 15 + mx - 1) * 8
    let hf0 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff].reinterpret_as_uint())
    let hf1 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 1].reinterpret_as_uint())
    let hf2 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 2].reinterpret_as_uint())
    let hf3 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 3].reinterpret_as_uint())
    let hf4 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 4].reinterpret_as_uint())
    let hf5 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 5].reinterpret_as_uint())
    let hf6 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 6].reinterpret_as_uint())
    let hf7 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 7].reinterpret_as_uint())
    let hrnd = @simd.i32x4_splat((1 << (5 - ib)).reinterpret_as_uint())
    let hsh = 6 - ib
    let tmp = FixedArray::make((h + 7) * w, 0)
    for y in 0..<(h + 7) {
      let srow = (src_y + y - 3) * stride + src_x
      let trow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(src, srow + x, 1, hf0, hf1, hf2, hf3, hf4, hf5, hf6, hf7)
        amv_store4(tmp, trow + x, @simd.i32x4_shr_s(@simd.i32x4_add(s, hrnd), hsh))
        x += 4
      }
    }
    let voff = (vf * 15 + my - 1) * 8
    let vf0 = @simd.i32x4_splat(av1_mc_subpel_filters[voff].reinterpret_as_uint())
    let vf1 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 1].reinterpret_as_uint())
    let vf2 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 2].reinterpret_as_uint())
    let vf3 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 3].reinterpret_as_uint())
    let vf4 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 4].reinterpret_as_uint())
    let vf5 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 5].reinterpret_as_uint())
    let vf6 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 6].reinterpret_as_uint())
    let vf7 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 7].reinterpret_as_uint())
    let vrnd = @simd.i32x4_splat((1 << (5 + ib)).reinterpret_as_uint())
    let vsh = 6 + ib
    for y in 0..<h {
      let trow = (y + 3) * w
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(tmp, trow + x, w, vf0, vf1, vf2, vf3, vf4, vf5, vf6, vf7)
        let v = @simd.i32x4_shr_s(@simd.i32x4_add(s, vrnd), vsh)
        amv_store4(dst, drow + x, @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi))
        x += 4
      }
    }
  } else if mx != 0 {
    let hoff = (hf * 15 + mx - 1) * 8
    let hf0 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff].reinterpret_as_uint())
    let hf1 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 1].reinterpret_as_uint())
    let hf2 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 2].reinterpret_as_uint())
    let hf3 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 3].reinterpret_as_uint())
    let hf4 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 4].reinterpret_as_uint())
    let hf5 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 5].reinterpret_as_uint())
    let hf6 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 6].reinterpret_as_uint())
    let hf7 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 7].reinterpret_as_uint())
    let vrnd = @simd.i32x4_splat((32 + (1 << (5 - ib))).reinterpret_as_uint())
    for y in 0..<h {
      let srow = (src_y + y) * stride + src_x
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(src, srow + x, 1, hf0, hf1, hf2, hf3, hf4, hf5, hf6, hf7)
        let v = @simd.i32x4_shr_s(@simd.i32x4_add(s, vrnd), 6)
        amv_store4(dst, drow + x, @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi))
        x += 4
      }
    }
  } else if my != 0 {
    let voff = (vf * 15 + my - 1) * 8
    let vf0 = @simd.i32x4_splat(av1_mc_subpel_filters[voff].reinterpret_as_uint())
    let vf1 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 1].reinterpret_as_uint())
    let vf2 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 2].reinterpret_as_uint())
    let vf3 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 3].reinterpret_as_uint())
    let vf4 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 4].reinterpret_as_uint())
    let vf5 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 5].reinterpret_as_uint())
    let vf6 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 6].reinterpret_as_uint())
    let vf7 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 7].reinterpret_as_uint())
    let vrnd = @simd.i32x4_splat(32U)
    for y in 0..<h {
      let srow = (src_y + y) * stride + src_x
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(src, srow + x, stride, vf0, vf1, vf2, vf3, vf4, vf5, vf6, vf7)
        let v = @simd.i32x4_shr_s(@simd.i32x4_add(s, vrnd), 6)
        amv_store4(dst, drow + x, @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi))
        x += 4
      }
    }
  } else {
    for y in 0..<h {
      let srow = (src_y + y) * stride + src_x
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let v = amv_load4(src, srow + x)
        amv_store4(dst, drow + x, @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi))
        x += 4
      }
    }
  }
  dst
}

///|
/// Interior 8-tap `prep` (compound intermediate) in `i32x4`.
#cfg(any(target="native", target="wasm"))
fn av1_mc_prep_8tap_interior_v128(
  src : FixedArray[Int32],
  stride : Int32,
  src_x : Int32,
  src_y : Int32,
  w : Int32,
  h : Int32,
  mx : Int32,
  my : Int32,
  hf : Int32,
  vf : Int32,
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let dst = FixedArray::make(w * h, 0)
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let bias = if bitdepth == 8 { 0 } else { 8192 }
  let vbias = @simd.i32x4_splat(bias.reinterpret_as_uint())
  if mx != 0 && my != 0 {
    let hoff = (hf * 15 + mx - 1) * 8
    let hf0 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff].reinterpret_as_uint())
    let hf1 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 1].reinterpret_as_uint())
    let hf2 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 2].reinterpret_as_uint())
    let hf3 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 3].reinterpret_as_uint())
    let hf4 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 4].reinterpret_as_uint())
    let hf5 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 5].reinterpret_as_uint())
    let hf6 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 6].reinterpret_as_uint())
    let hf7 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 7].reinterpret_as_uint())
    let hrnd = @simd.i32x4_splat((1 << (5 - ib)).reinterpret_as_uint())
    let hsh = 6 - ib
    let tmp = FixedArray::make((h + 7) * w, 0)
    for y in 0..<(h + 7) {
      let srow = (src_y + y - 3) * stride + src_x
      let trow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(src, srow + x, 1, hf0, hf1, hf2, hf3, hf4, hf5, hf6, hf7)
        amv_store4(tmp, trow + x, @simd.i32x4_shr_s(@simd.i32x4_add(s, hrnd), hsh))
        x += 4
      }
    }
    let voff = (vf * 15 + my - 1) * 8
    let vf0 = @simd.i32x4_splat(av1_mc_subpel_filters[voff].reinterpret_as_uint())
    let vf1 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 1].reinterpret_as_uint())
    let vf2 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 2].reinterpret_as_uint())
    let vf3 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 3].reinterpret_as_uint())
    let vf4 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 4].reinterpret_as_uint())
    let vf5 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 5].reinterpret_as_uint())
    let vf6 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 6].reinterpret_as_uint())
    let vf7 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 7].reinterpret_as_uint())
    let vrnd = @simd.i32x4_splat(32U)
    for y in 0..<h {
      let trow = (y + 3) * w
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(tmp, trow + x, w, vf0, vf1, vf2, vf3, vf4, vf5, vf6, vf7)
        let v = @simd.i32x4_sub(@simd.i32x4_shr_s(@simd.i32x4_add(s, vrnd), 6), vbias)
        amv_store4(dst, drow + x, v)
        x += 4
      }
    }
  } else if mx != 0 {
    let hoff = (hf * 15 + mx - 1) * 8
    let hf0 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff].reinterpret_as_uint())
    let hf1 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 1].reinterpret_as_uint())
    let hf2 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 2].reinterpret_as_uint())
    let hf3 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 3].reinterpret_as_uint())
    let hf4 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 4].reinterpret_as_uint())
    let hf5 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 5].reinterpret_as_uint())
    let hf6 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 6].reinterpret_as_uint())
    let hf7 = @simd.i32x4_splat(av1_mc_subpel_filters[hoff + 7].reinterpret_as_uint())
    let vrnd = @simd.i32x4_splat((1 << (5 - ib)).reinterpret_as_uint())
    let sh = 6 - ib
    for y in 0..<h {
      let srow = (src_y + y) * stride + src_x
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(src, srow + x, 1, hf0, hf1, hf2, hf3, hf4, hf5, hf6, hf7)
        amv_store4(dst, drow + x, @simd.i32x4_sub(@simd.i32x4_shr_s(@simd.i32x4_add(s, vrnd), sh), vbias))
        x += 4
      }
    }
  } else if my != 0 {
    let voff = (vf * 15 + my - 1) * 8
    let vf0 = @simd.i32x4_splat(av1_mc_subpel_filters[voff].reinterpret_as_uint())
    let vf1 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 1].reinterpret_as_uint())
    let vf2 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 2].reinterpret_as_uint())
    let vf3 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 3].reinterpret_as_uint())
    let vf4 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 4].reinterpret_as_uint())
    let vf5 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 5].reinterpret_as_uint())
    let vf6 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 6].reinterpret_as_uint())
    let vf7 = @simd.i32x4_splat(av1_mc_subpel_filters[voff + 7].reinterpret_as_uint())
    let vrnd = @simd.i32x4_splat((1 << (5 - ib)).reinterpret_as_uint())
    let sh = 6 - ib
    for y in 0..<h {
      let srow = (src_y + y) * stride + src_x
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        let s = amv_dot8_row(src, srow + x, stride, vf0, vf1, vf2, vf3, vf4, vf5, vf6, vf7)
        amv_store4(dst, drow + x, @simd.i32x4_sub(@simd.i32x4_shr_s(@simd.i32x4_add(s, vrnd), sh), vbias))
        x += 4
      }
    }
  } else {
    for y in 0..<h {
      let srow = (src_y + y) * stride + src_x
      let drow = y * w
      let mut x = 0
      while x + 4 <= w {
        amv_store4(dst, drow + x, @simd.i32x4_sub(@simd.i32x4_shl(amv_load4(src, srow + x), ib), vbias))
        x += 4
      }
    }
  }
  dst
}

///|
/// Equal-weight compound average in `i32x4`.
#cfg(any(target="native", target="wasm"))
fn av1_mc_avg_v128(
  a : FixedArray[Int32],
  b : FixedArray[Int32],
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let n = a.length()
  let dst = FixedArray::make(n, 0)
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let bias = if bitdepth == 8 { 0 } else { 8192 }
  let max_pixel = (1 << bitdepth) - 1
  let rnd = (1 << ib) + bias * 2
  let vrnd = @simd.i32x4_splat(rnd.reinterpret_as_uint())
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(max_pixel.reinterpret_as_uint())
  let sh = ib + 1
  let mut i = 0
  while i + 4 <= n {
    let s = @simd.i32x4_add(@simd.i32x4_add(amv_load4(a, i), amv_load4(b, i)), vrnd)
    amv_store4(dst, i, @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_shr_s(s, sh), vzero), vhi))
    i += 4
  }
  while i < n {
    dst[i] = av1_mc_clip((a[i] + b[i] + rnd) >> sh, 0, max_pixel)
    i += 1
  }
  dst
}

///|
/// Distance-weighted compound average in `i32x4`.
#cfg(any(target="native", target="wasm"))
fn av1_mc_w_avg_v128(
  a : FixedArray[Int32],
  b : FixedArray[Int32],
  weight : Int32,
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let n = a.length()
  let dst = FixedArray::make(n, 0)
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let bias = if bitdepth == 8 { 0 } else { 8192 }
  let max_pixel = (1 << bitdepth) - 1
  let rnd = (8 << ib) + bias * 16
  let vw0 = @simd.i32x4_splat(weight.reinterpret_as_uint())
  let vw1 = @simd.i32x4_splat((16 - weight).reinterpret_as_uint())
  let vrnd = @simd.i32x4_splat(rnd.reinterpret_as_uint())
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(max_pixel.reinterpret_as_uint())
  let sh = ib + 4
  let mut i = 0
  while i + 4 <= n {
    let s = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_mul(amv_load4(a, i), vw0),
        @simd.i32x4_mul(amv_load4(b, i), vw1),
      ),
      vrnd,
    )
    amv_store4(dst, i, @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_shr_s(s, sh), vzero), vhi))
    i += 4
  }
  while i < n {
    dst[i] = av1_mc_clip((a[i] * weight + b[i] * (16 - weight) + rnd) >> sh, 0, max_pixel)
    i += 1
  }
  dst
}

///|
/// Build 15×8 warp horizontal intermediates in `i32x4` (4 columns per step,
/// against dav1d `src/x86/mc.asm` `warp_8x8` / `warp_8x8t`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_warp_mid_rows_v128(
  src : FixedArray[Int32],
  stride : Int32,
  width : Int32,
  height : Int32,
  ox : Int32,
  oy : Int32,
  abcd : FixedArray[Int32],
  mx : Int32,
  ib : Int32,
) -> FixedArray[Int32] {
  let mid = FixedArray::make(15 * 8, 0)
  let interior = ox >= 3 && ox + 12 <= width && oy >= 3 && oy + 12 <= height
  let vrnd = @simd.i32x4_splat((1 << (6 - ib)).reinterpret_as_uint())
  let sh = 7 - ib
  let a0 = abcd[0]
  let a1 = abcd[1]
  for m in 0..<15 {
    let row_mx = mx + m * a1
    let sy = oy + m - 3
    let srow = sy * stride + ox - 3
    let mrow = m * 8
    for grp = 0; grp < 8; grp = grp + 4 {
      let o0 = (64 + ((row_mx + grp * a0 + 512) >> 10)) * 8
      let o1 = (64 + ((row_mx + (grp + 1) * a0 + 512) >> 10)) * 8
      let o2 = (64 + ((row_mx + (grp + 2) * a0 + 512) >> 10)) * 8
      let o3 = (64 + ((row_mx + (grp + 3) * a0 + 512) >> 10)) * 8
      let mut acc = @simd.i32x4_splat(0U)
      if interior {
        for tap in 0..<8 {
          let fv = @simd.i32x4_const(
            av1_mc_warp_filter[o0 + tap].reinterpret_as_uint(),
            av1_mc_warp_filter[o1 + tap].reinterpret_as_uint(),
            av1_mc_warp_filter[o2 + tap].reinterpret_as_uint(),
            av1_mc_warp_filter[o3 + tap].reinterpret_as_uint(),
          )
          let pv = amv_load4(src, srow + grp + tap)
          acc = @simd.i32x4_add(acc, @simd.i32x4_mul(fv, pv))
        }
      } else {
        for tap in 0..<8 {
          let fv = @simd.i32x4_const(
            av1_mc_warp_filter[o0 + tap].reinterpret_as_uint(),
            av1_mc_warp_filter[o1 + tap].reinterpret_as_uint(),
            av1_mc_warp_filter[o2 + tap].reinterpret_as_uint(),
            av1_mc_warp_filter[o3 + tap].reinterpret_as_uint(),
          )
          let sx0 = ox + grp + tap - 3
          let pv = @simd.i32x4_const(
            av1_mc_sample(src, stride, width, height, sx0, sy).reinterpret_as_uint(),
            av1_mc_sample(src, stride, width, height, sx0 + 1, sy).reinterpret_as_uint(),
            av1_mc_sample(src, stride, width, height, sx0 + 2, sy).reinterpret_as_uint(),
            av1_mc_sample(src, stride, width, height, sx0 + 3, sy).reinterpret_as_uint(),
          )
          acc = @simd.i32x4_add(acc, @simd.i32x4_mul(fv, pv))
        }
      }
      amv_store4(mid, mrow + grp, @simd.i32x4_shr_s(@simd.i32x4_add(acc, vrnd), sh))
    }
  }
  mid
}

///|
/// Warp-affine 8x8 pixel block in `i32x4`.
#cfg(any(target="native", target="wasm"))
fn av1_mc_warp_affine_8x8_v128(
  src : FixedArray[Int32],
  stride : Int32,
  width : Int32,
  height : Int32,
  ox : Int32,
  oy : Int32,
  abcd : FixedArray[Int32],
  mx : Int32,
  my : Int32,
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let dst = FixedArray::make(64, 0)
  let max_pixel = (1 << bitdepth) - 1
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let mid = av1_mc_warp_mid_rows_v128(
    src, stride, width, height, ox, oy, abcd, mx, ib,
  )
  let vrnd = @simd.i32x4_splat((1 << (6 + ib)).reinterpret_as_uint())
  let sh = 7 + ib
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(max_pixel.reinterpret_as_uint())
  let a2 = abcd[2]
  let a3 = abcd[3]
  for y in 0..<8 {
    let row_my = my + y * a3
    for grp = 0; grp < 8; grp = grp + 4 {
      let o0 = (64 + ((row_my + grp * a2 + 512) >> 10)) * 8
      let o1 = (64 + ((row_my + (grp + 1) * a2 + 512) >> 10)) * 8
      let o2 = (64 + ((row_my + (grp + 2) * a2 + 512) >> 10)) * 8
      let o3 = (64 + ((row_my + (grp + 3) * a2 + 512) >> 10)) * 8
      let mut acc = @simd.i32x4_splat(0U)
      for tap in 0..<8 {
        let fv = @simd.i32x4_const(
          av1_mc_warp_filter[o0 + tap].reinterpret_as_uint(),
          av1_mc_warp_filter[o1 + tap].reinterpret_as_uint(),
          av1_mc_warp_filter[o2 + tap].reinterpret_as_uint(),
          av1_mc_warp_filter[o3 + tap].reinterpret_as_uint(),
        )
        acc = @simd.i32x4_add(acc, @simd.i32x4_mul(fv, amv_load4(mid, (y + tap) * 8 + grp)))
      }
      let px = @simd.i32x4_min_s(
        @simd.i32x4_max_s(@simd.i32x4_shr_s(@simd.i32x4_add(acc, vrnd), sh), vzero),
        vhi,
      )
      amv_store4(dst, y * 8 + grp, px)
    }
  }
  dst
}

///|
/// Warp-affine 8x8 `prep` block in `i32x4`.
#cfg(any(target="native", target="wasm"))
fn av1_mc_warp_affine_8x8t_v128(
  src : FixedArray[Int32],
  stride : Int32,
  width : Int32,
  height : Int32,
  ox : Int32,
  oy : Int32,
  abcd : FixedArray[Int32],
  mx : Int32,
  my : Int32,
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let dst = FixedArray::make(64, 0)
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let bias = if bitdepth == 8 { 0 } else { 8192 }
  let mid = av1_mc_warp_mid_rows_v128(
    src, stride, width, height, ox, oy, abcd, mx, ib,
  )
  let vrnd = @simd.i32x4_splat(64U)
  let vbias = @simd.i32x4_splat(bias.reinterpret_as_uint())
  let a2 = abcd[2]
  let a3 = abcd[3]
  for y in 0..<8 {
    let row_my = my + y * a3
    for grp = 0; grp < 8; grp = grp + 4 {
      let o0 = (64 + ((row_my + grp * a2 + 512) >> 10)) * 8
      let o1 = (64 + ((row_my + (grp + 1) * a2 + 512) >> 10)) * 8
      let o2 = (64 + ((row_my + (grp + 2) * a2 + 512) >> 10)) * 8
      let o3 = (64 + ((row_my + (grp + 3) * a2 + 512) >> 10)) * 8
      let mut acc = @simd.i32x4_splat(0U)
      for tap in 0..<8 {
        let fv = @simd.i32x4_const(
          av1_mc_warp_filter[o0 + tap].reinterpret_as_uint(),
          av1_mc_warp_filter[o1 + tap].reinterpret_as_uint(),
          av1_mc_warp_filter[o2 + tap].reinterpret_as_uint(),
          av1_mc_warp_filter[o3 + tap].reinterpret_as_uint(),
        )
        acc = @simd.i32x4_add(acc, @simd.i32x4_mul(fv, amv_load4(mid, (y + tap) * 8 + grp)))
      }
      amv_store4(dst, y * 8 + grp, @simd.i32x4_sub(@simd.i32x4_shr_s(@simd.i32x4_add(acc, vrnd), 7), vbias))
    }
  }
  dst
}

///|
/// Masked compound blend in `i32x4` (dav1d `mask_c`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_mask_v128(
  a : FixedArray[Int32],
  b : FixedArray[Int32],
  mask : FixedArray[Int32],
  bitdepth : Int32,
) -> FixedArray[Int32] {
  let n = a.length()
  let dst = FixedArray::make(n, 0)
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let bias = if bitdepth == 8 { 0 } else { 8192 }
  let rnd = (32 << ib) + bias * 64
  let max_pixel = (1 << bitdepth) - 1
  let vrnd = @simd.i32x4_splat(rnd.reinterpret_as_uint())
  let v64 = @simd.i32x4_splat(64U)
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(max_pixel.reinterpret_as_uint())
  let sh = ib + 6
  let mut i = 0
  while i + 4 <= n {
    let vm = amv_load4(mask, i)
    let s = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_mul(amv_load4(a, i), vm),
        @simd.i32x4_mul(amv_load4(b, i), @simd.i32x4_sub(v64, vm)),
      ),
      vrnd,
    )
    amv_store4(dst, i, @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_shr_s(s, sh), vzero), vhi))
    i += 4
  }
  while i < n {
    let m = mask[i]
    dst[i] = av1_mc_clip((a[i] * m + b[i] * (64 - m) + rnd) >> sh, 0, max_pixel)
    i += 1
  }
  dst
}

///|
/// Pixel-domain blend in `i32x4` (dav1d `blend_c`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_blend_pixels_v128(
  a : FixedArray[Int32],
  b : FixedArray[Int32],
  mask : FixedArray[Int32],
) -> FixedArray[Int32] {
  let n = a.length()
  let dst = FixedArray::make(n, 0)
  let v64 = @simd.i32x4_splat(64U)
  let v32 = @simd.i32x4_splat(32U)
  let mut i = 0
  while i + 4 <= n {
    let vm = amv_load4(mask, i)
    let s = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_mul(amv_load4(a, i), @simd.i32x4_sub(v64, vm)),
        @simd.i32x4_mul(amv_load4(b, i), vm),
      ),
      v32,
    )
    amv_store4(dst, i, @simd.i32x4_shr_s(s, 6))
    i += 4
  }
  while i < n {
    let m = mask[i]
    dst[i] = (a[i] * (64 - m) + b[i] * m + 32) >> 6
    i += 1
  }
  dst
}

///|
/// Difference-weighted compound prediction in `i32x4` (dav1d `w_mask_444/422/420`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_diffwtd_mask_v128(
  a : FixedArray[Int32],
  b : FixedArray[Int32],
  w : Int32,
  h : Int32,
  sign : Int32,
  ss_hor : Int32,
  ss_ver : Int32,
  bitdepth : Int32,
) -> (FixedArray[Int32], FixedArray[Int32]) {
  let dst = FixedArray::make(w * h, 0)
  let mask_w = w >> ss_hor
  let mask = FixedArray::make(mask_w * (h >> ss_ver), 0)
  let ib = if bitdepth == 12 { 2 } else { 4 }
  let bias = if bitdepth == 8 { 0 } else { 8192 }
  let rnd = (32 << ib) + bias * 64
  let max_pixel = (1 << bitdepth) - 1
  let mask_sh = bitdepth + ib - 4
  let mask_rnd = 1 << (mask_sh - 5)
  let v38 = @simd.i32x4_splat(38U)
  let v64 = @simd.i32x4_splat(64U)
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(max_pixel.reinterpret_as_uint())
  let vrnd = @simd.i32x4_splat(rnd.reinterpret_as_uint())
  let vmrnd = @simd.i32x4_splat(mask_rnd.reinterpret_as_uint())
  let sh = ib + 6
  let full_m = FixedArray::make(w * h, 0)
  let total = w * h
  let mut idx = 0
  while idx + 4 <= total {
    let va = amv_load4(a, idx)
    let vb = amv_load4(b, idx)
    let vabs = @simd.i32x4_abs(@simd.i32x4_sub(va, vb))
    let vm = @simd.i32x4_min_s(
      @simd.i32x4_max_s(
        @simd.i32x4_add(v38, @simd.i32x4_shr_s(@simd.i32x4_add(vabs, vmrnd), mask_sh)),
        vzero,
      ),
      v64,
    )
    amv_store4(full_m, idx, vm)
    let s = @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_mul(va, vm),
        @simd.i32x4_mul(vb, @simd.i32x4_sub(v64, vm)),
      ),
      vrnd,
    )
    amv_store4(dst, idx, @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_shr_s(s, sh), vzero), vhi))
    idx += 4
  }
  while idx < total {
    let diff = a[idx] - b[idx]
    let abs_diff = if diff < 0 { -diff } else { diff }
    let m = av1_mc_clip(38 + ((abs_diff + mask_rnd) >> mask_sh), 0, 64)
    full_m[idx] = m
    dst[idx] = av1_mc_clip((a[idx] * m + b[idx] * (64 - m) + rnd) >> sh, 0, max_pixel)
    idx += 1
  }
  if ss_hor == 0 {
    for i in 0..<total {
      mask[i] = full_m[i]
    }
  } else if ss_ver == 0 {
    for y in 0..<h {
      let row = y * w
      let mrow = y * mask_w
      for x in 0..<mask_w {
        mask[mrow + x] = (full_m[row + 2 * x] + full_m[row + 2 * x + 1] + 1 - sign) >> 1
      }
    }
  } else {
    let mh = h >> 1
    for y in 0..<mh {
      let r0 = 2 * y * w
      let r1 = r0 + w
      let mrow = y * mask_w
      for x in 0..<mask_w {
        let s = full_m[r0 + 2 * x] + full_m[r0 + 2 * x + 1] + full_m[r1 + 2 * x] + full_m[r1 + 2 * x + 1]
        mask[mrow + x] = (s + 2 - sign) >> 2
      }
    }
  }
  (dst, mask)
}

///|
/// OBMC vertical overlap blend in `i32x4` (dav1d `blend_v_c`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_obmc_vertical_v128(
  dst : FixedArray[Int32],
  tmp : FixedArray[Int32],
  w : Int32,
  h : Int32,
) -> FixedArray[Int32] {
  let out = FixedArray::make(w * h, 0)
  let overlap = (w * 3) >> 2
  let v64 = @simd.i32x4_splat(64U)
  let v32 = @simd.i32x4_splat(32U)
  for y in 0..<h {
    let row = y * w
    let mut x = 0
    while x + 4 <= overlap {
      let vm = amv_load4(av1_mc_obmc_masks, w + x)
      let s = @simd.i32x4_add(
        @simd.i32x4_add(
          @simd.i32x4_mul(amv_load4(dst, row + x), @simd.i32x4_sub(v64, vm)),
          @simd.i32x4_mul(amv_load4(tmp, row + x), vm),
        ),
        v32,
      )
      amv_store4(out, row + x, @simd.i32x4_shr_s(s, 6))
      x += 4
    }
    while x < overlap {
      let m = av1_mc_obmc_masks[w + x]
      out[row + x] = (dst[row + x] * (64 - m) + tmp[row + x] * m + 32) >> 6
      x += 1
    }
    while x < w {
      out[row + x] = dst[row + x]
      x += 1
    }
  }
  out
}

///|
/// OBMC horizontal overlap blend in `i32x4` (dav1d `blend_h_c`).
#cfg(any(target="native", target="wasm"))
fn av1_mc_obmc_horizontal_v128(
  dst : FixedArray[Int32],
  tmp : FixedArray[Int32],
  w : Int32,
  h : Int32,
) -> FixedArray[Int32] {
  let out = FixedArray::make(w * h, 0)
  let overlap = (h * 3) >> 2
  let v32 = @simd.i32x4_splat(32U)
  for y in 0..<overlap {
    let row = y * w
    let m = av1_mc_obmc_masks[h + y]
    let vm = @simd.i32x4_splat(m.reinterpret_as_uint())
    let vinv = @simd.i32x4_splat((64 - m).reinterpret_as_uint())
    let mut x = 0
    while x + 4 <= w {
      let s = @simd.i32x4_add(
        @simd.i32x4_add(
          @simd.i32x4_mul(amv_load4(dst, row + x), vinv),
          @simd.i32x4_mul(amv_load4(tmp, row + x), vm),
        ),
        v32,
      )
      amv_store4(out, row + x, @simd.i32x4_shr_s(s, 6))
      x += 4
    }
    while x < w {
      out[row + x] = (dst[row + x] * (64 - m) + tmp[row + x] * m + 32) >> 6
      x += 1
    }
  }
  for y in overlap..<h {
    let row = y * w
    for x in 0..<w {
      out[row + x] = dst[row + x]
    }
  }
  out
}
