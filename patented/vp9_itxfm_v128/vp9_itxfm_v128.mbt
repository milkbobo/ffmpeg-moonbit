///|
/// SIMD (`@v128`) versions of VP9 inverse transforms and residual-add
/// (`libavcodec/vp9dsp_template.c`: `idct4/8`, `iadst4/8`, `iwht4`, DC-only
/// add), against `libavcodec/x86/vp9itxfm.asm` / `vp9itxfm_16bpp.asm`.
/// Copyright (C) 2013 Ronald S. Bultje <rsbultje gmail com>
/// Copyright (C) 2013 Clément Bœsch <u pkh me>
/// Copyright (C) 2015 Ronald S. Bultje <rsbultje gmail com>
///
/// The scalar port is `vp9_itxfm_add` and `vp9_{idct,iadst,iwht}*_1d` in
/// `libavcodec/vp9_dsp.mbt`. Running two columns/rows in `i64x2` (four for
/// `iwht4` and residual-add in `i32x4`) preserves exact 64-bit intermediate
/// precision across 8-, 10-, and 12-bit profiles, bit-identical to scalar.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn v9t_pair(a : FixedArray[Int32], i0 : Int32, i1 : Int32) -> V128 {
  @simd.i64x2_const(a[i0].to_int64().reinterpret_as_uint64(), a[i1].to_int64().reinterpret_as_uint64())
}

