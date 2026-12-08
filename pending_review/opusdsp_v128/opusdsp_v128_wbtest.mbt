// Moved to the restricted opusdsp_v128 package on 2026-12-08.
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

///|
test "opusdsp v128: celt_pvq_search bit-exact across band sizes and pulse counts" {
  for n in [2, 3, 4, 6, 8, 12, 16, 24, 35] {
    let x = opr_gen(0x50565100U + n.reinterpret_as_uint(), n + 5)
    for k0 in [1, 3, 7, 15, 32] {
      let y1 = Array::make(n, 0)
      let y2 = Array::make(n, 0)
      // Scalar reference verbatim from opus_enc_pvq_search2
      let mut k = k0
      let mut res : Float = 0.0
      for i in 0..<n {
        res += x[2 + i].abs()
      }
      let scale : Float = Float::from_int(k) / (res + 1.1920928955078125e-7)
      let mut y_norm = 0
      let mut xy_norm : Float = 0.0
      for i in 0..<n {
        y1[i] = opv_rintf(scale * x[2 + i])
        y_norm += y1[i] * y1[i]
        xy_norm += Float::from_int(y1[i]) * x[2 + i]
        k -= y1[i].abs()
      }
      while k != 0 {
        let mut max_idx = 0
        let phase = if k > 0 { 1 } else { -1 }
        let mut max_num : Float = 0.0
        let mut max_den : Float = 1.0
        y_norm += 1
        for i in 0..<n {
          let ca = 1 ^ ((if y1[i] == 0 { 1 } else { 0 }) & (if phase < 0 { 1 } else { 0 }))
          let y_new = y_norm + 2 * phase * y1[i].abs()
          let mut xy_new : Float = xy_norm + Float::from_int(phase) * x[2 + i].abs()
          xy_new = xy_new * xy_new
          if ca != 0 && max_den * xy_new > Float::from_int(y_new) * max_num {
            max_den = Float::from_int(y_new)
            max_num = xy_new
            max_idx = i
          }
        }
        k -= phase
        let sign = if x[2 + max_idx] > 0.0 { 1 } else if x[2 + max_idx] < 0.0 { -1 } else { 0 }
        let effective = phase * sign
        xy_norm += Float::from_int(effective) * x[2 + max_idx]
        y_norm += 2 * effective * y1[max_idx]
        y1[max_idx] += effective
      }
      let ref_norm = Float::from_int(y_norm)
      let simd_norm = opus_celt_pvq_search_v128(x, 2, y2, k0, n)
      assert_eq(simd_norm.reinterpret_as_uint(), ref_norm.reinterpret_as_uint())
      assert_eq(y2, y1)
    }
  }
}
