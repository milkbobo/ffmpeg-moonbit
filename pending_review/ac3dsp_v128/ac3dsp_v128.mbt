// Moved to the pending-review ac3dsp_v128 package on 2026-12-08.
///|
/// AC-3 fixed-point SIMD (`@v128`) kernels, split from
/// `libavcodec/aacenc_dsp_v128/aacenc_dsp_v128.mbt`.
/// Copyright (c) 2011 Justin Ruggles
/// Copyright 2016 James Almer
/// Ported from FFmpeg 9.0.3 `libavcodec/x86/ac3dsp.asm` and
/// `libavutil/x86/fixed_dsp.asm` (LGPL-2.1-or-later).

///|
/// `ac3_extract_exponents` over `FixedArray[Int32]`:
/// `exp[i] = a != 0 ? 23 - log2(a) : 24` with `a = |coef[i]|`, 4-wide `i32x4_abs`.
#cfg(any(target="native", target="wasm"))
pub fn ac3_extract_exponents_fixed_v128(
  exp : FixedArray[Int32],
  coef : FixedArray[Int32],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let v = @simd.i32x4_abs(
      @simd.i32x4_const(
        coef[i].reinterpret_as_uint(),
        coef[i + 1].reinterpret_as_uint(),
        coef[i + 2].reinterpret_as_uint(),
        coef[i + 3].reinterpret_as_uint(),
      ),
    )
    for k = 0; k < 4; k = k + 1 {
      let a = @simd.i32x4_extract_lane(v, k).reinterpret_as_int()
      exp[i + k] = if a != 0 { a.clz() - 8 } else { 24 }
    }
    i = i + 4
  }
  while i < len {
    let c = coef[i]
    let a = if c < 0 { -c } else { c }
    exp[i] = if a != 0 { a.clz() - 8 } else { 24 }
    i = i + 1
  }
}

///|
/// AC-3 fixed-point MDCT windowing (`libavutil/x86/fixed_dsp.asm`
/// `vector_fmul` + `vector_fmul_reverse`).
#cfg(any(target="native", target="wasm"))
pub fn ac3_apply_mdct_window_fixed_v128(
  ws : FixedArray[Int32],
  in0 : FixedArray[Int32],
  in0_off : Int32,
  in1 : FixedArray[Int32],
  in1_off : Int32,
  win : FixedArray[Int32],
  n : Int32,
) -> Unit {
  let rnd = @simd.i64x2_splat(0x40000000UL)
  let mut i = 0
  while i + 2 <= n {
    let a0 = @simd.i64x2_const(
      in0[in0_off + i].to_int64().reinterpret_as_uint64(),
      in0[in0_off + i + 1].to_int64().reinterpret_as_uint64(),
    )
    let w0 = @simd.i64x2_const(
      win[i].to_int64().reinterpret_as_uint64(),
      win[i + 1].to_int64().reinterpret_as_uint64(),
    )
    let p0 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_mul(a0, w0), rnd), 31)
    ws[i] = @simd.i64x2_extract_lane(p0, 0).reinterpret_as_int64().to_int()
    ws[i + 1] = @simd.i64x2_extract_lane(p0, 1).reinterpret_as_int64().to_int()

    let a1 = @simd.i64x2_const(
      in1[in1_off + i].to_int64().reinterpret_as_uint64(),
      in1[in1_off + i + 1].to_int64().reinterpret_as_uint64(),
    )
    let w1 = @simd.i64x2_const(
      win[n - 1 - i].to_int64().reinterpret_as_uint64(),
      win[n - 2 - i].to_int64().reinterpret_as_uint64(),
    )
    let p1 = @simd.i64x2_shr_s(@simd.i64x2_add(@simd.i64x2_mul(a1, w1), rnd), 31)
    ws[n + i] = @simd.i64x2_extract_lane(p1, 0).reinterpret_as_int64().to_int()
    ws[n + i + 1] = @simd.i64x2_extract_lane(p1, 1).reinterpret_as_int64().to_int()
    i = i + 2
  }
  while i < n {
    ws[i] = ((in0[in0_off + i].to_int64() * win[i].to_int64() + 0x40000000L) >> 31).to_int()
    ws[n + i] = ((in1[in1_off + i].to_int64() * win[n - 1 - i].to_int64() + 0x40000000L) >> 31).to_int()
    i = i + 1
  }
}

