///|
/// SIMD (`@v128`) polyphase FIR dot products for `SwrResampler`
/// (`libswresample/resample_template.c`), against
/// `libswresample/x86/resample.asm` (SSE `mulps`).
///
/// The scalar port is `SwrResampler::swr_resample_drain` in
/// `libswresample/swresample_resample.mbt`. Products are computed 4-wide in
/// `f32x4` and accumulated in the exact even/odd (non-linear) or sequential
/// (linear) order of the scalar loop, keeping outputs bit-identical.

///|
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_load4_fx(a : FixedArray[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
#cfg(any(target="native", target="wasm", target="wasm-gc"))
fn swr_v128_load4(a : Array[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
/// Non-linear polyphase dot: accumulates even taps into `val` and odd taps
/// into `val2` (`val + val2`), matching the scalar unrolled-by-2 loop.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
pub fn swr_resample_dot_v128(
  h : Array[Float],
  h_off : Int32,
  bank : FixedArray[Float],
  b_off : Int32,
  fl : Int32,
) -> Float {
  let mut val : Float = 0.0
  let mut val2 : Float = 0.0
  let mut i = 0
  while i + 4 <= fl {
    let prod = @simd.f32x4_mul(swr_v128_load4(h, h_off + i), swr_v128_load4_fx(bank, b_off + i))
    val = val + @simd.f32x4_extract_lane(prod, 0)
    val2 = val2 + @simd.f32x4_extract_lane(prod, 1)
    val = val + @simd.f32x4_extract_lane(prod, 2)
    val2 = val2 + @simd.f32x4_extract_lane(prod, 3)
    i = i + 4
  }
  while i + 1 < fl {
    val = val + h[h_off + i] * bank[b_off + i]
    val2 = val2 + h[h_off + i + 1] * bank[b_off + i + 1]
    i = i + 2
  }
  if i < fl {
    val = val + h[h_off + i] * bank[b_off + i]
  }
  val + val2
}

///|
/// Linear-interpolation dual-phase polyphase dot: returns `(val, v2)`
/// evaluated in exact sequential `Float` order with `f32x4` products.
#cfg(any(target="native", target="wasm", target="wasm-gc"))
pub fn swr_resample_dot_linear_v128(
  h : Array[Float],
  h_off : Int32,
  bank : FixedArray[Float],
  b_off : Int32,
  alloc : Int32,
  fl : Int32,
) -> (Float, Float) {
  let mut val : Float = 0.0
  let mut v2 : Float = 0.0
  let mut i = 0
  while i + 4 <= fl {
    let hv = swr_v128_load4(h, h_off + i)
    let p1 = @simd.f32x4_mul(hv, swr_v128_load4_fx(bank, b_off + i))
    let p2 = @simd.f32x4_mul(hv, swr_v128_load4_fx(bank, b_off + alloc + i))
    val = val + @simd.f32x4_extract_lane(p1, 0)
    val = val + @simd.f32x4_extract_lane(p1, 1)
    val = val + @simd.f32x4_extract_lane(p1, 2)
    val = val + @simd.f32x4_extract_lane(p1, 3)
    v2 = v2 + @simd.f32x4_extract_lane(p2, 0)
    v2 = v2 + @simd.f32x4_extract_lane(p2, 1)
    v2 = v2 + @simd.f32x4_extract_lane(p2, 2)
    v2 = v2 + @simd.f32x4_extract_lane(p2, 3)
    i = i + 4
  }
  while i < fl {
    val = val + h[h_off + i] * bank[b_off + i]
    v2 = v2 + h[h_off + i] * bank[b_off + alloc + i]
    i = i + 1
  }
  (val, v2)
}
