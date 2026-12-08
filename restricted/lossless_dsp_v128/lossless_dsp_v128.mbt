///|
/// SIMD (`@v128`) versions of the lossless-audio DSP kernels:
///
///   - FLAC stereo decorrelation (`libavcodec/flacdsp_template.c`:
///     `flac_decorrelate_indep/ls/rs/ms_{16,32}`), against
///     `libavcodec/x86/flacdsp.asm` (`flac_decorrelate_*_16`,
///     `flac_decorrelate_*_32`);
///   - FLAC LPC reconstruction (`libavcodec/flacdsp_lpc_template.c`:
///     `flac_lpc_32_q12/15`), against `x86/flacdsp.asm` (`flac_lpc_%2`);
///   - AC-3 `float_to_fixed24` (`libavcodec/ac3dsp.c`), against
///     `libavcodec/x86/ac3dsp.asm`.
///
/// The scalar ports are `flac_lpc_predict` in `libavcodec/flac_decode.mbt`
/// and the decorrelation inline in the same file.
///
/// **Two distinct lane domains**, deliberately kept separate:
///
///   - the **decorrelation** kernels are pure `i32` arithmetic on
///     `unsigned`/`int` values, so they run on `i32x4` lanes. The C mixes
///     `unsigned` and `int` deliberately (`unsigned a = in[0][i]` then
///     `a -= b >> 1` in the ms case) — the `@v128` port reproduces that by
///     doing the whole thing in `i32x4` with wrapping ops, which is
///     bit-identical to the C's two's-complement behaviour. The `<< shift`
///     at the end is a left shift on an `unsigned`, i.e. a wrapping `i32`
///     shift, so no masking is needed.
///   - the **LPC** kernels accumulate a dot product whose intermediate the
///     C stores in `int` (32-bit, wrapping). Reordering that accumulation
///     would change the wrapped value in exactly the cases where it wraps,
///     so the accumulation order is **kept scalar** and only the
///     per-sample add/indexing is expressed with `i64x2` where it is
///     provably order-free (the `lpc32` wide path). This is the same call
///     §480/§481 made for their running sums.
///
/// `float_to_fixed24` is `av_clip_int24(lrintf(f * (1 << 24)))`; the vector
/// body scales in `f32x4`, rounds with `f32x4_nearest`, converts with
/// `i32x4_trunc_sat_f32x4_s` and clamps to the int24 range — the asm's
/// `cvtps2dq` + `packssdw` shape.
///
/// Gated to `native`/`wasm`; other targets keep the scalar kernels. Equal
/// outputs are asserted in `lossless_dsp_v128_wbtest.mbt`.

///|
/// Load four `i32x4` lanes. */
#cfg(any(target="native", target="wasm"))
fn ldv_load4(a : Array[Int32], at : Int32) -> V128 {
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
fn ldv_store4(a : Array[Int32], at : Int32, v : V128) -> Unit {
  let mut i = 0
  while i < 4 {
    a[at + i] = @simd.i32x4_extract_lane(v, i).reinterpret_as_int()
    i = i + 1
  }
}

///|
/// The `indep` case reduces to a shifted copy per channel.
#cfg(any(target="native", target="wasm"))
pub fn flac_decorrelate_indep_v128(
  out : Array[Int32],
  out_off : Int32,
  in0 : Array[Int32],
  in_off : Int32,
  len : Int32,
  shift : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    ldv_store4(
      out,
      out_off + i,
      @simd.i32x4_shl(ldv_load4(in0, in_off + i), shift),
    )
    i = i + 4
  }
  while i < len {
    out[out_off + i] = in0[in_off + i] << shift
    i = i + 1
  }
}

///|
/// `flac_decorrelate_ls`: `out0 = a`, `out1 = a - b` (both shifted).
#cfg(any(target="native", target="wasm"))
pub fn flac_decorrelate_ls_v128(
  out0 : Array[Int32],
  o0 : Int32,
  out1 : Array[Int32],
  o1 : Int32,
  in0 : Array[Int32],
  i0 : Int32,
  in1 : Array[Int32],
  i1 : Int32,
  len : Int32,
  shift : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a = ldv_load4(in0, i0 + i)
    let b = ldv_load4(in1, i1 + i)
    ldv_store4(out0, o0 + i, @simd.i32x4_shl(a, shift))
    ldv_store4(out1, o1 + i, @simd.i32x4_shl(@simd.i32x4_sub(a, b), shift))
    i = i + 4
  }
  while i < len {
    let a = in0[i0 + i]
    let b = in1[i1 + i]
    out0[o0 + i] = a << shift
    out1[o1 + i] = (a - b) << shift
    i = i + 1
  }
}

