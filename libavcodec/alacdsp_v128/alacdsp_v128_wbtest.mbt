///|
fn ar_gen(seed : UInt32, n : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = s.reinterpret_as_int()
  }
  a
}

///|
test "alacdsp v128: decorrelate_stereo and append_extra_bits bit-exact" {
  for len in [0, 1, 3, 4, 5, 7, 8, 33] {
    let s0 = ar_gen(0x1111U + len.reinterpret_as_uint(), len + 4)
    let s1 = ar_gen(0x2222U + len.reinterpret_as_uint(), len + 4)
    for shift in [0, 4, 8, 16] {
      for weight in [-128, 0, 1, 64, 255] {
        let a0 = Array::makei(len + 4, i => s0[i])
        let a1 = Array::makei(len + 4, i => s1[i])
        let b0 = Array::makei(len + 4, i => s0[i])
        let b1 = Array::makei(len + 4, i => s1[i])
        for i = 0; i < len; i = i + 1 {
          let x0 = a0[i].reinterpret_as_uint()
          let y0 = a1[i].reinterpret_as_uint()
          let w = (y0 * weight.reinterpret_as_uint()).reinterpret_as_int() >> shift
          let a = x0 - w.reinterpret_as_uint()
          let b = y0 + a
          a0[i] = b.reinterpret_as_int()
          a1[i] = a.reinterpret_as_int()
        }
        alac_decorrelate_stereo_v128(b0, b1, len, shift, weight)
        assert_eq(b0, a0)
        assert_eq(b1, a1)
      }
    }
    let ext = ar_gen(0x3333U, 2 * len + 4)
    for eb in [1, 4, 8, 16] {
      let mask = (1 << eb) - 1
      let ex = Array::makei(2 * len + 4, i => ext[i] & mask)
      let m0 = Array::makei(len + 4, i => s0[i])
      let m1 = Array::makei(len + 4, i => s0[i])
      for i = 0; i < len; i = i + 1 {
        m0[i] = ((m0[i].reinterpret_as_uint() << eb) | ex[i].reinterpret_as_uint()).reinterpret_as_int()
      }
      alac_append_extra_bits_mono_v128(m1, ex, len, eb)
      assert_eq(m1, m0)

      let c0 = Array::makei(len + 4, i => s0[i])
      let c1 = Array::makei(len + 4, i => s1[i])
      let d0 = Array::makei(len + 4, i => s0[i])
      let d1 = Array::makei(len + 4, i => s1[i])
      for i = 0; i < len; i = i + 1 {
        c0[i] = ((c0[i].reinterpret_as_uint() << eb) | ex[i * 2].reinterpret_as_uint()).reinterpret_as_int()
        c1[i] = ((c1[i].reinterpret_as_uint() << eb) | ex[i * 2 + 1].reinterpret_as_uint()).reinterpret_as_int()
      }
      alac_append_extra_bits_stereo_v128(d0, d1, ex, len, eb)
      assert_eq(d0, c0)
      assert_eq(d1, c1)
    }
  }
}
