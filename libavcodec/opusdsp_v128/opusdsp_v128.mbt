///|
/// SIMD (`@v128`) versions of Opus CELT synthesis DSP kernels
/// (`libavcodec/opus/dsp.c`: `opus_postfilter`, plus the 60-sample CELT
/// `vector_fmul_window` overlap), against `libavcodec/x86/opusdsp.asm`
/// (SSE / FMA3) and `libavutil/x86/float_dsp.asm`.
///
/// The scalar port is `opus_celt_filter_stationary` and `opus_celt_overlap`
/// in `libavcodec/opus_celt_synthesis.mbt`. Both preserve the exact unfused
/// `Float` evaluation order so the outputs are bit-identical to the scalar
/// paths.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn opv_load4(a : Array[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
#cfg(any(target="native", target="wasm"))
fn opv_store4(a : Array[Float], at : Int32, v : V128) -> Unit {
  a[at] = @simd.f32x4_extract_lane(v, 0)
  a[at + 1] = @simd.f32x4_extract_lane(v, 1)
  a[at + 2] = @simd.f32x4_extract_lane(v, 2)
  a[at + 3] = @simd.f32x4_extract_lane(v, 3)
}

///|
/// `opus_postfilter`: 5-tap stationary comb filter on `data[offset..]`.
/// Requires `period >= 6` for 4-wide non-overlapping read/write (CELT's
/// minimum period is 15; smaller periods fall back to the scalar tail).
#cfg(any(target="native", target="wasm"))
pub fn opus_postfilter_v128(
  data : Array[Float],
  offset : Int32,
  period : Int32,
  g0 : Float,
  g1 : Float,
  g2 : Float,
  length : Int32,
) -> Unit {
  let mut i = 0
  if period >= 6 {
    let vg0 = @simd.f32x4_splat(g0)
    let vg1 = @simd.f32x4_splat(g1)
    let vg2 = @simd.f32x4_splat(g2)
    while i + 4 <= length {
      let p = offset + i - period
      let x4 = opv_load4(data, p - 2)
      let x3 = opv_load4(data, p - 1)
      let x2 = opv_load4(data, p)
      let x1 = opv_load4(data, p + 1)
      let x0 = opv_load4(data, p + 2)
      let cur = opv_load4(data, offset + i)
      let t0 = @simd.f32x4_mul(vg0, x2)
      let t1 = @simd.f32x4_mul(vg1, @simd.f32x4_add(x1, x3))
      let t2 = @simd.f32x4_mul(vg2, @simd.f32x4_add(x0, x4))
      let sum = @simd.f32x4_add(@simd.f32x4_add(t0, t1), t2)
      opv_store4(data, offset + i, @simd.f32x4_add(cur, sum))
      i = i + 4
    }
  }
  while i < length {
    let p = offset + i - period
    data[offset + i] += g0 * data[p] +
      g1 * (data[p + 1] + data[p - 1]) +
      g2 * (data[p + 2] + data[p - 2])
    i = i + 1
  }
}

///|
/// `opus_celt_overlap`: 60-pair in-place `vector_fmul_window` on `Float`
/// (`buffer[offset .. offset + 120)` with `win[8 .. 128)`).
#cfg(any(target="native", target="wasm"))
pub fn opus_celt_overlap_v128(
  buffer : Array[Float],
  offset : Int32,
  window_padded : FixedArray[Float],
) -> Unit {
  let mut i = 0
  while i < 60 {
    let j = 59 - i
    let a = opv_load4(buffer, offset + i)
    let b = @simd.f32x4_const(
      buffer[offset + 60 + j],
      buffer[offset + 60 + j - 1],
      buffer[offset + 60 + j - 2],
      buffer[offset + 60 + j - 3],
    )
    let wi = @simd.f32x4_const(
      window_padded[8 + i],
      window_padded[8 + i + 1],
      window_padded[8 + i + 2],
      window_padded[8 + i + 3],
    )
    let wj = @simd.f32x4_const(
      window_padded[68 + j],
      window_padded[68 + j - 1],
      window_padded[68 + j - 2],
      window_padded[68 + j - 3],
    )
    let lo = @simd.f32x4_sub(@simd.f32x4_mul(a, wj), @simd.f32x4_mul(b, wi))
    let hi = @simd.f32x4_add(@simd.f32x4_mul(a, wi), @simd.f32x4_mul(b, wj))
    opv_store4(buffer, offset + i, lo)
    buffer[offset + 60 + j] = @simd.f32x4_extract_lane(hi, 0)
    buffer[offset + 60 + j - 1] = @simd.f32x4_extract_lane(hi, 1)
    buffer[offset + 60 + j - 2] = @simd.f32x4_extract_lane(hi, 2)
    buffer[offset + 60 + j - 3] = @simd.f32x4_extract_lane(hi, 3)
    i = i + 4
  }
}