///|
/// `flac_decorrelate_rs`: `out0 = a + b`, `out1 = b`.
#cfg(any(target="native", target="wasm"))
pub fn flac_decorrelate_rs_v128(
  out0 : Array[Int32],
  o0 : Int32,
  out1 : Array[Int32],
  o1 : Int32,
  in0 : Array[Int32],
  i0 : Int32,
  in1 : Array[Int32],
  i1 : Int32,
  len : Int32,
  shift : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a = ldv_load4(in0, i0 + i)
    let b = ldv_load4(in1, i1 + i)
    ldv_store4(out0, o0 + i, @simd.i32x4_shl(@simd.i32x4_add(a, b), shift))
    ldv_store4(out1, o1 + i, @simd.i32x4_shl(b, shift))
    i = i + 4
  }
  while i < len {
    let a = in0[i0 + i]
    let b = in1[i1 + i]
    out0[o0 + i] = (a + b) << shift
    out1[o1 + i] = b << shift
    i = i + 1
  }
}

///|
/// `flac_decorrelate_ms`: `a -= b >> 1` (unsigned a, signed b),
/// `out0 = a + b`, `out1 = a`. All in wrapping `i32`, matching the C's
/// mixed `unsigned`/`int` two's-complement arithmetic.
#cfg(any(target="native", target="wasm"))
pub fn flac_decorrelate_ms_v128(
  out0 : Array[Int32],
  o0 : Int32,
  out1 : Array[Int32],
  o1 : Int32,
  in0 : Array[Int32],
  i0 : Int32,
  in1 : Array[Int32],
  i1 : Int32,
  len : Int32,
  shift : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a0 = ldv_load4(in0, i0 + i)
    let b = ldv_load4(in1, i1 + i)
    // a -= b >> 1  (arithmetic shift on the signed b, then wrapping sub)
    let a = @simd.i32x4_sub(a0, @simd.i32x4_shr_s(b, 1))
    ldv_store4(out0, o0 + i, @simd.i32x4_shl(@simd.i32x4_add(a, b), shift))
    ldv_store4(out1, o1 + i, @simd.i32x4_shl(a, shift))
    i = i + 4
  }
  while i < len {
    let a0 = in0[i0 + i]
    let b = in1[i1 + i]
    let a = a0 - (b >> 1)
    out0[o0 + i] = (a + b) << shift
    out1[o1 + i] = a << shift
    i = i + 1
  }
}

///|
/// FLAC `lpc32` reconstruction: the wide (`Int64`) accumulator form.
///
/// Each output sample is `decoded[i] + (sum >> qlevel)` where `sum` is a
/// 64-bit dot product over the previous `pred_order` samples. The dot is
/// strictly sequential in the C (each term added in order, 64-bit so no
/// wrap), so summing it in any order is safe — here the terms are
/// accumulated in `i64x2` pairs, which cannot overflow either.
#cfg(any(target="native", target="wasm"))
pub fn flac_lpc32_v128(
  decoded : Array[Int32],
  coeffs : Array[Int32],
  pred_order : Int32,
  qlevel : Int32,
  blocksize : Int32,
) -> Unit {
  let mut i = pred_order
  while i < blocksize {
    let mut acc = @simd.i64x2_splat(0UL)
    let mut j = 0
    while j + 2 <= pred_order {
      let d = @simd.i64x2_const(
        (coeffs[j].to_int64() * decoded[i - pred_order + j].to_int64()).reinterpret_as_uint64(),
        (coeffs[j + 1].to_int64() * decoded[i - pred_order + j + 1].to_int64()).reinterpret_as_uint64(),
      )
      acc = @simd.i64x2_add(acc, d)
      j = j + 2
    }
    let mut sum : Int64 = @simd.i64x2_extract_lane(acc, 0).reinterpret_as_int64() +
      @simd.i64x2_extract_lane(acc, 1).reinterpret_as_int64()
    while j < pred_order {
      sum = sum + coeffs[j].to_int64() * decoded[i - pred_order + j].to_int64()
      j = j + 1
    }
    decoded[i] = (decoded[i].to_int64() + (sum >> qlevel)).to_int()
    i = i + 1
  }
}

