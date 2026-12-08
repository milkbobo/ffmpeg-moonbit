///|
/// Whitebox tests for `ttadsp_v128.mbt`.
///
/// `tr_filter` is a verbatim transcription of the scalar port
/// (`libavcodec/tta.mbt`: `tta_filter_process`).

///|
fn tr_filter(
  qm : FixedArray[Int32],
  dx : FixedArray[Int32],
  dl : FixedArray[Int32],
  error : Int32,
  input : Int32,
  shift : Int32,
  round : Int32,
  encode : Bool,
) -> (Int32, Int32) {
  let mut error = error
  if error < 0 {
    for i = 0; i < 8; i = i + 1 {
      qm[i] = qm[i] - dx[i]
    }
  } else if error > 0 {
    for i = 0; i < 8; i = i + 1 {
      qm[i] = qm[i] + dx[i]
    }
  }
  let mut r = round
  for i = 0; i < 8; i = i + 1 {
    r = r + dl[i] * qm[i]
  }
  dx[0] = dx[1]
  dx[1] = dx[2]
  dx[2] = dx[3]
  dx[3] = dx[4]
  dl[0] = dl[1]
  dl[1] = dl[2]
  dl[2] = dl[3]
  dl[3] = dl[4]
  dx[4] = (dl[4] >> 30) | 1
  dx[5] = ((dl[5] >> 30) | 2) & -2
  dx[6] = ((dl[6] >> 30) | 2) & -2
  dx[7] = ((dl[7] >> 30) | 4) & -4
  let correction = r >> shift
  let signal = if encode { input } else { input + correction }
  let residual = if encode { input - correction } else { input }
  error = residual
  dl[4] = -dl[5]
  dl[5] = -dl[6]
  dl[6] = signal - dl[7]
  dl[7] = signal
  dl[5] = dl[5] + dl[6]
  dl[4] = dl[4] + dl[5]
  (if encode { residual } else { signal }, error)
}

///|
fn tr_gen(seed : UInt32, n : Int32, bits : Int32) -> FixedArray[Int32] {
  let a : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    let v = (s * 1664525U + 1013904223U).reinterpret_as_int()
    a[i] = v >> (32 - bits)
    s = v.reinterpret_as_uint()
  }
  a
}

///|
fn tr_copy(a : FixedArray[Int32]) -> FixedArray[Int32] {
  FixedArray::makei(a.length(), i => a[i])
}

///|
test "ttadsp v128: filter_process decode and encode bit-exact per sample" {
  for encode in [false, true] {
    for shift in [10, 12, 16] {
      for round in [1 << (shift - 1), 0, 7] {
        for seed in [0x9E3779B9U, 0x5A5A5A5AU, 0x13572468U] {
          let inputs = tr_gen(seed, 64, 24)
          let qm_a = tr_gen(seed ^ 11U, 8, 16)
          let dx_a = tr_gen(seed ^ 22U, 8, 16)
          let dl_a = tr_gen(seed ^ 33U, 8, 24)
          let qm_b = tr_copy(qm_a)
          let dx_b = tr_copy(dx_a)
          let dl_b = tr_copy(dl_a)
          let mut ea = 0
          let mut eb = 0
          for i = 0; i < 64; i = i + 1 {
            let (oa, na) = tr_filter(
              qm_a, dx_a, dl_a, ea, inputs[i], shift, round, encode,
            )
            let (ob, nb) = tta_filter_process_v128(
              qm_b, dx_b, dl_b, eb, inputs[i], shift, round, encode,
            )
            assert_eq(ob, oa)
            assert_eq(nb, na)
            ea = na
            eb = nb
          }
          assert_eq(qm_b, qm_a)
          assert_eq(dx_b, dx_a)
          assert_eq(dl_b, dl_a)
        }
      }
    }
  }
}
