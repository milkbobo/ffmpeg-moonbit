// Moved to the restricted float_dsp_v128 package on 2026-12-08.
///|
/// SIMD (`@v128`) versions of the shared `AVFloatDSPContext` primitives
/// (`libavutil/float_dsp.c` and `libavutil/float_dsp.h`:
/// `vector_fmul`, `vector_dmul`, `vector_fmac_scalar`, `vector_fmul_scalar`,
/// `vector_dmac_scalar`, `vector_dmul_scalar`, `vector_fmul_window`,
/// `vector_fmul_add`, `vector_fmul_reverse`, `butterflies_float`,
/// `scalarproduct_float`, `scalarproduct_double`).
/// Copyright 2005 Balatoni Denes
/// Copyright 2006 Loren Merritt
///
/// Port of the vectorised formulation used by FFmpeg's x86 SIMD path
/// (`libavutil/x86/float_dsp.asm`: `vector_fmul`, `vector_dmul`,
/// `vector_fmac_scalar`, `vector_fmul_scalar`, `vector_dmac_scalar`,
/// `vector_dmul_scalar`, `vector_fmul_window`, `vector_fmul_add`,
/// `vector_fmul_reverse`, `scalarproduct_float`, `scalarproduct_double`,
/// `butterflies_float`).
///
/// This is the **shared layer** the remaining audio slices build on, so it
/// exposes both precisions:
///   - `f32` kernels run on `f32x4` (four lanes), matching the C's `float`;
///   - `f64` kernels run on `f64x2` (two lanes), matching the C's `double`.
///
/// **Ordering is the whole story here.** These primitives are called inside
/// codec inner loops where FFmpeg's own C and SIMD paths already differ in
/// the last bits (that is why `avpriv_float_dsp_alloc` takes a
/// `bit_exact` flag). This port holds every kernel to *bit-exactness
/// against the scalar port* — which is achievable for all the elementwise
/// kernels (mul, mul-add, scalar variants, window, reverse, butterflies)
/// because each output is a single fixed-order expression.
///
/// The two **dot products** (`scalarproduct_float`/`_double`) are the
/// exception: the C sums sequentially, so reordering changes the result on
/// inputs where the rounding differs. Both therefore keep the exact scalar
/// accumulation order; the `f32x4` body only performs the elementwise
/// products and the sum is folded in the same left-to-right sequence. This
/// is the same ruling §480/§481/§483 made for their running sums, applied
/// here to the layer that everything else depends on.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels. Equal
/// outputs are asserted in `float_dsp_v128_wbtest.mbt`.

///|
/// Load four `f32` lanes from an `Array[Float]`. */
#cfg(any(target="native", target="wasm"))
fn fdv_load4(a : Array[Float], at : Int32) -> V128 {
  @simd.f32x4_const(a[at], a[at + 1], a[at + 2], a[at + 3])
}

///|
/// Store four `f32` lanes. */
#cfg(any(target="native", target="wasm"))
fn fdv_store4(a : Array[Float], at : Int32, v : V128) -> Unit {
  a[at] = @simd.f32x4_extract_lane(v, 0)
  a[at + 1] = @simd.f32x4_extract_lane(v, 1)
  a[at + 2] = @simd.f32x4_extract_lane(v, 2)
  a[at + 3] = @simd.f32x4_extract_lane(v, 3)
}

///|
/// `vector_fmul`: `dst[i] = src0[i] * src1[i]`.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_v128(
  dst : Array[Float],
  src0 : Array[Float],
  src1 : Array[Float],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    fdv_store4(dst, i, @simd.f32x4_mul(fdv_load4(src0, i), fdv_load4(src1, i)))
    i = i + 4
  }
  while i < len {
    dst[i] = src0[i] * src1[i]
    i = i + 1
  }
}

