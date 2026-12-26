///|
/// Bit-exact scalar transcription of FFmpeg's hand-written AVX2 split-radix
/// 64-point FFT.
///
/// The original is `libavutil/x86/tx_float.asm`, macro `FFT_SPLIT_RADIX_FN`
/// instantiated as `fft_sr_float_avx2` with the second template argument 0
/// (the map/gather, non-asm-call variant; see tx_float.asm 1123-1509 and
/// 1516). The intermediate model this file transcribes
/// (`.scratch/wmavoice/fft64_scalar_model.c`) was validated bit-exact against
/// the real codelet (`ff_sr_64_float_avx2` of a locally built FFmpeg 9.0.3)
/// over 300 random inputs, forward AND inverse: every output float matched
/// (`0 / 19200` differing floats). The transcription below therefore does not
/// "improve" anything: every SIMD instruction of the assembly is eight scalar
/// `f32` operations in the same order, and every helper keeps the C's exact
/// lane semantics (two independent 128-bit lanes for `V_SH`, `V_P2`, `V_PERM`,
/// `V_LP`, `V_HP`, `V_MD`, `V_MH`).
/// Copyright (c) Lynne
/// Copyright (c) 2008 Loren Merritt
/// Copyright (c) 2002 Fabrice Bellard
///
/// Choices worth knowing when reading this against the C model:
///
/// - A "vector" is a `FixedArray[Float]` of length 8 = one YMM register, and
///   `Float` is binary32, i.e. exactly what the SSE/AVX instructions compute,
///   so no rounding helper is needed anywhere in the DSP math.
/// - `V_XOR` is a bit-level sign flip through `Float::reinterpret_from_int`;
///   the seven `0x80000000` mask arrays are the assembly's `dd NEG` / `dd POS`
///   rodata, copied verbatim from `tx_float.asm`.
/// - The real codelet is assembled *with* FMA3 (`vfmaddsub213ps`,
///   `vfmsubadd213ps` and `vfmadd132ps` all appear in its objdump), so the
///   mul/add pairs of `FFT16` and of `SPLIT_RADIX_COMBINE*` are fused. MoonBit
///   exposes one primitive that compiles to a truly fused multiply-add on both
///   `wasm` and `wasm-gc`: `@simd.f32x4_relaxed_madd` (verified over 200
///   vectors against C `fmaf`). `@simd.f32x4_relaxed_nmadd` is *not* fused, so
///   the sign-flipped halves are expressed as `fma(a, b, -c)` instead — see
///   `wmavoice_simd_fma`.
/// - No `inv` flag is modelled, and none is needed: the codelet reads only
///   `ctx->len` and `ctx->map`, never `ctx->inv`. Forward and inverse call the
///   same function body with a different split-radix parity map, so one body
///   serves both directions; the caller picks `wmavoice_tx_revtab_64_fwd` or
///   `_inv`, exactly like `wmavoice_tx_fft64_gather`.
/// - The store pattern is the assembly's: `out + k*mmsize` is float index `8k`,
///   `vextractf128` writes 16 bytes = 4 floats, and the two 32-byte stores of
///   the deinterleave tail overwrite the halves extracted just before them.
///
/// Original FFmpeg code is LGPL-2.1-or-later, (c) the FFmpeg developers; the
/// AVX2 kernels in `tx_float.asm` are by Henrik Gramner and James Almer.

// ---------------------------------------------------------------------------
// Twiddle tables
// ---------------------------------------------------------------------------
//
// `ff_tx_init_tab_32` / `ff_tx_init_tab_64` from `libavutil/tx_template.c`:
// `cos(i * 2*pi/len)` as f32 for `i < len/4`, then a terminating 0, so 9 and 17
// entries. Built with the *same* expression as `wmavoice_tx_pow2_tab` in
// `libavcodec/wmavoice_tx.mbt` (double cos, then a single rounding to f32), so
// the two copies are bit-identical by construction.
//
// They are repeated rather than imported because `libavcodec` imports this
// package (to re-export the FFT entry point); importing back would be a cycle.
// `wmavoice_tx_simd_wbtest.mbt` pins the copies against each other.

///|
/// `ff_tx_init_tab_##len`: `cos(i * 2*PI/len)` for `i < len/4`, then 0.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_pow2_tab(len : Int32) -> FixedArray[Float] {
  let freq = 2.0 * 3.14159265358979323846 / len.to_double()
  FixedArray::makei(len / 4 + 1, i => {
    if i < len / 4 {
      Float::from_double(@math.cos(i.to_double() * freq))
    } else {
      0.0
    }
  })
}

///|
/// `ff_tx_tab_32_float`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_tab_32 : FixedArray[Float] = wmavoice_simd_pow2_tab(32)

///|
/// `ff_tx_tab_64_float`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_tab_64 : FixedArray[Float] = wmavoice_simd_pow2_tab(64)

// ---------------------------------------------------------------------------
// Constants (tx_float.asm lines 70-100, SECTION_RODATA 32)
// ---------------------------------------------------------------------------

///|
/// `M_SQRT1_2_f`, i.e. `sqrt(0.5)` rounded to binary32.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_sqrt1_2 : Float = Float::from_double(0.707106781186547524401)

///|
/// `COS16_1_f`, i.e. `cos(pi/16)` at binary32 precision.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_cos16_1 : Float = Float::from_double(
  0.92387950420379638671875,
)

///|
/// `COS16_3_f`, i.e. `cos(3*pi/16)` at binary32 precision.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_cos16_3 : Float = Float::from_double(
  0.3826834261417388916015625,
)

///|
/// `d8_mult_odd`: the odd twiddles of the 8-point SSE butterfly.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_d8_mult_odd : FixedArray[Float] = [
  wmavoice_simd_sqrt1_2,
  -wmavoice_simd_sqrt1_2,
  -wmavoice_simd_sqrt1_2,
  wmavoice_simd_sqrt1_2,
  wmavoice_simd_sqrt1_2,
  -wmavoice_simd_sqrt1_2,
  -wmavoice_simd_sqrt1_2,
  wmavoice_simd_sqrt1_2,
]

///|
/// `s8_mult_odd`: the odd multiplicands of the AVX 8-point butterfly.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s8_mult_odd : FixedArray[Float] = [
  1.0,
  1.0,
  -1.0,
  1.0,
  -wmavoice_simd_sqrt1_2,
  -wmavoice_simd_sqrt1_2,
  wmavoice_simd_sqrt1_2,
  wmavoice_simd_sqrt1_2,
]

///|
/// `s8_perm_even`: the `vpermilps` index table for the even output.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s8_perm_even : FixedArray[Int32] = [1, 3, 0, 2, 1, 3, 2, 0]

///|
/// `s8_perm_odd1`: the `vpermilps` index table of the first odd pass.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s8_perm_odd1 : FixedArray[Int32] = [3, 3, 1, 1, 1, 1, 3, 3]

///|
/// `s8_perm_odd2`: the `vpermilps` index table of the second odd pass.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s8_perm_odd2 : FixedArray[Int32] = [1, 2, 0, 3, 1, 0, 0, 1]

///|
/// `s16_mult_even`: the even multiplicands of the 16-point recombine.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s16_mult_even : FixedArray[Float] = [
  1.0,
  1.0,
  wmavoice_simd_sqrt1_2,
  wmavoice_simd_sqrt1_2,
  1.0,
  -1.0,
  wmavoice_simd_sqrt1_2,
  -wmavoice_simd_sqrt1_2,
]

///|
/// `s16_mult_odd1`: the first odd multiplicands of the 16-point recombine
/// (also the `vfmadd132ps` multiplicand of the real codelet).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s16_mult_odd1 : FixedArray[Float] = [
  wmavoice_simd_cos16_1,
  wmavoice_simd_cos16_1,
  wmavoice_simd_cos16_3,
  wmavoice_simd_cos16_3,
  wmavoice_simd_cos16_1,
  -wmavoice_simd_cos16_1,
  wmavoice_simd_cos16_3,
  -wmavoice_simd_cos16_3,
]

///|
/// `s16_mult_odd2`: the second odd multiplicands of the 16-point recombine,
/// consumed by the fused multiply-add.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s16_mult_odd2 : FixedArray[Float] = [
  wmavoice_simd_cos16_3,
  -wmavoice_simd_cos16_3,
  wmavoice_simd_cos16_1,
  -wmavoice_simd_cos16_1,
  -wmavoice_simd_cos16_3,
  -wmavoice_simd_cos16_3,
  -wmavoice_simd_cos16_1,
  -wmavoice_simd_cos16_1,
]

///|
/// `s16_perm`: the `vpermilps` index table that deinterleaves the 16-point
/// output.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_s16_perm : FixedArray[Int32] = [0, 1, 2, 3, 1, 0, 3, 2]