///|
/// FLAC `wasted32`: left-shift decoded 32-bit residuals by `wasted` bits.
#cfg(any(target="native", target="wasm"))
pub fn flac_wasted32_v128(
  decoded : Array[Int32],
  wasted : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    ldv_store4(decoded, i, @simd.i32x4_shl(ldv_load4(decoded, i), wasted))
    i = i + 4
  }
  while i < len {
    decoded[i] = decoded[i] << wasted
    i = i + 1
  }
}

///|
/// FLAC `wasted33`: sign-extend 32-bit residuals and left-shift into 64-bit
/// decoded samples. The C performs the shift in `uint64_t`, so wrapping
/// `Int64` shift semantics are intentional.
#cfg(any(target="native", target="wasm"))
pub fn flac_wasted33_v128(
  decoded : Array[Int64],
  residual : Array[Int32],
  wasted : Int32,
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 2 <= len {
    let r = @simd.i32x4_const(
      residual[i].reinterpret_as_uint(),
      residual[i + 1].reinterpret_as_uint(),
      0U,
      0U,
    )
    let lo = @simd.i64x2_shl(@simd.i64x2_extend_low_i32x4_s(r), wasted)
    decoded[i] = @simd.i64x2_extract_lane(lo, 0).reinterpret_as_int64()
    decoded[i + 1] = @simd.i64x2_extract_lane(lo, 1).reinterpret_as_int64()
    i = i + 2
  }
  while i < len {
    decoded[i] = residual[i].to_int64() << wasted
    i = i + 1
  }
}

///|
/// FLAC 33-bit LPC reconstruction. The dot product is accumulated in
/// `i64x2` pairs; the C's mixed signed/unsigned arithmetic has the same
/// two's-complement wrapping bits.
#cfg(any(target="native", target="wasm"))
pub fn flac_lpc33_v128(
  decoded : Array[Int64],
  residual : Array[Int32],
  coeffs : Array[Int32],
  pred_order : Int32,
  qlevel : Int32,
  blocksize : Int32,
) -> Unit {
  let mut i = pred_order
  while i < blocksize {
    let mut acc = @simd.i64x2_splat(0UL)
    let mut j = 0
    while j + 2 <= pred_order {
      let p = @simd.i64x2_const(
        (coeffs[j].to_int64() * decoded[i - pred_order + j]).reinterpret_as_uint64(),
        (coeffs[j + 1].to_int64() * decoded[i - pred_order + j + 1]).reinterpret_as_uint64(),
      )
      acc = @simd.i64x2_add(acc, p)
      j = j + 2
    }
    let mut sum : Int64 = @simd.i64x2_extract_lane(acc, 0).reinterpret_as_int64() +
      @simd.i64x2_extract_lane(acc, 1).reinterpret_as_int64()
    while j < pred_order {
      sum = sum + coeffs[j].to_int64() * decoded[i - pred_order + j]
      j = j + 1
    }
    decoded[i] = residual[i].to_int64() + (sum >> qlevel)
    i = i + 1
  }
}

///|
/// FLAC `lpc16` reconstruction: the C accumulates in a wrapping `int`
/// (`int s0`), so the per-term order is observable when the sum wraps.
/// The accumulation is kept exactly scalar and only the outer loop is
/// shared — documented deviation (see the module doc).
#cfg(any(target="native", target="wasm"))
pub fn flac_lpc16_v128(
  decoded : Array[Int32],
  coeffs : Array[Int32],
  pred_order : Int32,
  qlevel : Int32,
  blocksize : Int32,
) -> Unit {
  for i = pred_order; i < blocksize; i = i + 1 {
    let mut sum : Int32 = 0
    for j = 0; j < pred_order; j = j + 1 {
      sum = sum + coeffs[j] * decoded[i - pred_order + j]
    }
    decoded[i] = decoded[i] + (sum >> qlevel)
  }
}