///|
/// `vector_fmac_scalar`: `dst[i] += src[i] * mul`.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmac_scalar_v128(
  dst : Array[Float],
  src : Array[Float],
  mul : Float,
  len : Int32,
) -> Unit {
  let m = @simd.f32x4_splat(mul)
  let mut i = 0
  while i + 4 <= len {
    fdv_store4(
      dst,
      i,
      @simd.f32x4_add(fdv_load4(dst, i), @simd.f32x4_mul(fdv_load4(src, i), m)),
    )
    i = i + 4
  }
  while i < len {
    dst[i] = dst[i] + src[i] * mul
    i = i + 1
  }
}

///|
/// `vector_fmul_scalar`: `dst[i] = src[i] * mul`.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_scalar_v128(
  dst : Array[Float],
  src : Array[Float],
  mul : Float,
  len : Int32,
) -> Unit {
  let m = @simd.f32x4_splat(mul)
  let mut i = 0
  while i + 4 <= len {
    fdv_store4(dst, i, @simd.f32x4_mul(fdv_load4(src, i), m))
    i = i + 4
  }
  while i < len {
    dst[i] = src[i] * mul
    i = i + 1
  }
}

///|
/// `vector_fmul_add`: `dst[i] = src0[i]*src1[i] + src2[i]`.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_add_v128(
  dst : Array[Float],
  src0 : Array[Float],
  src1 : Array[Float],
  src2 : Array[Float],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    fdv_store4(
      dst,
      i,
      @simd.f32x4_add(
        @simd.f32x4_mul(fdv_load4(src0, i), fdv_load4(src1, i)),
        fdv_load4(src2, i),
      ),
    )
    i = i + 4
  }
  while i < len {
    dst[i] = src0[i] * src1[i] + src2[i]
    i = i + 1
  }
}

///|
/// `vector_fmul_reverse`: `dst[i] = src0[i] * src1[len-1-i]`.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_reverse_v128(
  dst : Array[Float],
  src0 : Array[Float],
  src1 : Array[Float],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    // gather the four reversed samples into one vector
    let r = @simd.f32x4_const(
      src1[len - 1 - i],
      src1[len - 2 - i],
      src1[len - 3 - i],
      src1[len - 4 - i],
    )
    fdv_store4(dst, i, @simd.f32x4_mul(fdv_load4(src0, i), r))
    i = i + 4
  }
  while i < len {
    dst[i] = src0[i] * src1[len - 1 - i]
    i = i + 1
  }
}

///|
/// `vector_fmul_window`: the MDCT window product.
///
/// The C advances `dst`, `win` and `src0` by `len` and walks `i` from `-len`
/// to `-1` with `j = len-1-i`; each iteration produces two outputs:
/// `s0 = src0[k]`, `s1 = src1[len-1-k]`, `wi = win[k]`, `wj = win[2*len-1-k]`,
/// `dst[k] = s0*wj - s1*wi`, `dst[2*len-1-k] = s0*wi + s1*wj`. Every step
/// keeps the C's exact expression order.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_window_v128(
  dst : Array[Float],
  dst_off : Int32,
  src0 : Array[Float],
  s0_off : Int32,
  src1 : Array[Float],
  s1_off : Int32,
  win : Array[Float],
  w_off : Int32,
  len : Int32,
) -> Unit {
  // C: dst += len; win += len; src0 += len; loop i = -len .. -1
  let mut i = 0
  while i + 4 <= len {
    let mut lo = @simd.f32x4_splat(0.0)
    let mut hi = @simd.f32x4_splat(0.0)
    let mut k = 0
    while k < 4 {
      // C's i_c = -len + (i + k); j_c = len - 1 - (i + k)
      let ic = 0 - len + i + k
      let jc = len - 1 - (i + k)
      let s0 = src0[s0_off + len + ic]
      let s1 = src1[s1_off + jc]
      let wi = win[w_off + len + ic]
      let wj = win[w_off + len + jc]
      lo = @simd.f32x4_replace_lane(
        lo,
        Float::from_double(
          (Float::from_double(s0.to_double() * wj.to_double()) -
          Float::from_double(s1.to_double() * wi.to_double())).to_double(),
        ),
        k,
      )
      hi = @simd.f32x4_replace_lane(
        hi,
        Float::from_double(
          (Float::from_double(s0.to_double() * wi.to_double()) +
          Float::from_double(s1.to_double() * wj.to_double())).to_double(),
        ),
        k,
      )
      k = k + 1
    }
    // dst[len + ic] = lo[k], dst[len + jc] = hi[k]: the C's dst[j] with
    // j = len-1-i lands on dst_abs[len + j] — the second half of the
    // 2*len output.
    let mut k2 = 0
    while k2 < 4 {
      let ic = 0 - len + i + k2
      let jc = len - 1 - (i + k2)
      dst[dst_off + len + ic] = @simd.f32x4_extract_lane(lo, k2)
      dst[dst_off + len + jc] = @simd.f32x4_extract_lane(hi, k2)
      k2 = k2 + 1
    }
    i = i + 4
  }
  while i < len {
    let ic = 0 - len + i
    let jc = len - 1 - i
    let s0 = src0[s0_off + len + ic]
    let s1 = src1[s1_off + jc]
    let wi = win[w_off + len + ic]
    let wj = win[w_off + len + jc]
    dst[dst_off + len + ic] = s0 * wj - s1 * wi
    dst[dst_off + len + jc] = s0 * wi + s1 * wj
    i = i + 1
  }
}