// ---------------------------------------------------------------------------
// Sign masks (`dd NEG = 0x80000000`, `POS = 0`), byte-identical to the rodata
// of tx_float.asm.
// ---------------------------------------------------------------------------

// NOTE: `tx_float.asm` also defines `mask_mmppmmmm`. It is deliberately absent
// here: it belongs to the inverse (`%2 == 1`) template instantiation of
// `FFT_SPLIT_RADIX_FN`, and this port reaches the inverse through the parity
// map alone (the codelet never reads `ctx->inv`), so no code path in this file
// can select it. Six of the seven masks are enough for both directions.

///|
/// `mask_mmmmpppm`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_mmmmpppm : FixedArray[UInt32] = [
  0x80000000U, 0x80000000U, 0x80000000U, 0x80000000U, 0U, 0U, 0U, 0x80000000U,
]

///|
/// `mask_ppmpmmpm`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_ppmpmmpm : FixedArray[UInt32] = [
  0U, 0U, 0x80000000U, 0U, 0x80000000U, 0x80000000U, 0U, 0x80000000U,
]

///|
/// `mask_mppmmpmp`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_mppmmpmp : FixedArray[UInt32] = [
  0x80000000U, 0U, 0U, 0x80000000U, 0x80000000U, 0U, 0x80000000U, 0U,
]

///|
/// `mask_mpmppmpm`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_mpmppmpm : FixedArray[UInt32] = [
  0x80000000U, 0U, 0x80000000U, 0U, 0U, 0x80000000U, 0U, 0x80000000U,
]

///|
/// `mask_pmmppmmp`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_pmmppmmp : FixedArray[UInt32] = [
  0U, 0x80000000U, 0x80000000U, 0U, 0U, 0x80000000U, 0x80000000U, 0U,
]

///|
/// `mask_pmpmpmpm`, also materialised as a vector by the combine macros
/// (`movaps %N, [mask_pmpmpmpm]`).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_pmpmpmpm : FixedArray[UInt32] = [
  0U, 0x80000000U, 0U, 0x80000000U, 0U, 0x80000000U, 0U, 0x80000000U,
]

// ---------------------------------------------------------------------------
// Helper ops: each maps 1:1 onto one x86 SIMD instruction. A "vector" is a
// length-8 `FixedArray[Float]`, i.e. one YMM register; it is mutated in place
// like the C model's `V` parameters. Every helper reads all of its inputs
// before writing its destination, so a destination may alias a source exactly
// as in the C model (where the same is guaranteed by a local temp).
// ---------------------------------------------------------------------------

///|
/// One fresh YMM register (8 x binary32), the MoonBit equivalent of `V v`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v() -> FixedArray[Float] {
  FixedArray::make(8, (0.0 : Float))
}

///|
/// A fused (single-rounding) `a * b + c` in binary32.
///
/// The codelet is FMA3 assembly, so its `mulps`+`addps` pairs are one fused
/// operation; computing them as separate multiplies and adds would differ in
/// the last bit. `@simd.f32x4_relaxed_madd` is the one primitive of this
/// toolchain that lowers to a genuinely fused multiply-add on both `wasm` and
/// `wasm-gc` (validated over 200 vectors against C `fmaf`), so the scalar FMA
/// is that intrinsic on splatted lanes. `relaxed_nmadd` is deliberately NOT
/// used: it is not fused.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_fma(a : Float, b : Float, c : Float) -> Float {
  @simd.f32x4_extract_lane(
    @simd.f32x4_relaxed_madd(
      @simd.f32x4_splat(a),
      @simd.f32x4_splat(b),
      @simd.f32x4_splat(c),
    ),
    0,
  )
}

///|
/// `xorps` with an immediate-memory sign mask (`dd NEG` / `dd POS`): flips the
/// float's sign bit without touching the mantissa, so `-0.0` and NaNs behave
/// like the instruction.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_xor_f(a : Float, m : UInt32) -> Float {
  Float::reinterpret_from_int(a.reinterpret_as_int() ^ m.reinterpret_as_int())
}

///|
/// `V_ADD`: `addps`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_add(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  r[0] = a[0] + b[0]
  r[1] = a[1] + b[1]
  r[2] = a[2] + b[2]
  r[3] = a[3] + b[3]
  r[4] = a[4] + b[4]
  r[5] = a[5] + b[5]
  r[6] = a[6] + b[6]
  r[7] = a[7] + b[7]
}

///|
/// `V_SUB`: `subps`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_sub(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  r[0] = a[0] - b[0]
  r[1] = a[1] - b[1]
  r[2] = a[2] - b[2]
  r[3] = a[3] - b[3]
  r[4] = a[4] - b[4]
  r[5] = a[5] - b[5]
  r[6] = a[6] - b[6]
  r[7] = a[7] - b[7]
}

///|
/// `V_MUL`: `mulps`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_mul(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  r[0] = a[0] * b[0]
  r[1] = a[1] * b[1]
  r[2] = a[2] * b[2]
  r[3] = a[3] * b[3]
  r[4] = a[4] * b[4]
  r[5] = a[5] * b[5]
  r[6] = a[6] * b[6]
  r[7] = a[7] * b[7]
}

///|
/// `V_XOR`: `xorps` against a constant sign-mask vector.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_xor(
  r : FixedArray[Float],
  a : FixedArray[Float],
  m : FixedArray[UInt32],
) -> Unit {
  r[0] = wmavoice_simd_xor_f(a[0], m[0])
  r[1] = wmavoice_simd_xor_f(a[1], m[1])
  r[2] = wmavoice_simd_xor_f(a[2], m[2])
  r[3] = wmavoice_simd_xor_f(a[3], m[3])
  r[4] = wmavoice_simd_xor_f(a[4], m[4])
  r[5] = wmavoice_simd_xor_f(a[5], m[5])
  r[6] = wmavoice_simd_xor_f(a[6], m[6])
  r[7] = wmavoice_simd_xor_f(a[7], m[7])
}

///|
/// `V_XORV`: `xorps` with a runtime vector operand (the mask held in another
/// YMM register, `movaps %N, [mask]`).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_xorv(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  r[0] = Float::reinterpret_from_int(
    a[0].reinterpret_as_int() ^ b[0].reinterpret_as_int(),
  )
  r[1] = Float::reinterpret_from_int(
    a[1].reinterpret_as_int() ^ b[1].reinterpret_as_int(),
  )
  r[2] = Float::reinterpret_from_int(
    a[2].reinterpret_as_int() ^ b[2].reinterpret_as_int(),
  )
  r[3] = Float::reinterpret_from_int(
    a[3].reinterpret_as_int() ^ b[3].reinterpret_as_int(),
  )
  r[4] = Float::reinterpret_from_int(
    a[4].reinterpret_as_int() ^ b[4].reinterpret_as_int(),
  )
  r[5] = Float::reinterpret_from_int(
    a[5].reinterpret_as_int() ^ b[5].reinterpret_as_int(),
  )
  r[6] = Float::reinterpret_from_int(
    a[6].reinterpret_as_int() ^ b[6].reinterpret_as_int(),
  )
  r[7] = Float::reinterpret_from_int(
    a[7].reinterpret_as_int() ^ b[7].reinterpret_as_int(),
  )
}

///|
/// `V_ADDSUB`: `addsubps` — even float index subtracts, odd adds. The lane
/// size (4 floats) is even, so `i & 1` is correct across both 128-bit lanes.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_addsub(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  r[0] = a[0] - b[0]
  r[1] = a[1] + b[1]
  r[2] = a[2] - b[2]
  r[3] = a[3] + b[3]
  r[4] = a[4] - b[4]
  r[5] = a[5] + b[5]
  r[6] = a[6] - b[6]
  r[7] = a[7] + b[7]
}

///|
/// `V_SH`: `vshufps` with the imm digits as spelled in the asm comments
/// (`qXYZW` in NASM is MSB-first, so the C signature takes `d3 d2 d1 d0`):
/// `r[0]=a[d0] r[1]=a[d1] r[2]=b[d2] r[3]=b[d3]`, and the high 128-bit lane
/// repeats the same selectors offset by 4. The full temp is needed because the
/// destination may alias either source.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_sh(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
  d3 : Int32,
  d2 : Int32,
  d1 : Int32,
  d0 : Int32,
) -> Unit {
  let t0 = a[d0]
  let t1 = a[d1]
  let t2 = b[d2]
  let t3 = b[d3]
  let t4 = a[4 + d0]
  let t5 = a[4 + d1]
  let t6 = b[4 + d2]
  let t7 = b[4 + d3]
  r[0] = t0
  r[1] = t1
  r[2] = t2
  r[3] = t3
  r[4] = t4
  r[5] = t5
  r[6] = t6
  r[7] = t7
}

