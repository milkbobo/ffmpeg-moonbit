///|
/// SIMD (`@v128`) versions of the TAK decorrelation kernels
/// (`libavcodec/takdsp.c`: `tak_decorrelate_ls/sr/sm/sf`), against
/// `libavcodec/x86/takdsp.asm` (SSE2 / SSE4 / AVX2).
/// Copyright (c) 2015 Paul B Mahol
/// Copyright (C) 2015 Paul B Mahol
/// Copyright (c) 2008 Loren Merritt
///
/// The scalar port is `tak_dsp.mbt` in the parent package. Every kernel is
/// plain wrapping `i32` arithmetic, so the vector body is bit-identical to
/// the scalar loop. `sm` reads both inputs before writing (the asm keeps
/// `m1`/`m4` live for the second `paddd`); as in the asm, `p1` and `p2`
/// must not alias, which `takdec` guarantees by giving every channel its
/// own slice of the decode buffer.
///
/// Also `ff_scalarproduct_and_madd_int16`'s TAK cousin, the shared
/// `scalarproduct_int16` (`libavcodec/audiodsp.c`, `x86/audiodsp.asm`
/// SSE2 `pmaddwd` + horizontal add) that `takdec` uses for the FIR filter.
/// Its `int` sum is folded in the asm's pair order; the scalar C adds term
/// by term and the two agree unless the sum overflows, which the short
/// (order <= 16, int16 inputs) filters never reach.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels. Equal
/// outputs are asserted in `takdsp_v128_wbtest.mbt`.