///|
/// `ac3_sum_square_butterfly_int32` (`libavcodec/x86/ac3dsp.asm`).
#cfg(any(target="native", target="wasm"))
pub fn ac3_sum_square_butterfly_int32_v128(
  c0 : FixedArray[Int32],
  c1 : FixedArray[Int32],
  start : Int32,
  end : Int32,
) -> (Int64, Int64, Int64, Int64) {
  let mut v0 = @simd.i64x2_splat(0UL)
  let mut v1 = @simd.i64x2_splat(0UL)
  let mut v2 = @simd.i64x2_splat(0UL)
  let mut v3 = @simd.i64x2_splat(0UL)
  let mut i = start
  while i + 2 <= end {
    let lt = @simd.i64x2_const(
      c0[i].to_int64().reinterpret_as_uint64(),
      c0[i + 1].to_int64().reinterpret_as_uint64(),
    )
    let rt = @simd.i64x2_const(
      c1[i].to_int64().reinterpret_as_uint64(),
      c1[i + 1].to_int64().reinterpret_as_uint64(),
    )
    let md = @simd.i64x2_add(lt, rt)
    let sd = @simd.i64x2_sub(lt, rt)
    v0 = @simd.i64x2_add(v0, @simd.i64x2_mul(lt, lt))
    v1 = @simd.i64x2_add(v1, @simd.i64x2_mul(rt, rt))
    v2 = @simd.i64x2_add(v2, @simd.i64x2_mul(md, md))
    v3 = @simd.i64x2_add(v3, @simd.i64x2_mul(sd, sd))
    i = i + 2
  }
  let mut sum0 = @simd.i64x2_extract_lane(v0, 0).reinterpret_as_int64() +
    @simd.i64x2_extract_lane(v0, 1).reinterpret_as_int64()
  let mut sum1 = @simd.i64x2_extract_lane(v1, 0).reinterpret_as_int64() +
    @simd.i64x2_extract_lane(v1, 1).reinterpret_as_int64()
  let mut sum2 = @simd.i64x2_extract_lane(v2, 0).reinterpret_as_int64() +
    @simd.i64x2_extract_lane(v2, 1).reinterpret_as_int64()
  let mut sum3 = @simd.i64x2_extract_lane(v3, 0).reinterpret_as_int64() +
    @simd.i64x2_extract_lane(v3, 1).reinterpret_as_int64()
  while i < end {
    let lt = c0[i].to_int64()
    let rt = c1[i].to_int64()
    let md = lt + rt
    let sd = lt - rt
    sum0 += lt * lt
    sum1 += rt * rt
    sum2 += md * md
    sum3 += sd * sd
    i = i + 1
  }
  (sum0, sum1, sum2, sum3)
}

