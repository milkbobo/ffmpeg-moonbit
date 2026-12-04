///|
/// Whitebox tests for the SIMD (`@v128`) lossless-audio DSP kernels
/// (`lossless_dsp_v128.mbt`).
///
/// The `lr_*` functions are verbatim transcriptions of the C reference
/// (`libavcodec/flacdsp_template.c` decorrelation, `flacdsp_lpc_template.c`
/// LPC) and of the scalar ports in `libavcodec/flac_decode.mbt`, plus the
/// AC-3 `float_to_fixed24` contract — the parent package's privates are not
/// visible from a subpackage, so the reference is carried here.

///|
/// Verbatim `flac_decorrelate_indep`. */
fn lr_decorrelate_indep(
  out : Array[Int32],
  out_off : Int32,
  in0 : Array[Int32],
  in_off : Int32,
  len : Int32,
  shift : Int32,
) -> Unit {
  for j = 0; j < len; j = j + 1 {
    out[out_off + j] = in0[in_off + j] << shift
  }
}

///|
/// Verbatim `flac_decorrelate_ls`. */
fn lr_decorrelate_ls(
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
  for i = 0; i < len; i = i + 1 {
    let a = in0[i0 + i]
    let b = in1[i1 + i]
    out0[o0 + i] = a << shift
    out1[o1 + i] = (a - b) << shift
  }
}

///|
/// Verbatim `flac_decorrelate_rs`. */
fn lr_decorrelate_rs(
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
  for i = 0; i < len; i = i + 1 {
    let a = in0[i0 + i]
    let b = in1[i1 + i]
    out0[o0 + i] = (a + b) << shift
    out1[o1 + i] = b << shift
  }
}

///|
/// Verbatim `flac_decorrelate_ms`. */
fn lr_decorrelate_ms(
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
  for i = 0; i < len; i = i + 1 {
    let a0 = in0[i0 + i]
    let b = in1[i1 + i]
    let a = a0 - (b >> 1)
    out0[o0 + i] = (a + b) << shift
    out1[o1 + i] = a << shift
  }
}

///|
/// Verbatim `flac_lpc_predict` (32-bit / wide variant). */
fn lr_lpc32(
  decoded : Array[Int32],
  coeffs : Array[Int32],
  pred_order : Int32,
  qlevel : Int32,
  blocksize : Int32,
) -> Unit {
  for i = pred_order; i < blocksize; i = i + 1 {
    let mut sum : Int64 = 0L
    for j = 0; j < pred_order; j = j + 1 {
      sum = sum + coeffs[j].to_int64() * decoded[i - pred_order + j].to_int64()
    }
    decoded[i] = (decoded[i].to_int64() + (sum >> qlevel)).to_int()
  }
}

///|
/// Verbatim `flac_lpc_predict` (16-bit / wrapping `int` variant). */
fn lr_lpc16(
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
/// Verbatim `flac_wasted_32_c`.
fn lr_wasted32(decoded : Array[Int32], wasted : Int32, len : Int32) -> Unit {
  for i = 0; i < len; i = i + 1 {
    decoded[i] = (decoded[i].reinterpret_as_uint() << wasted).reinterpret_as_int()
  }
}

///|
/// Verbatim `flac_wasted_33_c`.
fn lr_wasted33(
  decoded : Array[Int64],
  residual : Array[Int32],
  wasted : Int32,
  len : Int32,
) -> Unit {
  for i = 0; i < len; i = i + 1 {
    decoded[i] = residual[i].to_int64() << wasted
  }
}

///|
/// Verbatim `flac_lpc_33_c`.
fn lr_lpc33(
  decoded : Array[Int64],
  residual : Array[Int32],
  coeffs : Array[Int32],
  pred_order : Int32,
  qlevel : Int32,
  blocksize : Int32,
) -> Unit {
  for i = pred_order; i < blocksize; i = i + 1 {
    let mut sum = 0L
    for j = 0; j < pred_order; j = j + 1 {
      sum = sum + coeffs[j].to_int64() * decoded[i - pred_order + j]
    }
    decoded[i] = residual[i].to_int64() + (sum >> qlevel)
  }
}

///|
/// Verbatim `float_to_fixed24`: `lrintf(src * (1 << 24))`, i.e. the
/// f32 product rounded to nearest-even. (The C applies no int24 clamp here;
/// the caller guarantees the range, and the SIMD kernel keeps a clamp only
/// as a belt-and-braces guard.)
fn lr_float_to_fixed24(
  dst : Array[Int32],
  src : Array[Float],
  len : Int32,
) -> Unit {
  for i = 0; i < len; i = i + 1 {
    let scaled = Float::from_double(src[i].to_double() * 16777216.0)
    // round-half-to-even, the `lrintf` default mode
    let f = scaled.to_double()
    let fl = f.floor()
    let frac = f - fl
    let r = if frac > 0.5 {
      fl + 1.0
    } else if frac < 0.5 {
      fl
    } else if fl / 2.0 == (fl / 2.0).floor() {
      fl
    } else {
      fl + 1.0
    }
    let v = r.to_int()
    dst[i] = if v < -8388608 {
      -8388608
    } else if v > 8388607 {
      8388607
    } else {
      v
    }
  }
}

///|
/// Deterministic `Int32` generator (LCG) over a signed range. */
fn lr_gen(seed : UInt32, n : Int32, limit : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1103515245U + 12345U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() % (2 * limit + 1) - limit
  }
  a
}

