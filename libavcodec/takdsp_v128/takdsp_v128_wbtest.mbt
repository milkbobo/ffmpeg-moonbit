///|
/// Whitebox tests for `takdsp_v128.mbt`.
///
/// The `tr_*` functions are verbatim transcriptions of the scalar port
/// (`libavcodec/tak_dsp.mbt`); the parent package's privates are not
/// visible from a subpackage, so the reference is carried here.

///|
fn tr_add(a : Int32, b : Int32) -> Int32 {
  (a.reinterpret_as_uint() + b.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn tr_sub(a : Int32, b : Int32) -> Int32 {
  (a.reinterpret_as_uint() - b.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn tr_ls(p1 : Array[Int32], p2 : Array[Int32], off : Int32, length : Int32) -> Unit {
  for i in 0..<length {
    p2[off + i] = tr_add(p1[off + i], p2[off + i])
  }
}

///|
fn tr_sr(p1 : Array[Int32], p2 : Array[Int32], off : Int32, length : Int32) -> Unit {
  for i in 0..<length {
    p1[off + i] = tr_sub(p2[off + i], p1[off + i])
  }
}

///|
fn tr_sm(p1 : Array[Int32], p2 : Array[Int32], off : Int32, length : Int32) -> Unit {
  for i in 0..<length {
    let a = tr_sub(p1[off + i], p2[off + i] >> 1)
    p1[off + i] = a
    p2[off + i] = tr_add(a, p2[off + i])
  }
}

///|
fn tr_sf(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
  dshift : Int32,
  dfactor : Int32,
) -> Unit {
  for i in 0..<length {
    let shifted = (p2[off + i] >> dshift).reinterpret_as_uint()
    let scaled = dfactor.reinterpret_as_uint() * shifted + 128U
    let reconstructed = ((scaled.reinterpret_as_int() >> 8).reinterpret_as_uint() <<
    dshift).reinterpret_as_int()
    p1[off + i] = tr_sub(reconstructed, p1[off + i])
  }
}

///|
/// Full-range `i32` generator (LCG). */
fn tr_gen_i32(seed : UInt32, n : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = s.reinterpret_as_int()
  }
  a
}

///|
test "takdsp v128: ls/sr/sm/sf bit-exact over lengths, offsets and seeds" {
  let lengths = [0, 1, 2, 3, 4, 5, 7, 8, 9, 12, 16, 31, 32, 33, 64]
  for seed in [0x9E3779B9U, 0x5A5A5A5AU, 0x13572468U, 0xFEDCBA98U] {
    let a = tr_gen_i32(seed, 80)
    let b = tr_gen_i32(seed ^ 0x0BADF00DU, 80)
    for off in [0, 1, 3, 5] {
      for n in lengths {
        let c1 = Array::makei(80, i => a[i])
        let c2 = Array::makei(80, i => b[i])
        let d1 = Array::makei(80, i => a[i])
        let d2 = Array::makei(80, i => b[i])
        tr_ls(c1, c2, off, n)
        tak_decorrelate_ls_v128(d1, d2, off, n)
        assert_eq(d1, c1)
        assert_eq(d2, c2)

        let c1 = Array::makei(80, i => a[i])
        let c2 = Array::makei(80, i => b[i])
        let d1 = Array::makei(80, i => a[i])
        let d2 = Array::makei(80, i => b[i])
        tr_sr(c1, c2, off, n)
        tak_decorrelate_sr_v128(d1, d2, off, n)
        assert_eq(d1, c1)
        assert_eq(d2, c2)

        let c1 = Array::makei(80, i => a[i])
        let c2 = Array::makei(80, i => b[i])
        let d1 = Array::makei(80, i => a[i])
        let d2 = Array::makei(80, i => b[i])
        tr_sm(c1, c2, off, n)
        tak_decorrelate_sm_v128(d1, d2, off, n)
        assert_eq(d1, c1)
        assert_eq(d2, c2)

        for dshift in [1, 2, 5, 9, 15] {
          for dfactor in [0, 1, -1, 255, 256, 65535, 0x7FFFFFFF, -0x80000000] {
            let c1 = Array::makei(80, i => a[i])
            let c2 = Array::makei(80, i => b[i])
            let d1 = Array::makei(80, i => a[i])
            let d2 = Array::makei(80, i => b[i])
            tr_sf(c1, c2, off, n, dshift, dfactor)
            tak_decorrelate_sf_v128(d1, d2, off, n, dshift, dfactor)
            assert_eq(d1, c1)
            assert_eq(d2, c2)
          }
        }
      }
    }
  }
}

///|
/// Verbatim `tak_scalar_signed`. */
fn tr_scalar_signed(
  residues : Array[Int32],
  filter : Array[Int32],
  residue_off : Int32,
  filter_off : Int32,
  length : Int32,
) -> Int32 {
  let mut sum = 0U
  for i in 0..<length {
    let product = (residues[residue_off + i] << 16 >> 16) *
      (filter[filter_off + i] << 16 >> 16)
    sum = sum + product.reinterpret_as_uint()
  }
  sum.reinterpret_as_int()
}

///|
test "takdsp v128: scalarproduct_int16 bit-exact over lengths and offsets" {
  let r = tr_gen_i32(0xABCDEFU, 40)
  let f = tr_gen_i32(0x1234567U, 40)
  // keep the residues and filter in the int16 range the codec stores
  for i = 0; i < 40; i = i + 1 {
    r[i] = r[i] << 16 >> 16
    f[i] = f[i] << 16 >> 16
  }
  for roff in [0, 1, 5] {
    for foff in [0, 2] {
      for length in [0, 1, 2, 7, 8, 9, 15, 16, 17] {
        assert_eq(
          tak_scalarproduct_int16_v128(r, f, roff, foff, length),
          tr_scalar_signed(r, f, roff, foff, length),
        )
      }
    }
  }
}

///|
test "takdsp v128: scalarproduct_int16_fixed bit-exact (ra144 40-tap energy)" {
  let r = tr_gen_i32(0x1440U, 48)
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
