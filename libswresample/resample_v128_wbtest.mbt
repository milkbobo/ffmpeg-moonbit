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
    // Common kernel reference: one eight-lane accumulator advanced
    // with fused multiply-adds, then the asm horizontal reduction.
    let ra : Array[Float] = Array::make(8, 0.0)
    let mut k = 0
    while k + 8 <= fl {
      for lane in 0..<8 {
        ra[lane] = swr_fma32(h[5 + k + lane], bank[12 + k + lane], ra[lane])
      }
      k = k + 8
    }
    while k < fl {
      ra[k % 8] = swr_fma32(h[5 + k], bank[12 + k], ra[k % 8])
      k = k + 1
    }
    let want = swr_v128_reduce_fma3_of(ra)
    let got = swr_resample_dot_v128(h, 5, bank, 12, fl)
    assert_eq(got.reinterpret_as_uint(), want.reinterpret_as_uint())

    // Linear kernel reference: eight lane accumulators advanced with
    // fused multiply-adds (Double-emulated, one rounding), then the asm's
    // horizontal reduction.
    let la : Array[Float] = Array::make(8, 0.0)
    let lb : Array[Float] = Array::make(8, 0.0)
    let mut k = 0
    while k + 8 <= fl {
      for lane in 0..<8 {
        la[lane] = swr_fma32(h[5 + k + lane], bank[12 + k + lane], la[lane])
        lb[lane] = swr_fma32(
          h[5 + k + lane],
          bank[12 + 64 + k + lane],
          lb[lane],
        )
      }
      k = k + 8
    }
    while k < fl {
      la[k % 8] = swr_fma32(h[5 + k], bank[12 + k], la[k % 8])
      lb[k % 8] = swr_fma32(h[5 + k], bank[12 + 64 + k], lb[k % 8])
      k = k + 1
    }
    let (g1, g2) = swr_resample_dot_linear_v128(h, 5, bank, 12, 64, fl)
    assert_eq(g1.reinterpret_as_uint(), swr_v128_reduce_fma3_of(la).reinterpret_as_uint())
    assert_eq(g2.reinterpret_as_uint(), swr_v128_reduce_fma3_of(lb).reinterpret_as_uint())
  }
}

///|
/// Reference of the asm horizontal reduction over eight lane accumulators.
fn swr_v128_reduce_fma3_of(l : Array[Float]) -> Float {
  let r = [l[0] + l[4], l[1] + l[5], l[2] + l[6], l[3] + l[7]]
  let s0 = r[0] + r[2]
  let s1 = r[1] + r[3]
  s0 + s1
}
