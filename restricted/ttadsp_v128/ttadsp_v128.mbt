///|
/// SIMD (`@v128`) version of the TTA hybrid filter
/// (`libavcodec/ttadsp.c` / `libavcodec/ttaencdsp.c`: `tta_filter_process`),
/// against `libavcodec/x86/ttadsp.asm` (SSSE3 / SSE4) and
/// `libavcodec/x86/ttaencdsp.asm`. One call handles one sample for either
/// direction: `encode=false` is the decoder (`out = in + correction`,
/// `error = in`), `encode=true` the encoder (`out = in - correction`,
/// `error = out`).
/// Copyright (C) 2014 James Almer
/// Copyright (C) 2014-2016 James Almer
///
/// The scalar port is `tta_filter_process` in `libavcodec/tta.mbt`.
///
/// **Lane order of the sum.** The asm multiplies `dl` by the just-updated
/// `qm` in two `i32x4`, adds the halves, folds lane pairs with two
/// `pshufd`s and adds `round` last. This port reproduces that order. The
/// scalar C adds `round` first and term by term; the two agree unless the
/// `int` accumulator overflows, which TTA streams (24-bit signal, bounded
/// `qm`) never reach. The libavformat TTA realdata regressions stay
/// byte-identical. `psignd` is expressed as `neg`/pass/zero selected by
/// the sign of `error`.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernel. Equal
/// outputs are asserted in `ttadsp_v128_wbtest.mbt`.

///|
#cfg(any(target="native", target="wasm"))
fn ttv_load4(a : FixedArray[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn ttv_store4(a : FixedArray[Int32], at : Int32, v : V128) -> Unit {
  a[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
/// `palignr a, b, 4`: lanes `[a1 a2 a3 b0]`.
#cfg(any(target="native", target="wasm"))
fn ttv_drop1(a : V128, b : V128) -> V128 {
  @simd.i8x16_shuffle(
    a, b, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19,
  )
}

///|
/// `pshufd 0xE`: lanes `[a2 a3 a0 a1]`.
#cfg(any(target="native", target="wasm"))
fn ttv_swap_pairs(a : V128) -> V128 {
  @simd.i8x16_shuffle(
    a, a, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7,
  )
}

///|
/// `tta_filter_process` over the three 8-entry state arrays. Updates
/// `qm`, `dx`, `dl` in place and returns `(out, error)`.
#cfg(any(target="native", target="wasm"))
pub fn tta_filter_process_v128(
  qm : FixedArray[Int32],
  dx : FixedArray[Int32],
  dl : FixedArray[Int32],
  error : Int32,
  input : Int32,
  shift : Int32,
  round : Int32,
  encode : Bool,
) -> (Int32, Int32) {
  let mut qm0 = ttv_load4(qm, 0)
  let mut qm1 = ttv_load4(qm, 4)
  let dx0 = ttv_load4(dx, 0)
  let dx1 = ttv_load4(dx, 4)
  let dl0 = ttv_load4(dl, 0)
  let dl1 = ttv_load4(dl, 4)
  // psignd dx, error ; paddd qm
  if error < 0 {
    qm0 = @simd.i32x4_add(qm0, @simd.i32x4_neg(dx0))
    qm1 = @simd.i32x4_add(qm1, @simd.i32x4_neg(dx1))
  } else if error > 0 {
    qm0 = @simd.i32x4_add(qm0, dx0)
    qm1 = @simd.i32x4_add(qm1, dx1)
  }
  ttv_store4(qm, 0, qm0)
  ttv_store4(qm, 4, qm1)
  // pmulld dl, qm ; pairwise horizontal fold
  let mut p = @simd.i32x4_add(
    @simd.i32x4_mul(dl0, qm0),
    @simd.i32x4_mul(dl1, qm1),
  )
  let q = ttv_swap_pairs(p)
  p = @simd.i32x4_add(p, q)
  let lo = @simd.i32x4_extract_lane(p, 0).reinterpret_as_int()
  let hi = @simd.i32x4_extract_lane(p, 1).reinterpret_as_int()
  let sum = round.reinterpret_as_uint() + lo.reinterpret_as_uint() +
    hi.reinterpret_as_uint()
  // dx[0..3] = dx[1..4] ; dl[0..3] = dl[1..4]
  ttv_store4(dx, 0, ttv_drop1(dx0, dx1))
  ttv_store4(dl, 0, ttv_drop1(dl0, dl1))
  // dx[4..7] = ((dl[4..7] >> 30) | [1 2 2 4]) & [~0 ~1 ~1 ~3]
  let mask = @simd.v128_or_(
    @simd.i32x4_shr_s(dl1, 30),
    @simd.i32x4_const(1U, 2U, 2U, 4U),
  )
  ttv_store4(
    dx,
    4,
    @simd.v128_and_(
      mask,
      @simd.i32x4_const(0xFFFFFFFFU, 0xFFFFFFFEU, 0xFFFFFFFEU, 0xFFFFFFFCU),
    ),
  )
  let correction = (sum.reinterpret_as_int() >> shift).reinterpret_as_uint()
  let raw = input.reinterpret_as_uint()
  let (out, new_error) = if encode {
    let residual = (raw - correction).reinterpret_as_int()
    (residual, residual)
  } else {
    let signal = (raw + correction).reinterpret_as_int()
    (signal, input)
  }
  // dl[4..7] from the old dl[5], dl[6], dl[7]
  let o5 = dl[5]
  let o6 = dl[6]
  let o7 = dl[7]
  let signal = if encode { input } else { out }
  let n6 = signal.reinterpret_as_uint() - o7.reinterpret_as_uint()
  let n5 = (0U - o6.reinterpret_as_uint()) + n6
  let n4 = (0U - o5.reinterpret_as_uint()) + n5
  ttv_store4(
    dl,
    4,
    @simd.i32x4_const(
      n4, n5, n6, signal.reinterpret_as_uint(),
    ),
  )
  (out, new_error)
}