///|
/// AC-3 mid-side rematrixing band pass: `c0[i] = (lt + rt) >> 1`,
/// `c1[i] = (lt - rt) >> 1` over `[start, end)` in `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn ac3_apply_rematrixing_band_v128(
  c0 : FixedArray[Int32],
  c1 : FixedArray[Int32],
  start : Int32,
  end : Int32,
) -> Unit {
  let mut i = start
  while i + 4 <= end {
    let lt = @simd.i32x4_const(
      c0[i].reinterpret_as_uint(),
      c0[i + 1].reinterpret_as_uint(),
      c0[i + 2].reinterpret_as_uint(),
      c0[i + 3].reinterpret_as_uint(),
    )
    let rt = @simd.i32x4_const(
      c1[i].reinterpret_as_uint(),
      c1[i + 1].reinterpret_as_uint(),
      c1[i + 2].reinterpret_as_uint(),
      c1[i + 3].reinterpret_as_uint(),
    )
    let md = @simd.i32x4_shr_s(@simd.i32x4_add(lt, rt), 1)
    let sd = @simd.i32x4_shr_s(@simd.i32x4_sub(lt, rt), 1)
    for k = 0; k < 4; k = k + 1 {
      c0[i + k] = @simd.i32x4_extract_lane(md, k).reinterpret_as_int()
      c1[i + k] = @simd.i32x4_extract_lane(sd, k).reinterpret_as_int()
    }
    i = i + 4
  }
  while i < end {
    let lt = c0[i]
    let rt = c1[i]
    c0[i] = (lt + rt) >> 1
    c1[i] = (lt - rt) >> 1
    i = i + 1
  }
}

///|
/// AC-3 `float_to_fixed24`: `av_clip_int24(lrintf(f * (1 << 24)))`.
///
/// The vector body scales in `f32x4`, rounds with `f32x4_nearest` (the
/// `lrintf` default round-to-nearest-even), converts with
/// `i32x4_trunc_sat_f32x4_s`, then clamps to `[-2^23, 2^23-1]` — the
/// `cvtps2dq` + `packssdw` shape of `ac3dsp.asm`.
#cfg(any(target="native", target="wasm"))
pub fn ac3_float_to_fixed24_v128(
  dst : Array[Int32],
  src : Array[Float],
  len : Int32,
) -> Unit {
  let scale = @simd.f32x4_splat(16777216.0)
  let lo = @simd.i32x4_splat((0 - 8388608).reinterpret_as_uint())
  let hi = @simd.i32x4_splat(8388607)
  let mut i = 0
  while i + 4 <= len {
    let f = @simd.f32x4_const(src[i], src[i + 1], src[i + 2], src[i + 3])
    let r = @simd.f32x4_nearest(@simd.f32x4_mul(f, scale))
    let c = @simd.i32x4_trunc_sat_f32x4_s(r)
    let clamped = @simd.i32x4_min_s(@simd.i32x4_max_s(c, lo), hi)
    for k in 0..<4 {
      dst[i + k] = @simd.i32x4_extract_lane(clamped, k).reinterpret_as_int()
    }
    i = i + 4
  }
  while i < len {
    let r = Float::from_double(src[i].to_double() * 16777216.0)
    let v = r.to_int()
    dst[i] = if v < -8388608 {
      -8388608
    } else if v > 8388607 {
      8388607
    } else {
      v
    }
    i = i + 1
  }
}

///|
/// `ac3_exponent_min` pair step (`libavcodec/ac3dsp.c`, against
/// `libavcodec/x86/ac3dsp.asm` SSE2 `pmin*`): `dst[i] = min(dst[i], src[i])`.
#cfg(any(target="native", target="wasm"))
pub fn ac3_exponent_min_pair_v128(
  dst : FixedArray[Int32],
  src : FixedArray[Int32],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a = @simd.i32x4_const(
      dst[i].reinterpret_as_uint(),
      dst[i + 1].reinterpret_as_uint(),
      dst[i + 2].reinterpret_as_uint(),
      dst[i + 3].reinterpret_as_uint(),
    )
    let b = @simd.i32x4_const(
      src[i].reinterpret_as_uint(),
      src[i + 1].reinterpret_as_uint(),
      src[i + 2].reinterpret_as_uint(),
      src[i + 3].reinterpret_as_uint(),
    )
    let m = @simd.i32x4_min_s(a, b)
    for k = 0; k < 4; k = k + 1 {
      dst[i + k] = @simd.i32x4_extract_lane(m, k).reinterpret_as_int()
    }
    i = i + 4
  }
  while i < len {
    if src[i] < dst[i] {
      dst[i] = src[i]
    }
    i = i + 1
  }
}