///|
#cfg(any(target="native", target="wasm"))
fn v9t_mul_round14(v : V128, c : Int64) -> V128 {
  @simd.i64x2_shr_s(
    @simd.i64x2_add(@simd.i64x2_mul(v, @simd.i64x2_splat(c.reinterpret_as_uint64())), @simd.i64x2_splat(8192UL)),
    14,
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn v9t_store2_i32(out : FixedArray[Int32], o0 : Int32, o1 : Int32, v : V128) -> Unit {
  out[o0] = @simd.i64x2_extract_lane(v, 0).reinterpret_as_int64().to_int()
  out[o1] = @simd.i64x2_extract_lane(v, 1).reinterpret_as_int64().to_int()
}

///|
/// DC-only inverse transform add (`sz` in {4, 8, 16, 32}).
#cfg(any(target="native", target="wasm"))
pub fn vp9_dc_add_v128(
  p : FixedArray[Int32],
  off : Int32,
  stride : Int32,
  sz : Int32,
  add : Int32,
  pixel_max : Int32,
) -> Unit {
  let vadd = @simd.i32x4_splat(add.reinterpret_as_uint())
  let zero = @simd.i32x4_splat(0U)
  let vmax = @simd.i32x4_splat(pixel_max.reinterpret_as_uint())
  for j in 0..<sz {
    let row = off + j * stride
    let mut i = 0
    while i + 4 <= sz {
      let cur = @simd.i32x4_const(
        p[row + i].reinterpret_as_uint(),
        p[row + i + 1].reinterpret_as_uint(),
        p[row + i + 2].reinterpret_as_uint(),
        p[row + i + 3].reinterpret_as_uint(),
      )
      let r = @simd.i32x4_max_s(@simd.i32x4_min_s(@simd.i32x4_add(cur, vadd), vmax), zero)
      p[row + i] = @simd.i32x4_extract_lane(r, 0).reinterpret_as_int()
      p[row + i + 1] = @simd.i32x4_extract_lane(r, 1).reinterpret_as_int()
      p[row + i + 2] = @simd.i32x4_extract_lane(r, 2).reinterpret_as_int()
      p[row + i + 3] = @simd.i32x4_extract_lane(r, 3).reinterpret_as_int()
      i = i + 4
    }
  }
}

///|
/// Four parallel 4-point inverse Walsh-Hadamard 1D transforms (`i32x4`).
#cfg(any(target="native", target="wasm"))
pub fn vp9_iwht4_4x_v128(
  inp : FixedArray[Int32],
  ibase : Int32,
  out : FixedArray[Int32],
  pass : Int32,
) -> Unit {
  let mut t0 = @simd.i32x4_const(
    inp[ibase].reinterpret_as_uint(),
    inp[ibase + 1].reinterpret_as_uint(),
    inp[ibase + 2].reinterpret_as_uint(),
    inp[ibase + 3].reinterpret_as_uint(),
  )
  let mut t2 = @simd.i32x4_const(
    inp[ibase + 4].reinterpret_as_uint(),
    inp[ibase + 5].reinterpret_as_uint(),
    inp[ibase + 6].reinterpret_as_uint(),
    inp[ibase + 7].reinterpret_as_uint(),
  )
  let mut t3 = @simd.i32x4_const(
    inp[ibase + 8].reinterpret_as_uint(),
    inp[ibase + 9].reinterpret_as_uint(),
    inp[ibase + 10].reinterpret_as_uint(),
    inp[ibase + 11].reinterpret_as_uint(),
  )
  let mut t1 = @simd.i32x4_const(
    inp[ibase + 12].reinterpret_as_uint(),
    inp[ibase + 13].reinterpret_as_uint(),
    inp[ibase + 14].reinterpret_as_uint(),
    inp[ibase + 15].reinterpret_as_uint(),
  )
  if pass == 0 {
    t0 = @simd.i32x4_shr_s(t0, 2)
    t1 = @simd.i32x4_shr_s(t1, 2)
    t2 = @simd.i32x4_shr_s(t2, 2)
    t3 = @simd.i32x4_shr_s(t3, 2)
  }
  t0 = @simd.i32x4_add(t0, t2)
  t3 = @simd.i32x4_sub(t3, t1)
  let t4 = @simd.i32x4_shr_s(@simd.i32x4_sub(t0, t3), 1)
  t1 = @simd.i32x4_sub(t4, t1)
  t2 = @simd.i32x4_sub(t4, t2)
  t0 = @simd.i32x4_sub(t0, t1)
  t3 = @simd.i32x4_add(t3, t2)
  // Transpose into 4 rows of 4 outputs
  for k = 0; k < 4; k = k + 1 {
    out[k * 4] = @simd.i32x4_extract_lane(t0, k).reinterpret_as_int()
    out[k * 4 + 1] = @simd.i32x4_extract_lane(t1, k).reinterpret_as_int()
    out[k * 4 + 2] = @simd.i32x4_extract_lane(t2, k).reinterpret_as_int()
    out[k * 4 + 3] = @simd.i32x4_extract_lane(t3, k).reinterpret_as_int()
  }
}

///|
/// Two parallel 4-point 1D IDCTs (`i64x2`).
#cfg(any(target="native", target="wasm"))
pub fn vp9_idct4_2x_v128(
  inp : FixedArray[Int32],
  ibase0 : Int32,
  ibase1 : Int32,
  istride : Int32,
  out : FixedArray[Int32],
  obase0 : Int32,
  obase1 : Int32,
) -> Unit {
  let i0 = v9t_pair(inp, ibase0, ibase1)
  let i1 = v9t_pair(inp, ibase0 + istride, ibase1 + istride)
  let i2 = v9t_pair(inp, ibase0 + 2 * istride, ibase1 + 2 * istride)
  let i3 = v9t_pair(inp, ibase0 + 3 * istride, ibase1 + 3 * istride)
  let t0 = v9t_mul_round14(@simd.i64x2_add(i0, i2), 11585L)
  let t1 = v9t_mul_round14(@simd.i64x2_sub(i0, i2), 11585L)
  let c6270 = @simd.i64x2_splat(6270UL)
  let c15137 = @simd.i64x2_splat(15137UL)
  let r14 = @simd.i64x2_splat(8192UL)
  let t2 = @simd.i64x2_shr_s(
    @simd.i64x2_add(@simd.i64x2_sub(@simd.i64x2_mul(i1, c6270), @simd.i64x2_mul(i3, c15137)), r14),
    14,
  )
  let t3 = @simd.i64x2_shr_s(
    @simd.i64x2_add(@simd.i64x2_add(@simd.i64x2_mul(i1, c15137), @simd.i64x2_mul(i3, c6270)), r14),
    14,
  )
  v9t_store2_i32(out, obase0, obase1, @simd.i64x2_add(t0, t3))
  v9t_store2_i32(out, obase0 + 1, obase1 + 1, @simd.i64x2_add(t1, t2))
  v9t_store2_i32(out, obase0 + 2, obase1 + 2, @simd.i64x2_sub(t1, t2))
  v9t_store2_i32(out, obase0 + 3, obase1 + 3, @simd.i64x2_sub(t0, t3))
}

///|
/// Two parallel 4-point 1D IADSTs (`i64x2`).
#cfg(any(target="native", target="wasm"))
pub fn vp9_iadst4_2x_v128(
  inp : FixedArray[Int32],
  ibase0 : Int32,
  ibase1 : Int32,
  istride : Int32,
  out : FixedArray[Int32],
  obase0 : Int32,
  obase1 : Int32,
) -> Unit {
  let i0 = v9t_pair(inp, ibase0, ibase1)
  let i1 = v9t_pair(inp, ibase0 + istride, ibase1 + istride)
  let i2 = v9t_pair(inp, ibase0 + 2 * istride, ibase1 + 2 * istride)
  let i3 = v9t_pair(inp, ibase0 + 3 * istride, ibase1 + 3 * istride)
  let c5283 = @simd.i64x2_splat(5283UL)
  let c15212 = @simd.i64x2_splat(15212UL)
  let c9929 = @simd.i64x2_splat(9929UL)
  let c13377 = @simd.i64x2_splat(13377UL)
  let r14 = @simd.i64x2_splat(8192UL)
  let t0 = @simd.i64x2_add(
    @simd.i64x2_add(@simd.i64x2_mul(c5283, i0), @simd.i64x2_mul(c15212, i2)),
    @simd.i64x2_mul(c9929, i3),
  )
  let t1 = @simd.i64x2_sub(
    @simd.i64x2_sub(@simd.i64x2_mul(c9929, i0), @simd.i64x2_mul(c5283, i2)),
    @simd.i64x2_mul(c15212, i3),
  )
  let t2 = @simd.i64x2_mul(c13377, @simd.i64x2_add(@simd.i64x2_sub(i0, i2), i3))
  let t3 = @simd.i64x2_mul(c13377, i1)
  v9t_store2_i32(out, obase0, obase1, @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(t0, t3), r14), 14))
  v9t_store2_i32(out, obase0 + 1, obase1 + 1, @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(t1, t3), r14), 14))
  v9t_store2_i32(out, obase0 + 2, obase1 + 2, @simd.i64x2_shr_s(@simd.i64x2_add(t2, r14), 14))
  v9t_store2_i32(out, obase0 + 3, obase1 + 3, @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(@simd.i64x2_add(t0, t1), t3), r14), 14))
}

