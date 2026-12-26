///|
/// SIMD (`@v128`) versions of HEVC SAO band and edge filters
/// (`libavcodec/h26x/h2656_sao_template.c`), against
/// `libavcodec/x86/hevc/sao.asm` / `sao_10bit.asm` (SSE2 / AVX2).
/// Copyright (C) 2024 Nuo Mi
/// Copyright (C) 2012 - 2013 Guillaume Martres
/// Copyright (c) 2013 Pierre-Edouard LEPERE
/// Copyright (c) 2014 James Almer
///
/// The scalar port is `hevc_sao_apply` in `libavcodec/hevc_sao.mbt`.
/// Works identically across 8-, 10-, and 12-bit planes (`Array[Int32]`)
/// with `i32x4` arithmetic and branchless sign comparison
/// `cmp(v, n) = lt_s(v, n) - gt_s(v, n)`.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn hsv_load4(a : Array[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn hsv_store4(a : Array[Int32], at : Int32, v : V128) -> Unit {
  a[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
/// HEVC SAO band filter: `dst[i] = clip(src[i] + table[(src[i] >> shift) & 31], 0, max)`.
#cfg(any(target="native", target="wasm"))
pub fn hevc_sao_band_v128(
  dst : Array[Int32],
  src : Array[Int32],
  stride : Int32,
  x0 : Int32,
  y0 : Int32,
  width : Int32,
  height : Int32,
  table : Array[Int32],
  band_shift : Int32,
  max_val : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(max_val.reinterpret_as_uint())
  let mask31 = @simd.i32x4_splat(31U)
  for y in 0..<height {
    let row = (y0 + y) * stride + x0
    let mut x = 0
    while x + 4 <= width {
      let v = hsv_load4(src, row + x)
      let bi = @simd.v128_and_(@simd.i32x4_shr_s(v, band_shift), mask31)
      let o = @simd.i32x4_const(
        table[@simd.i32x4_extract_lane(bi, 0).reinterpret_as_int()].reinterpret_as_uint(),
        table[@simd.i32x4_extract_lane(bi, 1).reinterpret_as_int()].reinterpret_as_uint(),
        table[@simd.i32x4_extract_lane(bi, 2).reinterpret_as_int()].reinterpret_as_uint(),
        table[@simd.i32x4_extract_lane(bi, 3).reinterpret_as_int()].reinterpret_as_uint(),
      )
      let r = @simd.i32x4_max_s(@simd.i32x4_min_s(@simd.i32x4_add(v, o), hi), zero)
      hsv_store4(dst, row + x, r)
      x = x + 4
    }
    while x < width {
      let v = src[row + x]
      let mut s = v + table[(v >> band_shift) & 31]
      if s < 0 {
        s = 0
      } else if s > max_val {
        s = max_val
      }
      dst[row + x] = s
      x = x + 1
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn hsv_edge_idx(d : Int32) -> Int32 {
  // edge_idx = [1, 2, 0, 3, 4] indexed by (2 + d0 + d1)
  match d {
    0 => 1
    1 => 2
    2 => 0
    3 => 3
    _ => 4
  }
}

///|
/// HEVC SAO edge filter across a CTB for one of the 4 EO directions.
#cfg(any(target="native", target="wasm"))
pub fn hevc_sao_edge_v128(
  dst : Array[Int32],
  src : Array[Int32],
  stride : Int32,
  pw : Int32,
  ph : Int32,
  x0 : Int32,
  y0 : Int32,
  width : Int32,
  height : Int32,
  dx0 : Int32,
  dy0 : Int32,
  dx1 : Int32,
  dy1 : Int32,
  offset_val : Array[Int32],
  off_base : Int32,
  max_val : Int32,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let hi = @simd.i32x4_splat(max_val.reinterpret_as_uint())
  let two = @simd.i32x4_splat(2U)
  let off0 = dy0 * stride + dx0
  let off1 = dy1 * stride + dx1
  for y in 0..<height {
    let pyi = y0 + y
    let ny0 = pyi + dy0
    let ny1 = pyi + dy1
    let y_in = ny0 >= 0 && ny0 < ph && ny1 >= 0 && ny1 < ph
    let row = pyi * stride + x0
    if !y_in {
      for x in 0..<width {
        let px = x0 + x
        let idx = row + x
        let v = src[idx]
        let nx0 = px + dx0
        let n0 = if nx0 < 0 || nx0 >= pw || ny0 < 0 || ny0 >= ph {
          v
        } else {
          src[ny0 * stride + nx0]
        }
        let nx1 = px + dx1
        let n1 = if nx1 < 0 || nx1 >= pw || ny1 < 0 || ny1 >= ph {
          v
        } else {
          src[ny1 * stride + nx1]
        }
        let d0 = if v > n0 { 1 } else if v < n0 { -1 } else { 0 }
        let d1 = if v > n1 { 1 } else if v < n1 { -1 } else { 0 }
        let mut s = v + offset_val[off_base + hsv_edge_idx(2 + d0 + d1)]
        if s < 0 {
          s = 0
        } else if s > max_val {
          s = max_val
        }
        dst[idx] = s
      }
      continue
    }
    // Determine interior x range [x_lo, x_hi) where both neighbors are in bounds
    let mut x_lo = 0
    if x0 + dx0 < 0 || x0 + dx1 < 0 {
      x_lo = 1
    }
    let mut x_hi = width
    if x0 + width - 1 + dx0 >= pw || x0 + width - 1 + dx1 >= pw {
      x_hi = width - 1
    }
    if x_lo > x_hi {
      x_lo = x_hi
    }
    let mut x = 0
    while x < x_lo {
      let px = x0 + x
      let idx = row + x
      let v = src[idx]
      let nx0 = px + dx0
      let n0 = if nx0 < 0 || nx0 >= pw { v } else { src[idx + off0] }
      let nx1 = px + dx1
      let n1 = if nx1 < 0 || nx1 >= pw { v } else { src[idx + off1] }
      let d0 = if v > n0 { 1 } else if v < n0 { -1 } else { 0 }
      let d1 = if v > n1 { 1 } else if v < n1 { -1 } else { 0 }
      let mut s = v + offset_val[off_base + hsv_edge_idx(2 + d0 + d1)]
      if s < 0 { s = 0 } else if s > max_val { s = max_val }
      dst[idx] = s
      x = x + 1
    }
    while x + 4 <= x_hi {
      let idx = row + x
      let v = hsv_load4(src, idx)
      let n0 = hsv_load4(src, idx + off0)
      let n1 = hsv_load4(src, idx + off1)
      // cmp(v, n) = lt_s(v, n) - gt_s(v, n) in {-1, 0, +1}
      let d0 = @simd.i32x4_sub(@simd.i32x4_lt_s(v, n0), @simd.i32x4_gt_s(v, n0))
      let d1 = @simd.i32x4_sub(@simd.i32x4_lt_s(v, n1), @simd.i32x4_gt_s(v, n1))
      let cls = @simd.i32x4_add(two, @simd.i32x4_add(d0, d1))
      let o = @simd.i32x4_const(
        offset_val[off_base + hsv_edge_idx(@simd.i32x4_extract_lane(cls, 0).reinterpret_as_int())].reinterpret_as_uint(),
        offset_val[off_base + hsv_edge_idx(@simd.i32x4_extract_lane(cls, 1).reinterpret_as_int())].reinterpret_as_uint(),
        offset_val[off_base + hsv_edge_idx(@simd.i32x4_extract_lane(cls, 2).reinterpret_as_int())].reinterpret_as_uint(),
        offset_val[off_base + hsv_edge_idx(@simd.i32x4_extract_lane(cls, 3).reinterpret_as_int())].reinterpret_as_uint(),
      )
      let r = @simd.i32x4_max_s(@simd.i32x4_min_s(@simd.i32x4_add(v, o), hi), zero)
      hsv_store4(dst, idx, r)
      x = x + 4
    }
    while x < width {
      let px = x0 + x
      let idx = row + x
      let v = src[idx]
      let nx0 = px + dx0
      let n0 = if nx0 < 0 || nx0 >= pw { v } else { src[idx + off0] }
      let nx1 = px + dx1
      let n1 = if nx1 < 0 || nx1 >= pw { v } else { src[idx + off1] }
      let d0 = if v > n0 { 1 } else if v < n0 { -1 } else { 0 }
      let d1 = if v > n1 { 1 } else if v < n1 { -1 } else { 0 }
      let mut s = v + offset_val[off_base + hsv_edge_idx(2 + d0 + d1)]
      if s < 0 { s = 0 } else if s > max_val { s = max_val }
      dst[idx] = s
      x = x + 1
    }
  }
}