///|
fn lr_copy(a : Array[Int32]) -> Array[Int32] {
  let b : Array[Int32] = Array::make(a.length(), 0)
  for i = 0; i < a.length(); i = i + 1 {
    b[i] = a[i]
  }
  b
}

///|
fn lr_same(a : Array[Int32], b : Array[Int32]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
test "lossless dsp v128: FLAC decorrelation (indep/ls/rs/ms) bit-exact" {
  for len in [1, 2, 3, 4, 8, 17, 64] {
    for shift in [0, 1, 2, 8] {
      for k = 0; k < 3; k = k + 1 {
        let seed = 0x9E3779B9U +
          len.reinterpret_as_uint() * 31U +
          shift.reinterpret_as_uint() * 7U +
          k.reinterpret_as_uint()
        let in0 = lr_gen(seed, len + 8, 1000000)
        let in1 = lr_gen(seed + 1234U, len + 8, 1000000)
        let o0 = 3
        let o1 = 2
        let i0 = 1
        let i1 = 4
        // indep
        let a0 = lr_gen(0x11111111U, len + 8, 1000)
        let a1 = lr_copy(a0)
        lr_decorrelate_indep(a0, o0, in0, i0, len, shift)
        flac_decorrelate_indep_v128(a1, o0, in0, i0, len, shift)
        assert_true(lr_same(a0, a1))
        // ls
        let b0 = lr_gen(0x22222222U, len + 8, 1000)
        let b1 = lr_copy(b0)
        let c0 = lr_gen(0x33333333U, len + 8, 1000)
        let c1 = lr_copy(c0)
        lr_decorrelate_ls(b0, o0, c0, o1, in0, i0, in1, i1, len, shift)
        flac_decorrelate_ls_v128(b1, o0, c1, o1, in0, i0, in1, i1, len, shift)
        assert_true(lr_same(b0, b1))
        assert_true(lr_same(c0, c1))
        // rs
        let d0 = lr_gen(0x44444444U, len + 8, 1000)
        let d1 = lr_copy(d0)
        let e0 = lr_gen(0x55555555U, len + 8, 1000)
        let e1 = lr_copy(e0)
        lr_decorrelate_rs(d0, o0, e0, o1, in0, i0, in1, i1, len, shift)
        flac_decorrelate_rs_v128(d1, o0, e1, o1, in0, i0, in1, i1, len, shift)
        assert_true(lr_same(d0, d1))
        assert_true(lr_same(e0, e1))
        // ms
        let f0 = lr_gen(0x66666666U, len + 8, 1000)
        let f1 = lr_copy(f0)
        let g0 = lr_gen(0x77777777U, len + 8, 1000)
        let g1 = lr_copy(g0)
        lr_decorrelate_ms(f0, o0, g0, o1, in0, i0, in1, i1, len, shift)
        flac_decorrelate_ms_v128(f1, o0, g1, o1, in0, i0, in1, i1, len, shift)
        assert_true(lr_same(f0, f1))
        assert_true(lr_same(g0, g1))
      }
    }
  }
}

///|
test "lossless dsp v128: FLAC decorrelation wrapping extremes" {
  // min/max int32 sources make the wrapping sub/add observable; the C
  // relies on two's-complement wrap (it stores into `unsigned` first).
  let len : Int32 = 9
  let shifts : Array[Int32] = [0, 1, 3]
  for shift in shifts {
    let vals : Array[Int32] = [
      0, 1, -1, 2147483647, -2147483648, 2147483647, -1, 0, 12345,
    ]
    let in0 = lr_copy(vals)
    let in1 = lr_copy(vals)
    let b0 = lr_gen(0xABU, len, 1000)
    let b1 = lr_copy(b0)
    let c0 = lr_gen(0xCDU, len, 1000)
    let c1 = lr_copy(c0)
    lr_decorrelate_ms(b0, 0, c0, 0, in0, 0, in1, 0, len, shift)
    flac_decorrelate_ms_v128(b1, 0, c1, 0, in0, 0, in1, 0, len, shift)
    assert_true(lr_same(b0, b1))
    assert_true(lr_same(c0, c1))
  }
}

///|
test "lossless dsp v128: FLAC lpc32 and lpc16 reconstruction" {
  for
    (pred_order, qlevel) in [
      (1, 9),
      (2, 12),
      (4, 15),
      (8, 12),
      (12, 15),
      (3, 5),
    ] {
    for blocksize in [pred_order + 1, 16, 64, 257] {
      for k = 0; k < 2; k = k + 1 {
        let seed = 0xABCDEF01U +
          pred_order.reinterpret_as_uint() * 13U +
          blocksize.reinterpret_as_uint()
        // 32-bit path: large residuals
        let dec = lr_gen(seed, blocksize, 1000000)
        let coeffs = lr_gen(seed + 77U, pred_order + 1, 32767)
        let a = lr_copy(dec)
        let b = lr_copy(dec)
        lr_lpc32(a, coeffs, pred_order, qlevel, blocksize)
        flac_lpc32_v128(b, coeffs, pred_order, qlevel, blocksize)
        assert_true(lr_same(a, b))
        // 16-bit path
        let dec2 = lr_gen(seed + 11U, blocksize, 30000)
        let c = lr_copy(dec2)
        let d = lr_copy(dec2)
        lr_lpc16(c, coeffs, pred_order, qlevel, blocksize)
        flac_lpc16_v128(d, coeffs, pred_order, qlevel, blocksize)
        assert_true(lr_same(c, d))
      }
    }
  }
}

///|
test "lossless dsp v128: FLAC wasted32/wasted33 bit-exact" {
  let vals : Array[Int32] = [
    0, 1, -1, 2147483647, -2147483648, 305419896, -19088743, 7, -7, 123456789,
  ]
  for wasted in [0, 1, 3, 31] {
    for len in [0, 1, 2, 3, 4, 5, 7, 8, 9, 17] {
      let src = Array::makei(len, i => vals[i % vals.length()])
      let a = lr_copy(src)
      let b = lr_copy(src)
      lr_wasted32(a, wasted, len)
      flac_wasted32_v128(b, wasted, len)
      assert_eq(b, a)

      let wide_a : Array[Int64] = Array::make(len, 0L)
      let wide_b : Array[Int64] = Array::make(len, 0L)
      lr_wasted33(wide_a, src, wasted, len)
      flac_wasted33_v128(wide_b, src, wasted, len)
      assert_eq(wide_b, wide_a)
    }
  }
}

///|
test "lossless dsp v128: FLAC wasted32/wasted33 independent C golden" {
  let src : Array[Int32] = [
    0, 1, -1, 2147483647, -2147483648, 305419896, -19088743, 7, -7, 123456789,
  ]
  let want32 : Array[Int32] = [
    0, 8, -8, -8, 0, -1851608128, -152709944, 56, -56, 987654312,
  ]
  let got32 = lr_copy(src)
  flac_wasted32_v128(got32, 3, src.length())
  assert_eq(got32, want32)

  let want33 : Array[Int64] = [
    0L, 8L, -8L, 17179869176L, -17179869184L, 2443359168L, -152709944L, 56L, -56L,
    987654312L,
  ]
  let got33 : Array[Int64] = Array::make(src.length(), 0L)
  flac_wasted33_v128(got33, src, 3, src.length())
  assert_eq(got33, want33)
}

///|
fn lr_gen64(seed : UInt32, n : Int32) -> Array[Int64] {
  let out : Array[Int64] = Array::make(n, 0L)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    let lo = s & 0xFFFFU
    s = s * 1664525U + 1013904223U
    let hi = s & 0xFFFFU
    let mag = lo.to_uint64() | (hi.to_uint64() << 16)
    out[i] = if (s & 0x80000000U) != 0U {
      mag.reinterpret_as_int64() - 4294967296L
    } else {
      mag.reinterpret_as_int64()
    }
  }
  out
}

