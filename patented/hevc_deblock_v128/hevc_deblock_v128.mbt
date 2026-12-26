///|
/// SIMD (`@v128`) versions of HEVC deblocking luma and chroma edge filters
/// (`libavcodec/h26x/h2656_deblock_template.c`), against
/// `libavcodec/x86/hevc/deblock.asm` (SSE2 / AVX2).
/// Copyright (C) 2024 Nuo Mi
/// Copyright (C) 2012 - 2013 Guillaume Martres
/// Copyright (C) 2013 VTT
///
/// The scalar port is `hevc_luma_group` and `hevc_deblock_chroma` in
/// `libavcodec/hevc_deblock.mbt`. Each 4-line edge group packs its 4
/// parallel lines (`d = 0..3`) into one `i32x4` vector, covering 8-, 10-,
/// and 12-bit planes bit-identically.
///
/// Gated to `native`/`wasm`; other targets keep the scalar loops.

///|
#cfg(any(target="native", target="wasm"))
fn hdv_gather4(a : Array[Int32], base : Int32, yp : Int32) -> V128 {
  @simd.i32x4_const(
    a[base].reinterpret_as_uint(),
    a[base + yp].reinterpret_as_uint(),
    a[base + 2 * yp].reinterpret_as_uint(),
    a[base + 3 * yp].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn hdv_scatter4(a : Array[Int32], base : Int32, yp : Int32, v : V128) -> Unit {
  a[base] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  a[base + yp] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  a[base + 2 * yp] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  a[base + 3 * yp] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn hdv_clip(v : V128, lo : V128, hi : V128) -> V128 {
  @simd.i32x4_max_s(@simd.i32x4_min_s(v, hi), lo)
}

///|
#cfg(any(target="native", target="wasm"))
fn hdv_abs(v : Int32) -> Int32 {
  if v < 0 { -v } else { v }
}

///|
/// HEVC 4-line luma edge deblock (`hevc_luma_group`).
#cfg(any(target="native", target="wasm"))
pub fn hevc_luma_group_v128(
  plane : Array[Int32],
  base : Int32,
  xp : Int32,
  yp : Int32,
  beta : Int32,
  tc : Int32,
  max_val : Int32,
) -> Unit {
  let p3 = plane[base - 4 * xp]
  let p2 = plane[base - 3 * xp]
  let p1 = plane[base - 2 * xp]
  let p0 = plane[base - xp]
  let q0 = plane[base]
  let q1 = plane[base + xp]
  let q2 = plane[base + 2 * xp]
  let q3 = plane[base + 3 * xp]
  let dp0 = hdv_abs(p2 - 2 * p1 + p0)
  let dq0 = hdv_abs(q2 - 2 * q1 + q0)
  let dp3 = hdv_abs(
    plane[base - 3 * xp + 3 * yp] -
    2 * plane[base - 2 * xp + 3 * yp] +
    plane[base - 1 * xp + 3 * yp],
  )
  let dq3 = hdv_abs(
    plane[base + 2 * xp + 3 * yp] -
    2 * plane[base + xp + 3 * yp] +
    plane[base + 3 * yp],
  )
  let d0 = dp0 + dq0
  let d3 = dp3 + dq3
  if d0 + d3 >= beta {
    return
  }
  let beta_3 = beta >> 3
  let beta_2 = beta >> 2
  let tc25 = (tc * 5 + 1) >> 1
  let tp3 = plane[base - 4 * xp + 3 * yp]
  let tp0 = plane[base - 1 * xp + 3 * yp]
  let tq0 = plane[base + 3 * yp]
  let tq3 = plane[base + 3 * xp + 3 * yp]
  let strong = hdv_abs(p3 - p0) + hdv_abs(q3 - q0) < beta_3 &&
    hdv_abs(p0 - q0) < tc25 &&
    hdv_abs(tp3 - tp0) + hdv_abs(tq3 - tq0) < beta_3 &&
    hdv_abs(tp0 - tq0) < tc25 &&
    d0 << 1 < beta_2 &&
    d3 << 1 < beta_2
  let zero = @simd.i32x4_splat(0U)
  let vmax = @simd.i32x4_splat(max_val.reinterpret_as_uint())
  let vp2 = hdv_gather4(plane, base - 3 * xp, yp)
  let vp1 = hdv_gather4(plane, base - 2 * xp, yp)
  let vp0 = hdv_gather4(plane, base - xp, yp)
  let vq0 = hdv_gather4(plane, base, yp)
  let vq1 = hdv_gather4(plane, base + xp, yp)
  let vq2 = hdv_gather4(plane, base + 2 * xp, yp)
  if strong {
    let vp3 = hdv_gather4(plane, base - 4 * xp, yp)
    let vq3 = hdv_gather4(plane, base + 3 * xp, yp)
    let tc2 = tc << 1
    let vtc2 = @simd.i32x4_splat(tc2.reinterpret_as_uint())
    let vntc2 = @simd.i32x4_splat((0 - tc2).reinterpret_as_uint())
    let v2 = @simd.i32x4_splat(2U)
    let v4 = @simd.i32x4_splat(4U)
    let v3 = @simd.i32x4_splat(3U)
    // p0 = clip(p0 + clip(((p2 + 2*p1 + 2*p0 + 2*q0 + q1 + 4) >> 3) - p0, -2tc, 2tc))
    let sp0 = @simd.i32x4_add(
      @simd.i32x4_add(vp2, @simd.i32x4_shl(@simd.i32x4_add(@simd.i32x4_add(vp1, vp0), vq0), 1)),
      @simd.i32x4_add(vq1, v4),
    )
    let np0 = hdv_clip(
      @simd.i32x4_add(vp0, hdv_clip(@simd.i32x4_sub(@simd.i32x4_shr_s(sp0, 3), vp0), vntc2, vtc2)),
      zero, vmax,
    )
    // p1 = clip(p1 + clip(((p2 + p1 + p0 + q0 + 2) >> 2) - p1, -2tc, 2tc))
    let sp1 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(vp2, vp1), @simd.i32x4_add(vp0, vq0)),
      v2,
    )
    let np1 = hdv_clip(
      @simd.i32x4_add(vp1, hdv_clip(@simd.i32x4_sub(@simd.i32x4_shr_s(sp1, 2), vp1), vntc2, vtc2)),
      zero, vmax,
    )
    // p2 = clip(p2 + clip(((2*p3 + 3*p2 + p1 + p0 + q0 + 4) >> 3) - p2, -2tc, 2tc))
    let sp2 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_shl(vp3, 1), @simd.i32x4_mul(vp2, v3)),
      @simd.i32x4_add(@simd.i32x4_add(vp1, vp0), @simd.i32x4_add(vq0, v4)),
    )
    let np2 = hdv_clip(
      @simd.i32x4_add(vp2, hdv_clip(@simd.i32x4_sub(@simd.i32x4_shr_s(sp2, 3), vp2), vntc2, vtc2)),
      zero, vmax,
    )
    // q0 = clip(q0 + clip(((p1 + 2*p0 + 2*q0 + 2*q1 + q2 + 4) >> 3) - q0, -2tc, 2tc))
    let sq0 = @simd.i32x4_add(
      @simd.i32x4_add(vp1, @simd.i32x4_shl(@simd.i32x4_add(@simd.i32x4_add(vp0, vq0), vq1), 1)),
      @simd.i32x4_add(vq2, v4),
    )
    let nq0 = hdv_clip(
      @simd.i32x4_add(vq0, hdv_clip(@simd.i32x4_sub(@simd.i32x4_shr_s(sq0, 3), vq0), vntc2, vtc2)),
      zero, vmax,
    )
    // q1 = clip(q1 + clip(((p0 + q0 + q1 + q2 + 2) >> 2) - q1, -2tc, 2tc))
    let sq1 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(vp0, vq0), @simd.i32x4_add(vq1, vq2)),
      v2,
    )
    let nq1 = hdv_clip(
      @simd.i32x4_add(vq1, hdv_clip(@simd.i32x4_sub(@simd.i32x4_shr_s(sq1, 2), vq1), vntc2, vtc2)),
      zero, vmax,
    )
    // q2 = clip(q2 + clip(((2*q3 + 3*q2 + q1 + q0 + p0 + 4) >> 3) - q2, -2tc, 2tc))
    let sq2 = @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_shl(vq3, 1), @simd.i32x4_mul(vq2, v3)),
      @simd.i32x4_add(@simd.i32x4_add(vq1, vq0), @simd.i32x4_add(vp0, v4)),
    )
    let nq2 = hdv_clip(
      @simd.i32x4_add(vq2, hdv_clip(@simd.i32x4_sub(@simd.i32x4_shr_s(sq2, 3), vq2), vntc2, vtc2)),
      zero, vmax,
    )
    hdv_scatter4(plane, base - xp, yp, np0)
    hdv_scatter4(plane, base - 2 * xp, yp, np1)
    hdv_scatter4(plane, base - 3 * xp, yp, np2)
    hdv_scatter4(plane, base, yp, nq0)
    hdv_scatter4(plane, base + xp, yp, nq1)
    hdv_scatter4(plane, base + 2 * xp, yp, nq2)
  } else {
    let nd_p = if dp0 + dp3 < (beta + (beta >> 1)) >> 3 { 2 } else { 1 }
    let nd_q = if dq0 + dq3 < (beta + (beta >> 1)) >> 3 { 2 } else { 1 }
    let tc_2 = tc >> 1
    let v9 = @simd.i32x4_splat(9U)
    let v3 = @simd.i32x4_splat(3U)
    let v8 = @simd.i32x4_splat(8U)
    let v1 = @simd.i32x4_splat(1U)
    let vtc = @simd.i32x4_splat(tc.reinterpret_as_uint())
    let vntc = @simd.i32x4_splat((0 - tc).reinterpret_as_uint())
    let vtc10 = @simd.i32x4_splat((10 * tc).reinterpret_as_uint())
    let raw = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(
          @simd.i32x4_mul(v9, @simd.i32x4_sub(vq0, vp0)),
          @simd.i32x4_mul(v3, @simd.i32x4_sub(vq1, vp1)),
        ),
        v8,
      ),
      4,
    )
    let active = @simd.i32x4_lt_s(@simd.i32x4_abs(raw), vtc10)
    let delta0 = hdv_clip(raw, vntc, vtc)
    let np0 = @simd.v128_bitselect(hdv_clip(@simd.i32x4_add(vp0, delta0), zero, vmax), vp0, active)
    let nq0 = @simd.v128_bitselect(hdv_clip(@simd.i32x4_sub(vq0, delta0), zero, vmax), vq0, active)
    hdv_scatter4(plane, base - xp, yp, np0)
    hdv_scatter4(plane, base, yp, nq0)
    if nd_p > 1 || nd_q > 1 {
      let vtc2 = @simd.i32x4_splat(tc_2.reinterpret_as_uint())
      let vntc2 = @simd.i32x4_splat((0 - tc_2).reinterpret_as_uint())
      if nd_p > 1 {
        let dp1 = hdv_clip(
          @simd.i32x4_shr_s(
            @simd.i32x4_add(
              @simd.i32x4_sub(@simd.i32x4_shr_s(@simd.i32x4_add(@simd.i32x4_add(vp2, vp0), v1), 1), vp1),
              delta0,
            ),
            1,
          ),
          vntc2, vtc2,
        )
        let np1 = @simd.v128_bitselect(hdv_clip(@simd.i32x4_add(vp1, dp1), zero, vmax), vp1, active)
        hdv_scatter4(plane, base - 2 * xp, yp, np1)
      }
      if nd_q > 1 {
        let dq1 = hdv_clip(
          @simd.i32x4_shr_s(
            @simd.i32x4_sub(
              @simd.i32x4_sub(@simd.i32x4_shr_s(@simd.i32x4_add(@simd.i32x4_add(vq2, vq0), v1), 1), vq1),
              delta0,
            ),
            1,
          ),
          vntc2, vtc2,
        )
        let nq1 = @simd.v128_bitselect(hdv_clip(@simd.i32x4_add(vq1, dq1), zero, vmax), vq1, active)
        hdv_scatter4(plane, base + xp, yp, nq1)
      }
    }
  }
}