///|
/// `butterflies_float`: `t = v1[i]-v2[i]; v1[i] += v2[i]; v2[i] = t`.
#cfg(any(target="native", target="wasm"))
pub fn butterflies_float_v128(
  v1 : Array[Float],
  v2 : Array[Float],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a = fdv_load4(v1, i)
    let b = fdv_load4(v2, i)
    fdv_store4(v1, i, @simd.f32x4_add(a, b))
    fdv_store4(v2, i, @simd.f32x4_sub(a, b))
    i = i + 4
  }
  while i < len {
    let t = v1[i] - v2[i]
    v1[i] = v1[i] + v2[i]
    v2[i] = t
    i = i + 1
  }
}

///|
/// `scalarproduct_float`: left-to-right sum of `v1[i]*v2[i]`.
///
/// The products are computed four at a time in `f32x4`, but the **sum is
/// folded in the C's sequential order** — see the module doc for why
/// reordering is not allowed here.
#cfg(any(target="native", target="wasm"))
pub fn scalarproduct_float_v128(
  v1 : Array[Float],
  v2 : Array[Float],
  len : Int32,
) -> Float {
  let mut p : Float = 0.0
  let mut i = 0
  while i + 4 <= len {
    let pr = @simd.f32x4_mul(fdv_load4(v1, i), fdv_load4(v2, i))
    p = p + @simd.f32x4_extract_lane(pr, 0)
    p = p + @simd.f32x4_extract_lane(pr, 1)
    p = p + @simd.f32x4_extract_lane(pr, 2)
    p = p + @simd.f32x4_extract_lane(pr, 3)
    i = i + 4
  }
  while i < len {
    p = p + v1[i] * v2[i]
    i = i + 1
  }
  p
}

///|
/// `vector_dmul`: `dst[i] = src0[i] * src1[i]` on doubles.
#cfg(any(target="native", target="wasm"))
fn fdv_load2_f64(a : Array[Double], at : Int32) -> V128 {
  @simd.f64x2_const(a[at], a[at + 1])
}

///|
/// Store two `f64x2` lanes. */
#cfg(any(target="native", target="wasm"))
fn fdv_store2_f64(a : Array[Double], at : Int32, v : V128) -> Unit {
  a[at] = @simd.f64x2_extract_lane(v, 0)
  a[at + 1] = @simd.f64x2_extract_lane(v, 1)
}