///|
fn lr_copy64(a : Array[Int64]) -> Array[Int64] {
  Array::makei(a.length(), i => a[i])
}

///|
test "lossless dsp v128: FLAC lpc33 bit-exact across orders and tails" {
  for pred_order in [0, 1, 2, 3, 4, 5, 8, 16, 31, 32] {
    for qlevel in [0, 1, 9, 15, 31] {
      for blocksize in [pred_order, pred_order + 1, 64, 257] {
        let seed = 0x1234ABCDU +
          pred_order.reinterpret_as_uint() * 97U +
          qlevel.reinterpret_as_uint() * 7U +
          blocksize.reinterpret_as_uint()
        let decoded = lr_gen64(seed, blocksize)
        let residual = lr_gen(seed + 11U, blocksize, 1000000)
        let coeffs = lr_gen(seed + 29U, pred_order, 32767)
        let a = lr_copy64(decoded)
        let b = lr_copy64(decoded)
        lr_lpc33(a, residual, coeffs, pred_order, qlevel, blocksize)
        flac_lpc33_v128(b, residual, coeffs, pred_order, qlevel, blocksize)
        assert_eq(b, a)
      }
    }
  }
}

///|
test "lossless dsp v128: FLAC lpc33 independent C golden and int64 wrap" {
  let decoded : Array[Int64] = [
    -4294967295L, 2147483647L, -2147483648L, 1234567890L, -987654321L, 42L, -42L,
    2147483646L, -2147483647L,
  ]
  let residual : Array[Int32] = [
    0, 0, 0, 17, -19, 2147483647, -2147483648, 305419896, -19088743,
  ]
  let coeffs : Array[Int32] = [
    32767, -32768, 12345, -23456, 777, -888, 999, -1111, 2222, -3333,
  ]
  let want : Array[Int64] = [
    -4294967295L, 2147483647L, -2147483648L, 1234567890L, -987654321L, -519997154967L,
    -441396093443L, 22912561264416L, 42597438987477L,
  ]
  let got = lr_copy64(decoded)
  flac_lpc33_v128(got, residual, coeffs, 5, 9, decoded.length())
  assert_eq(got, want)

  let extreme : Array[Int64] = [
    -4294967296L, 4294967295L, -4294967296L, 4294967295L,
  ]
  let ext_residual : Array[Int32] = [1, -1, 2147483647, -2147483648]
  let ext_coeffs : Array[Int32] = [2147483647, -2147483648]
  let a = lr_copy64(extreme)
  let b = lr_copy64(extreme)
  lr_lpc33(a, ext_residual, ext_coeffs, 2, 0, extreme.length())
  flac_lpc33_v128(b, ext_residual, ext_coeffs, 2, 0, extreme.length())
  assert_eq(b, a)
}