///|
/// HEVC 4-line chroma edge deblock (`hevc_deblock_chroma` single group).
#cfg(any(target="native", target="wasm"))
pub fn hevc_chroma_group_v128(
  plane : Array[Int32],
  group : Int32,
  xp : Int32,
  yp : Int32,
  tc : Int32,
  max_val : Int32,
  no_p : Bool,
  no_q : Bool,
) -> Unit {
  let zero = @simd.i32x4_splat(0U)
  let vmax = @simd.i32x4_splat(max_val.reinterpret_as_uint())
  let vtc = @simd.i32x4_splat(tc.reinterpret_as_uint())
  let vntc = @simd.i32x4_splat((0 - tc).reinterpret_as_uint())
  let v4 = @simd.i32x4_splat(4U)
  let vp1 = hdv_gather4(plane, group - 2 * xp, yp)
  let vp0 = hdv_gather4(plane, group - xp, yp)
  let vq0 = hdv_gather4(plane, group, yp)
  let vq1 = hdv_gather4(plane, group + xp, yp)
  let delta0 = hdv_clip(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(
          @simd.i32x4_add(@simd.i32x4_shl(@simd.i32x4_sub(vq0, vp0), 2), vp1),
          vq1,
        ),
        v4,
      ),
      3,
    ),
    vntc, vtc,
  )
  if !no_p {
    hdv_scatter4(plane, group - xp, yp, hdv_clip(@simd.i32x4_add(vp0, delta0), zero, vmax))
  }
  if !no_q {
    hdv_scatter4(plane, group, yp, hdv_clip(@simd.i32x4_sub(vq0, delta0), zero, vmax))
  }
}