///|
/// Two parallel 8-point 1D IDCTs (`i64x2`).
#cfg(any(target="native", target="wasm"))
pub fn vp9_idct8_2x_v128(
  inp : FixedArray[Int32],
  ibase0 : Int32,
  ibase1 : Int32,
  istride : Int32,
  out : FixedArray[Int32],
  obase0 : Int32,
  obase1 : Int32,
) -> Unit {
  let i0 = v9t_pair(inp, ibase0, ibase1)
  let i1 = v9t_pair(inp, ibase0 + istride, ibase1 + istride)
  let i2 = v9t_pair(inp, ibase0 + 2 * istride, ibase1 + 2 * istride)
  let i3 = v9t_pair(inp, ibase0 + 3 * istride, ibase1 + 3 * istride)
  let i4 = v9t_pair(inp, ibase0 + 4 * istride, ibase1 + 4 * istride)
  let i5 = v9t_pair(inp, ibase0 + 5 * istride, ibase1 + 5 * istride)
  let i6 = v9t_pair(inp, ibase0 + 6 * istride, ibase1 + 6 * istride)
  let i7 = v9t_pair(inp, ibase0 + 7 * istride, ibase1 + 7 * istride)
  let r14 = @simd.i64x2_splat(8192UL)
  let t0a = v9t_mul_round14(@simd.i64x2_add(i0, i4), 11585L)
  let t1a = v9t_mul_round14(@simd.i64x2_sub(i0, i4), 11585L)
  let c6270 = @simd.i64x2_splat(6270UL)
  let c15137 = @simd.i64x2_splat(15137UL)
  let t2a = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(@simd.i64x2_mul(i2, c6270), @simd.i64x2_mul(i6, c15137)), r14), 14)
  let t3a = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(@simd.i64x2_mul(i2, c15137), @simd.i64x2_mul(i6, c6270)), r14), 14)
  let c3196 = @simd.i64x2_splat(3196UL)
  let c16069 = @simd.i64x2_splat(16069UL)
  let c13623 = @simd.i64x2_splat(13623UL)
  let c9102 = @simd.i64x2_splat(9102UL)
  let t4a = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(@simd.i64x2_mul(i1, c3196), @simd.i64x2_mul(i7, c16069)), r14), 14)
  let t5a = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(@simd.i64x2_mul(i5, c13623), @simd.i64x2_mul(i3, c9102)), r14), 14)
  let t6a = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(@simd.i64x2_mul(i5, c9102), @simd.i64x2_mul(i3, c13623)), r14), 14)
  let t7a = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(@simd.i64x2_mul(i1, c16069), @simd.i64x2_mul(i7, c3196)), r14), 14)
  let t0 = @simd.i64x2_add(t0a, t3a)
  let t1 = @simd.i64x2_add(t1a, t2a)
  let t2 = @simd.i64x2_sub(t1a, t2a)
  let t3 = @simd.i64x2_sub(t0a, t3a)
  let t4 = @simd.i64x2_add(t4a, t5a)
  let t5a2 = @simd.i64x2_sub(t4a, t5a)
  let t7 = @simd.i64x2_add(t7a, t6a)
  let t6a2 = @simd.i64x2_sub(t7a, t6a)
  let t5 = v9t_mul_round14(@simd.i64x2_sub(t6a2, t5a2), 11585L)
  let t6 = v9t_mul_round14(@simd.i64x2_add(t6a2, t5a2), 11585L)
  v9t_store2_i32(out, obase0, obase1, @simd.i64x2_add(t0, t7))
  v9t_store2_i32(out, obase0 + 1, obase1 + 1, @simd.i64x2_add(t1, t6))
  v9t_store2_i32(out, obase0 + 2, obase1 + 2, @simd.i64x2_add(t2, t5))
  v9t_store2_i32(out, obase0 + 3, obase1 + 3, @simd.i64x2_add(t3, t4))
  v9t_store2_i32(out, obase0 + 4, obase1 + 4, @simd.i64x2_sub(t3, t4))
  v9t_store2_i32(out, obase0 + 5, obase1 + 5, @simd.i64x2_sub(t2, t5))
  v9t_store2_i32(out, obase0 + 6, obase1 + 6, @simd.i64x2_sub(t1, t6))
  v9t_store2_i32(out, obase0 + 7, obase1 + 7, @simd.i64x2_sub(t0, t7))
}