///|
test "lossless dsp v128: AC-3 float_to_fixed24 rounding and clamping" {
  let vals : Array[Float] = [
    0.0, 1.0, -1.0, 0.5, -0.5, 0.25, 0.75, 1.5, 1.4999999, 1.0e-8, -1.0e-8, 100.0,
    -100.0, 1.0e30, -1.0e30, 0.0000001, 0.0000003, 127.99999, -128.0,
  ]
  let n = vals.length()
  let a : Array[Int32] = Array::make(n, 0)
  let b : Array[Int32] = Array::make(n, 0)
  lr_float_to_fixed24(a, vals, n)
  ac3_float_to_fixed24_v128(b, vals, n)
  for i = 0; i < n; i = i + 1 {
    assert_eq(b[i], a[i])
    assert_true(b[i] >= -8388608)
    assert_true(b[i] <= 8388607)
  }
  // exact scaling checks: 1.0*2^24 and 100.0*2^24 are both outside int24,
  // so they clamp to the int24 rails just like the C's caller-range
  // guarantee would; 0.5*2^24 = 2^23 is the largest in-range positive.
  assert_eq(b[0], 0)
  assert_eq(b[1], 8388607)
  assert_eq(b[2], -8388608)
  // 0.5*2^24 = 2^23 exactly, which is one past the int24 max -> clamps
  assert_eq(b[3], 8388607)
  assert_eq(b[13], 8388607)
  assert_eq(b[14], -8388608)
}

