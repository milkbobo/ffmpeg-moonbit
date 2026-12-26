///|
/// SIMD (`@v128`) versions of the WMA Lossless LMS dot-product kernels
/// (`libavcodec/lossless_audiodsp.c`: `scalarproduct_and_madd_int16` /
/// `_int32`), against `libavcodec/x86/lossless_audiodsp.asm` (SSSE3 / SSE4).
/// Copyright (c) 2007 Benjamin Zores <ben@geexbox.org>
/// Copyright (c) 2008 Loren Merritt
///
/// The scalar port is `revert_cdlms` in `libavcodec/wmalossless_tile.mbt`.
/// All codec buffers are `Array[Int32]` holding `int16`- or `int32`-valued
/// samples, so every load gathers lanes explicitly (same technique as
/// `g722_dsp_v128`).
///
///   - `_int16` (16-bit streams): `v1[i] = (int16)(v1[i] + (int16)(v3[i] *
///     mul))` and the sum of `v1[i] * v2[i]`. The asm runs `pmullw`/`paddw`
///     for the update and `pmaddwd` for exact i16 products, then `HADDD`.
///     This port accumulates the four product-pair lanes across the whole
///     loop and reduces at the end, like the asm. The scalar C adds term by
///     term; the two agree unless the `int` accumulator overflows. Real
///     streams keep the adapted coefficients small enough that it never
///     does (the libavformat WMA Lossless realdata regressions stay
///     byte-identical); synthetic `int16` extremes at the maximum order are
///     outside that guarantee, the same as upstream asm versus C.
///   - `_int32` (24-bit streams): `v2[i]` is a full `int32`; products use
///     `i32x4` multiplies of the sign-extended `v1` lanes.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels. Equal
/// outputs are asserted in `lossless_audiodsp_v128_wbtest.mbt`.

///|
/// Eight `int16`-valued `Int32` samples as an `i16x8` (low 16 bits). */
#cfg(any(target="native", target="wasm"))
fn ladv_pack8(
  a0 : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
  a7 : Int32,
) -> V128 {
  @simd.i16x8_const(
    a0.reinterpret_as_uint().to_uint16(),
    a1.reinterpret_as_uint().to_uint16(),
    a2.reinterpret_as_uint().to_uint16(),
    a3.reinterpret_as_uint().to_uint16(),
    a4.reinterpret_as_uint().to_uint16(),
    a5.reinterpret_as_uint().to_uint16(),
    a6.reinterpret_as_uint().to_uint16(),
    a7.reinterpret_as_uint().to_uint16(),
  )
}

