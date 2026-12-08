///|
fn mr_gen(seed : UInt32, n : Int32, shift : Int32) -> FixedArray[Int32] {
  let a : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = s.reinterpret_as_int() >> shift
  }
  a
}

///|
test "mlpdsp v128: rematrix_channel bit-exact across channel counts and noise" {
  let stride = 8
  let blockpos = 40
  let noise = mr_gen(0x4D4C50U, 128, 24)
  let blsbs = mr_gen(0xBEEFU, blockpos * stride, 28)
  let coeffs = mr_gen(0xCAFEU, 4 * stride, 16)
  for maxchan in [1, 2, 5, 7] {
    for noise_shift in [0, 3, 7] {
      let a = mr_gen(0x1357U + maxchan.reinterpret_as_uint(), blockpos * stride, 8)
      let b = FixedArray::makei(a.length(), i => a[i])
      let dest_ch = 1
      let mat = 2
      let mask = -(1 << 2)
      let mut idx = 3
      let idx2 = 7
      for i = 0; i < blockpos; i = i + 1 {
        let base = i * stride
        let mut accum : Int64 = 0
        for src = 0; src <= maxchan; src = src + 1 {
          accum += a[base + src].to_int64() * coeffs[mat * stride + src].to_int64()
        }
        if noise_shift != 0 {
          idx = idx & 127
          accum += noise[idx].to_int64() * (1 << (noise_shift + 7)).to_int64()
          idx += idx2
        }
        a[base + dest_ch] = (((accum >> 14) & mask.to_int64()) +
        blsbs[base + mat].to_int64()).to_int()
      }
      mlp_rematrix_channel_v128(
        b, coeffs, mat * stride, noise, blsbs, blockpos, maxchan, stride,
        dest_ch, mat, mask, noise_shift, 127, 3, idx2,
      )
      assert_eq(b, a)
    }
  }
}