///|
/// One 4-float lane of the `vperm2f128` operand block:
/// `q = [a.lo, a.hi, b.lo, b.hi]`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_p2_lane(
  a : FixedArray[Float],
  b : FixedArray[Float],
  sel : Int32,
  i : Int32,
) -> Float {
  match sel {
    0 => a[i]
    1 => a[4 + i]
    2 => b[i]
    _ => b[4 + i]
  }
}

///|
/// `V_P2`: `vperm2f128 a, b, imm` — the low 128 bits take `q[imm & 3]` and the
/// high 128 bits take `q[(imm >> 4) & 3]`, with `q = [a.lo, a.hi, b.lo, b.hi]`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_p2(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
  imm : Int32,
) -> Unit {
  let t = FixedArray::make(8, (0.0 : Float))
  let lo = imm & 3
  let hi = (imm >> 4) & 3
  for i in 0..<4 {
    t[i] = wmavoice_simd_p2_lane(a, b, lo, i)
    t[4 + i] = wmavoice_simd_p2_lane(a, b, hi, i)
  }
  for i in 0..<8 {
    r[i] = t[i]
  }
}

///|
/// `V_PERM`: `vpermilps` with an 8-entry index table. The instruction works
/// within each 128-bit lane, so the low lane uses `sel[0..3]` as is and the
/// high lane uses `sel[4..7]` as offsets into its own lane.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_perm(
  r : FixedArray[Float],
  a : FixedArray[Float],
  sel : FixedArray[Int32],
) -> Unit {
  let t = FixedArray::make(8, (0.0 : Float))
  for i in 0..<4 {
    t[i] = a[sel[i]]
  }
  for i in 4..<8 {
    t[i] = a[4 + sel[i]]
  }
  for i in 0..<8 {
    r[i] = t[i]
  }
}

///|
/// `V_LP`: `unpcklpd` — per 128-bit lane `[a0, a1, b0, b1]`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_lp(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  let t0 = a[0]
  let t1 = a[1]
  let t2 = b[0]
  let t3 = b[1]
  let t4 = a[4]
  let t5 = a[5]
  let t6 = b[4]
  let t7 = b[5]
  r[0] = t0
  r[1] = t1
  r[2] = t2
  r[3] = t3
  r[4] = t4
  r[5] = t5
  r[6] = t6
  r[7] = t7
}

///|
/// `V_HP`: `unpckhpd` — per 128-bit lane `[a2, a3, b2, b3]`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_hp(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
) -> Unit {
  let t0 = a[2]
  let t1 = a[3]
  let t2 = b[2]
  let t3 = b[3]
  let t4 = a[6]
  let t5 = a[7]
  let t6 = b[6]
  let t7 = b[7]
  r[0] = t0
  r[1] = t1
  r[2] = t2
  r[3] = t3
  r[4] = t4
  r[5] = t5
  r[6] = t6
  r[7] = t7
}

///|
/// `V_FMADDSUB`: `vfmaddsub213ps` — `r[i] = fma(a[i], b[i], c[i])` on odd
/// float indices and `fma(a[i], b[i], -c[i])` on even ones, all fused.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_fmaddsub(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
  c : FixedArray[Float],
) -> Unit {
  let t0 = wmavoice_simd_fma(a[0], b[0], -c[0])
  let t1 = wmavoice_simd_fma(a[1], b[1], c[1])
  let t2 = wmavoice_simd_fma(a[2], b[2], -c[2])
  let t3 = wmavoice_simd_fma(a[3], b[3], c[3])
  let t4 = wmavoice_simd_fma(a[4], b[4], -c[4])
  let t5 = wmavoice_simd_fma(a[5], b[5], c[5])
  let t6 = wmavoice_simd_fma(a[6], b[6], -c[6])
  let t7 = wmavoice_simd_fma(a[7], b[7], c[7])
  r[0] = t0
  r[1] = t1
  r[2] = t2
  r[3] = t3
  r[4] = t4
  r[5] = t5
  r[6] = t6
  r[7] = t7
}

///|
/// `V_FMSUBADD`: `vfmsubadd213ps` — the sign-flipped variant of
/// `V_FMADDSUB`: even indices add, odd indices subtract.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_fmsubadd(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
  c : FixedArray[Float],
) -> Unit {
  let t0 = wmavoice_simd_fma(a[0], b[0], c[0])
  let t1 = wmavoice_simd_fma(a[1], b[1], -c[1])
  let t2 = wmavoice_simd_fma(a[2], b[2], c[2])
  let t3 = wmavoice_simd_fma(a[3], b[3], -c[3])
  let t4 = wmavoice_simd_fma(a[4], b[4], c[4])
  let t5 = wmavoice_simd_fma(a[5], b[5], -c[5])
  let t6 = wmavoice_simd_fma(a[6], b[6], c[6])
  let t7 = wmavoice_simd_fma(a[7], b[7], -c[7])
  r[0] = t0
  r[1] = t1
  r[2] = t2
  r[3] = t3
  r[4] = t4
  r[5] = t5
  r[6] = t6
  r[7] = t7
}

///|
/// `V_MD`: `movsldup` — `r[i] = a[i & ~1]` within each 128-bit lane.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_md(r : FixedArray[Float], a : FixedArray[Float]) -> Unit {
  let t0 = a[0]
  let t2 = a[2]
  let t4 = a[4]
  let t6 = a[6]
  r[0] = t0
  r[1] = t0
  r[2] = t2
  r[3] = t2
  r[4] = t4
  r[5] = t4
  r[6] = t6
  r[7] = t6
}

///|
/// `V_MH`: `movshdup` — `r[i] = a[i | 1]` within each 128-bit lane.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_mh(r : FixedArray[Float], a : FixedArray[Float]) -> Unit {
  let t1 = a[1]
  let t3 = a[3]
  let t5 = a[5]
  let t7 = a[7]
  r[0] = t1
  r[1] = t1
  r[2] = t3
  r[3] = t3
  r[4] = t5
  r[5] = t5
  r[6] = t7
  r[7] = t7
}

///|
/// Whole-register move (`movaps` between two YMM registers).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_copy(
  dst : FixedArray[Float],
  src : FixedArray[Float],
) -> Unit {
  for i in 0..<8 {
    dst[i] = src[i]
  }
}

///|
/// `SWAP` of two YMM registers (three `movaps` in the assembly). Both values
/// are read before either is written.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_swap(a : FixedArray[Float], b : FixedArray[Float]) -> Unit {
  let t = wmavoice_simd_v()
  wmavoice_simd_v_copy(t, a)
  wmavoice_simd_v_copy(a, b)
  wmavoice_simd_v_copy(b, t)
}

///|
/// `V_EXTRACT16`: `vextractf128 [mem], ymm, half` — copies the 4 floats of one
/// 128-bit half (imm 0 = low, 1 = high), i.e. two complex values, to the
/// float offsets `off .. off+3` of the interleaved output buffer.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_extract16(
  dst : Array[Float],
  off : Int32,
  v : FixedArray[Float],
  half : Int32,
) -> Unit {
  let base = 4 * half
  dst[off] = v[base]
  dst[off + 1] = v[base + 1]
  dst[off + 2] = v[base + 2]
  dst[off + 3] = v[base + 3]
}

///|
/// `V_GATHER`: `LOAD64_LUT`, one `vgatherdpd` of 4 complex values,
/// `r[2k] = src[2*map[base+k]]`, `r[2k+1] = src[2*map[base+k]+1]`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_gather(
  r : FixedArray[Float],
  src : Array[Float],
  src_off : Int32,
  map : FixedArray[Int32],
  base : Int32,
) -> Unit {
  for k in 0..<4 {
    let s = src_off + 2 * map[base + k]
    r[2 * k] = src[s]
    r[2 * k + 1] = src[s + 1]
  }
}

// ---------------------------------------------------------------------------
// Butterflies: FFT4 (tx_float.asm 150-164), FFT8 (173-207), FFT8_AVX
// (214-244), FFT16 (253-308)
// ---------------------------------------------------------------------------

///|
/// Plain fused multiply-add `r[i] = fma(a[i], b[i], c[i])` on all eight lanes
/// (the `vfmadd132ps %6, [s16_mult_odd2], %4` of FFT16).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_v_fma(
  r : FixedArray[Float],
  a : FixedArray[Float],
  b : FixedArray[Float],
  c : FixedArray[Float],
) -> Unit {
  let t0 = wmavoice_simd_fma(a[0], b[0], c[0])
  let t1 = wmavoice_simd_fma(a[1], b[1], c[1])
  let t2 = wmavoice_simd_fma(a[2], b[2], c[2])
  let t3 = wmavoice_simd_fma(a[3], b[3], c[3])
  let t4 = wmavoice_simd_fma(a[4], b[4], c[4])
  let t5 = wmavoice_simd_fma(a[5], b[5], c[5])
  let t6 = wmavoice_simd_fma(a[6], b[6], c[6])
  let t7 = wmavoice_simd_fma(a[7], b[7], c[7])
  r[0] = t0
  r[1] = t1
  r[2] = t2
  r[3] = t3
  r[4] = t4
  r[5] = t5
  r[6] = t6
  r[7] = t7
}