///|
/// Load four `i32x4` lanes. */
#cfg(any(target="native", target="wasm"))
fn tkv_load4(a : Array[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
/// Store four `i32x4` lanes. */
#cfg(any(target="native", target="wasm"))
fn tkv_store4(a : Array[Int32], at : Int32, v : V128) -> Unit {
  a[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
/// `tak_decorrelate_ls`: `p2[i] += p1[i]`.
#cfg(any(target="native", target="wasm"))
pub fn tak_decorrelate_ls_v128(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Unit {
  let mut i = off
  let stop = off + length - (length & 3)
  // two vectors per iteration, like the asm's mmsize*2 step
  while i + 8 <= stop {
    let a0 = tkv_load4(p1, i)
    let a1 = tkv_load4(p1, i + 4)
    tkv_store4(p2, i, @simd.i32x4_add(a0, tkv_load4(p2, i)))
    tkv_store4(p2, i + 4, @simd.i32x4_add(a1, tkv_load4(p2, i + 4)))
    i = i + 8
  }
  while i < off + length {
    p2[i] = (p1[i].reinterpret_as_uint() + p2[i].reinterpret_as_uint()).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// `tak_decorrelate_sr`: `p1[i] = p2[i] - p1[i]`.
#cfg(any(target="native", target="wasm"))
pub fn tak_decorrelate_sr_v128(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Unit {
  let mut i = off
  let stop = off + length - (length & 3)
  while i + 8 <= stop {
    let a0 = tkv_load4(p2, i)
    let a1 = tkv_load4(p2, i + 4)
    tkv_store4(p1, i, @simd.i32x4_sub(a0, tkv_load4(p1, i)))
    tkv_store4(p1, i + 4, @simd.i32x4_sub(a1, tkv_load4(p1, i + 4)))
    i = i + 8
  }
  while i < off + length {
    p1[i] = (p2[i].reinterpret_as_uint() - p1[i].reinterpret_as_uint()).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// `tak_decorrelate_sm`: `p1[i] -= p2[i] >> 1; p2[i] += p1[i]`.
#cfg(any(target="native", target="wasm"))
pub fn tak_decorrelate_sm_v128(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Unit {
  let mut i = off
  let stop = off + length - (length & 3)
  while i + 8 <= stop {
    let a0 = tkv_load4(p1, i)
    let b0 = tkv_load4(p2, i)
    let a1 = tkv_load4(p1, i + 4)
    let b1 = tkv_load4(p2, i + 4)
    let r0 = @simd.i32x4_sub(a0, @simd.i32x4_shr_s(b0, 1))
    let r1 = @simd.i32x4_sub(a1, @simd.i32x4_shr_s(b1, 1))
    tkv_store4(p1, i, r0)
    tkv_store4(p2, i, @simd.i32x4_add(b0, r0))
    tkv_store4(p1, i + 4, r1)
    tkv_store4(p2, i + 4, @simd.i32x4_add(b1, r1))
    i = i + 8
  }
  while i < off + length {
    let a = (p1[i].reinterpret_as_uint() -
      (p2[i] >> 1).reinterpret_as_uint()).reinterpret_as_int()
    p1[i] = a
    p2[i] = (a.reinterpret_as_uint() + p2[i].reinterpret_as_uint()).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// `tak_decorrelate_sf`: `p1[i] = ((p2[i] >> dshift) * dfactor + 128 >> 8)
/// << dshift - p1[i]` (wrapping `i32`, arithmetic shifts).
#cfg(any(target="native", target="wasm"))
pub fn tak_decorrelate_sf_v128(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
  dshift : Int32,
  dfactor : Int32,
) -> Unit {
  let f = @simd.i32x4_splat(dfactor.reinterpret_as_uint())
  let mut i = off
  let stop = off + length - (length & 3)
  while i + 4 <= stop {
    let m = @simd.i32x4_mul(@simd.i32x4_shr_s(tkv_load4(p2, i), dshift), f)
    let r = @simd.i32x4_sub(
      @simd.i32x4_shl(
        @simd.i32x4_shr_s(@simd.i32x4_add(m, @simd.i32x4_splat(128U)), 8),
        dshift,
      ),
      tkv_load4(p1, i),
    )
    tkv_store4(p1, i, r)
    i = i + 4
  }
  while i < off + length {
    let shifted = (p2[i] >> dshift).reinterpret_as_uint()
    let scaled = dfactor.reinterpret_as_uint() * shifted + 128U
    let reconstructed = ((scaled.reinterpret_as_int() >> 8).reinterpret_as_uint() <<
    dshift).reinterpret_as_int()
    p1[i] = (reconstructed.reinterpret_as_uint() - p1[i].reinterpret_as_uint()).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// `tak_scalar_signed`: `Σ_{i<length} (int16)residues[residue_off + i] *
/// (int16)filter[filter_off + i]`.
#cfg(any(target="native", target="wasm"))
pub fn tak_scalarproduct_int16_v128(
  residues : Array[Int32],
  filter : Array[Int32],
  residue_off : Int32,
  filter_off : Int32,
  length : Int32,
) -> Int32 {
  let mut acc = @simd.i32x4_splat(0U)
  let mut i = 0
  while i + 8 <= length {
    let a = @simd.i16x8_const(
      residues[residue_off + i].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 1].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 2].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 3].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 4].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 5].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 6].reinterpret_as_uint().to_uint16(),
      residues[residue_off + i + 7].reinterpret_as_uint().to_uint16(),
    )
    let b = @simd.i16x8_const(
      filter[filter_off + i].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 1].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 2].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 3].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 4].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 5].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 6].reinterpret_as_uint().to_uint16(),
      filter[filter_off + i + 7].reinterpret_as_uint().to_uint16(),
    )
    acc = @simd.i32x4_add(acc, @simd.i32x4_dot_i16x8_s(a, b))
    i = i + 8
  }
  let mut sum = 0
  for k = 0; k < 4; k = k + 1 {
    sum = sum + @simd.i32x4_extract_lane(acc, k).reinterpret_as_int()
  }
  while i < length {
    sum = sum +
      ((residues[residue_off + i] << 16 >> 16) *
      (filter[filter_off + i] << 16 >> 16))
    i = i + 1
  }
  sum
}

///|
/// `scalarproduct_int16` over `FixedArray[Int32]` (`ra144` 40-tap energy sum).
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