///|
/// Verbatim `flac_lpc_residual` (`libavcodec/flac_encode.mbt`).
fn flac_lpc_residual_ref(
  samples : Array[Int64],
  n : Int32,
  order : Int32,
  coefs : Array[Int32],
  shift : Int32,
) -> Array[Int32]? {
  let res : Array[Int32] = Array::make(n, 0)
  for i = order; i < n; i = i + 1 {
    let mut sum = 0L
    for j = 0; j < order; j = j + 1 {
      sum = sum + coefs[j].to_int64() * samples[i - 1 - j]
    }
    let r = samples[i] - (sum >> shift)
    if r < -2147483648L || r > 2147483647L {
      return None
    }
    res[i] = r.to_int()
  }
  Some(res)
}

///|
test "flac_enc_lpc_residual_v128: bit-exact with the scalar encoder residual" {
  let n : Int32 = 96
  for bits in [12, 16, 24, 33] {
    for order in [1, 2, 3, 8, 12, 16, 31, 32] {
      let samples : Array[Int64] = Array::make(n, 0L)
      let coefs : Array[Int32] = Array::make(order, 0)
      let mut s = 0x9E3779B9U + bits.reinterpret_as_uint()
      for i = 0; i < n; i = i + 1 {
        let v = (s * 1664525U + 1013904223U).reinterpret_as_int()
        samples[i] = (v >> (32 - bits)).to_int64()
        s = v.reinterpret_as_uint()
      }
      for j = 0; j < order; j = j + 1 {
        let v = (s * 1664525U + 1013904223U).reinterpret_as_int()
        coefs[j] = v >> 14
        s = v.reinterpret_as_uint()
      }
      let shift = 8 + bits % 9
      let want = flac_lpc_residual_ref(samples, n, order, coefs, shift)
      let got : Array[Int32] = Array::make(n, 0)
      let ok = flac_enc_lpc_residual_v128(samples, n, order, coefs, shift, got)
      match want {
        Some(w) => {
          assert_true(ok)
          assert_eq(got, w)
        }
        None => assert_false(ok)
      }
    }
  }
  // 33-bit samples with order 1: a residual outside int32 must be rejected
  let big : Array[Int64] = Array::make(4, 0L)
  big[0] = 4294967295L
  big[1] = -4294967295L
  big[2] = 0L
  big[3] = 0L
  let c1 : Array[Int32] = [1]
  let out : Array[Int32] = Array::make(4, 0)
  assert_false(flac_enc_lpc_residual_v128(big, 4, 1, c1, 14, out))
}

///|
/// Verbatim `flac_lpc_autocorr` (`libavcodec/flac_encode.mbt`).
fn lpc_welch_autocorr_ref(
  samples : Array[Int64],
  n : Int32,
  lag : Int32,
) -> Array[Double] {
  let windowed : Array[Double] = Array::make(n, 0.0)
  let c = 2.0 / (n - 1).to_double()
  for i = 0; i < n; i = i + 1 {
    let t = c * i.to_double() - 1.0
    windowed[i] = samples[i].to_double() * (1.0 - t * t)
  }
  let autoc : Array[Double] = Array::make(lag + 1, 1.0)
  for j = 0; j <= lag; j = j + 1 {
    let mut sum = 1.0
    for i = j; i < n; i = i + 1 {
      sum = sum + windowed[i] * windowed[i - j]
    }
    autoc[j] = sum
  }
  autoc
}