///|
/// `vector_dmul`: `dst[i] = src0[i] * src1[i]`.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_v128(
  dst : Array[Double],
  src0 : Array[Double],
  src1 : Array[Double],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 2 <= len {
    fdv_store2_f64(
      dst,
      i,
      @simd.f64x2_mul(fdv_load2_f64(src0, i), fdv_load2_f64(src1, i)),
    )
    i = i + 2
  }
  while i < len {
    dst[i] = src0[i] * src1[i]
    i = i + 1
  }
}

///|
/// `vector_dmac_scalar`: `dst[i] += src[i] * mul`.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmac_scalar_v128(
  dst : Array[Double],
  src : Array[Double],
  mul : Double,
  len : Int32,
) -> Unit {
  let m = @simd.f64x2_splat(mul)
  let mut i = 0
  while i + 2 <= len {
    fdv_store2_f64(
      dst,
      i,
      @simd.f64x2_add(
        fdv_load2_f64(dst, i),
        @simd.f64x2_mul(fdv_load2_f64(src, i), m),
      ),
    )
    i = i + 2
  }
  while i < len {
    dst[i] = dst[i] + src[i] * mul
    i = i + 1
  }
}

///|
/// `vector_dmul_scalar`: `dst[i] = src[i] * mul`.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_scalar_v128(
  dst : Array[Double],
  src : Array[Double],
  mul : Double,
  len : Int32,
) -> Unit {
  let m = @simd.f64x2_splat(mul)
  let mut i = 0
  while i + 2 <= len {
    fdv_store2_f64(dst, i, @simd.f64x2_mul(fdv_load2_f64(src, i), m))
    i = i + 2
  }
  while i < len {
    dst[i] = src[i] * mul
    i = i + 1
  }
}

///|
/// `scalarproduct_double`: left-to-right sum of `v1[i]*v2[i]`.
#cfg(any(target="native", target="wasm"))
pub fn scalarproduct_double_v128(
  v1 : Array[Double],
  v2 : Array[Double],
  len : Int32,
) -> Double {
  let mut p : Double = 0.0
  let mut i = 0
  while i + 2 <= len {
    let pr = @simd.f64x2_mul(fdv_load2_f64(v1, i), fdv_load2_f64(v2, i))
    p = p + @simd.f64x2_extract_lane(pr, 0)
    p = p + @simd.f64x2_extract_lane(pr, 1)
    i = i + 2
  }
  while i < len {
    p = p + v1[i] * v2[i]
    i = i + 1
  }
  p
}

///|
/// `vector_fmul_window(start, start, start + len, win, len)` in place on
/// `buf[start ..]` in `f64x2` (`wmaprodec`'s only call shape). Keeps the
/// C's expressions `s0*wj - s1*wi` / `s0*wi + s1*wj`; the reversed inputs
/// are gathered lane by lane, which is exact because each product is a
/// single `f64` operation.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_window_inplace_v128(
  buf : Array[Double],
  start : Int32,
  win : Array[Double],
  len : Int32,
) -> Unit {
  let mut k = 0
  while k + 2 <= len {
    let j = len - 1 - k
    let s0 = fdv_load2_f64(buf, start + k)
    let s1 = @simd.f64x2_const(buf[start + len + j], buf[start + len + j - 1])
    let wi = fdv_load2_f64(win, k)
    let wj = @simd.f64x2_const(win[len + j], win[len + j - 1])
    let lo = @simd.f64x2_sub(@simd.f64x2_mul(s0, wj), @simd.f64x2_mul(s1, wi))
    let hi = @simd.f64x2_add(@simd.f64x2_mul(s0, wi), @simd.f64x2_mul(s1, wj))
    fdv_store2_f64(buf, start + k, lo)
    buf[start + len + j] = @simd.f64x2_extract_lane(hi, 0)
    buf[start + len + j - 1] = @simd.f64x2_extract_lane(hi, 1)
    k = k + 2
  }
  while k < len {
    let j = len - 1 - k
    let s0 = buf[start + k]
    let s1 = buf[start + len + j]
    let wi = win[k]
    let wj = win[len + j]
    buf[start + k] = s0 * wj - s1 * wi
    buf[start + len + j] = s0 * wi + s1 * wj
    k = k + 1
  }
}

