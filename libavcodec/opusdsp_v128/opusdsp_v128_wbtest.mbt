///|
fn opr_gen(seed : UInt32, n : Int32) -> Array[Float] {
  let a : Array[Float] = Array::make(n, 0.0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = Float::from_double(
      s.reinterpret_as_int().to_double() / 2147483648.0,
    )
  }
  a
}

///|
test "opusdsp v128: postfilter and overlap bit-exact with scalar" {
  let g0 : Float = 0.5
  let g1 : Float = 0.25
  let g2 : Float = 0.125
  for period in [4, 6, 15, 64, 127] {
    for len in [0, 1, 3, 4, 7, 120, 240] {
      let base = 200
      let src = opr_gen(0x4F505553U + period.reinterpret_as_uint(), base + len + 8)
      let a = Array::makei(src.length(), i => src[i])
      let b = Array::makei(src.length(), i => src[i])
      let mut x4 = a[base - period - 2]
      let mut x3 = a[base - period - 1]
      let mut x2 = a[base - period]
      let mut x1 = a[base - period + 1]
      for i in 0..<len {
        let x0 = a[base + i - period + 2]
        a[base + i] += g0 * x2 + g1 * (x1 + x3) + g2 * (x0 + x4)
        x4 = x3
        x3 = x2
        x2 = x1
        x1 = x0
      }
      opus_postfilter_v128(b, base, period, g0, g1, g2, len)
      assert_eq(b, a)
    }
  }
  let win_a = opr_gen(0xCE17U, 136)
  let win : FixedArray[Float] = FixedArray::makei(136, i => win_a[i])
  let buf_a = opr_gen(0x1234U, 200)
  let buf_b = Array::makei(200, i => buf_a[i])
  for i in 0..<60 {
    let j = 59 - i
    let a = buf_a[32 + i]
    let b = buf_a[32 + 60 + j]
    let wi = win[8 + i]
    let wj = win[68 + j]
    buf_a[32 + i] = a * wj - b * wi
    buf_a[32 + 60 + j] = a * wi + b * wj
  }
  opus_celt_overlap_v128(buf_b, 32, win)
  assert_eq(buf_b, buf_a)
}
