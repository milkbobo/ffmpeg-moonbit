///|
test "swr resample v128: polyphase dot and linear dual-phase dot bit-exact" {
  let h : Array[Float] = Array::make(80, 0.0)
  let bank : FixedArray[Float] = FixedArray::make(160, 0.0)
  let mut s = 0x5752U
  for i = 0; i < 80; i = i + 1 {
    s = s * 1664525U + 1013904223U
    h[i] = Float::from_double(s.reinterpret_as_int().to_double() / 2147483648.0)
  }
  for i = 0; i < 160; i = i + 1 {
    s = s * 1664525U + 1013904223U
    bank[i] = Float::from_double(s.reinterpret_as_int().to_double() / 2147483648.0)
  }
  for fl in [1, 2, 3, 4, 5, 7, 16, 32, 33, 48] {
    let mut r1 : Float = 0.0
    let mut r2 : Float = 0.0
    let mut i = 0
    while i + 1 < fl {
      r1 = r1 + h[5 + i] * bank[12 + i]
      r2 = r2 + h[5 + i + 1] * bank[12 + i + 1]
      i = i + 2
    }
    if i < fl {
      r1 = r1 + h[5 + i] * bank[12 + i]
    }
    let want = r1 + r2
    let got = swr_resample_dot_v128(h, 5, bank, 12, fl)
    assert_eq(got.reinterpret_as_uint(), want.reinterpret_as_uint())

    let mut l1 : Float = 0.0
    let mut l2 : Float = 0.0
    for k in 0..<fl {
      l1 = l1 + h[5 + k] * bank[12 + k]
      l2 = l2 + h[5 + k] * bank[12 + 64 + k]
    }
    let (g1, g2) = swr_resample_dot_linear_v128(h, 5, bank, 12, 64, fl)
    assert_eq(g1.reinterpret_as_uint(), l1.reinterpret_as_uint())
    assert_eq(g2.reinterpret_as_uint(), l2.reinterpret_as_uint())
  }
}