///|
/// `vector_clipf` on `double` rows (`cook`'s `saturate_output`):
/// `out[i] = clamp(src[i], min, max)`. `f64x2_min`/`max` keep NaN and the
/// sign of zero exactly like the scalar branch.
#cfg(any(target="native", target="wasm"))
pub fn vector_clip_double_v128(
  out : FixedArray[Double],
  out_off : Int32,
  src : FixedArray[Double],
  src_off : Int32,
  len : Int32,
  min : Double,
  max : Double,
) -> Unit {
  let lo = @simd.f64x2_splat(min)
  let hi = @simd.f64x2_splat(max)
  let mut i = 0
  while i + 2 <= len {
    let v = @simd.f64x2_const(src[src_off + i], src[src_off + i + 1])
    let c = @simd.f64x2_max(@simd.f64x2_min(v, hi), lo)
    out[out_off + i] = @simd.f64x2_extract_lane(c, 0)
    out[out_off + i + 1] = @simd.f64x2_extract_lane(c, 1)
    i = i + 2
  }
  while i < len {
    let v = src[src_off + i]
    out[out_off + i] = if v < min { min } else if v > max { max } else { v }
    i = i + 1
  }
}

///|
/// `vector_fmul` on `double` rows: `dst[dst_off + i] = src[src_off + i] *
/// mul[mul_off + i]`. `dst` and `src` may be the same array (the `lpc *=
/// bandwidth` in-place shape of `ra288`): both lanes are read first.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_off_v128(
  dst : Array[Double],
  dst_off : Int32,
  src : Array[Double],
  src_off : Int32,
  mul : FixedArray[Double],
  mul_off : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 2 <= len {
    let a = fdv_load2_f64(src, src_off + i)
    let b = @simd.f64x2_const(mul[mul_off + i], mul[mul_off + i + 1])
    fdv_store2_f64(dst, dst_off + i, @simd.f64x2_mul(a, b))
    i = i + 2
  }
  while i < len {
    dst[dst_off + i] = src[src_off + i] * mul[mul_off + i]
    i = i + 1
  }
}

///|
/// `vector_fmul_window` for `double` rows that hold `float`-rounded values
/// and round to `float` (`siren`): every product and sum is a single `f32`
/// operation, which `f32x4` reproduces bit for bit. `s0 = prev[p_off + k]`,
/// `s1 = trans[t_off + len - 1 - k]`, `wi = win[w_off + k]`,
/// `wj = win[w_off + len - 1 - k]`; writes `out[out_off + k] = s0*wj -
/// s1*wi` and `out[out_off + len + len - 1 - k] = s0*wi + s1*wj`.
#cfg(any(target="native", target="wasm"))
pub fn vector_f32_window_double_v128(
  prev : Array[Double],
  p_off : Int32,
  trans : Array[Double],
  t_off : Int32,
  win : Array[Double],
  w_off : Int32,
  len : Int32,
  out : Array[Double],
  out_off : Int32,
) -> Unit {
  let mut k = 0
  while k + 4 <= len {
    let s0 = @simd.f32x4_const(
      Float::from_double(prev[p_off + k]),
      Float::from_double(prev[p_off + k + 1]),
      Float::from_double(prev[p_off + k + 2]),
      Float::from_double(prev[p_off + k + 3]),
    )
    let s1 = @simd.f32x4_const(
      Float::from_double(trans[t_off + len - 1 - k]),
      Float::from_double(trans[t_off + len - 2 - k]),
      Float::from_double(trans[t_off + len - 3 - k]),
      Float::from_double(trans[t_off + len - 4 - k]),
    )
    let wi = @simd.f32x4_const(
      Float::from_double(win[w_off + k]),
      Float::from_double(win[w_off + k + 1]),
      Float::from_double(win[w_off + k + 2]),
      Float::from_double(win[w_off + k + 3]),
    )
    let wj = @simd.f32x4_const(
      Float::from_double(win[w_off + 2 * len - 1 - k]),
      Float::from_double(win[w_off + 2 * len - 2 - k]),
      Float::from_double(win[w_off + 2 * len - 3 - k]),
      Float::from_double(win[w_off + 2 * len - 4 - k]),
    )
    let lo = @simd.f32x4_sub(@simd.f32x4_mul(s0, wj), @simd.f32x4_mul(s1, wi))
    let hi = @simd.f32x4_add(@simd.f32x4_mul(s0, wi), @simd.f32x4_mul(s1, wj))
    for l = 0; l < 4; l = l + 1 {
      out[out_off + k + l] = @simd.f32x4_extract_lane(lo, l).to_double()
      out[out_off + 2 * len - 1 - k - l] = @simd.f32x4_extract_lane(hi, l).to_double()
    }
    k = k + 4
  }
  while k < len {
    let j = len - 1 - k
    let s0 = Float::from_double(prev[p_off + k])
    let s1 = Float::from_double(trans[t_off + j])
    let wi = Float::from_double(win[w_off + k])
    let wj = Float::from_double(win[w_off + len + j])
    out[out_off + k] = (s0 * wj - s1 * wi).to_double()
    out[out_off + len + j] = (s0 * wi + s1 * wj).to_double()
    k = k + 1
  }
}