///|
/// AC-3 `float_to_fixed24`: `av_clip_int24(lrintf(f * (1 << 24)))`.
///
/// The vector body scales in `f32x4`, rounds with `f32x4_nearest` (the
/// `lrintf` default round-to-nearest-even), converts with
/// `i32x4_trunc_sat_f32x4_s`, then clamps to `[-2^23, 2^23-1]` — the
/// `cvtps2dq` + `packssdw` shape of `ac3dsp.asm`.
#cfg(any(target="native", target="wasm"))
pub fn ac3_float_to_fixed24_v128(
  dst : Array[Int32],
  src : Array[Float],
  len : Int32,
) -> Unit {
  let scale = @simd.f32x4_splat(16777216.0)
  let lo = @simd.i32x4_splat((0 - 8388608).reinterpret_as_uint())
  let hi = @simd.i32x4_splat(8388607)
  let mut i = 0
  while i + 4 <= len {
    let f = @simd.f32x4_const(src[i], src[i + 1], src[i + 2], src[i + 3])
    let r = @simd.f32x4_nearest(@simd.f32x4_mul(f, scale))
    let c = @simd.i32x4_trunc_sat_f32x4_s(r)
    ldv_store4(dst, i, @simd.i32x4_min_s(@simd.i32x4_max_s(c, lo), hi))
    i = i + 4
  }
  while i < len {
    let r = Float::from_double(src[i].to_double() * 16777216.0)
    let v = r.to_int()
    dst[i] = if v < -8388608 {
      -8388608
    } else if v > 8388607 {
      8388607
    } else {
      v
    }
    i = i + 1
  }
}

///|
/// FLAC encoder LPC residual (`libavcodec/flacencdsp.c`:
/// `ff_flac_enc_lpc_16`, against `x86/flacdsp.asm`-style paired
/// products): `res[i] = samples[i] - (Σ_j coefs[j] * samples[i-1-j] >>
/// shift)` for `i in order..n`. The accumulator is 64-bit, so the order of
/// the `i64x2` pair accumulation is unobservable. Returns `false` when a
/// residual leaves the 32-bit range, like the scalar port's `None`.
#cfg(any(target="native", target="wasm"))
pub fn flac_enc_lpc_residual_v128(
  samples : Array[Int64],
  n : Int32,
  order : Int32,
  coefs : Array[Int32],
  shift : Int32,
  res : Array[Int32],
) -> Bool {
  let mut i = order
  while i < n {
    let mut acc = @simd.i64x2_splat(0UL)
    let mut j = 0
    while j + 2 <= order {
      let c = @simd.i64x2_extend_low_i32x4_s(
        @simd.i32x4_const(
          coefs[j].reinterpret_as_uint(),
          coefs[j + 1].reinterpret_as_uint(),
          0U,
          0U,
        ),
      )
      let sv = @simd.i64x2_const(
        samples[i - 1 - j].reinterpret_as_uint64(),
        samples[i - 2 - j].reinterpret_as_uint64(),
      )
      acc = @simd.i64x2_add(acc, @simd.i64x2_mul(c, sv))
      j = j + 2
    }
    let mut sum : Int64 = @simd.i64x2_extract_lane(acc, 0).reinterpret_as_int64() +
      @simd.i64x2_extract_lane(acc, 1).reinterpret_as_int64()
    while j < order {
      sum = sum + coefs[j].to_int64() * samples[i - 1 - j]
      j = j + 1
    }
    let r = samples[i] - (sum >> shift)
    if r < -2147483648L || r > 2147483647L {
      return false
    }
    res[i] = r.to_int()
    i = i + 1
  }
  true
}