///|
test "lpc_welch_autocorr_v128 and bswap32_buf_v128: bit-exact with scalar" {
  for n in [2, 3, 16, 17, 64, 65] {
    let samples : Array[Int64] = Array::make(n, 0L)
    let mut s = 0x517CC1B7U + n.reinterpret_as_uint()
    for i = 0; i < n; i = i + 1 {
      s = s * 1664525U + 1013904223U
      samples[i] = (s.reinterpret_as_int() >> 8).to_int64()
    }
    let lag = if n - 1 < 12 { n - 1 } else { 12 }
    assert_eq(
      lpc_welch_autocorr_v128(samples, n, lag),
      lpc_welch_autocorr_ref(samples, n, lag),
    )
  }
  for len in [0, 3, 4, 7, 12, 16, 17, 20, 35, 64] {
    let raw = Bytes::makei(len, i => ((i * 73 + 19) & 0xFF).to_byte())
    let want = Bytes::makei(len & -4, i => raw[i ^ 3])
    assert_eq(bswap32_buf_v128(raw[:]), want)
  }
}

///|
test "butterflies_fixed_v128 and ac3_exponent_min_pair_v128: bit-exact" {
  for len in [0, 1, 3, 4, 7, 16, 256] {
    let a1 : FixedArray[Int32] = FixedArray::make(len, 0)
    let b1 : FixedArray[Int32] = FixedArray::make(len, 0)
    let mut s = 0xDCA0U + len.reinterpret_as_uint()
    for i = 0; i < len; i = i + 1 {
      s = s * 1664525U + 1013904223U
      a1[i] = s.reinterpret_as_int() >> 4
      s = s * 1664525U + 1013904223U
      b1[i] = s.reinterpret_as_int() >> 4
    }
    let a2 = FixedArray::makei(len, i => a1[i])
    let b2 = FixedArray::makei(len, i => b1[i])
    for i = 0; i < len; i = i + 1 {
      let t = a1[i] - b1[i]
      a1[i] = a1[i] + b1[i]
      b1[i] = t
    }
    butterflies_fixed_v128(a2, b2, len)
    assert_eq(a2, a1)
    assert_eq(b2, b1)

    let e1 = FixedArray::makei(len, i => a1[i])
    let e2 = FixedArray::makei(len, i => a1[i])
    for i = 0; i < len; i = i + 1 {
      if b1[i] < e1[i] {
        e1[i] = b1[i]
      }
    }
    ac3_exponent_min_pair_v128(e2, b1, len)
    assert_eq(e2, e1)
  }
}

///|
test "lossless_dsp v128: flac_decorrelate_stereo_v128 matches scalar for all modes" {
  for n in [0, 1, 3, 4, 7, 16, 33] {
    let ch0 = Array::makei(n, i => (i * 12345 - 67890) ^ (i << 9))
    let ch1 = Array::makei(n, i => (i * -9876 + 54321) ^ (i << 7))
    for mode in 0..<=3 {
      for shift in [0, 4, 8] {
        let s1 : Array[Int32] = []
        let s2 : Array[Int32] = []
        for i = 0; i < n; i = i + 1 {
          let a = ch0[i].reinterpret_as_uint()
          let b = ch1[i].reinterpret_as_uint()
          let (l, r) = if mode == 1 {
            (a, a - b)
          } else if mode == 2 {
            (a + b, b)
          } else if mode == 3 {
            let mid = a - (ch1[i] >> 1).reinterpret_as_uint()
            (mid + b, mid)
          } else {
            (a, b)
          }
          s1.push((l << shift).reinterpret_as_int())
          s1.push((r << shift).reinterpret_as_int())
        }
        flac_decorrelate_stereo_v128(ch0, ch1, s2, n, mode, shift)
        assert_eq(s2, s1)
      }
    }
  }
}
