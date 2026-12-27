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
test "ac3_exponent_min_pair_v128 matches the scalar minimum" {
  for len in [0, 1, 3, 4, 7, 16, 256] {
    let a1 = FixedArray::makei(len, i => i * 31 % 17 - 9)
    let b1 = FixedArray::makei(len, i => i * 17 % 29 - 14)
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
test "ac3dsp v128: ac3_extract_exponents_fixed bit-exact" {
  let coef : FixedArray[Int32] = FixedArray::make(256, 0)
  let mut s = 0xAC3EU
  for i = 0; i < 256; i = i + 1 {
    s = s * 1664525U + 1013904223U
    coef[i] = if i % 11 == 0 { 0 } else { s.reinterpret_as_int() >> 8 }
  }
  let want : FixedArray[Int32] = FixedArray::make(256, 0)
  let got : FixedArray[Int32] = FixedArray::make(256, 0)
  for i = 0; i < 256; i = i + 1 {
    let a = if coef[i] < 0 { -coef[i] } else { coef[i] }
    want[i] = if a != 0 { 23 - (31 - a.clz()) } else { 24 }
  }
  ac3_extract_exponents_fixed_v128(got, coef, 256)
  assert_eq(got, want)
}

///|
test "ac3dsp v128: ac3 window, sum_square_butterfly, rematrixing bit-exact" {
  let n = 256
  let in0 : FixedArray[Int32] = FixedArray::makei(n + 5, i => {
    (i * 19381 - 123456) << 4
  })
  let in1 : FixedArray[Int32] = FixedArray::makei(n + 5, i => {
    (i * -17123 + 98765) << 4
  })
  let win : FixedArray[Int32] = FixedArray::makei(n, i => i * 8388607 / n)
  let w1 : FixedArray[Int32] = FixedArray::make(2 * n, 0)
  let w2 : FixedArray[Int32] = FixedArray::make(2 * n, 0)
  for i = 0; i < n; i = i + 1 {
    w1[i] = ((in0[2 + i].to_int64() * win[i].to_int64() + 0x40000000L) >> 31).to_int()
    w1[n + i] = ((
      in1[3 + i].to_int64() * win[n - 1 - i].to_int64() + 0x40000000L
    ) >>
    31).to_int()
  }
  ac3_apply_mdct_window_fixed_v128(w2, in0, 2, in1, 3, win, n)
  assert_eq(w2, w1)

  // sum_square_butterfly_int32 + rematrixing
  let c0 : FixedArray[Int32] = FixedArray::makei(64, i => i * 4093 - 91000)
  let c1 : FixedArray[Int32] = FixedArray::makei(64, i => i * -3517 + 77000)
  let mut s0 = 0L
  let mut s1 = 0L
  let mut s2 = 0L
  let mut s3 = 0L
  for i = 13; i < 60; i = i + 1 {
    let lt = c0[i].to_int64()
    let rt = c1[i].to_int64()
    let md = lt + rt
    let sd = lt - rt
    s0 += lt * lt
    s1 += rt * rt
    s2 += md * md
    s3 += sd * sd
  }
  let (g0, g1, g2, g3) = ac3_sum_square_butterfly_int32_v128(c0, c1, 13, 60)
  assert_eq((g0, g1, g2, g3), (s0, s1, s2, s3))

  let r0a : FixedArray[Int32] = FixedArray::makei(64, i => c0[i])
  let r1a : FixedArray[Int32] = FixedArray::makei(64, i => c1[i])
  let r0b : FixedArray[Int32] = FixedArray::makei(64, i => c0[i])
  let r1b : FixedArray[Int32] = FixedArray::makei(64, i => c1[i])
  for i = 13; i < 60; i = i + 1 {
    let lt = r0a[i]
    let rt = r1a[i]
    r0a[i] = (lt + rt) >> 1
    r1a[i] = (lt - rt) >> 1
  }
  ac3_apply_rematrixing_band_v128(r0b, r1b, 13, 60)
  assert_eq(r0b, r0a)
  assert_eq(r1b, r1a)
}