///|
/// Welch-windowed autocorrelation (`libavcodec/lpc.c`:
/// `lpc_apply_welch_window_c` + `lpc_compute_autocorr_c`, against
/// `libavcodec/x86/lpc.asm` SSE2 `f64x2` windowing and paired products).
/// Shared by FLAC and ALAC encoders (`flac_lpc_autocorr`).
///
/// The Welch window is elementwise `f64x2` (bit-exact with scalar). The
/// autocorrelation products are paired in `f64x2` and folded left-to-right
/// in the scalar order so every lag stays bit-identical to the scalar loop.
#cfg(any(target="native", target="wasm"))
pub fn lpc_welch_autocorr_v128(
  samples : Array[Int64],
  n : Int32,
  lag : Int32,
) -> Array[Double] {
  let windowed : Array[Double] = Array::make(n, 0.0)
  let c = 2.0 / (n - 1).to_double()
  let cv = @simd.f64x2_splat(c)
  let one = @simd.f64x2_splat(1.0)
  let mut i = 0
  while i + 2 <= n {
    let idx = @simd.f64x2_const(i.to_double(), (i + 1).to_double())
    let t = @simd.f64x2_sub(@simd.f64x2_mul(cv, idx), one)
    let w = @simd.f64x2_sub(one, @simd.f64x2_mul(t, t))
    let sv = @simd.f64x2_const(
      samples[i].to_double(),
      samples[i + 1].to_double(),
    )
    let prod = @simd.f64x2_mul(sv, w)
    windowed[i] = @simd.f64x2_extract_lane(prod, 0)
    windowed[i + 1] = @simd.f64x2_extract_lane(prod, 1)
    i = i + 2
  }
  while i < n {
    let t = c * i.to_double() - 1.0
    windowed[i] = samples[i].to_double() * (1.0 - t * t)
    i = i + 1
  }
  let autoc : Array[Double] = Array::make(lag + 1, 1.0)
  for j = 0; j <= lag; j = j + 1 {
    let mut sum = 1.0
    let mut k = j
    while k + 2 <= n {
      let a = @simd.f64x2_const(windowed[k], windowed[k + 1])
      let b = @simd.f64x2_const(windowed[k - j], windowed[k + 1 - j])
      let p = @simd.f64x2_mul(a, b)
      sum = sum + @simd.f64x2_extract_lane(p, 0)
      sum = sum + @simd.f64x2_extract_lane(p, 1)
      k = k + 2
    }
    while k < n {
      sum = sum + windowed[k] * windowed[k - j]
      k = k + 1
    }
    autoc[j] = sum
  }
  autoc
}

///|
/// 32-bit word byte-swap (`libavcodec/bswapdsp.c`: `bswap_buf`, against
/// `libavcodec/x86/bswapdsp.asm` SSSE3 `pshufb`). Swaps each 4-byte word
/// in `data[0 .. len & ~3]` using `i8x16_shuffle` (16 bytes per step).
#cfg(any(target="native", target="wasm"))
pub fn bswap32_buf_v128(data : BytesView) -> Bytes {
  let n = data.length() & -4
  let out : FixedArray[Byte] = FixedArray::make(n, b' ')
  let mut i = 0
  while i + 16 <= n {
    let v = @simd.i8x16_const(
      data[i],
      data[i + 1],
      data[i + 2],
      data[i + 3],
      data[i + 4],
      data[i + 5],
      data[i + 6],
      data[i + 7],
      data[i + 8],
      data[i + 9],
      data[i + 10],
      data[i + 11],
      data[i + 12],
      data[i + 13],
      data[i + 14],
      data[i + 15],
    )
    let sw = @simd.i8x16_shuffle(
      v, v, 3, 2, 1, 0, 7, 6, 5, 4, 11, 10, 9, 8, 15, 14, 13, 12,
    )
    @simd.v128_store(out, i, sw)
    i = i + 16
  }
  while i < n {
    out[i] = data[i + 3]
    out[i + 1] = data[i + 2]
    out[i + 2] = data[i + 1]
    out[i + 3] = data[i]
    i = i + 4
  }
  Bytes::from_array(out)
}

