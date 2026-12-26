///|
/// SIMD (`@v128`) versions of the SBC encoder DSP kernels
/// (`libavcodec/sbcdsp.c`: `sbc_analyze_4/8`, `sbc_calc_scalefactors`),
/// against `libavcodec/x86/sbcdsp.asm` (SSE2 / SSE4).
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>
/// Copyright (C) 2012-2013 Intel Corporation
/// Copyright (C) 2008-2010 Nokia Corporation
/// Copyright (C) 2004-2010 Marcel Holtmann <marcel@holtmann.org>
/// Copyright (C) 2004-2005 Henryk Ploetz <henryk@ploetzli.ch>
/// Copyright (C) 2005-2006 Brad Midgley <bmidgley@xmission.com>
///
/// The scalar port is `sbc_enc_analyze` and `SbcEncoder::scale_factors`
/// in `libavcodec/sbc_encode.mbt`. Buffers are `Array[Int32]` holding
/// `int16`-valued samples, so lanes are gathered explicitly.
///
///   - `analyze`: stage one is the polyphase window with `0x8000` added
///     first, stage two the cosine transform. The asm feeds `pmaddwd` with
///     the interleaved `(x[2i], x[2i+1])` pairs, which is exactly the
///     `t1[i]` grouping of the C. Between the stages the shifted
///     accumulator is narrowed with `packssdw`, i.e. saturated to `int16`
///     (the C truncates; the two agree inside the representable range,
///     which valid 16-bit input never leaves). Pairwise products are exact
///     in `i32`, and the pair sums are folded in the asm's order.
///   - `scalefactors`: `pabsd`/`pmaxud` over the blocks, then
///     `max(max - 1, 0)` and the exponent trick, which equals the scalar
///     `16 - clz(0x8000 | (|v| - 1) | ...)`.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels. Equal
/// outputs are asserted in `sbcdsp_v128_wbtest.mbt`.

///|
/// Eight `int16`-valued `Int32` samples as an `i16x8` (low 16 bits). */
#cfg(any(target="native", target="wasm"))
fn sbv_pack8(
  a : FixedArray[Int32],
  at : Int32,
  stride : Int32,
) -> V128 {
  @simd.i16x8_const(
    a[at].reinterpret_as_uint().to_uint16(),
    a[at + stride].reinterpret_as_uint().to_uint16(),
    a[at + 2 * stride].reinterpret_as_uint().to_uint16(),
    a[at + 3 * stride].reinterpret_as_uint().to_uint16(),
    a[at + 4 * stride].reinterpret_as_uint().to_uint16(),
    a[at + 5 * stride].reinterpret_as_uint().to_uint16(),
    a[at + 6 * stride].reinterpret_as_uint().to_uint16(),
    a[at + 7 * stride].reinterpret_as_uint().to_uint16(),
  )
}

///|
/// `sbc_analyze_{4,8}`: `subbands` outputs at `out[out_base..]`.
#cfg(any(target="native", target="wasm"))
pub fn sbc_analyze_v128(
  x : FixedArray[Int32],
  base : Int32,
  consts : FixedArray[Int32],
  subbands : Int32,
  out : FixedArray[Int32],
  out_base : Int32,
) -> Unit {
  let two_sb = 2 * subbands
  // stage one: t1[i] = 0x8000 + Σ_hops x[hop + 2i (+1)] * consts[hop + 2i (+1)]
  let mut acc0 = @simd.i32x4_splat(0x8000U)
  let mut acc1 = acc0
  let mut hop = 0
  while hop < 10 * subbands {
    acc0 = @simd.i32x4_add(
      acc0,
      @simd.i32x4_dot_i16x8_s(
        sbv_pack8(x, base + hop, 1),
        sbv_pack8(consts, hop, 1),
      ),
    )
    if subbands == 8 {
      acc1 = @simd.i32x4_add(
        acc1,
        @simd.i32x4_dot_i16x8_s(
          sbv_pack8(x, base + hop + 8, 1),
          sbv_pack8(consts, hop + 8, 1),
        ),
      )
    }
    hop += two_sb
  }
  // packssdw: saturate (t1 >> 16) to int16
  let t2 = @simd.i16x8_narrow_i32x4_s(@simd.i32x4_shr_s(acc0, 16), @simd.i32x4_shr_s(acc1, 16))
  // stage two: t1[k] += Σ_i t2[2i + (j & 1)] * consts[10*sb + i*2*sb + j]
  let mut s0 = @simd.i32x4_splat(0U)
  let mut s1 = s0
  let cos_base = 10 * subbands
  let mut i = 0
  while i < subbands / 2 {
    // t2 lanes [2i 2i+1 2i 2i+1 ...] paired with consts [j = 0..7]
    let pair = @simd.i8x16_shuffle(
      t2,
      t2,
      4 * i,
      4 * i + 1,
      4 * i + 2,
      4 * i + 3,
      4 * i,
      4 * i + 1,
      4 * i + 2,
      4 * i + 3,
      4 * i,
      4 * i + 1,
      4 * i + 2,
      4 * i + 3,
      4 * i,
      4 * i + 1,
      4 * i + 2,
      4 * i + 3,
    )
    let cbase = cos_base + i * two_sb
    s0 = @simd.i32x4_add(
      s0,
      @simd.i32x4_dot_i16x8_s(pair, sbv_pack8(consts, cbase, 1)),
    )
    if subbands == 8 {
      s1 = @simd.i32x4_add(
        s1,
        @simd.i32x4_dot_i16x8_s(pair, sbv_pack8(consts, cbase + 8, 1)),
      )
    }
    i += 1
  }
  for k = 0; k < 4; k = k + 1 {
    out[out_base + k] = @simd.i32x4_extract_lane(s0, k).reinterpret_as_int()
    if subbands == 8 {
      out[out_base + 4 + k] = @simd.i32x4_extract_lane(s1, k).reinterpret_as_int()
    }
  }
}

///|
/// `sbc_calc_scalefactors` for one channel: `subbands` factors at
/// `scale[scale_base..]` from `sb[blk * 16 + sb_base + sb]`.
#cfg(any(target="native", target="wasm"))
pub fn sbc_calc_scalefactors_v128(
  sb : FixedArray[Int32],
  sb_base : Int32,
  blocks : Int32,
  subbands : Int32,
  scale : FixedArray[Int32],
  scale_base : Int32,
) -> Unit {
  let mut sboff = 0
  while sboff < subbands {
    let mut m = @simd.i32x4_splat(0U)
    for blk in 0..<blocks {
      let at = blk * 16 + sb_base + sboff
      let v = @simd.i32x4_const(
        sb[at].reinterpret_as_uint(),
        sb[at + 1].reinterpret_as_uint(),
        sb[at + 2].reinterpret_as_uint(),
        sb[at + 3].reinterpret_as_uint(),
      )
      m = @simd.i32x4_max_u(m, @simd.i32x4_abs(v))
    }
    // max - 1 (wrapping), clamped at zero, OR-ed onto the 0x8000 floor
    let bits = @simd.v128_or_(
      @simd.i32x4_splat(0x8000U),
      @simd.i32x4_max_s(
        @simd.i32x4_sub(m, @simd.i32x4_splat(1U)),
        @simd.i32x4_splat(0U),
      ),
    )
    for k = 0; k < 4; k = k + 1 {
      let b = @simd.i32x4_extract_lane(bits, k).reinterpret_as_int()
      scale[scale_base + sboff + k] = 16 - b.clz()
    }
    sboff += 4
  }
}
