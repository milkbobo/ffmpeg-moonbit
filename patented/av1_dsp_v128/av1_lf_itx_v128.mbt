///|
/// SIMD (`@v128`) kernels for AV1 loop filter (`av1_lf_filter_v128`, against
/// dav1d `src/x86/loopfilter.asm`) and AV1 inverse transforms (DC-only,
/// row shift/clip, residual add, 4x4 WHT_WHT, and 4-column-parallel 1D
/// DCT4 / DCT8 / ADST4 / Identity, against dav1d `src/x86/itx.asm`).
/// Copyright © 2018, VideoLAN and dav1d authors
/// Copyright © 2018, Two Orioles, LLC
/// Copyright © 2018-2019, VideoLAN and dav1d authors
/// Copyright © 2018-2019, Two Orioles, LLC
/// dav1d is BSD-2-Clause; this port keeps the same algorithm with LGPL-2.1-or-later packaging. See LICENSE.md.
///
/// Bit-exact against `libavcodec/av1_lf.mbt` and `libavcodec/av1_itx.mbt`.
/// Gated to `native`/`wasm`.

///|
#cfg(any(target="native", target="wasm"))
fn av1v_lf_gather(
  dst : FixedArray[Int32],
  off : Int32,
  stridea : Int32,
  strideb : Int32,
  tap : Int32,
) -> V128 {
  let b = off + tap * strideb
  @simd.i32x4_const(
    dst[b].reinterpret_as_uint(),
    dst[b + stridea].reinterpret_as_uint(),
    dst[b + 2 * stridea].reinterpret_as_uint(),
    dst[b + 3 * stridea].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_lf_scatter(
  dst : FixedArray[Int32],
  off : Int32,
  stridea : Int32,
  strideb : Int32,
  tap : Int32,
  v : V128,
) -> Unit {
  let b = off + tap * strideb
  dst[b] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  dst[b + stridea] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  dst[b + 2 * stridea] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  dst[b + 3 * stridea] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_abs_le(a : V128, b : V128, lim : V128) -> V128 {
  @simd.i32x4_le_s(@simd.i32x4_abs(@simd.i32x4_sub(a, b)), lim)
}

///|
/// 14-tap flat filter: 10 single-weight taps + 2 * (d0 + d1 + d2) + 8, >> 4.
#cfg(any(target="native", target="wasm"))
fn av1v_lf_flat14(
  s0 : V128,
  s1 : V128,
  s2 : V128,
  s3 : V128,
  s4 : V128,
  s5 : V128,
  s6 : V128,
  s7 : V128,
  s8 : V128,
  s9 : V128,
  d0 : V128,
  d1 : V128,
  d2 : V128,
) -> V128 {
  let singles = @simd.i32x4_add(
    @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_add(s0, s1), @simd.i32x4_add(s2, s3)),
      @simd.i32x4_add(@simd.i32x4_add(s4, s5), @simd.i32x4_add(s6, s7)),
    ),
    @simd.i32x4_add(@simd.i32x4_add(s8, s9), @simd.i32x4_splat(8U)),
  )
  let doubles = @simd.i32x4_shl(@simd.i32x4_add(@simd.i32x4_add(d0, d1), d2), 1)
  @simd.i32x4_shr_s(@simd.i32x4_add(singles, doubles), 4)
}

///|
/// `loop_filter` over 4 parallel lines in `i32x4`, bit-exact against
/// `libavcodec/av1_lf.mbt:av1_lf_filter`.
#cfg(any(target="native", target="wasm"))
pub fn av1_lf_filter_v128(
  dst : FixedArray[Int32],
  off : Int32,
  stridea : Int32,
  strideb : Int32,
  wd : Int32,
  bpc : Int32,
  e_in : Int32,
  i_in : Int32,
  h_in : Int32,
) -> Unit {
  let bd8 = bpc - 8
  let f_add = 1 << bd8
  let ve = @simd.i32x4_splat((e_in << bd8).reinterpret_as_uint())
  let vi = @simd.i32x4_splat((i_in << bd8).reinterpret_as_uint())
  let vh = @simd.i32x4_splat((h_in << bd8).reinterpret_as_uint())
  let vf = @simd.i32x4_splat(f_add.reinterpret_as_uint())
  let zero = @simd.i32x4_splat(0U)

  let p1 = av1v_lf_gather(dst, off, stridea, strideb, -2)
  let p0 = av1v_lf_gather(dst, off, stridea, strideb, -1)
  let q0 = av1v_lf_gather(dst, off, stridea, strideb, 0)
  let q1 = av1v_lf_gather(dst, off, stridea, strideb, 1)

  let mut fm = @simd.v128_and_(
    @simd.v128_and_(av1v_abs_le(p1, p0, vi), av1v_abs_le(q1, q0, vi)),
    @simd.i32x4_le_s(
      @simd.i32x4_add(
        @simd.i32x4_shl(@simd.i32x4_abs(@simd.i32x4_sub(p0, q0)), 1),
        @simd.i32x4_shr_s(@simd.i32x4_abs(@simd.i32x4_sub(p1, q1)), 1),
      ),
      ve,
    ),
  )
  let mut p2 = zero
  let mut q2 = zero
  let mut p3 = zero
  let mut q3 = zero
  if wd > 4 {
    p2 = av1v_lf_gather(dst, off, stridea, strideb, -3)
    q2 = av1v_lf_gather(dst, off, stridea, strideb, 2)
    fm = @simd.v128_and_(
      fm,
      @simd.v128_and_(av1v_abs_le(p2, p1, vi), av1v_abs_le(q2, q1, vi)),
    )
    if wd > 6 {
      p3 = av1v_lf_gather(dst, off, stridea, strideb, -4)
      q3 = av1v_lf_gather(dst, off, stridea, strideb, 3)
      fm = @simd.v128_and_(
        fm,
        @simd.v128_and_(av1v_abs_le(p3, p2, vi), av1v_abs_le(q3, q2, vi)),
      )
    }
  }
  if @simd.i32x4_bitmask(fm) == 0 {
    return
  }

  let mut p4 = zero
  let mut p5 = zero
  let mut p6 = zero
  let mut q4 = zero
  let mut q5 = zero
  let mut q6 = zero
  let mut flat8out = zero
  if wd >= 16 {
    p6 = av1v_lf_gather(dst, off, stridea, strideb, -7)
    p5 = av1v_lf_gather(dst, off, stridea, strideb, -6)
    p4 = av1v_lf_gather(dst, off, stridea, strideb, -5)
    q4 = av1v_lf_gather(dst, off, stridea, strideb, 4)
    q5 = av1v_lf_gather(dst, off, stridea, strideb, 5)
    q6 = av1v_lf_gather(dst, off, stridea, strideb, 6)
    flat8out = @simd.v128_and_(
      @simd.v128_and_(
        @simd.v128_and_(av1v_abs_le(p6, p0, vf), av1v_abs_le(p5, p0, vf)),
        av1v_abs_le(p4, p0, vf),
      ),
      @simd.v128_and_(
        @simd.v128_and_(av1v_abs_le(q4, q0, vf), av1v_abs_le(q5, q0, vf)),
        av1v_abs_le(q6, q0, vf),
      ),
    )
  }
  let mut flat8in = zero
  if wd >= 6 {
    flat8in = @simd.v128_and_(
      @simd.v128_and_(av1v_abs_le(p2, p0, vf), av1v_abs_le(p1, p0, vf)),
      @simd.v128_and_(av1v_abs_le(q1, q0, vf), av1v_abs_le(q2, q0, vf)),
    )
  }
  if wd >= 8 {
    flat8in = @simd.v128_and_(
      flat8in,
      @simd.v128_and_(av1v_abs_le(p3, p0, vf), av1v_abs_le(q3, q0, vf)),
    )
  }

  let m16 = if wd >= 16 {
    @simd.v128_and_(fm, @simd.v128_and_(flat8out, flat8in))
  } else {
    zero
  }
  let fm_not16 = @simd.v128_andnot(fm, m16)
  let m8 = if wd >= 8 { @simd.v128_and_(fm_not16, flat8in) } else { zero }
  let m6 = if wd == 6 { @simd.v128_and_(fm, flat8in) } else { zero }
  let m4 = @simd.v128_andnot(fm_not16, @simd.v128_or_(m8, m6))

  let mut op5 = p5
  let mut op4 = p4
  let mut op3 = p3
  let mut op2 = p2
  let mut op1 = p1
  let mut op0 = p0
  let mut oq0 = q0
  let mut oq1 = q1
  let mut oq2 = q2
  let mut oq3 = q3
  let mut oq4 = q4
  let mut oq5 = q5

  if @simd.i32x4_bitmask(m4) != 0 {
    let hev = @simd.v128_or_(
      @simd.i32x4_gt_s(@simd.i32x4_abs(@simd.i32x4_sub(p1, p0)), vh),
      @simd.i32x4_gt_s(@simd.i32x4_abs(@simd.i32x4_sub(q1, q0)), vh),
    )
    let lim = 128 << bd8
    let vmlim = @simd.i32x4_splat((-lim).reinterpret_as_uint())
    let vplim = @simd.i32x4_splat((lim - 1).reinterpret_as_uint())
    let v3 = @simd.i32x4_splat(3U)
    let v4 = @simd.i32x4_splat(4U)
    let vmax = @simd.i32x4_splat(((1 << bpc) - 1).reinterpret_as_uint())
    let base3 = @simd.i32x4_mul(v3, @simd.i32x4_sub(q0, p0))
    let f_p1q1 = @simd.i32x4_min_s(
      @simd.i32x4_max_s(@simd.i32x4_sub(p1, q1), vmlim),
      vplim,
    )
    let f_raw = @simd.v128_bitselect(@simd.i32x4_add(base3, f_p1q1), base3, hev)
    let f = @simd.i32x4_min_s(@simd.i32x4_max_s(f_raw, vmlim), vplim)
    let f1 = @simd.i32x4_shr_s(
      @simd.i32x4_min_s(@simd.i32x4_add(f, v4), vplim),
      3,
    )
    let f2 = @simd.i32x4_shr_s(
      @simd.i32x4_min_s(@simd.i32x4_add(f, v3), vplim),
      3,
    )
    let f3 = @simd.i32x4_shr_s(@simd.i32x4_add(f1, @simd.i32x4_splat(1U)), 1)
    let clip = fn(v : V128) -> V128 {
      @simd.i32x4_min_s(@simd.i32x4_max_s(v, zero), vmax)
    }
    let m4_nhev = @simd.v128_andnot(m4, hev)
    op0 = @simd.v128_bitselect(clip(@simd.i32x4_add(p0, f2)), op0, m4)
    oq0 = @simd.v128_bitselect(clip(@simd.i32x4_sub(q0, f1)), oq0, m4)
    op1 = @simd.v128_bitselect(clip(@simd.i32x4_add(p1, f3)), op1, m4_nhev)
    oq1 = @simd.v128_bitselect(clip(@simd.i32x4_sub(q1, f3)), oq1, m4_nhev)
  }
  if @simd.i32x4_bitmask(m6) != 0 {
    let v4 = @simd.i32x4_splat(4U)
    let dbl = fn(a : V128, b : V128, c : V128) -> V128 {
      @simd.i32x4_shl(@simd.i32x4_add(@simd.i32x4_add(a, b), c), 1)
    }
    let np1 = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_add(p2, q0), v4),
        dbl(p2, p1, p0),
      ),
      3,
    )
    let np0 = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_add(p2, q1), v4),
        dbl(p1, p0, q0),
      ),
      3,
    )
    let nq0 = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_add(p1, q2), v4),
        dbl(p0, q0, q1),
      ),
      3,
    )
    let nq1 = @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_add(p0, q2), v4),
        dbl(q0, q1, q2),
      ),
      3,
    )
    op1 = @simd.v128_bitselect(np1, op1, m6)
    op0 = @simd.v128_bitselect(np0, op0, m6)
    oq0 = @simd.v128_bitselect(nq0, oq0, m6)
    oq1 = @simd.v128_bitselect(nq1, oq1, m6)
  }
  if @simd.i32x4_bitmask(m8) != 0 {
    let v4 = @simd.i32x4_splat(4U)
    let f8 = fn(
      a : V128,
      b : V128,
      c : V128,
      d : V128,
      e : V128,
      g : V128,
      h : V128,
    ) -> V128 {
      @simd.i32x4_shr_s(
        @simd.i32x4_add(
          @simd.i32x4_add(@simd.i32x4_add(a, b), @simd.i32x4_add(c, d)),
          @simd.i32x4_add(@simd.i32x4_add(e, g), @simd.i32x4_add(h, v4)),
        ),
        3,
      )
    }
    let np2 = f8(p3, p3, p3, @simd.i32x4_shl(p2, 1), p1, p0, q0)
    let np1 = f8(p3, p3, p2, @simd.i32x4_shl(p1, 1), p0, q0, q1)
    let np0 = f8(p3, p2, p1, @simd.i32x4_shl(p0, 1), q0, q1, q2)
    let nq0 = f8(p2, p1, p0, @simd.i32x4_shl(q0, 1), q1, q2, q3)
    let nq1 = f8(p1, p0, q0, @simd.i32x4_shl(q1, 1), q2, q3, q3)
    let nq2 = f8(p0, q0, q1, @simd.i32x4_shl(q2, 1), q3, q3, q3)
    op2 = @simd.v128_bitselect(np2, op2, m8)
    op1 = @simd.v128_bitselect(np1, op1, m8)
    op0 = @simd.v128_bitselect(np0, op0, m8)
    oq0 = @simd.v128_bitselect(nq0, oq0, m8)
    oq1 = @simd.v128_bitselect(nq1, oq1, m8)
    oq2 = @simd.v128_bitselect(nq2, oq2, m8)
  }
  if @simd.i32x4_bitmask(m16) != 0 {
    op5 = @simd.v128_bitselect(
      av1v_lf_flat14(p6, p6, p6, p6, p6, p3, p2, p1, p0, q0, p6, p5, p4),
      op5,
      m16,
    )
    op4 = @simd.v128_bitselect(
      av1v_lf_flat14(p6, p6, p6, p6, p6, p2, p1, p0, q0, q1, p5, p4, p3),
      op4,
      m16,
    )
    op3 = @simd.v128_bitselect(
      av1v_lf_flat14(p6, p6, p6, p6, p5, p1, p0, q0, q1, q2, p4, p3, p2),
      op3,
      m16,
    )
    op2 = @simd.v128_bitselect(
      av1v_lf_flat14(p6, p6, p6, p5, p4, p0, q0, q1, q2, q3, p3, p2, p1),
      op2,
      m16,
    )
    op1 = @simd.v128_bitselect(
      av1v_lf_flat14(p6, p6, p5, p4, p3, q0, q1, q2, q3, q4, p2, p1, p0),
      op1,
      m16,
    )
    op0 = @simd.v128_bitselect(
      av1v_lf_flat14(p6, p5, p4, p3, p2, q1, q2, q3, q4, q5, p1, p0, q0),
      op0,
      m16,
    )
    oq0 = @simd.v128_bitselect(
      av1v_lf_flat14(p5, p4, p3, p2, p1, q2, q3, q4, q5, q6, p0, q0, q1),
      oq0,
      m16,
    )
    oq1 = @simd.v128_bitselect(
      av1v_lf_flat14(p4, p3, p2, p1, p0, q3, q4, q5, q6, q6, q0, q1, q2),
      oq1,
      m16,
    )
    oq2 = @simd.v128_bitselect(
      av1v_lf_flat14(p3, p2, p1, p0, q0, q4, q5, q6, q6, q6, q1, q2, q3),
      oq2,
      m16,
    )
    oq3 = @simd.v128_bitselect(
      av1v_lf_flat14(p2, p1, p0, q0, q1, q5, q6, q6, q6, q6, q2, q3, q4),
      oq3,
      m16,
    )
    oq4 = @simd.v128_bitselect(
      av1v_lf_flat14(p1, p0, q0, q1, q2, q6, q6, q6, q6, q6, q3, q4, q5),
      oq4,
      m16,
    )
    oq5 = @simd.v128_bitselect(
      av1v_lf_flat14(p0, q0, q1, q2, q3, q6, q6, q6, q6, q6, q4, q5, q6),
      oq5,
      m16,
    )
    av1v_lf_scatter(dst, off, stridea, strideb, -6, op5)
    av1v_lf_scatter(dst, off, stridea, strideb, -5, op4)
    av1v_lf_scatter(dst, off, stridea, strideb, -4, op3)
    av1v_lf_scatter(dst, off, stridea, strideb, 3, oq3)
    av1v_lf_scatter(dst, off, stridea, strideb, 4, oq4)
    av1v_lf_scatter(dst, off, stridea, strideb, 5, oq5)
  }
  if wd >= 8 && (@simd.i32x4_bitmask(m8) != 0 || @simd.i32x4_bitmask(m16) != 0) {
    av1v_lf_scatter(dst, off, stridea, strideb, -3, op2)
    av1v_lf_scatter(dst, off, stridea, strideb, 2, oq2)
  }
  av1v_lf_scatter(dst, off, stridea, strideb, -2, op1)
  av1v_lf_scatter(dst, off, stridea, strideb, -1, op0)
  av1v_lf_scatter(dst, off, stridea, strideb, 0, oq0)
  av1v_lf_scatter(dst, off, stridea, strideb, 1, oq1)
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_itx_dc_add_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  dst_stride : Int32,
  w : Int32,
  h : Int32,
  dc : Int32,
  bd_max : Int32,
) -> Unit {
  let vdc = @simd.i32x4_splat(dc.reinterpret_as_uint())
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(bd_max.reinterpret_as_uint())
  for y in 0..<h {
    let row = dst_off + y * dst_stride
    let mut x = 0
    while x + 4 <= w {
      let v = @simd.i32x4_add(av1v_load4(dst, row + x), vdc)
      av1v_store4(
        dst,
        row + x,
        @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi),
      )
      x += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_itx_row_shift_clip_v128(
  tmp : FixedArray[Int32],
  n : Int32,
  rnd : Int32,
  shift : Int32,
  clip_min : Int32,
  clip_max : Int32,
) -> Unit {
  let vrnd = @simd.i32x4_splat(rnd.reinterpret_as_uint())
  let vlo = @simd.i32x4_splat(clip_min.reinterpret_as_uint())
  let vhi = @simd.i32x4_splat(clip_max.reinterpret_as_uint())
  let mut i = 0
  while i + 4 <= n {
    let v = @simd.i32x4_shr_s(@simd.i32x4_add(av1v_load4(tmp, i), vrnd), shift)
    av1v_store4(tmp, i, @simd.i32x4_min_s(@simd.i32x4_max_s(v, vlo), vhi))
    i += 4
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_itx_add_residual_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  dst_stride : Int32,
  tmp : FixedArray[Int32],
  w : Int32,
  h : Int32,
  bd_max : Int32,
) -> Unit {
  let v8 = @simd.i32x4_splat(8U)
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(bd_max.reinterpret_as_uint())
  let mut t = 0
  for y in 0..<h {
    let row = dst_off + y * dst_stride
    let mut x = 0
    while x + 4 <= w {
      let res = @simd.i32x4_shr_s(@simd.i32x4_add(av1v_load4(tmp, t), v8), 4)
      let v = @simd.i32x4_add(av1v_load4(dst, row + x), res)
      av1v_store4(
        dst,
        row + x,
        @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi),
      )
      x += 4
      t += 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn av1v_wht4_step(
  in0 : V128,
  in1 : V128,
  in2 : V128,
  in3 : V128,
) -> (V128, V128, V128, V128) {
  let t0 = @simd.i32x4_add(in0, in1)
  let t2 = @simd.i32x4_sub(in2, in3)
  let t4 = @simd.i32x4_shr_s(@simd.i32x4_sub(t0, t2), 1)
  let t3 = @simd.i32x4_sub(t4, in3)
  let t1 = @simd.i32x4_sub(t4, in1)
  (@simd.i32x4_sub(t0, t3), t3, t1, @simd.i32x4_add(t2, t1))
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_wht4x4_add_v128(
  dst : FixedArray[Int32],
  dst_off : Int32,
  dst_stride : Int32,
  coeff : FixedArray[Int32],
  bd_max : Int32,
) -> Unit {
  let c0 = @simd.i32x4_shr_s(av1v_load4(coeff, 0), 2)
  let c1 = @simd.i32x4_shr_s(av1v_load4(coeff, 4), 2)
  let c2 = @simd.i32x4_shr_s(av1v_load4(coeff, 8), 2)
  let c3 = @simd.i32x4_shr_s(av1v_load4(coeff, 12), 2)
  for i in 0..<16 {
    coeff[i] = 0
  }
  let (a0, a1, a2, a3) = av1v_wht4_step(c0, c1, c2, c3)
  let r0 = @simd.i32x4_const(
    @simd.i32x4_extract_lane(a0, 0),
    @simd.i32x4_extract_lane(a1, 0),
    @simd.i32x4_extract_lane(a2, 0),
    @simd.i32x4_extract_lane(a3, 0),
  )
  let r1 = @simd.i32x4_const(
    @simd.i32x4_extract_lane(a0, 1),
    @simd.i32x4_extract_lane(a1, 1),
    @simd.i32x4_extract_lane(a2, 1),
    @simd.i32x4_extract_lane(a3, 1),
  )
  let r2 = @simd.i32x4_const(
    @simd.i32x4_extract_lane(a0, 2),
    @simd.i32x4_extract_lane(a1, 2),
    @simd.i32x4_extract_lane(a2, 2),
    @simd.i32x4_extract_lane(a3, 2),
  )
  let r3 = @simd.i32x4_const(
    @simd.i32x4_extract_lane(a0, 3),
    @simd.i32x4_extract_lane(a1, 3),
    @simd.i32x4_extract_lane(a2, 3),
    @simd.i32x4_extract_lane(a3, 3),
  )
  let (o0, o1, o2, o3) = av1v_wht4_step(r0, r1, r2, r3)
  let vzero = @simd.i32x4_splat(0U)
  let vhi = @simd.i32x4_splat(bd_max.reinterpret_as_uint())
  let rows = [o0, o1, o2, o3]
  for y in 0..<4 {
    let p = dst_off + y * dst_stride
    let v = @simd.i32x4_add(av1v_load4(dst, p), rows[y])
    av1v_store4(dst, p, @simd.i32x4_min_s(@simd.i32x4_max_s(v, vzero), vhi))
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_dct4_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
) -> Unit {
  let in0 = av1v_load4(c, base)
  let in1 = av1v_load4(c, base + stride)
  let in2 = av1v_load4(c, base + 2 * stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let v181 = @simd.i32x4_splat(181U)
  let v128 = @simd.i32x4_splat(128U)
  let v1567 = @simd.i32x4_splat(1567U)
  let vm312 = @simd.i32x4_splat((-312).reinterpret_as_uint())
  let v2048 = @simd.i32x4_splat(2048U)
  let vlo = @simd.i32x4_splat(min.reinterpret_as_uint())
  let vhi = @simd.i32x4_splat(max.reinterpret_as_uint())
  let t0 = @simd.i32x4_shr_s(
    @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_add(in0, in2), v181), v128),
    8,
  )
  let t1 = @simd.i32x4_shr_s(
    @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_sub(in0, in2), v181), v128),
    8,
  )
  let t2 = @simd.i32x4_sub(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(
          @simd.i32x4_mul(in1, v1567),
          @simd.i32x4_mul(in3, vm312),
        ),
        v2048,
      ),
      12,
    ),
    in3,
  )
  let t3 = @simd.i32x4_add(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(
          @simd.i32x4_mul(in1, vm312),
          @simd.i32x4_mul(in3, v1567),
        ),
        v2048,
      ),
      12,
    ),
    in1,
  )
  av1v_store4(
    c,
    base,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_add(t0, t3), vlo), vhi),
  )
  av1v_store4(
    c,
    base + stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_add(t1, t2), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 2 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_sub(t1, t2), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 3 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_sub(t0, t3), vlo), vhi),
  )
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_dct8_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
) -> Unit {
  av1_inv_dct4_4col_v128(c, base, stride << 1, min, max)
  let in1 = av1v_load4(c, base + stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let in5 = av1v_load4(c, base + 5 * stride)
  let in7 = av1v_load4(c, base + 7 * stride)
  let vlo = @simd.i32x4_splat(min.reinterpret_as_uint())
  let vhi = @simd.i32x4_splat(max.reinterpret_as_uint())
  let v799 = @simd.i32x4_splat(799U)
  let vm79 = @simd.i32x4_splat((-79).reinterpret_as_uint())
  let v1703 = @simd.i32x4_splat(1703U)
  let v1138 = @simd.i32x4_splat(1138U)
  let v2048 = @simd.i32x4_splat(2048U)
  let v1024 = @simd.i32x4_splat(1024U)
  let v181 = @simd.i32x4_splat(181U)
  let v128 = @simd.i32x4_splat(128U)
  let t4a = @simd.i32x4_sub(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_sub(@simd.i32x4_mul(in1, v799), @simd.i32x4_mul(in7, vm79)),
        v2048,
      ),
      12,
    ),
    in7,
  )
  let t5a = @simd.i32x4_shr_s(
    @simd.i32x4_add(
      @simd.i32x4_sub(@simd.i32x4_mul(in5, v1703), @simd.i32x4_mul(in3, v1138)),
      v1024,
    ),
    11,
  )
  let t6a = @simd.i32x4_shr_s(
    @simd.i32x4_add(
      @simd.i32x4_add(@simd.i32x4_mul(in5, v1138), @simd.i32x4_mul(in3, v1703)),
      v1024,
    ),
    11,
  )
  let t7a = @simd.i32x4_add(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_mul(in1, vm79), @simd.i32x4_mul(in7, v799)),
        v2048,
      ),
      12,
    ),
    in1,
  )
  let t4 = @simd.i32x4_min_s(
    @simd.i32x4_max_s(@simd.i32x4_add(t4a, t5a), vlo),
    vhi,
  )
  let t5a2 = @simd.i32x4_min_s(
    @simd.i32x4_max_s(@simd.i32x4_sub(t4a, t5a), vlo),
    vhi,
  )
  let t7 = @simd.i32x4_min_s(
    @simd.i32x4_max_s(@simd.i32x4_add(t7a, t6a), vlo),
    vhi,
  )
  let t6a2 = @simd.i32x4_min_s(
    @simd.i32x4_max_s(@simd.i32x4_sub(t7a, t6a), vlo),
    vhi,
  )
  let t5 = @simd.i32x4_shr_s(
    @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_sub(t6a2, t5a2), v181), v128),
    8,
  )
  let t6 = @simd.i32x4_shr_s(
    @simd.i32x4_add(@simd.i32x4_mul(@simd.i32x4_add(t6a2, t5a2), v181), v128),
    8,
  )
  let t0 = av1v_load4(c, base)
  let t1 = av1v_load4(c, base + 2 * stride)
  let t2 = av1v_load4(c, base + 4 * stride)
  let t3 = av1v_load4(c, base + 6 * stride)
  av1v_store4(
    c,
    base,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_add(t0, t7), vlo), vhi),
  )
  av1v_store4(
    c,
    base + stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_add(t1, t6), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 2 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_add(t2, t5), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 3 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_add(t3, t4), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 4 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_sub(t3, t4), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 5 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_sub(t2, t5), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 6 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_sub(t1, t6), vlo), vhi),
  )
  av1v_store4(
    c,
    base + 7 * stride,
    @simd.i32x4_min_s(@simd.i32x4_max_s(@simd.i32x4_sub(t0, t7), vlo), vhi),
  )
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_adst4_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  min : Int32,
  max : Int32,
  flip : Bool,
) -> Unit {
  let in0 = av1v_load4(c, base)
  let in1 = av1v_load4(c, base + stride)
  let in2 = av1v_load4(c, base + 2 * stride)
  let in3 = av1v_load4(c, base + 3 * stride)
  let v1321 = @simd.i32x4_splat(1321U)
  let vm293 = @simd.i32x4_splat((-293).reinterpret_as_uint())
  let vm1614 = @simd.i32x4_splat((-1614).reinterpret_as_uint())
  let vm752 = @simd.i32x4_splat((-752).reinterpret_as_uint())
  let v209 = @simd.i32x4_splat(209U)
  let v2048 = @simd.i32x4_splat(2048U)
  let v128 = @simd.i32x4_splat(128U)
  let vlo = @simd.i32x4_splat(min.reinterpret_as_uint())
  let vhi = @simd.i32x4_splat(max.reinterpret_as_uint())

  let o0 = @simd.i32x4_add(
    @simd.i32x4_shr_s(
      @simd.i32x4_add(
        @simd.i32x4_add(
          @simd.i32x4_add(
            @simd.i32x4_mul(v1321, in0),
            @simd.i32x4_mul(vm293, in2),
          ),
          @simd.i32x4_add(
            @simd.i32x4_mul(vm1614, in3),
            @simd.i32x4_mul(vm752, in1),
          ),
        ),
        v2048,
      ),
      12,
    ),
    @simd.i32x4_add(@simd.i32x4_add(in2, in3), in1),
  )
  let o1 = @simd.i32x4_add(
    @simd.i32x4_sub(
      @simd.i32x4_add(
        @simd.i32x4_shr_s(
          @simd.i32x4_add(
            @simd.i32x4_add(
              @simd.i32x4_sub(
                @simd.i32x4_mul(vm1614, in0),
                @simd.i32x4_mul(v1321, in2),
              ),
              @simd.i32x4_sub(
                @simd.i32x4_mul(vm752, in1),
                @simd.i32x4_mul(vm293, in3),
              ),
            ),
            v2048,
          ),
          12,
        ),
        in0,
      ),
      in3,
    ),
    in1,
  )
  let o2 = @simd.i32x4_shr_s(
    @simd.i32x4_add(
      @simd.i32x4_mul(v209, @simd.i32x4_add(@simd.i32x4_sub(in0, in2), in3)),
      v128,
    ),
    8,
  )
  let o3 = @simd.i32x4_sub(
    @simd.i32x4_add(
      @simd.i32x4_add(
        @simd.i32x4_shr_s(
          @simd.i32x4_add(
            @simd.i32x4_sub(
              @simd.i32x4_sub(
                @simd.i32x4_add(
                  @simd.i32x4_mul(vm293, in0),
                  @simd.i32x4_mul(vm1614, in2),
                ),
                @simd.i32x4_mul(v1321, in3),
              ),
              @simd.i32x4_mul(vm752, in1),
            ),
            v2048,
          ),
          12,
        ),
        in0,
      ),
      in2,
    ),
    in1,
  )
  let s0 = @simd.i32x4_min_s(@simd.i32x4_max_s(o0, vlo), vhi)
  let s1 = @simd.i32x4_min_s(@simd.i32x4_max_s(o1, vlo), vhi)
  let s2 = @simd.i32x4_min_s(@simd.i32x4_max_s(o2, vlo), vhi)
  let s3 = @simd.i32x4_min_s(@simd.i32x4_max_s(o3, vlo), vhi)
  if flip {
    av1v_store4(c, base + 3 * stride, s0)
    av1v_store4(c, base + 2 * stride, s1)
    av1v_store4(c, base + stride, s2)
    av1v_store4(c, base, s3)
  } else {
    av1v_store4(c, base, s0)
    av1v_store4(c, base + stride, s1)
    av1v_store4(c, base + 2 * stride, s2)
    av1v_store4(c, base + 3 * stride, s3)
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn av1_inv_identity_4col_v128(
  c : FixedArray[Int32],
  base : Int32,
  stride : Int32,
  log2_sz : Int32,
) -> Unit {
  if log2_sz == 0 {
    let v1697 = @simd.i32x4_splat(1697U)
    let v2048 = @simd.i32x4_splat(2048U)
    for i in 0..<4 {
      let p = base + stride * i
      let v = av1v_load4(c, p)
      av1v_store4(
        c,
        p,
        @simd.i32x4_add(
          v,
          @simd.i32x4_shr_s(
            @simd.i32x4_add(@simd.i32x4_mul(v, v1697), v2048),
            12,
          ),
        ),
      )
    }
  } else if log2_sz == 1 {
    for i in 0..<8 {
      let p = base + stride * i
      av1v_store4(c, p, @simd.i32x4_shl(av1v_load4(c, p), 1))
    }
  } else if log2_sz == 2 {
    let v1697 = @simd.i32x4_splat(1697U)
    let v1024 = @simd.i32x4_splat(1024U)
    for i in 0..<16 {
      let p = base + stride * i
      let v = av1v_load4(c, p)
      av1v_store4(
        c,
        p,
        @simd.i32x4_add(
          @simd.i32x4_shl(v, 1),
          @simd.i32x4_shr_s(
            @simd.i32x4_add(@simd.i32x4_mul(v, v1697), v1024),
            11,
          ),
        ),
      )
    }
  } else {
    for i in 0..<32 {
      let p = base + stride * i
      av1v_store4(c, p, @simd.i32x4_shl(av1v_load4(c, p), 2))
    }
  }
}