///|
/// Two parallel 8-point 1D IADSTs (`i64x2`).
#cfg(any(target="native", target="wasm"))
pub fn vp9_iadst8_2x_v128(
  inp : FixedArray[Int32],
  ibase0 : Int32,
  ibase1 : Int32,
  istride : Int32,
  out : FixedArray[Int32],
  obase0 : Int32,
  obase1 : Int32,
) -> Unit {
  let i0 = v9t_pair(inp, ibase0, ibase1)
  let i1 = v9t_pair(inp, ibase0 + istride, ibase1 + istride)
  let i2 = v9t_pair(inp, ibase0 + 2 * istride, ibase1 + 2 * istride)
  let i3 = v9t_pair(inp, ibase0 + 3 * istride, ibase1 + 3 * istride)
  let i4 = v9t_pair(inp, ibase0 + 4 * istride, ibase1 + 4 * istride)
  let i5 = v9t_pair(inp, ibase0 + 5 * istride, ibase1 + 5 * istride)
  let i6 = v9t_pair(inp, ibase0 + 6 * istride, ibase1 + 6 * istride)
  let i7 = v9t_pair(inp, ibase0 + 7 * istride, ibase1 + 7 * istride)
  let r14 = @simd.i64x2_splat(8192UL)
  let t0a = @simd.i64x2_add(@simd.i64x2_mul(@simd.i64x2_splat(16305UL), i7), @simd.i64x2_mul(@simd.i64x2_splat(1606UL), i0))
  let t1a = @simd.i64x2_sub(@simd.i64x2_mul(@simd.i64x2_splat(1606UL), i7), @simd.i64x2_mul(@simd.i64x2_splat(16305UL), i0))
  let t2a = @simd.i64x2_add(@simd.i64x2_mul(@simd.i64x2_splat(14449UL), i5), @simd.i64x2_mul(@simd.i64x2_splat(7723UL), i2))
  let t3a = @simd.i64x2_sub(@simd.i64x2_mul(@simd.i64x2_splat(7723UL), i5), @simd.i64x2_mul(@simd.i64x2_splat(14449UL), i2))
  let t4a = @simd.i64x2_add(@simd.i64x2_mul(@simd.i64x2_splat(10394UL), i3), @simd.i64x2_mul(@simd.i64x2_splat(12665UL), i4))
  let t5a = @simd.i64x2_sub(@simd.i64x2_mul(@simd.i64x2_splat(12665UL), i3), @simd.i64x2_mul(@simd.i64x2_splat(10394UL), i4))
  let t6a = @simd.i64x2_add(@simd.i64x2_mul(@simd.i64x2_splat(4756UL), i1), @simd.i64x2_mul(@simd.i64x2_splat(15679UL), i6))
  let t7a = @simd.i64x2_sub(@simd.i64x2_mul(@simd.i64x2_splat(15679UL), i1), @simd.i64x2_mul(@simd.i64x2_splat(4756UL), i6))
  let t0 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(t0a, t4a), r14), 14)
  let t1 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(t1a, t5a), r14), 14)
  let t2 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(t2a, t6a), r14), 14)
  let t3 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(t3a, t7a), r14), 14)
  let t4 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(t0a, t4a), r14), 14)
  let t5 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(t1a, t5a), r14), 14)
  let t6 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(t2a, t6a), r14), 14)
  let t7 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_sub(t3a, t7a), r14), 14)
  let c15137 = @simd.i64x2_splat(15137UL)
  let c6270 = @simd.i64x2_splat(6270UL)
  let u4a = @simd.i64x2_add(@simd.i64x2_mul(c15137, t4), @simd.i64x2_mul(c6270, t5))
  let u5a = @simd.i64x2_sub(@simd.i64x2_mul(c6270, t4), @simd.i64x2_mul(c15137, t5))
  let u6a = @simd.i64x2_sub(@simd.i64x2_mul(c15137, t7), @simd.i64x2_mul(c6270, t6))
  let u7a = @simd.i64x2_add(@simd.i64x2_mul(c6270, t7), @simd.i64x2_mul(c15137, t6))
  v9t_store2_i32(out, obase0, obase1, @simd.i64x2_add(t0, t2))
  v9t_store2_i32(out, obase0 + 7, obase1 + 7, @simd.i64x2_neg(@simd.i64x2_add(t1, t3)))
  let t2b = @simd.i64x2_sub(t0, t2)
  let t3b = @simd.i64x2_sub(t1, t3)
  v9t_store2_i32(out, obase0 + 1, obase1 + 1, @simd.i64x2_neg(@simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(r14, u4a), u6a), 14)))
  v9t_store2_i32(out, obase0 + 6, obase1 + 6, @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_add(r14, u5a), u7a), 14))
  let t6b = @simd.i64x2_shr_s(@simd.i64x2_sub(@simd.i64x2_add(r14, u4a), u6a), 14)
  let t7b = @simd.i64x2_shr_s(@simd.i64x2_sub(@simd.i64x2_add(r14, u5a), u7a), 14)
  v9t_store2_i32(out, obase0 + 3, obase1 + 3, @simd.i64x2_neg(v9t_mul_round14(@simd.i64x2_add(t2b, t3b), 11585L)))
  v9t_store2_i32(out, obase0 + 4, obase1 + 4, v9t_mul_round14(@simd.i64x2_sub(t2b, t3b), 11585L))
  v9t_store2_i32(out, obase0 + 2, obase1 + 2, v9t_mul_round14(@simd.i64x2_add(t6b, t7b), 11585L))
  v9t_store2_i32(out, obase0 + 5, obase1 + 5, @simd.i64x2_neg(v9t_mul_round14(@simd.i64x2_sub(t6b, t7b), 11585L)))
}