///|
/// `vector_fmul_window(aptr, prev, out, win, len)` on `float` rows that
/// land in a `double` output (`nellymoserdec`): `dst[len + k] = s0*wj -
/// s1*wi`, `dst[len - 1 - k] = s0*wi + s1*wj` with `s0 = prev[s0_off + k]`,
/// `s1 = out[o_off + len - 1 - k]`, `wi = win[wi_off + k]`,
/// `wj = win[wj_off + len - 1 - k]`. `f32x4` matches the `float` arithmetic
/// bit for bit.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_window_to_double_v128(
  dst : Array[Double],
  dst_off : Int32,
  src0 : Array[Float],
  s0_off : Int32,
  src1 : Array[Float],
  s1_off : Int32,
  win : Array[Float],
  wi_off : Int32,
  wj_off : Int32,
  len : Int32,
) -> Unit {
  let mut k = 0
  while k + 4 <= len {
    let s0 = @simd.f32x4_const(
      src0[s0_off + k],
      src0[s0_off + k + 1],
      src0[s0_off + k + 2],
      src0[s0_off + k + 3],
    )
    let s1 = @simd.f32x4_const(
      src1[s1_off + len - 1 - k],
      src1[s1_off + len - 2 - k],
      src1[s1_off + len - 3 - k],
      src1[s1_off + len - 4 - k],
    )
    let wi = @simd.f32x4_const(
      win[wi_off + k],
      win[wi_off + k + 1],
      win[wi_off + k + 2],
      win[wi_off + k + 3],
    )
    let wj = @simd.f32x4_const(
      win[wj_off + len - 1 - k],
      win[wj_off + len - 2 - k],
      win[wj_off + len - 3 - k],
      win[wj_off + len - 4 - k],
    )
    let lo = @simd.f32x4_sub(@simd.f32x4_mul(s0, wj), @simd.f32x4_mul(s1, wi))
    let hi = @simd.f32x4_add(@simd.f32x4_mul(s0, wi), @simd.f32x4_mul(s1, wj))
    for l = 0; l < 4; l = l + 1 {
      dst[dst_off + len + k + l] = @simd.f32x4_extract_lane(lo, l).to_double()
      dst[dst_off + len - 1 - k - l] = @simd.f32x4_extract_lane(hi, l).to_double()
    }
    k = k + 4
  }
  while k < len {
    let j = len - 1 - k
    let s0 = src0[s0_off + k]
    let s1 = src1[s1_off + j]
    let wi = win[wi_off + k]
    let wj = win[wj_off + j]
    dst[dst_off + len + k] = (s0 * wj - s1 * wi).to_double()
    dst[dst_off + j] = (s0 * wi + s1 * wj).to_double()
    k = k + 1
  }
}

