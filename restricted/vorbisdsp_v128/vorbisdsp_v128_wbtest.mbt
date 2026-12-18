// Moved to the restricted vorbisdsp_v128 package on 2026-12-08.
///|
fn vr_ref(
  vec : Array[Double],
  mag_off : Int32,
  ang_off : Int32,
  len : Int32,
) -> Unit {
  for i = 0; i < len; i = i + 1 {
    let magi = vec[mag_off + i]
    let angi = vec[ang_off + i]
    if magi > 0.0 {
      if angi > 0.0 {
        vec[ang_off + i] = magi - angi
      } else {
        vec[ang_off + i] = magi
        vec[mag_off + i] = magi + angi
      }
    } else if angi > 0.0 {
      vec[ang_off + i] = magi + angi
    } else {
      vec[ang_off + i] = magi
      vec[mag_off + i] = magi - angi
    }
  }
}

///|
test "vorbisdsp v128: inverse_coupling bit-exact including +-0.0" {
  // All sign combinations including +-0.0
  let edge_m : Array[Double] = [-2.5, -0.0, 0.0, 2.5, -1.25, 1.25, -0.0, 0.0]
  let edge_a : Array[Double] = [-0.5, -0.0, 0.0, 0.5, 0.75, -0.75, 0.0, -0.0]
  let a = Array::make(16, 0.0)
  for i = 0; i < 8; i = i + 1 {
    a[i] = edge_m[i]
    a[8 + i] = edge_a[i]
  }
  let b = Array::makei(16, i => a[i])
  vr_ref(a, 0, 8, 8)
  vorbis_inverse_coupling_v128(b, 0, 8, 8)
  for i = 0; i < 16; i = i + 1 {
    assert_eq(b[i].reinterpret_as_uint64(), a[i].reinterpret_as_uint64())
  }
  // Random lengths including odd tails
  for len in [0, 1, 2, 3, 7, 16, 65] {
    let v : Array[Double] = Array::make(2 * len + 4, 0.0)
    let mut s = 0x564F5242U + len.reinterpret_as_uint()
    for i = 0; i < v.length(); i = i + 1 {
      s = s * 1664525U + 1013904223U
      v[i] = s.reinterpret_as_int().to_double() / 536870912.0
    }
    let w = Array::makei(v.length(), i => v[i])
    vr_ref(v, 1, len + 2, len)
    vorbis_inverse_coupling_v128(w, 1, len + 2, len)
    for i = 0; i < v.length(); i = i + 1 {
      assert_eq(w[i].reinterpret_as_uint64(), v[i].reinterpret_as_uint64())
    }
  }
}
