///|
test "libavfilter v128: volume gain, peak, mix and ebur128 stereo match scalar" {
  for len in [0, 1, 2, 3, 7, 16, 33] {
    let a = Array::makei(len, i => (i.to_double() - 10.5) * 0.07)
    let b = Array::makei(len + 3, i => (i.to_double() - 4.25) * -0.05)
    let a1 = Array::makei(len, i => a[i])
    let a2 = Array::makei(len, i => a[i])
    for i in 0..<len { a1[i] *= 0.75 }
    af_apply_gain_v128(a2, 0.75)
    assert_eq(a2, a1)

    let mut pk = 0.0
    for v in a { pk = pk.max(v.abs()) }
    assert_eq(af_sample_peak_v128(a), pk)

    let m = af_mix_plane_v128(a, b, 0.35)
    for i in 0..<(len + 3) {
      let dry = if i < len { a[i] } else { 0.0 }
      let wet = b[i]
      assert_eq(m[i], dry + wet * 0.35)
    }
  }
  // EBU R128 stereo biquad block vs scalar
  let l = Array::makei(480, i => @math.sin(i.to_double() * 0.13) * 0.5)
  let r = Array::makei(480, i => @math.cos(i.to_double() * 0.09) * 0.4)
  let s_l = loudness_filter(48000, true)
  let h_l = loudness_filter(48000, false)
  let s_r = loudness_filter(48000, true)
  let h_r = loudness_filter(48000, false)
  let mut e_l = 0.0
  let mut e_r = 0.0
  for i in 0..<480 {
    let fl = h_l.step(s_l.step(l[i]))
    let fr = h_r.step(s_r.step(r[i]))
    e_l += fl * fl
    e_r += fr * fr
  }
  let s0 = loudness_filter(48000, true)
  let h0 = loudness_filter(48000, false)
  let (eg, sz1l, sz2l, hz1l, hz2l, sz1r, sz2r, hz1r, hz2r) = af_ebur128_stereo_block_v128(
    l, r, 0, 480,
    s0.b0, s0.b1, s0.b2, s0.a1, s0.a2,
    h0.b0, h0.b1, h0.b2, h0.a1, h0.a2,
    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
  )
  assert_eq(eg, e_l + e_r)
  assert_eq(sz1l, s_l.z1)
  assert_eq(sz2l, s_l.z2)
  assert_eq(hz1l, h_l.z1)
  assert_eq(hz2l, h_l.z2)
  assert_eq(sz1r, s_r.z1)
  assert_eq(sz2r, s_r.z2)
  assert_eq(hz1r, h_r.z1)
  assert_eq(hz2r, h_r.z2)
}