///|
/// Sum of the four `i32x4` lanes (the asm's `HADDD`). */
#cfg(any(target="native", target="wasm"))
fn ladv_hadd4(v : V128) -> Int32 {
  @simd.i32x4_extract_lane(v, 0).reinterpret_as_int() +
  @simd.i32x4_extract_lane(v, 1).reinterpret_as_int() +
  @simd.i32x4_extract_lane(v, 2).reinterpret_as_int() +
  @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
/// `scalarproduct_and_madd_int16`: returns `Σ v1[i] * v2[i + off2]` over
/// `order` terms and updates `v1[i] += (int16)(v3[i + off3] * mul)`.
#cfg(any(target="native", target="wasm"))
pub fn wmall_sp_and_madd_i16_v128(
  v1 : Array[Int32],
  v2 : Array[Int32],
  v3 : Array[Int32],
  off2 : Int32,
  off3 : Int32,
  order : Int32,
  mul : Int32,
) -> Int32 {
  let m = @simd.i16x8_splat(mul.reinterpret_as_uint().to_uint16())
  let mut acc = @simd.i32x4_splat(0U)
  let mut i = 0
  while i + 8 <= order {
    let t1 = ladv_pack8(
      v1[i], v1[i + 1], v1[i + 2], v1[i + 3], v1[i + 4], v1[i + 5], v1[i + 6],
      v1[i + 7],
    )
    let t2 = ladv_pack8(
      v2[off2 + i],
      v2[off2 + i + 1],
      v2[off2 + i + 2],
      v2[off2 + i + 3],
      v2[off2 + i + 4],
      v2[off2 + i + 5],
      v2[off2 + i + 6],
      v2[off2 + i + 7],
    )
    let t3 = ladv_pack8(
      v3[off3 + i],
      v3[off3 + i + 1],
      v3[off3 + i + 2],
      v3[off3 + i + 3],
      v3[off3 + i + 4],
      v3[off3 + i + 5],
      v3[off3 + i + 6],
      v3[off3 + i + 7],
    )
    acc = @simd.i32x4_add(acc, @simd.i32x4_dot_i16x8_s(t2, t1))
    let u = @simd.i16x8_add(t1, @simd.i16x8_mul(t3, m))
    for k = 0; k < 8; k = k + 1 {
      v1[i + k] = @simd.i16x8_extract_lane_s(u, k).reinterpret_as_int()
    }
    i = i + 8
  }
  let mut sum = ladv_hadd4(acc)
  while i < order {
    let coef = (v1[i] << 16 >> 16)
    let product = coef * (v2[off2 + i] << 16 >> 16)
    sum = (sum.reinterpret_as_uint() + product.reinterpret_as_uint()).reinterpret_as_int()
    v1[i] = (coef + (v3[off3 + i] << 16 >> 16) * mul) << 16 >> 16
    i = i + 1
  }
  sum
}

///|
/// `scalarproduct_and_madd_int32`: like the `int16` variant, but `v2`
/// holds full `int32` samples.
#cfg(any(target="native", target="wasm"))
pub fn wmall_sp_and_madd_i32_v128(
  v1 : Array[Int32],
  v2 : Array[Int32],
  v3 : Array[Int32],
  off2 : Int32,
  off3 : Int32,
  order : Int32,
  mul : Int32,
) -> Int32 {
  let m = @simd.i16x8_splat(mul.reinterpret_as_uint().to_uint16())
  let mut acc = @simd.i32x4_splat(0U)
  let mut i = 0
  while i + 8 <= order {
    let t1 = ladv_pack8(
      v1[i], v1[i + 1], v1[i + 2], v1[i + 3], v1[i + 4], v1[i + 5], v1[i + 6],
      v1[i + 7],
    )
    let t3 = ladv_pack8(
      v3[off3 + i],
      v3[off3 + i + 1],
      v3[off3 + i + 2],
      v3[off3 + i + 3],
      v3[off3 + i + 4],
      v3[off3 + i + 5],
      v3[off3 + i + 6],
      v3[off3 + i + 7],
    )
    let lo = @simd.i32x4_extend_low_i16x8_s(t1)
    let hi = @simd.i32x4_extend_high_i16x8_s(t1)
    let p0 = @simd.i32x4_const(
      v2[off2 + i].reinterpret_as_uint(),
      v2[off2 + i + 1].reinterpret_as_uint(),
      v2[off2 + i + 2].reinterpret_as_uint(),
      v2[off2 + i + 3].reinterpret_as_uint(),
    )
    let p1 = @simd.i32x4_const(
      v2[off2 + i + 4].reinterpret_as_uint(),
      v2[off2 + i + 5].reinterpret_as_uint(),
      v2[off2 + i + 6].reinterpret_as_uint(),
      v2[off2 + i + 7].reinterpret_as_uint(),
    )
    acc = @simd.i32x4_add(acc, @simd.i32x4_mul(lo, p0))
    acc = @simd.i32x4_add(acc, @simd.i32x4_mul(hi, p1))
    let u = @simd.i16x8_add(t1, @simd.i16x8_mul(t3, m))
    for k = 0; k < 8; k = k + 1 {
      v1[i + k] = @simd.i16x8_extract_lane_s(u, k).reinterpret_as_int()
    }
    i = i + 8
  }
  let mut sum = ladv_hadd4(acc)
  while i < order {
    let coef = v1[i] << 16 >> 16
    let product = coef.reinterpret_as_uint() * v2[off2 + i].reinterpret_as_uint()
    sum = (sum.reinterpret_as_uint() + product).reinterpret_as_int()
    v1[i] = (coef + (v3[off3 + i] << 16 >> 16) * mul) << 16 >> 16
    i = i + 1
  }
  sum
}

///|
/// `scalarproduct_and_madd_int16` over a single `FixedArray[Int16]` filter
/// buffer (`libavcodec/ape.mbt`: `ape_scalarproduct_and_madd_int16`),
/// against `libavcodec/x86/lossless_audiodsp.asm` (SSSE3 `pmaddwd` +
/// `pmullw`/`paddw`).
#cfg(any(target="native", target="wasm"))
pub fn ape_sp_and_madd_i16_v128(
  buf : FixedArray[Int16],
  delay_off : Int32,
  adapt_off : Int32,
  order : Int32,
  mul : Int32,
) -> Int32 {
  let m = @simd.i16x8_splat(mul.reinterpret_as_uint().to_uint16())
  let mut acc = @simd.i32x4_splat(0U)
  let mut i = 0
  while i + 8 <= order {
    let t1 = @simd.i16x8_const(
      buf[i].reinterpret_as_uint16(),
      buf[i + 1].reinterpret_as_uint16(),
      buf[i + 2].reinterpret_as_uint16(),
      buf[i + 3].reinterpret_as_uint16(),
      buf[i + 4].reinterpret_as_uint16(),
      buf[i + 5].reinterpret_as_uint16(),
      buf[i + 6].reinterpret_as_uint16(),
      buf[i + 7].reinterpret_as_uint16(),
    )
    let t2 = @simd.i16x8_const(
      buf[delay_off + i].reinterpret_as_uint16(),
      buf[delay_off + i + 1].reinterpret_as_uint16(),
      buf[delay_off + i + 2].reinterpret_as_uint16(),
      buf[delay_off + i + 3].reinterpret_as_uint16(),
      buf[delay_off + i + 4].reinterpret_as_uint16(),
      buf[delay_off + i + 5].reinterpret_as_uint16(),
      buf[delay_off + i + 6].reinterpret_as_uint16(),
      buf[delay_off + i + 7].reinterpret_as_uint16(),
    )
    let t3 = @simd.i16x8_const(
      buf[adapt_off + i].reinterpret_as_uint16(),
      buf[adapt_off + i + 1].reinterpret_as_uint16(),
      buf[adapt_off + i + 2].reinterpret_as_uint16(),
      buf[adapt_off + i + 3].reinterpret_as_uint16(),
      buf[adapt_off + i + 4].reinterpret_as_uint16(),
      buf[adapt_off + i + 5].reinterpret_as_uint16(),
      buf[adapt_off + i + 6].reinterpret_as_uint16(),
      buf[adapt_off + i + 7].reinterpret_as_uint16(),
    )
    acc = @simd.i32x4_add(acc, @simd.i32x4_dot_i16x8_s(t2, t1))
    let u = @simd.i16x8_add(t1, @simd.i16x8_mul(t3, m))
    for k = 0; k < 8; k = k + 1 {
      buf[i + k] = Int16::from_int(@simd.i16x8_extract_lane_s(u, k).reinterpret_as_int())
    }
    i = i + 8
  }
  let mut sum = ladv_hadd4(acc).reinterpret_as_uint()
  while i < order {
    let v1 = buf[i].to_int()
    let v2 = buf[delay_off + i].to_int()
    let v3 = buf[adapt_off + i].to_int()
    sum = sum + v1.reinterpret_as_uint() * v2.reinterpret_as_uint()
    buf[i] = Int16::from_int(v1 + v3 * mul)
    i = i + 1
  }
  sum.reinterpret_as_int()
}

///|
/// `scalarproduct_int16` over `FixedArray[Int32]` (`ra144` 40-tap energy sum),
/// ported from FFmpeg 9.0.3 `libavcodec/x86/audiodsp.asm` (LGPL-2.1-or-later).
#cfg(any(target="native", target="wasm"))
pub fn scalarproduct_int16_fixed_v128(
  v1 : FixedArray[Int32],
  v2 : FixedArray[Int32],
  length : Int32,
) -> Int32 {
  let mut acc = @simd.i32x4_splat(0U)
  let mut i = 0
  while i + 8 <= length {
    let a = @simd.i16x8_const(
      v1[i].reinterpret_as_uint().to_uint16(),
      v1[i + 1].reinterpret_as_uint().to_uint16(),
      v1[i + 2].reinterpret_as_uint().to_uint16(),
      v1[i + 3].reinterpret_as_uint().to_uint16(),
      v1[i + 4].reinterpret_as_uint().to_uint16(),
      v1[i + 5].reinterpret_as_uint().to_uint16(),
      v1[i + 6].reinterpret_as_uint().to_uint16(),
      v1[i + 7].reinterpret_as_uint().to_uint16(),
    )
    let b = @simd.i16x8_const(
      v2[i].reinterpret_as_uint().to_uint16(),
      v2[i + 1].reinterpret_as_uint().to_uint16(),
      v2[i + 2].reinterpret_as_uint().to_uint16(),
      v2[i + 3].reinterpret_as_uint().to_uint16(),
      v2[i + 4].reinterpret_as_uint().to_uint16(),
      v2[i + 5].reinterpret_as_uint().to_uint16(),
      v2[i + 6].reinterpret_as_uint().to_uint16(),
      v2[i + 7].reinterpret_as_uint().to_uint16(),
    )
    acc = @simd.i32x4_add(acc, @simd.i32x4_dot_i16x8_s(a, b))
    i = i + 8
  }
  let mut sum = 0
  for k = 0; k < 4; k = k + 1 {
    sum = sum + @simd.i32x4_extract_lane(acc, k).reinterpret_as_int()
  }
  while i < length {
    sum = sum + ((v1[i] << 16 >> 16) * (v2[i] << 16 >> 16))
    i = i + 1
  }
  sum
}
