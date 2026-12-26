///|
/// SIMD (`@v128`) versions of the ALAC decoder DSP kernels
/// (`libavcodec/alacdsp.c`: `decorrelate_stereo`, `append_extra_bits`),
/// against `libavcodec/x86/alacdsp.asm` (SSE2 / SSE4).
/// Copyright (c) 2005 David Hammerton
/// Copyright (C) 2015 James Almer
///
/// The scalar port is inline in `alac_decode_element` (`libavcodec/alac.mbt`).
/// Every operation is wrapping `i32` lane arithmetic (`i32x4`), so the SIMD
/// outputs are bit-identical to the scalar loops.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn alv_load4(a : Array[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn alv_store4(a : Array[Int32], at : Int32, v : V128) -> Unit {
  a[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
/// `alac_decorrelate_stereo`:
///   a = out0[i] - ((out1[i] * weight) >> shift)
///   b = out1[i] + a
///   out0[i] = b; out1[i] = a
#cfg(any(target="native", target="wasm"))
pub fn alac_decorrelate_stereo_v128(
  out0 : Array[Int32],
  out1 : Array[Int32],
  len : Int32,
  shift : Int32,
  weight : Int32,
) -> Unit {
  let w = @simd.i32x4_splat(weight.reinterpret_as_uint())
  let mut i = 0
  while i + 4 <= len {
    let a0 = alv_load4(out0, i)
    let b0 = alv_load4(out1, i)
    let weighted = @simd.i32x4_shr_s(@simd.i32x4_mul(b0, w), shift)
    let a = @simd.i32x4_sub(a0, weighted)
    let b = @simd.i32x4_add(b0, a)
    alv_store4(out0, i, b)
    alv_store4(out1, i, a)
    i = i + 4
  }
  while i < len {
    let a0 = out0[i].reinterpret_as_uint()
    let b0 = out1[i].reinterpret_as_uint()
    let weighted = (b0 * weight.reinterpret_as_uint()).reinterpret_as_int() >>
      shift
    let a = a0 - weighted.reinterpret_as_uint()
    let b = b0 + a
    out0[i] = b.reinterpret_as_int()
    out1[i] = a.reinterpret_as_int()
    i = i + 1
  }
}

///|
/// `alac_append_extra_bits_mono`: `out[i] = (out[i] << extra_bits) | extra[i]`.
#cfg(any(target="native", target="wasm"))
pub fn alac_append_extra_bits_mono_v128(
  out : Array[Int32],
  extra : Array[Int32],
  len : Int32,
  extra_bits : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let v = @simd.v128_or_(
      @simd.i32x4_shl(alv_load4(out, i), extra_bits),
      alv_load4(extra, i),
    )
    alv_store4(out, i, v)
    i = i + 4
  }
  while i < len {
    out[i] = ((out[i].reinterpret_as_uint() << extra_bits) |
    extra[i].reinterpret_as_uint()).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// `alac_append_extra_bits_stereo`: `extra` is interleaved `[ch0, ch1, ...]`.
#cfg(any(target="native", target="wasm"))
pub fn alac_append_extra_bits_stereo_v128(
  out0 : Array[Int32],
  out1 : Array[Int32],
  extra : Array[Int32],
  len : Int32,
  extra_bits : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let e0 = @simd.i32x4_const(
      extra[i * 2].reinterpret_as_uint(),
      extra[i * 2 + 2].reinterpret_as_uint(),
      extra[i * 2 + 4].reinterpret_as_uint(),
      extra[i * 2 + 6].reinterpret_as_uint(),
    )
    let e1 = @simd.i32x4_const(
      extra[i * 2 + 1].reinterpret_as_uint(),
      extra[i * 2 + 3].reinterpret_as_uint(),
      extra[i * 2 + 5].reinterpret_as_uint(),
      extra[i * 2 + 7].reinterpret_as_uint(),
    )
    let v0 = @simd.v128_or_(@simd.i32x4_shl(alv_load4(out0, i), extra_bits), e0)
    let v1 = @simd.v128_or_(@simd.i32x4_shl(alv_load4(out1, i), extra_bits), e1)
    alv_store4(out0, i, v0)
    alv_store4(out1, i, v1)
    i = i + 4
  }
  while i < len {
    out0[i] = ((out0[i].reinterpret_as_uint() << extra_bits) |
    extra[i * 2].reinterpret_as_uint()).reinterpret_as_int()
    out1[i] = ((out1[i].reinterpret_as_uint() << extra_bits) |
    extra[i * 2 + 1].reinterpret_as_uint()).reinterpret_as_int()
    i = i + 1
  }
}