///|
/// `FFT4`, in place on the pair `(a, b)`. Registers `%1=even`, `%2=odd`,
/// `%3=temp`; the lowered sequence is
/// `t = a-b; a = a+b; even = SH(a,t,q1010); odd = SH(a,t,q2332)` then the
/// second half on the swapped pair, ending with `SH(odd, odd, q1320)`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_fft4(a : FixedArray[Float], b : FixedArray[Float]) -> Unit {
  let r = wmavoice_simd_v()
  wmavoice_simd_v_sub(r, a, b) // subps  %3, %1, %2
  wmavoice_simd_v_add(a, a, b) // addps  %1, %1, %2
  wmavoice_simd_v_sh(b, a, r, 1, 0, 1, 0) // shufps %2, %1, %3, q1010
  wmavoice_simd_v_sh(a, a, r, 2, 3, 3, 2) // shufps %1, %1, %3, q2332
  wmavoice_simd_v_sub(r, b, a) // subps  %3, %2, %1
  wmavoice_simd_v_add(b, b, a) // addps  %2, %2, %1
  wmavoice_simd_v_sh(a, b, r, 1, 0, 1, 0) // shufps %1, %2, %3, q1010 -> even
  wmavoice_simd_v_sh(b, b, r, 2, 3, 3, 2) // shufps %2, %2, %3, q2332
  wmavoice_simd_v_sh(b, b, b, 1, 3, 2, 0) // shufps %2, %2, %2, q1320 -> odd
}

///|
/// `FFT8` (SSE, tx_float.asm 173-207). `a0, a1` are the even coefficients and
/// `b0, b1` the odd ones, all in/out. The final register assignment is exactly
/// the assembly's: `a0=w1234`, `a1=h1234`, `b0=o1234`, `b1=u1234`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_fft8(
  a0 : FixedArray[Float],
  a1 : FixedArray[Float],
  b0 : FixedArray[Float],
  b1 : FixedArray[Float],
) -> Unit {
  let q1 = wmavoice_simd_v()
  let q2 = wmavoice_simd_v()
  let r1 = wmavoice_simd_v()
  let r2 = wmavoice_simd_v()
  let r4343 = wmavoice_simd_v()
  let q34k14 = wmavoice_simd_v()
  let r1212 = wmavoice_simd_v()
  let q12k32 = wmavoice_simd_v()
  let r4343s = wmavoice_simd_v()
  let s12g12 = wmavoice_simd_v()
  let r8odd = wmavoice_simd_v()
  let s34g43 = wmavoice_simd_v()
  let z1234 = wmavoice_simd_v()
  let s1234 = wmavoice_simd_v()
  let j2143 = wmavoice_simd_v()
  let g1234 = wmavoice_simd_v()
  let l2143 = wmavoice_simd_v()
  let l3412 = wmavoice_simd_v()
  let t1234 = wmavoice_simd_v()
  let h1234 = wmavoice_simd_v()
  let u1234 = wmavoice_simd_v()
  let w1234 = wmavoice_simd_v()
  let o1234 = wmavoice_simd_v()
  wmavoice_simd_v_add(q1, a0, b0) // addps    %5, %1, %3
  wmavoice_simd_v_add(q2, a1, b1) // addps    %6, %2, %4
  wmavoice_simd_v_sub(r1, a0, b0) // subps    %1, %1, %3
  wmavoice_simd_v_sub(r2, a1, b1) // subps    %2, %2, %4
  wmavoice_simd_v_sh(r4343, r1, r1, 2, 3, 2, 3) // shufps   %4, %1, %1, q2323
  wmavoice_simd_v_sh(q34k14, q1, q2, 3, 0, 3, 2) // shufps   %3, %5, %6, q3032
  wmavoice_simd_v_sh(r1212, r1, r1, 1, 0, 1, 0) // shufps   %1, %1, %1, q1010
  wmavoice_simd_v_sh(q12k32, q1, q2, 1, 2, 1, 0) // shufps   %5, %5, %6, q1210
  wmavoice_simd_v_xor(r4343s, r4343, wmavoice_simd_mask_pmmppmmp)
  wmavoice_simd_v_add(s12g12, q12k32, q34k14) // addps    %6, %5, %3
  wmavoice_simd_v_mul(r8odd, r2, wmavoice_simd_d8_mult_odd) // mulps    %2, %2, [d8_mult_odd]
  wmavoice_simd_v_sub(s34g43, q12k32, q34k14) // subps    %5, %5, %3
  wmavoice_simd_v_add(z1234, r1212, r4343s) // addps    %3, %1, %4
  wmavoice_simd_v_lp(s1234, s12g12, s34g43) // unpcklpd %1, %6, %5
  wmavoice_simd_v_sh(j2143, r8odd, r8odd, 2, 3, 0, 1) // shufps   %4, %2, %2, q2301
  wmavoice_simd_v_sh(g1234, s12g12, s34g43, 2, 3, 3, 2) // shufps   %6, %6, %5, q2332
  wmavoice_simd_v_addsub(l2143, r8odd, j2143) // addsubps %2, %2, %4
  wmavoice_simd_v_sh(l3412, l2143, l2143, 0, 1, 2, 3) // shufps   %5, %2, %2, q0123
  wmavoice_simd_v_addsub(t1234, l3412, l2143) // addsubps %5, %5, %2
  wmavoice_simd_v_sub(h1234, s1234, g1234) // subps    %2, %1, %6
  wmavoice_simd_v_sub(u1234, z1234, t1234) // subps    %4, %3, %5
  wmavoice_simd_v_add(w1234, s1234, g1234) // addps    %1, %1, %6
  wmavoice_simd_v_add(o1234, z1234, t1234) // addps    %3, %3, %5
  wmavoice_simd_v_copy(a0, w1234) // asm 205: %1 = w1234 even
  wmavoice_simd_v_copy(a1, h1234) // asm 202: %2 = h1234 even
  wmavoice_simd_v_copy(b0, o1234) // asm 206: %3 = o1234 odd
  wmavoice_simd_v_copy(b1, u1234) // asm 203: %4 = u1234 odd
}

///|
/// `FFT8_AVX` (tx_float.asm 214-244): `a` is the even register, `b` the odd
/// one. Outputs `a = w1234,w5678` and `b = u1234,u5678`.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_fft8_avx(a : FixedArray[Float], b : FixedArray[Float]) -> Unit {
  let r = wmavoice_simd_v()
  let q = wmavoice_simd_v()
  let r4422 = wmavoice_simd_v()
  let q1122 = wmavoice_simd_v()
  let r1133 = wmavoice_simd_v()
  let q3344 = wmavoice_simd_v()
  let z = wmavoice_simd_v()
  let s = wmavoice_simd_v()
  let zm = wmavoice_simd_v()
  let s1234 = wmavoice_simd_v()
  let z7887 = wmavoice_simd_v()
  let e = wmavoice_simd_v()
  let z2314 = wmavoice_simd_v()
  let half = wmavoice_simd_v()
  let t = wmavoice_simd_v()
  let w = wmavoice_simd_v()
  let t5678 = wmavoice_simd_v()
  let z2314b = wmavoice_simd_v()
  let tm = wmavoice_simd_v()
  let u = wmavoice_simd_v()
  wmavoice_simd_v_sub(r, a, b) // subps      %3, %1, %2
  wmavoice_simd_v_add(q, a, b) // addps      %1, %1, %2
  wmavoice_simd_v_perm(r4422, r, wmavoice_simd_s8_perm_odd1) // vpermilps  %2, %3, [s8_perm_odd1]
  wmavoice_simd_v_sh(q1122, q, q, 3, 3, 2, 2) // shufps     %4, %1, %1, q3322
  wmavoice_simd_v_md(r1133, r) // movsldup   %3, %3
  wmavoice_simd_v_sh(q3344, q, q, 1, 1, 0, 0) // shufps     %1, %1, %1, q1100
  wmavoice_simd_v_addsub(z, r1133, r4422) // addsubps   %3, %3, %2
  wmavoice_simd_v_addsub(s, q3344, q1122) // addsubps   %1, %1, %4
  wmavoice_simd_v_mul(zm, z, wmavoice_simd_s8_mult_odd) // mulps      %3, %3, [s8_mult_odd]
  wmavoice_simd_v_perm(s1234, s, wmavoice_simd_s8_perm_even) // vpermilps  %1, %1, [s8_perm_even]
  wmavoice_simd_v_sh(z7887, zm, zm, 2, 3, 3, 2) // shufps     %2, %3, %3, q2332
  wmavoice_simd_v_xor(e, s1234, wmavoice_simd_mask_mmmmpppm) // xorps      %4, %1, [mask_mmmmpppm]
  wmavoice_simd_v_perm(z2314, zm, wmavoice_simd_s8_perm_odd2) // vpermilps  %3, %3, [s8_perm_odd2]
  wmavoice_simd_v_p2(half, s1234, e, 0x03) // vperm2f128 %1, %1, %4, 0x03
  wmavoice_simd_v_addsub(t, z7887, z2314) // addsubps   %2, %2, %3
  wmavoice_simd_v_sub(w, half, e) // subps      %1, %1, %4
  wmavoice_simd_v_p2(t5678, t, t, 0x11) // vperm2f128 %2, %2, %2, 0x11
  wmavoice_simd_v_p2(z2314b, z2314, z2314, 0x00) // vperm2f128 %3, %3, %3, 0x00
  wmavoice_simd_v_xor(tm, t5678, wmavoice_simd_mask_ppmpmmpm) // xorps      %2, %2, [mask_ppmpmmpm]
  wmavoice_simd_v_add(u, z2314b, tm) // addps      %2, %3, %2
  wmavoice_simd_v_copy(a, w) // %1 = even
  wmavoice_simd_v_copy(b, u) // %2 = odd
}