///|
/// `vector_dmul_scalar` with source and destination offsets; in place the
/// pair is read before it is written.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_scalar_off_v128(
  dst : Array[Double],
  dst_off : Int32,
  src : Array[Double],
  src_off : Int32,
  mul : Double,
  len : Int32,
) -> Unit {
  let m = @simd.f64x2_splat(mul)
  let mut i = 0
  while i + 2 <= len {
    let v = @simd.f64x2_mul(fdv_load2_f64(src, src_off + i), m)
    fdv_store2_f64(dst, dst_off + i, v)
    i = i + 2
  }
  while i < len {
    dst[dst_off + i] = src[src_off + i] * mul
    i = i + 1
  }
}

///|
/// `vector_fmul_scalar` in place on a `FixedArray[Float]` (`speexdec`).
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_scalar_fixed_v128(
  dst : FixedArray[Float],
  mul : Float,
  len : Int32,
) -> Unit {
  let m = @simd.f32x4_splat(mul)
  let mut i = 0
  while i + 4 <= len {
    let v = @simd.f32x4_mul(
      @simd.f32x4_const(dst[i], dst[i + 1], dst[i + 2], dst[i + 3]),
      m,
    )
    dst[i] = @simd.f32x4_extract_lane(v, 0)
    dst[i + 1] = @simd.f32x4_extract_lane(v, 1)
    dst[i + 2] = @simd.f32x4_extract_lane(v, 2)
    dst[i + 3] = @simd.f32x4_extract_lane(v, 3)
    i = i + 4
  }
  while i < len {
    dst[i] = dst[i] * mul
    i = i + 1
  }
}

///|
/// `vector_fmul` of two `Float` slices widened to `Double` (`nellymoserenc`).
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_to_double_v128(
  dst : Array[Double],
  dst_off : Int32,
  src0 : Array[Float],
  s0_off : Int32,
  src1 : Array[Float],
  s1_off : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let v = @simd.f32x4_mul(
      fdv_load4(src0, s0_off + i),
      fdv_load4(src1, s1_off + i),
    )
    dst[dst_off + i] = @simd.f32x4_extract_lane(v, 0).to_double()
    dst[dst_off + i + 1] = @simd.f32x4_extract_lane(v, 1).to_double()
    dst[dst_off + i + 2] = @simd.f32x4_extract_lane(v, 2).to_double()
    dst[dst_off + i + 3] = @simd.f32x4_extract_lane(v, 3).to_double()
    i = i + 4
  }
  while i < len {
    dst[dst_off + i] = (src0[s0_off + i] * src1[s1_off + i]).to_double()
    i = i + 1
  }
}

///|
/// `vector_fmul_reverse` of two `Float` slices widened to `Double`
/// (`nellymoserenc`): `dst[dst_off + i] = (src0[s0_off + i] * src1[s1_off + len - 1 - i]).to_double()`.
#cfg(any(target="native", target="wasm"))
pub fn vector_fmul_reverse_to_double_v128(
  dst : Array[Double],
  dst_off : Int32,
  src0 : Array[Float],
  s0_off : Int32,
  src1 : Array[Float],
  s1_off : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let r = s1_off + len - 1 - i
    let a = fdv_load4(src0, s0_off + i)
    let b = @simd.f32x4_const(src1[r], src1[r - 1], src1[r - 2], src1[r - 3])
    let v = @simd.f32x4_mul(a, b)
    dst[dst_off + i] = @simd.f32x4_extract_lane(v, 0).to_double()
    dst[dst_off + i + 1] = @simd.f32x4_extract_lane(v, 1).to_double()
    dst[dst_off + i + 2] = @simd.f32x4_extract_lane(v, 2).to_double()
    dst[dst_off + i + 3] = @simd.f32x4_extract_lane(v, 3).to_double()
    i = i + 4
  }
  while i < len {
    dst[dst_off + i] = (src0[s0_off + i] * src1[s1_off + len - 1 - i]).to_double()
    i = i + 1
  }
}

