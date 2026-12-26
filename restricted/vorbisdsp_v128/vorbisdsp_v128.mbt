// Moved to the restricted vorbisdsp_v128 package on 2026-12-08.
///|
/// SIMD (`@v128`) version of Vorbis polar channel inverse coupling
/// (`libavcodec/vorbisdsp.c`: `vorbis_inverse_coupling`), against
/// `libavcodec/x86/vorbisdsp.asm` (SSE).
/// Copyright (C) 2006 Loren Merritt <lorenm@u.washington.edu>
///
/// The scalar port is `vorbis_inverse_coupling` in `libavcodec/vorbis.mbt`
/// on `Array[Double]`. Using `f64x2` sign-flip + `v128_bitselect` matches
/// every branch including `+-0.0` bit for bit.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loop.

///|
#cfg(any(target="native", target="wasm"))
pub fn vorbis_inverse_coupling_v128(
  vec : Array[Double],
  mag_off : Int32,
  ang_off : Int32,
  len : Int32,
) -> Unit {
  let zero = @simd.f64x2_splat(0.0)
  let sign_bit = @simd.i64x2_splat(0x8000000000000000UL)
  let mut i = 0
  while i + 2 <= len {
    let m = @simd.f64x2_const(vec[mag_off + i], vec[mag_off + i + 1])
    let a = @simd.f64x2_const(vec[ang_off + i], vec[ang_off + i + 1])
    let m_gt = @simd.f64x2_gt(m, zero)
    let a_gt = @simd.f64x2_gt(a, zero)
    // flip sign of `a` whenever `!(m > 0.0)`
    let sa = @simd.v128_xor(a, @simd.v128_andnot(sign_bit, m_gt))
    let new_mag = @simd.v128_bitselect(m, @simd.f64x2_add(m, sa), a_gt)
    let new_ang = @simd.v128_bitselect(@simd.f64x2_sub(m, sa), m, a_gt)
    vec[mag_off + i] = @simd.f64x2_extract_lane(new_mag, 0)
    vec[mag_off + i + 1] = @simd.f64x2_extract_lane(new_mag, 1)
    vec[ang_off + i] = @simd.f64x2_extract_lane(new_ang, 0)
    vec[ang_off + i + 1] = @simd.f64x2_extract_lane(new_ang, 1)
    i = i + 2
  }
  while i < len {
    let magi = vec[mag_off + i]
    let angi = vec[ang_off + i]
    if magi > 0.0 {
      if angi > 0.0 {
        vec[ang_off + i] = magi - angi
      } else {
        vec[ang_off + i] = magi
        vec[mag_off + i] = magi + angi
      }
    } else if angi > 0.0 {
      vec[ang_off + i] = magi + angi
    } else {
      vec[ang_off + i] = magi
      vec[mag_off + i] = magi - angi
    }
    i = i + 1
  }
}