///|
/// `FFT16` (tx_float.asm 253-308) for the FMA + avx2 instantiation: `FFT4` on
/// the odd pair, `FFT8_AVX` on the even pair, then the recombine. The odd
/// twiddle product is the fused `vfmadd132ps` of asm 278-286.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_fft16(
  e0 : FixedArray[Float],
  e1 : FixedArray[Float],
  o0 : FixedArray[Float],
  o1 : FixedArray[Float],
) -> Unit {
  let zz = wmavoice_simd_v()
  let z6 = wmavoice_simd_v()
  let z5 = wmavoice_simd_v()
  let mul1 = wmavoice_simd_v()
  let s8 = wmavoice_simd_v()
  let s0 = wmavoice_simd_v()
  let s8sign = wmavoice_simd_v()
  let s0sign = wmavoice_simd_v()
  let s8sw = wmavoice_simd_v()
  let s0sw = wmavoice_simd_v()
  let y56 = wmavoice_simd_v()
  let w56 = wmavoice_simd_v()
  let y = wmavoice_simd_v()
  let w = wmavoice_simd_v()
  let odd2 = wmavoice_simd_v()
  let odd1 = wmavoice_simd_v()
  let even2 = wmavoice_simd_v()
  let even1 = wmavoice_simd_v()
  wmavoice_simd_fft4(o0, o1)
  wmavoice_simd_fft8_avx(e0, e1)
  // asm 271-274: xorps %5,%5,%5 ; shufps %6,%4,%4,q2301 ; shufps %5,%5,%3,q2301
  wmavoice_simd_v_sh(z6, o1, o1, 2, 3, 0, 1) // shufps %6, %4, %4, q2301
  wmavoice_simd_v_sh(z5, zz, o0, 2, 3, 0, 1) // shufps %5, %5, %3, q2301
  wmavoice_simd_v_xor(z5, z5, wmavoice_simd_mask_mppmmpmp) // xorps %5, %5, [mask_mppmmpmp]
  wmavoice_simd_v_mul(mul1, o1, wmavoice_simd_s16_mult_odd1) // mulps %4, %4, [s16_mult_odd1]
  // asm 278-286: fmaddps %6,%6,[s16_mult_odd2],%4 (vfmadd132ps).
  wmavoice_simd_v_fma(s8, z6, wmavoice_simd_s16_mult_odd2, mul1)
  wmavoice_simd_v_add(s0, o0, z5) // addps %5, %3, %5
  wmavoice_simd_v_mul(s0, s0, wmavoice_simd_s16_mult_even) // mulps %5, %5, [s16_mult_even]
  wmavoice_simd_v_xor(s8sign, s8, wmavoice_simd_mask_mpmppmpm) // xorps %4, %6, mask
  wmavoice_simd_v_xor(s0sign, s0, wmavoice_simd_mask_mpmppmpm) // xorps %3, %5, mask
  wmavoice_simd_v_p2(s8sw, s8sign, s8sign, 0x01) // vperm2f128 %4, %4, %4, 0x01
  wmavoice_simd_v_p2(s0sw, s0sign, s0sign, 0x01) // vperm2f128 %3, %3, %3, 0x01
  wmavoice_simd_v_add(y56, s8, s8sw) // addps %6, %6, %4
  wmavoice_simd_v_add(w56, s0, s0sw) // addps %5, %5, %3
  wmavoice_simd_v_perm(y, y56, wmavoice_simd_s16_perm) // vpermilps %6, %6, perm
  wmavoice_simd_v_perm(w, w56, wmavoice_simd_s16_perm) // vpermilps %5, %5, perm
  wmavoice_simd_v_sub(odd2, e1, y) // subps %4, %2, %6
  wmavoice_simd_v_add(odd1, e1, y) // addps %3, %2, %6
  wmavoice_simd_v_sub(even2, e0, w) // subps %2, %1, %5
  wmavoice_simd_v_add(even1, e0, w) // addps %1, %1, %5
  wmavoice_simd_v_copy(o1, odd2)
  wmavoice_simd_v_copy(o0, odd1)
  wmavoice_simd_v_copy(e1, even2)
  wmavoice_simd_v_copy(e0, even1)
}

// ---------------------------------------------------------------------------
// Split-radix recombine macros: SPLIT_RADIX_COMBINE (tx_float.asm 440-514),
// SPLIT_RADIX_COMBINE_HALF (519-558) and SPLIT_RADIX_COMBINE_LITE (561-607)
// ---------------------------------------------------------------------------

///|
/// `mask_pmpmpmpm` as a float vector, i.e. the `movaps %N, [mask_pmpmpmpm]`
/// that both combine macros materialise before an `xorps` with a register
/// operand. Built by the same bit flip the instruction performs so the sign
/// bits are exact (`+0.0` with the sign bit set is `-0.0`).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
let wmavoice_simd_mask_pmpmpmpm_v : FixedArray[Float] = [
  wmavoice_simd_xor_f(0.0, 0U),
  wmavoice_simd_xor_f(0.0, 0x80000000U),
  wmavoice_simd_xor_f(0.0, 0U),
  wmavoice_simd_xor_f(0.0, 0x80000000U),
  wmavoice_simd_xor_f(0.0, 0U),
  wmavoice_simd_xor_f(0.0, 0x80000000U),
  wmavoice_simd_xor_f(0.0, 0U),
  wmavoice_simd_xor_f(0.0, 0x80000000U),
]