///|
/// `vector_fmul_window` on `Double` slices with arbitrary offsets
/// (`aac_mdct.mbt`, `ac3.mbt`, `vorbis.mbt`, against `libavutil/x86/float_dsp.asm`):
///   `dst[dst_off + k] = s0 * wj - s1 * wi`
///   `dst[dst_off + 2*len - 1 - k] = s0 * wi + s1 * wj`
/// where `s0 = src0[s0_off + k]`, `s1 = src1[s1_off + len - 1 - k]`,
/// `wi = win[k]`, `wj = win[2*len - 1 - k]`.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_window_off_v128(
  dst : Array[Double],
  dst_off : Int32,
  src0 : Array[Double],
  s0_off : Int32,
  src1 : Array[Double],
  s1_off : Int32,
  win : Array[Double],
  len : Int32,
) -> Unit {
  let mut k = 0
  while k + 2 <= len {
    let s0 = fdv_load2_f64(src0, s0_off + k)
    let r = len - 1 - k
    let s1 = @simd.f64x2_const(src1[s1_off + r], src1[s1_off + r - 1])
    let wi = fdv_load2_f64(win, k)
    let wj = @simd.f64x2_const(win[len + r], win[len + r - 1])
    let lo = @simd.f64x2_sub(@simd.f64x2_mul(s0, wj), @simd.f64x2_mul(s1, wi))
    let hi = @simd.f64x2_add(@simd.f64x2_mul(s0, wi), @simd.f64x2_mul(s1, wj))
    fdv_store2_f64(dst, dst_off + k, lo)
    dst[dst_off + len + r] = @simd.f64x2_extract_lane(hi, 0)
    dst[dst_off + len + r - 1] = @simd.f64x2_extract_lane(hi, 1)
    k = k + 2
  }
  while k < len {
    let r = len - 1 - k
    let s0 = src0[s0_off + k]
    let s1 = src1[s1_off + r]
    let wi = win[k]
    let wj = win[len + r]
    dst[dst_off + k] = s0 * wj - s1 * wi
    dst[dst_off + len + r] = s0 * wi + s1 * wj
    k = k + 1
  }
}

///|
/// `vector_dmac` with offsets (`wma_decode.mbt:window`):
/// `dst[dst_off + i] += src[s_off + i] * win[i]`, 2 doubles/step in `f64x2`.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmac_off_v128(
  dst : Array[Double],
  dst_off : Int32,
  src : Array[Double],
  s_off : Int32,
  win : Array[Double],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 2 <= len {
    let cur = fdv_load2_f64(dst, dst_off + i)
    let prod = @simd.f64x2_mul(fdv_load2_f64(src, s_off + i), fdv_load2_f64(win, i))
    fdv_store2_f64(dst, dst_off + i, @simd.f64x2_add(cur, prod))
    i = i + 2
  }
  while i < len {
    dst[dst_off + i] = dst[dst_off + i] + src[s_off + i] * win[i]
    i = i + 1
  }
}

///|
/// `vector_dmul_reverse` with offsets (`wma_decode.mbt:window`):
/// `dst[dst_off + i] = src[s_off + i] * win[len - 1 - i]`, 2 doubles/step.
#cfg(any(target="native", target="wasm"))
pub fn vector_dmul_reverse_off_v128(
  dst : Array[Double],
  dst_off : Int32,
  src : Array[Double],
  s_off : Int32,
  win : Array[Double],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 2 <= len {
    let r = len - 1 - i
    let a = fdv_load2_f64(src, s_off + i)
    let b = @simd.f64x2_const(win[r], win[r - 1])
    fdv_store2_f64(dst, dst_off + i, @simd.f64x2_mul(a, b))
    i = i + 2
  }
  while i < len {
    dst[dst_off + i] = src[s_off + i] * win[len - 1 - i]
    i = i + 1
  }
}
