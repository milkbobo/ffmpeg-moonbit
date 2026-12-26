///|
/// SIMD (`@v128`) audio filter kernels for `libavfilter`, against
/// `libavfilter/x86/af_volume.asm` (gain / peak / mix) and
/// `libavfilter/x86/f_ebur128.asm` (BS.1770 K-weighted stereo energy).
/// Copyright (c) 2012 Justin Ruggles <justin.ruggles@gmail.com>
/// Copyright (C) 2025 Niklas Haas
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
/// `af_volume`: scale `plane[0..n)` by `gain` in `f64x2`.
#cfg(any(target="native", target="wasm"))
pub fn af_apply_gain_v128(plane : Array[Double], gain : Double) -> Unit {
  let n = plane.length()
  let gv = @simd.f64x2_splat(gain)
  let mut i = 0
  while i + 2 <= n {
    let v = @simd.f64x2_mul(@simd.f64x2_const(plane[i], plane[i + 1]), gv)
    plane[i] = @simd.f64x2_extract_lane(v, 0)
    plane[i + 1] = @simd.f64x2_extract_lane(v, 1)
    i = i + 2
  }
  if i < n {
    plane[i] *= gain
  }
}

///|
/// Sample peak `max_i |plane[i]|` in `f64x2`.
#cfg(any(target="native", target="wasm"))
pub fn af_sample_peak_v128(plane : Array[Double]) -> Double {
  let n = plane.length()
  let mut pv = @simd.f64x2_splat(0.0)
  let mut i = 0
  while i + 2 <= n {
    let a = @simd.f64x2_abs(@simd.f64x2_const(plane[i], plane[i + 1]))
    pv = @simd.f64x2_max(pv, a)
    i = i + 2
  }
  let mut peak = @simd.f64x2_extract_lane(pv, 0).max(@simd.f64x2_extract_lane(pv, 1))
  if i < n {
    peak = peak.max(plane[i].abs())
  }
  peak
}

///|
/// Linear mix `out[i] = a[i] + b[i] * weight` in `f64x2`.
#cfg(any(target="native", target="wasm"))
pub fn af_mix_plane_v128(
  a : Array[Double],
  b : Array[Double],
  weight : Double,
) -> Array[Double] {
  let a_len = a.length()
  let b_len = b.length()
  let common = a_len.min(b_len)
  let total = a_len.max(b_len)
  let out : Array[Double] = Array::make(total, 0.0)
  let wv = @simd.f64x2_splat(weight)
  let mut i = 0
  while i + 2 <= common {
    let av = @simd.f64x2_const(a[i], a[i + 1])
    let bv = @simd.f64x2_const(b[i], b[i + 1])
    let mv = @simd.f64x2_add(av, @simd.f64x2_mul(bv, wv))
    out[i] = @simd.f64x2_extract_lane(mv, 0)
    out[i + 1] = @simd.f64x2_extract_lane(mv, 1)
    i = i + 2
  }
  while i < common {
    out[i] = a[i] + b[i] * weight
    i = i + 1
  }
  while i < a_len {
    out[i] = a[i]
    i = i + 1
  }
  while i < b_len {
    out[i] = b[i] * weight
    i = i + 1
  }
  out
}

///|
/// BS.1770 K-weighting stereo block energy (`libavfilter/x86/f_ebur128.asm`):
/// advances both channels' shelf + highpass biquads in lock-step inside
/// `f64x2` (lane 0 = L, lane 1 = R) and returns `(energy, z1s_l, z2s_l,
/// z1h_l, z2h_l, z1s_r, z2s_r, z1h_r, z2h_r)`.
#cfg(any(target="native", target="wasm"))
fn af_ebur128_stereo_block_v128(
  left : Array[Double],
  right : Array[Double],
  start : Int32,
  end : Int32,
  sb0 : Double,
  sb1 : Double,
  sb2 : Double,
  sa1 : Double,
  sa2 : Double,
  hb0 : Double,
  hb1 : Double,
  hb2 : Double,
  ha1 : Double,
  ha2 : Double,
  sz1_l : Double,
  sz2_l : Double,
  hz1_l : Double,
  hz2_l : Double,
  sz1_r : Double,
  sz2_r : Double,
  hz1_r : Double,
  hz2_r : Double,
) -> (Double, Double, Double, Double, Double, Double, Double, Double, Double) {
  let vsb0 = @simd.f64x2_splat(sb0)
  let vsb1 = @simd.f64x2_splat(sb1)
  let vsb2 = @simd.f64x2_splat(sb2)
  let vsa1 = @simd.f64x2_splat(sa1)
  let vsa2 = @simd.f64x2_splat(sa2)
  let vhb0 = @simd.f64x2_splat(hb0)
  let vhb1 = @simd.f64x2_splat(hb1)
  let vhb2 = @simd.f64x2_splat(hb2)
  let vha1 = @simd.f64x2_splat(ha1)
  let vha2 = @simd.f64x2_splat(ha2)
  let mut sz1 = @simd.f64x2_const(sz1_l, sz1_r)
  let mut sz2 = @simd.f64x2_const(sz2_l, sz2_r)
  let mut hz1 = @simd.f64x2_const(hz1_l, hz1_r)
  let mut hz2 = @simd.f64x2_const(hz2_l, hz2_r)
  let mut e_acc = @simd.f64x2_splat(0.0)
  for i in start..<end {
    let x = @simd.f64x2_const(left[i], right[i])
    let sy = @simd.f64x2_add(@simd.f64x2_mul(vsb0, x), sz1)
    sz1 = @simd.f64x2_add(@simd.f64x2_sub(@simd.f64x2_mul(vsb1, x), @simd.f64x2_mul(vsa1, sy)), sz2)
    sz2 = @simd.f64x2_sub(@simd.f64x2_mul(vsb2, x), @simd.f64x2_mul(vsa2, sy))
    let hy = @simd.f64x2_add(@simd.f64x2_mul(vhb0, sy), hz1)
    hz1 = @simd.f64x2_add(@simd.f64x2_sub(@simd.f64x2_mul(vhb1, sy), @simd.f64x2_mul(vha1, hy)), hz2)
    hz2 = @simd.f64x2_sub(@simd.f64x2_mul(vhb2, sy), @simd.f64x2_mul(vha2, hy))
    e_acc = @simd.f64x2_add(e_acc, @simd.f64x2_mul(hy, hy))
  }
  let energy = @simd.f64x2_extract_lane(e_acc, 0) + @simd.f64x2_extract_lane(e_acc, 1)
  (
    energy,
    @simd.f64x2_extract_lane(sz1, 0),
    @simd.f64x2_extract_lane(sz2, 0),
    @simd.f64x2_extract_lane(hz1, 0),
    @simd.f64x2_extract_lane(hz2, 0),
    @simd.f64x2_extract_lane(sz1, 1),
    @simd.f64x2_extract_lane(sz2, 1),
    @simd.f64x2_extract_lane(hz1, 1),
    @simd.f64x2_extract_lane(hz2, 1),
  )
}
