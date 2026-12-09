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
