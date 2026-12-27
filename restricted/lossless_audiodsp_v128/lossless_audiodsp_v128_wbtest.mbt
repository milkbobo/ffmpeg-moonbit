///|
/// Whitebox tests for `lossless_audiodsp_v128.mbt`.
///
/// The `lr_*` functions transcribe the scalar loop of `revert_cdlms`
/// (`libavcodec/wmalossless_tile.mbt`) for both sample widths.

///|
fn lr_i16(v : Int32) -> Int32 {
  v << 16 >> 16
}

///|
fn lr_scalar(
  v1 : Array[Int32],
  v2 : Array[Int32],
  v3 : Array[Int32],
  off2 : Int32,
  off3 : Int32,
  order : Int32,
  mul : Int32,
  wide : Bool,
) -> Int32 {
  let mut pred : Int32 = 0
  for i in 0..<order {
    let coef = lr_i16(v1[i])
    let previous = if wide { v2[off2 + i] } else { lr_i16(v2[off2 + i]) }
    let update = lr_i16(v3[off3 + i])
    let product = if wide {
      coef.reinterpret_as_uint() * previous.reinterpret_as_uint()
    } else {
      (coef * previous).reinterpret_as_uint()
    }
    pred = (pred.reinterpret_as_uint() + product).reinterpret_as_int()
    v1[i] = lr_i16(coef + mul * update)
  }
  pred
}

///|
fn lr_gen(seed : UInt32, n : Int32, bits : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let s = seed
  for i = 0; i < n; i = i + 1 {
    let v = (s * 1664525U + 1013904223U).reinterpret_as_int()
    a[i] = v >> (32 - bits)
  }
  a
}

///|
test "lossless_audiodsp v128: int16 and int32 madd dot bit-exact" {
  let orders = [0, 1, 7, 8, 9, 15, 16, 17, 32, 48]
  let n : Int32 = 128
  for seed in [0x9E3779B9U, 0x5A5A5A5AU, 0x13572468U] {
    // 16-bit streams: products stay well inside int32
    let c1 = lr_gen(seed, n, 16)
    let c2 = lr_gen(seed ^ 0x0BADF00DU, n, 16)
    let c3 = lr_gen(seed ^ 0xDEADBEEFU, n, 16)
    for off in [0, 1, 16] {
      for order in orders {
        for mul in [0, 1, 4, 5, 65535] {
          let a1 = Array::makei(n, i => c1[i])
          let b1 = Array::makei(n, i => c1[i])
          let r = lr_scalar(a1, c2, c3, off, off, order, mul, false)
          let s = wmall_sp_and_madd_i16_v128(b1, c2, c3, off, off, order, mul)
          assert_eq(s, r)
          assert_eq(b1, a1)
        }
      }
    }
    // 24-bit streams: v2 is a full int32, so keep products inside int32
    let d1 = lr_gen(seed, n, 16)
    let d2 = lr_gen(seed ^ 0x0BADF00DU, n, 8)
    let d3 = lr_gen(seed ^ 0xDEADBEEFU, n, 16)
    for order in orders {
      for mul in [0, 1, 4, 5, 65535] {
        let a1 = Array::makei(n, i => d1[i])
        let b1 = Array::makei(n, i => d1[i])
        let r = lr_scalar(a1, d2, d3, 3, 5, order, mul, true)
        let s = wmall_sp_and_madd_i32_v128(b1, d2, d3, 3, 5, order, mul)
        assert_eq(s, r)
        assert_eq(b1, a1)
      }
    }
  }
}

///|
test "lossless_audiodsp v128: max order with realistic coef magnitude" {
  // Largest supported aligned order (256) with prevvalues at the extremes and
  // coefs within +-128: the product sum stays inside int32, where the lane
  // order of the reduction is unobservable.
  let n : Int32 = 256
  let v1 = lr_gen(0xC0FFEEU, n, 8)
  let v2 = Array::makei(n, i => if i % 2 == 0 { 32767 } else { -32768 })
  let v3 = lr_gen(0xBEEFU, n, 16)
  let a1 = Array::makei(n, i => v1[i])
  let b1 = Array::makei(n, i => v1[i])
  let r = lr_scalar(a1, v2, v3, 0, 0, n, 5, false)
  let s = wmall_sp_and_madd_i16_v128(b1, v2, v3, 0, 0, n, 5)
  assert_eq(s, r)
  assert_eq(b1, a1)
}

///|
test "lossless_audiodsp v128: ape FixedArray[Int16] madd dot bit-exact" {
  for order in [16, 32, 64, 256] {
    let raw = lr_gen(0x415045U + order.reinterpret_as_uint(), order * 3, 12)
    let a : FixedArray[Int16] = FixedArray::makei(order * 3, i => {
      Int16::from_int(raw[i])
    })
    let b : FixedArray[Int16] = FixedArray::makei(order * 3, i => a[i])
    for mul in [-1, 0, 1] {
      let mut want = 0U
      for i = 0; i < order; i = i + 1 {
        let v1 = a[i].to_int()
        let v2 = a[order * 2 + i].to_int()
        let v3 = a[order + i].to_int()
        want = want + v1.reinterpret_as_uint() * v2.reinterpret_as_uint()
        a[i] = Int16::from_int(v1 + v3 * mul)
      }
      let got = ape_sp_and_madd_i16_v128(b, order * 2, order, order, mul)
      assert_eq(got, want.reinterpret_as_int())
      assert_eq(b, a)
    }
  }
}

///|
test "lossless_audiodsp v128: scalarproduct_int16_fixed bit-exact (ra144 40-tap energy)" {
  let r : Array[Int32] = []
  let mut s = 0x1440U
  for i = 0; i < 48; i = i + 1 {
    s = s * 1664525U + 1013904223U
    r.push(s.reinterpret_as_int())
  }
  let a : FixedArray[Int32] = FixedArray::makei(48, i => r[i] << 16 >> 16)
  for length in [0, 1, 7, 8, 16, 40, 41] {
    let mut want = 0U
    for i = 0; i < length; i = i + 1 {
      want = want + (a[i] * a[i]).reinterpret_as_uint()
    }
    assert_eq(
      scalarproduct_int16_fixed_v128(a, a, length),
      want.reinterpret_as_int(),
    )
  }
}