///|
/// `SPLIT_RADIX_COMBINE` for the FMA + avx2 instantiation.
///
/// The parameters keep the macro's positional names one for one: `p2..p5` are
/// the `m0..m3` results, `p6..p9` the high-frequency halves (`tx1_e`, `tx1_o`,
/// `tx2_e`, `tx2_o`), `q10`/`q11` the twiddle registers (`tw_e`/`tw_o`, both
/// rewritten in place) and `s12..s17` scratch registers. `first` selects the
/// `vperm2f128` pre-transform branch of asm 441-462.
///
/// The four `fmaddsub`/`fmsubadd` of asm 475-480 are fused; note that the
/// `s15`/`s17` operands are NOT xored with the mask in that branch — the fused
/// subtract-add supplies the sign pattern (the `xorps` with `mask_pmpmpmpm`
/// happens later, on the sums).
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_split_radix_combine(
  first : Bool,
  p2 : FixedArray[Float],
  p3 : FixedArray[Float],
  p4 : FixedArray[Float],
  p5 : FixedArray[Float],
  p6 : FixedArray[Float],
  p7 : FixedArray[Float],
  p8 : FixedArray[Float],
  p9 : FixedArray[Float],
  q10 : FixedArray[Float],
  q11 : FixedArray[Float],
  s12 : FixedArray[Float],
  s13 : FixedArray[Float],
  s14 : FixedArray[Float],
  s15 : FixedArray[Float],
  s16 : FixedArray[Float],
  s17 : FixedArray[Float],
) -> Unit {
  if first {
    // vperm2f128 %14,%6,%7,0x20 / %16,%9,%8,0x20 /
    //            %15,%6,%7,0x31 / %17,%9,%8,0x31
    wmavoice_simd_v_p2(s14, p6, p7, 0x20)
    wmavoice_simd_v_p2(s16, p9, p8, 0x20)
    wmavoice_simd_v_p2(s15, p6, p7, 0x31)
    wmavoice_simd_v_p2(s17, p9, p8, 0x31)
  }
  // shufps %12,%10,%10,q2200 ; %13,%11,%11,q1133 ;
  // movshdup %10,%10 ; shufps %11,%11,%11,q0022
  wmavoice_simd_v_sh(s12, q10, q10, 2, 2, 0, 0)
  wmavoice_simd_v_sh(s13, q11, q11, 1, 1, 3, 3)
  wmavoice_simd_v_mh(q10, q10)
  wmavoice_simd_v_sh(q11, q11, q11, 0, 0, 2, 2)
  if first {
    // shufps %6,%14,%14,q2301 ; %8,%16,%16,q2301 ;
    //        %7,%15,%15,q2301 ; %9,%17,%17,q2301
    wmavoice_simd_v_sh(p6, s14, s14, 2, 3, 0, 1)
    wmavoice_simd_v_sh(p8, s16, s16, 2, 3, 0, 1)
    wmavoice_simd_v_sh(p7, s15, s15, 2, 3, 0, 1)
    wmavoice_simd_v_sh(p9, s17, s17, 2, 3, 0, 1)
    // mulps %14,%14,%13 ; %16,%16,%11 ; %15,%15,%13 ; %17,%17,%11
    wmavoice_simd_v_mul(s14, s14, s13)
    wmavoice_simd_v_mul(s16, s16, q11)
    wmavoice_simd_v_mul(s15, s15, s13)
    wmavoice_simd_v_mul(s17, s17, q11)
  } else {
    // mulps %14,%6,%13 ; %16,%8,%11 ; %15,%7,%13 ; %17,%9,%11
    wmavoice_simd_v_mul(s14, p6, s13)
    wmavoice_simd_v_mul(s16, p8, q11)
    wmavoice_simd_v_mul(s15, p7, s13)
    wmavoice_simd_v_mul(s17, p9, q11)
    // shufps %6,%6,%6,q2301 ; %8,%8,%8,q2301 ;
    //        %7,%7,%7,q2301 ; %9,%9,%9,q2301
    wmavoice_simd_v_sh(p6, p6, p6, 2, 3, 0, 1)
    wmavoice_simd_v_sh(p8, p8, p8, 2, 3, 0, 1)
    wmavoice_simd_v_sh(p7, p7, p7, 2, 3, 0, 1)
    wmavoice_simd_v_sh(p9, p9, p9, 2, 3, 0, 1)
  }
  // asm 475-480: fmaddsubps %6,%6,%12,%14 ; fmaddsubps %8,%8,%10,%16 ;
  //              fmsubaddps %7,%7,%12,%15 ; fmsubaddps %9,%9,%10,%17
  wmavoice_simd_v_fmaddsub(p6, p6, s12, s14)
  wmavoice_simd_v_fmaddsub(p8, p8, q10, s16)
  wmavoice_simd_v_fmsubadd(p7, p7, s12, s15)
  wmavoice_simd_v_fmsubadd(p9, p9, q10, s17)
  wmavoice_simd_v_add(s14, p6, p7) // addps %14, %6, %7
  wmavoice_simd_v_add(s16, p8, p9) // addps %16, %8, %9
  wmavoice_simd_v_sub(s15, p6, p7) // subps %15, %6, %7
  wmavoice_simd_v_sub(s17, p8, p9) // subps %17, %8, %9
  wmavoice_simd_v_sh(s14, s14, s14, 2, 3, 0, 1) // shufps %14,%14,%14,q2301
  wmavoice_simd_v_sh(s16, s16, s16, 2, 3, 0, 1) // shufps %16,%16,%16,q2301
  wmavoice_simd_v_xor(s15, s15, wmavoice_simd_mask_pmpmpmpm) // xorps %15, %15, %13
  wmavoice_simd_v_xor(s17, s17, wmavoice_simd_mask_pmpmpmpm) // xorps %17, %17, %13
  wmavoice_simd_v_sub(p6, p2, s14) // subps %6, %2, %14
  wmavoice_simd_v_sub(p8, p4, s16) // subps %8, %4, %16
  wmavoice_simd_v_sub(p7, p3, s15) // subps %7, %3, %15
  wmavoice_simd_v_sub(p9, p5, s17) // subps %9, %5, %17
  wmavoice_simd_v_add(p2, p2, s14) // addps %2, %2, %14
  wmavoice_simd_v_add(p4, p4, s16) // addps %4, %4, %16
  wmavoice_simd_v_add(p3, p3, s15) // addps %3, %3, %15
  wmavoice_simd_v_add(p5, p5, s17) // addps %5, %5, %17
}

///|
/// `SPLIT_RADIX_COMBINE_HALF` (tx_float.asm 519-558), one parity only:
/// `m0..m3` are in/out, `tw_e`/`tw_o` are read-only twiddles and `t8..t10` are
/// the macro's three scratch registers. `t10` is reused as the
/// `movaps %10, [mask_pmpmpmpm]` before the `xorps` of asm 537/540.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_split_radix_combine_half(
  first : Bool,
  m0 : FixedArray[Float],
  m1 : FixedArray[Float],
  m2 : FixedArray[Float],
  m3 : FixedArray[Float],
  tw_e : FixedArray[Float],
  tw_o : FixedArray[Float],
  t8 : FixedArray[Float],
  t9 : FixedArray[Float],
  t10 : FixedArray[Float],
) -> Unit {
  if first {
    wmavoice_simd_v_sh(t8, tw_e, tw_e, 2, 2, 0, 0) // shufps %8, %6, %6, q2200
    wmavoice_simd_v_sh(t9, tw_o, tw_o, 1, 1, 3, 3) // shufps %9, %7, %7, q1133
  } else {
    wmavoice_simd_v_sh(t8, tw_e, tw_e, 3, 3, 1, 1) // shufps %8, %6, %6, q3311
    wmavoice_simd_v_sh(t9, tw_o, tw_o, 0, 0, 2, 2) // shufps %9, %7, %7, q0022
  }
  wmavoice_simd_v_mul(t10, m2, t9) // mulps %10, %4, %9
  wmavoice_simd_v_mul(t9, t9, m3) // mulps %9, %9, %5
  wmavoice_simd_v_sh(m2, m2, m2, 2, 3, 0, 1) // shufps %4, %4, %4, q2301
  wmavoice_simd_v_sh(m3, m3, m3, 2, 3, 0, 1) // shufps %5, %5, %5, q2301
  // asm 534-537: fmaddsubps %4,%4,%8,%10 ; fmsubaddps %5,%5,%8,%9
  wmavoice_simd_v_fmaddsub(m2, m2, t8, t10)
  wmavoice_simd_v_fmsubadd(m3, m3, t8, t9)
  wmavoice_simd_v_copy(t10, wmavoice_simd_mask_pmpmpmpm_v) // movaps %10, [mask_pmpmpmpm]
  wmavoice_simd_v_add(t8, m2, m3) // addps %8, %4, %5
  wmavoice_simd_v_sub(t9, m2, m3) // subps %9, %4, %5
  wmavoice_simd_v_sh(t8, t8, t8, 2, 3, 0, 1) // shufps %8, %8, %8, q2301
  wmavoice_simd_v_xorv(t9, t9, t10) // xorps %9, %9, %10
  wmavoice_simd_v_sub(m2, m0, t8) // subps %4, %2, %8
  wmavoice_simd_v_sub(m3, m1, t9) // subps %5, %3, %9 -- %3 = m1
  wmavoice_simd_v_add(m0, m0, t8) // addps %2, %2, %8
  wmavoice_simd_v_add(m1, m1, t9) // addps %3, %3, %9 -- %3 = m1
}