///|
/// Add one transformed column `out[0..sz)` (with rounding shift `bits`) into
/// `p[off + col + j * stride]` and clip to `[0, pixel_max]` (`i32x4`).
#cfg(any(target="native", target="wasm"))
pub fn vp9_add_col_v128(
  p : FixedArray[Int32],
  off : Int32,
  stride : Int32,
  col : Int32,
  out : FixedArray[Int32],
  sz : Int32,
  bits : Int32,
  bpp : Int32,
  pixel_max : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let vmax = @simd.i32x4_splat(pixel_max.reinterpret_as_uint())
  let rnd = if bits > 0 { @simd.i32x4_splat((1 << (bits - 1)).reinterpret_as_uint()) } else { zero }
  let mut j = 0
  while j + 4 <= sz {
    let mut ov = @simd.i32x4_const(
      out[j].reinterpret_as_uint(),
      out[j + 1].reinterpret_as_uint(),
      out[j + 2].reinterpret_as_uint(),
      out[j + 3].reinterpret_as_uint(),
    )
    if bpp == 8 {
      ov = @simd.i32x4_shr_s(@simd.i32x4_shl(ov, 16), 16)
    }
    let add = if bits > 0 { @simd.i32x4_shr_s(@simd.i32x4_add(ov, rnd), bits) } else { ov }
    let pv = @simd.i32x4_const(
      p[off + col + j * stride].reinterpret_as_uint(),
      p[off + col + (j + 1) * stride].reinterpret_as_uint(),
      p[off + col + (j + 2) * stride].reinterpret_as_uint(),
      p[off + col + (j + 3) * stride].reinterpret_as_uint(),
    )
    let r = @simd.i32x4_max_s(@simd.i32x4_min_s(@simd.i32x4_add(pv, add), vmax), zero)
    p[off + col + j * stride] = @simd.i32x4_extract_lane(r, 0).reinterpret_as_int()
    p[off + col + (j + 1) * stride] = @simd.i32x4_extract_lane(r, 1).reinterpret_as_int()
    p[off + col + (j + 2) * stride] = @simd.i32x4_extract_lane(r, 2).reinterpret_as_int()
    p[off + col + (j + 3) * stride] = @simd.i32x4_extract_lane(r, 3).reinterpret_as_int()
    j = j + 4
  }
}