///|
/// `butterflies_fixed` (`libavutil/fixed_dsp.c`, against
/// `libavutil/x86/fixed_dsp.asm` SSE2 `psubd`/`paddd`), used by DCA
/// (`dca_butterflies_fixed`): `t = v1[i] - v2[i]; v1[i] += v2[i]; v2[i] = t`.
#cfg(any(target="native", target="wasm"))
pub fn butterflies_fixed_v128(
  v1 : FixedArray[Int32],
  v2 : FixedArray[Int32],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a = @simd.i32x4_const(
      v1[i].reinterpret_as_uint(),
      v1[i + 1].reinterpret_as_uint(),
      v1[i + 2].reinterpret_as_uint(),
      v1[i + 3].reinterpret_as_uint(),
    )
    let b = @simd.i32x4_const(
      v2[i].reinterpret_as_uint(),
      v2[i + 1].reinterpret_as_uint(),
      v2[i + 2].reinterpret_as_uint(),
      v2[i + 3].reinterpret_as_uint(),
    )
    let diff = @simd.i32x4_sub(a, b)
    let sum = @simd.i32x4_add(a, b)
    for k = 0; k < 4; k = k + 1 {
      v1[i + k] = @simd.i32x4_extract_lane(sum, k).reinterpret_as_int()
      v2[i + k] = @simd.i32x4_extract_lane(diff, k).reinterpret_as_int()
    }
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
/// `ac3_exponent_min` pair step (`libavcodec/ac3dsp.c`, against
/// `libavcodec/x86/ac3dsp.asm` SSE2 `pmin*`): `dst[i] = min(dst[i], src[i])`.
#cfg(any(target="native", target="wasm"))
pub fn ac3_exponent_min_pair_v128(
  dst : FixedArray[Int32],
  src : FixedArray[Int32],
  len : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= len {
    let a = @simd.i32x4_const(
      dst[i].reinterpret_as_uint(),
      dst[i + 1].reinterpret_as_uint(),
      dst[i + 2].reinterpret_as_uint(),
      dst[i + 3].reinterpret_as_uint(),
    )
    let b = @simd.i32x4_const(
      src[i].reinterpret_as_uint(),
      src[i + 1].reinterpret_as_uint(),
      src[i + 2].reinterpret_as_uint(),
      src[i + 3].reinterpret_as_uint(),
    )
    let m = @simd.i32x4_min_s(a, b)
    for k = 0; k < 4; k = k + 1 {
      dst[i + k] = @simd.i32x4_extract_lane(m, k).reinterpret_as_int()
    }
    i = i + 4
  }
  while i < len {
    if src[i] < dst[i] {
      dst[i] = src[i]
    }
    i = i + 1
  }
}

///|
/// `flac_decorrelate_indep/ls/rs/ms` (`libavcodec/flacdsp.c`, against
/// `libavcodec/x86/flacdsp.asm` SSE2/AVX). Interleaves stereo frames into
/// `samples` with left-shift `shift` (`bps < 32`), 4 stereo frames/step in
/// `i32x4`.
#cfg(any(target="native", target="wasm"))
pub fn flac_decorrelate_stereo_v128(
  ch0 : Array[Int32],
  ch1 : Array[Int32],
  samples : Array[Int32],
  blocksize : Int32,
  ch_mode : Int32,
  shift : Int32,
) -> Unit {
  let mut i = 0
  while i + 4 <= blocksize {
    let va = @simd.i32x4_const(
      ch0[i].reinterpret_as_uint(),
      ch0[i + 1].reinterpret_as_uint(),
      ch0[i + 2].reinterpret_as_uint(),
      ch0[i + 3].reinterpret_as_uint(),
    )
    let vb = @simd.i32x4_const(
      ch1[i].reinterpret_as_uint(),
      ch1[i + 1].reinterpret_as_uint(),
      ch1[i + 2].reinterpret_as_uint(),
      ch1[i + 3].reinterpret_as_uint(),
    )
    let (vl0, vr0) = if ch_mode == 1 {
      (va, @simd.i32x4_sub(va, vb))
    } else if ch_mode == 2 {
      (@simd.i32x4_add(va, vb), vb)
    } else if ch_mode == 3 {
      let mid = @simd.i32x4_sub(va, @simd.i32x4_shr_s(vb, 1))
      (@simd.i32x4_add(mid, vb), mid)
    } else {
      (va, vb)
    }
    let vl = @simd.i32x4_shl(vl0, shift)
    let vr = @simd.i32x4_shl(vr0, shift)
    for k = 0; k < 4; k = k + 1 {
      samples.push(@simd.i32x4_extract_lane(vl, k).reinterpret_as_int())
      samples.push(@simd.i32x4_extract_lane(vr, k).reinterpret_as_int())
    }
    i = i + 4
  }
  while i < blocksize {
    let a = ch0[i].reinterpret_as_uint()
    let b = ch1[i].reinterpret_as_uint()
    let (l, r) = if ch_mode == 1 {
      (a, a - b)
    } else if ch_mode == 2 {
      (a + b, b)
    } else if ch_mode == 3 {
      let mid = a - (ch1[i] >> 1).reinterpret_as_uint()
      (mid + b, mid)
    } else {
      (a, b)
    }
    samples.push((l << shift).reinterpret_as_int())
    samples.push((r << shift).reinterpret_as_int())
    i = i + 1
  }
}