///|
/// `SPLIT_RADIX_COMBINE_LITE` (tx_float.asm 561-607): two scratch registers
/// (`t8`, `t9`), `m0..m3` in/out, twiddles read-only.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn wmavoice_simd_split_radix_combine_lite(
  first : Bool,
  m0 : FixedArray[Float],
  m1 : FixedArray[Float],
  m2 : FixedArray[Float],
  m3 : FixedArray[Float],
  tw_e : FixedArray[Float],
  tw_o : FixedArray[Float],
  t8 : FixedArray[Float],
  t9 : FixedArray[Float],
) -> Unit {
  if first {
    wmavoice_simd_v_sh(t8, tw_e, tw_e, 2, 2, 0, 0) // shufps %8, %6, %6, q2200
    wmavoice_simd_v_sh(t9, tw_o, tw_o, 1, 1, 3, 3) // shufps %9, %7, %7, q1133
  } else {
    wmavoice_simd_v_sh(t8, tw_e, tw_e, 3, 3, 1, 1) // shufps %8, %6, %6, q3311
    wmavoice_simd_v_sh(t9, tw_o, tw_o, 0, 0, 2, 2) // shufps %9, %7, %7, q0022
  }
  wmavoice_simd_v_mul(t9, t9, m2) // mulps %9, %9, %4
  wmavoice_simd_v_sh(m2, m2, m2, 2, 3, 0, 1) // shufps %4, %4, %4, q2301
  // asm 573-577: fmaddsubps %4,%4,%8,%9
  wmavoice_simd_v_fmaddsub(m2, m2, t8, t9)
  if first {
    wmavoice_simd_v_sh(t9, tw_o, tw_o, 1, 1, 3, 3) // shufps %9, %7, %7, q1133
  } else {
    wmavoice_simd_v_sh(t9, tw_o, tw_o, 0, 0, 2, 2) // shufps %9, %7, %7, q0022
  }
  wmavoice_simd_v_mul(t9, t9, m3) // mulps %9, %9, %5
  wmavoice_simd_v_sh(m3, m3, m3, 2, 3, 0, 1) // shufps %5, %5, %5, q2301
  // asm 588-589: fmsubaddps %5,%5,%8,%9
  wmavoice_simd_v_fmsubadd(m3, m3, t8, t9)
  wmavoice_simd_v_add(t8, m2, m3) // addps %8, %4, %5
  wmavoice_simd_v_sub(t9, m2, m3) // subps %9, %4, %5
  wmavoice_simd_v_sh(t8, t8, t8, 2, 3, 0, 1) // shufps %8, %8, %8, q2301
  wmavoice_simd_v_xor(t9, t9, wmavoice_simd_mask_pmpmpmpm) // xorps %9, %9, [mask_pmpmpmpm]
  wmavoice_simd_v_sub(m2, m0, t8) // subps %4, %2, %8
  wmavoice_simd_v_sub(m3, m1, t9) // subps %5, %3, %9 -- %3 = m1
  wmavoice_simd_v_add(m0, m0, t8) // addps %2, %2, %8
  wmavoice_simd_v_add(m1, m1, t9) // addps %3, %3, %9 -- %3 = m1
}

// ---------------------------------------------------------------------------
// The 64-point transform: .32pt (tx_float.asm 1136-1189), .64pt (1193-1248)
// and .64pt_deint (1420-1492)
// ---------------------------------------------------------------------------

///|
/// `fft_sr_float_avx2` with `len = 64`, in the map/gather instantiation, as a
/// drop-in replacement for `wmavoice_tx_fft64_gather`: gathers `src[map[i]]`
/// (64 complex = 128 floats) from `src[src_off..]` and writes the 64 complex
/// results (128 floats) to `dst[dst_off..]`.
///
/// Forward and inverse share this body — the codelet reads only the length and
/// the parity map — so `map` is the single knob: pass
/// `wmavoice_tx_revtab_64_fwd` for `rdft_r2c` and `wmavoice_tx_revtab_64_inv`
/// for `rdft_c2r`, exactly as the scalar gather does.
///
/// The stores follow the assembly: `out + k*mmsize` is float index `8k`, a
/// `vextractf128` writes 4 floats (2 complex), and the two 32-byte stores at
/// float offsets 8 and 40 of the deinterleave tail *overwrite* the halves
/// extracted just before them, so those extracts are kept for exactness of
/// ordering (they are dead in the end, like in the assembly).

///|
/// Whether the SIMD FFT-64 port exists on this target.
///
/// The port needs simd fused multiply-add, which is only fused on native,
/// wasm and wasm-gc; on js there is no fusion (verified: the same helper
/// returns the unfused value), so the port is compiled out and the RDFT
/// path must fall back to the C codelet. Callers should ask this instead
/// of testing the target themselves.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
pub fn wmavoice_tx_fft64_simd_available() -> Bool {
  true
}

///|
#cfg(not(any(target="native", target="wasm", target="wasm-gc")))
pub fn wmavoice_tx_fft64_simd_available() -> Bool {
  false
}

///|
#cfg(any(target="native", target="wasm", target="wasm-gc"))
pub fn wmavoice_tx_fft64_gather_simd(
  dst : Array[Float],
  dst_off : Int32,
  src : Array[Float],
  src_off : Int32,
  map : FixedArray[Int32],
) -> Unit {
  let m0 = wmavoice_simd_v()
  let m1 = wmavoice_simd_v()
  let m2 = wmavoice_simd_v()
  let m3 = wmavoice_simd_v()
  let m4 = wmavoice_simd_v()
  let m5 = wmavoice_simd_v()
  let m6 = wmavoice_simd_v()
  let m7 = wmavoice_simd_v()
  let m8 = wmavoice_simd_v()
  let m9 = wmavoice_simd_v()
  let m10 = wmavoice_simd_v()
  let m11 = wmavoice_simd_v()
  // m12..m15 are the four trailing scratch registers of the 32-point combine
  // (asm `%12..%15` = `s12..s15`); the remaining two, `%16`/`%17`, are tmp1/
  // tmp2 at that point in the assembly.
  let m12 = wmavoice_simd_v()
  let m13 = wmavoice_simd_v()
  let m14 = wmavoice_simd_v()
  let m15 = wmavoice_simd_v()
  let tw_e = wmavoice_simd_v()
  let tw_o = wmavoice_simd_v()
  let tmp1 = wmavoice_simd_v()
  let tmp2 = wmavoice_simd_v()
  // 16 YMM slots of 8 floats: the assembly's scratch `out32` buffer.
  let out32 : Array[Float] = Array::make(128, (0.0 : Float))
  let out = dst
  let out_off = dst_off
  // ===== .32pt: tx_float.asm 1136-1189 ===================================
  // LOAD64_LUT m4..m7 from map[16..31] (1143-1146)
  wmavoice_simd_v_gather(m4, src, src_off, map, 16)
  wmavoice_simd_v_gather(m5, src, src_off, map, 20)
  wmavoice_simd_v_gather(m6, src, src_off, map, 24)
  wmavoice_simd_v_gather(m7, src, src_off, map, 28)
  wmavoice_simd_fft8(m4, m5, m6, m7) // line 1149
  // LOAD64_LUT m0..m3 from map[0..15] (1157-1160)
  wmavoice_simd_v_gather(m0, src, src_off, map, 0)
  wmavoice_simd_v_gather(m1, src, src_off, map, 4)
  wmavoice_simd_v_gather(m2, src, src_off, map, 8)
  wmavoice_simd_v_gather(m3, src, src_off, map, 12)
  // Twiddles of the 32-point combine (1162-1163), as verified against the real
  // codelet: m8 = tab32[0..7] = cos(k*pi/16), and m9 built by the
  // `vperm2f128 m9, m9, [tab32 + 32 - 4*7], 0x23` form whose effective layout
  // is [tab32[5..8], tab32[1..4]].
  for i in 0..<8 {
    m8[i] = wmavoice_simd_tab_32[i]
  }
  m9[0] = wmavoice_simd_tab_32[5]
  m9[1] = wmavoice_simd_tab_32[6]
  m9[2] = wmavoice_simd_tab_32[7]
  m9[3] = wmavoice_simd_tab_32[8]
  m9[4] = wmavoice_simd_tab_32[1]
  m9[5] = wmavoice_simd_tab_32[2]
  m9[6] = wmavoice_simd_tab_32[3]
  m9[7] = wmavoice_simd_tab_32[4]
  wmavoice_simd_fft16(m0, m1, m2, m3) // line 1166
  // SPLIT_RADIX_COMBINE 1, m0,m1,m2,m3,m4,m5,m6,m7, m8,m9,
  //                         m10,m11,m12,m13,m14,m15 (1168-1169); here
  // %10 = m8 = cos_tab32 and %11 = m9 = wim_tab32.
  wmavoice_simd_split_radix_combine(
    true, m0, m1, m2, m3, m4, m5, m6, m7, m8, m9, m10, m11, m12, m13, m14, m15,
  )
  // Store pattern, 1171-1174 and 1184-1187 (len > 32 always here).
  for i in 0..<8 {
    out32[1 * 8 + i] = m1[i]
    out32[3 * 8 + i] = m3[i]
    out32[5 * 8 + i] = m5[i]
    out32[7 * 8 + i] = m7[i]
    out32[0 * 8 + i] = m0[i]
    out32[2 * 8 + i] = m2[i]
    out32[4 * 8 + i] = m4[i]
    out32[6 * 8 + i] = m6[i]
  }
  // ===== .64pt: tx_float.asm 1193-1248 ==================================
  // SWAP m4,m1 ; SWAP m6,m3 (1208-1209): the old .32pt m1/m3 results move to
  // m4/m6 and are preserved for the deinterleave tail.
  wmavoice_simd_v_swap(m4, m1)
  wmavoice_simd_v_swap(m6, m3)
  // LOAD64_LUT tx1_e0=m4, e1=m5, o0=m6, o1=m7 from map[32..63] (1217-1220)
  wmavoice_simd_v_gather(m4, src, src_off, map, 32)
  wmavoice_simd_v_gather(m5, src, src_off, map, 36)
  wmavoice_simd_v_gather(m6, src, src_off, map, 40)
  wmavoice_simd_v_gather(m7, src, src_off, map, 44)
  wmavoice_simd_fft16(m4, m5, m6, m7) // line 1223
  // LOAD64_LUT tx2_e0=m8, e1=m9, o0=m10, o1=m11 from map[48..63] (1231-1234)
  wmavoice_simd_v_gather(m8, src, src_off, map, 48)
  wmavoice_simd_v_gather(m9, src, src_off, map, 52)
  wmavoice_simd_v_gather(m10, src, src_off, map, 56)
  wmavoice_simd_v_gather(m11, src, src_off, map, 60)
  wmavoice_simd_fft16(m8, m9, m10, m11) // line 1237
  // First 64-point twiddles (1240-1241), as verified against the real codelet:
  // tw_e = tab64[0..7] = cos(k*pi/32) and
  // tw_o = [tab64[13..16], tab64[9..12]].
  for i in 0..<8 {
    tw_e[i] = wmavoice_simd_tab_64[i]
  }
  tw_o[0] = wmavoice_simd_tab_64[13]
  tw_o[1] = wmavoice_simd_tab_64[14]
  tw_o[2] = wmavoice_simd_tab_64[15]
  tw_o[3] = wmavoice_simd_tab_64[16]
  tw_o[4] = wmavoice_simd_tab_64[9]
  tw_o[5] = wmavoice_simd_tab_64[10]
  tw_o[6] = wmavoice_simd_tab_64[11]
  tw_o[7] = wmavoice_simd_tab_64[12]
  // tgtq == 64 -> jump .64pt_deint (1247-1248)
  // ===== .64pt_deint: tx_float.asm 1420-1492 ============================
  let m0s = wmavoice_simd_v()
  let m1s = wmavoice_simd_v()
  let m2s = wmavoice_simd_v()
  let m3s = wmavoice_simd_v()
  // COMBINE_LITE 1, m0,m1, tx1_e0(m4), tx2_e0(m8) (1421)
  wmavoice_simd_split_radix_combine_lite(
    true, m0, m1, m4, m8, tw_e, tw_o, tmp1, tmp2,
  )
  // COMBINE_HALF 0, m2,m3, tx1_o0(m6), tx2_o0(m10), temp=tw_e (1422).
  // In the assembly the 9th temp IS tw_e (the twiddles are dead from here on);
  // a copy plays that role so `tw_e` keeps its meaning for the next block.
  let tw_e_saved = wmavoice_simd_v()
  wmavoice_simd_v_copy(tw_e_saved, tw_e)
  wmavoice_simd_split_radix_combine_half(
    false, m2, m3, m6, m10, tw_e_saved, tw_o, tmp1, tmp2, tw_e_saved,
  )
  // unpcklpd / unpckhpd interleave, 1424-1431
  wmavoice_simd_v_lp(tmp1, m0, m2)
  wmavoice_simd_v_lp(tmp2, m1, m3)
  wmavoice_simd_v_lp(tw_o, m4, m6)
  wmavoice_simd_v_lp(tw_e, m8, m10)
  wmavoice_simd_v_hp(m0, m0, m2)
  wmavoice_simd_v_hp(m1, m1, m3)
  wmavoice_simd_v_hp(m4, m4, m6)
  wmavoice_simd_v_hp(m8, m8, m10)
  // vextractf128 stores, 1433-1449: each writes 4 floats at `out + k*mmsize`
  // (= float offset 8k) or `+16` (float offset 8k + 4).
  wmavoice_simd_v_extract16(out, out_off + 0, tmp1, 0) // [out+0*mmsize+0]
  wmavoice_simd_v_extract16(out, out_off + 4, m0, 0) // [out+0*mmsize+16]
  wmavoice_simd_v_extract16(out, out_off + 32, tmp2, 0) // [out+4*mmsize+0]
  wmavoice_simd_v_extract16(out, out_off + 36, m1, 0) // [out+4*mmsize+16]
  wmavoice_simd_v_extract16(out, out_off + 64, tw_o, 0) // [out+8*mmsize+0]
  wmavoice_simd_v_extract16(out, out_off + 68, m4, 0) // [out+8*mmsize+16]
  wmavoice_simd_v_extract16(out, out_off + 72, tw_o, 1) // [out+9*mmsize+0]
  wmavoice_simd_v_extract16(out, out_off + 76, m4, 1) // [out+9*mmsize+16]
  // vperm2f128 tmp1,tmp1,m0,0x31 ; tmp2,tmp2,m1,0x31 (1443-1444)
  wmavoice_simd_v_p2(tmp1, tmp1, m0, 0x31)
  wmavoice_simd_v_p2(tmp2, tmp2, m1, 0x31)
  // 1446-1449: tw_e/m8 -> float[96..111]
  wmavoice_simd_v_extract16(out, out_off + 96, tw_e, 0)
  wmavoice_simd_v_extract16(out, out_off + 100, m8, 0)
  wmavoice_simd_v_extract16(out, out_off + 104, tw_e, 1)
  wmavoice_simd_v_extract16(out, out_off + 108, m8, 1)
  // Second 64-point twiddles (1451-1452): tw_e = tab64[8..15],
  // tw_o = [tab64[5..8], tab64[1..4]].
  for i in 0..<8 {
    tw_e[i] = wmavoice_simd_tab_64[8 + i]
  }
  tw_o[0] = wmavoice_simd_tab_64[5]
  tw_o[1] = wmavoice_simd_tab_64[6]
  tw_o[2] = wmavoice_simd_tab_64[7]
  tw_o[3] = wmavoice_simd_tab_64[8]
  tw_o[4] = wmavoice_simd_tab_64[1]
  tw_o[5] = wmavoice_simd_tab_64[2]
  tw_o[6] = wmavoice_simd_tab_64[3]
  tw_o[7] = wmavoice_simd_tab_64[4]
  // movaps m0..m3 from out32 offsets 1,3,5,7 * 8 (1454-1457)
  for i in 0..<8 {
    m0s[i] = out32[1 * 8 + i]
    m1s[i] = out32[3 * 8 + i]
    m2s[i] = out32[5 * 8 + i]
    m3s[i] = out32[7 * 8 + i]
  }
  // movaps [out+1*mmsize],tmp1 ; [out+5*mmsize],tmp2 (1459-1460): these write
  // straight into the output buffer (float offsets 8..15 and 40..47),
  // overwriting the first-half extracts that landed there.
  for i in 0..<8 {
    out[out_off + 8 + i] = tmp1[i]
    out[out_off + 40 + i] = tmp2[i]
  }
  // SPLIT_RADIX_COMBINE 0, m0,m2,m1,m3, tx1_e1,tx2_e1,tx1_o1,tx2_o1, tw_e,tw_o
  // (1462-1463): %2=m0s, %3=m2s, %4=m1s, %5=m3s, %6=m5, %7=m9, %8=m7, %9=m11,
  // %10=tw_e, %11=tw_o.
  wmavoice_simd_split_radix_combine(
    false, m0s, m2s, m1s, m3s, m5, m9, m7, m11, tw_e, tw_o, tmp1, tmp2, m10, m6,
    m8, m4,
  )
  // 1465-1470: asm m0 = %2 = m0s, asm m1 = %3 = m2s, asm m2 = %4 = m1s,
  // asm m3 = %5 = m3s, so the unpacks are taken on (m0s,m1s) and (m2s,m3s).
  wmavoice_simd_v_lp(tmp1, m0s, m1s)
  wmavoice_simd_v_lp(tmp2, m2s, m3s)
  wmavoice_simd_v_lp(tw_e, m5, m7)
  wmavoice_simd_v_lp(tw_o, m9, m11)
  wmavoice_simd_v_hp(m0s, m0s, m1s)
  wmavoice_simd_v_hp(m2s, m2s, m3s)
  wmavoice_simd_v_hp(m5, m5, m7)
  wmavoice_simd_v_hp(m9, m9, m11)
  // vextractf128 stores, 1474-1492: `out + k*mmsize` = float offset 8k.
  wmavoice_simd_v_extract16(out, out_off + 16, tmp1, 0) // out+2*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 20, m0s, 0) // out+2*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 24, tmp1, 1) // out+3*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 28, m0s, 1) // out+3*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 48, tmp2, 0) // out+6*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 52, m2s, 0) // out+6*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 56, tmp2, 1) // out+7*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 60, m2s, 1) // out+7*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 80, tw_e, 0) // out+10*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 84, m5, 0) // out+10*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 88, tw_e, 1) // out+11*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 92, m5, 1) // out+11*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 112, tw_o, 0) // out+14*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 116, m9, 0) // out+14*mmsize+16
  wmavoice_simd_v_extract16(out, out_off + 120, tw_o, 1) // out+15*mmsize+0
  wmavoice_simd_v_extract16(out, out_off + 124, m9, 1) // out+15*mmsize+16
}
