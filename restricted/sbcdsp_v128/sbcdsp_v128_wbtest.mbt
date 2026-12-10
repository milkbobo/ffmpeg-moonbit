///|
/// Whitebox tests for `sbcdsp_v128.mbt`.
///
/// `sr_analyze` / `sr_scale` transcribe the scalar port
/// (`libavcodec/sbc_encode.mbt`: `sbc_enc_analyze`, `scale_factors`).
/// The kernel is table-agnostic, so the tests drive it with synthetic
/// `int16` tables in place of the parent package's private constants; the
/// real tables are covered by the libavformat SBC realdata regressions.

///|
fn sr_analyze(
  x : FixedArray[Int32],
  base : Int32,
  consts : FixedArray[Int32],
  subbands : Int32,
  out : FixedArray[Int32],
  out_base : Int32,
) -> Unit {
  let t1 = FixedArray::make(8, 0)
  let t2 = FixedArray::make(8, 0)
  for i in 0..<subbands {
    t1[i] = 0x8000
  }
  let mut hop = 0
  while hop < 10 * subbands {
    for i in 0..<(2 * subbands) {
      t1[i / 2] += x[base + hop + i] * consts[hop + i]
    }
    hop += 2 * subbands
  }
  for i in 0..<subbands {
    t2[i] = t1[i] >> 16 << 16 >> 16
  }
  for i in 0..<8 {
    t1[i] = 0
  }
  for i in 0..<(subbands / 2) {
    for j in 0..<(2 * subbands) {
      t1[j / 2] += t2[i * 2 + (j & 1)] *
        consts[10 * subbands + i * 2 * subbands + j]
    }
  }
  for i in 0..<subbands {
    out[out_base + i] = t1[i]
  }
}

///|
fn sr_abs(v : Int32) -> Int32 {
  if v < 0 {
    -v
  } else {
    v
  }
}

///|
fn sr_scale(
  sb : FixedArray[Int32],
  sb_base : Int32,
  blocks : Int32,
  subbands : Int32,
  scale : FixedArray[Int32],
  scale_base : Int32,
) -> Unit {
  for sbi in 0..<subbands {
    let mut bits = 0x8000
    for blk in 0..<blocks {
      let value = sr_abs(sb[blk * 16 + sb_base + sbi])
      if value != 0 {
        bits = bits | (value - 1)
      }
    }
    scale[scale_base + sbi] = 16 - bits.clz()
  }
}

///|
fn sr_gen(seed : UInt32, n : Int32, bits : Int32) -> FixedArray[Int32] {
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
test "sbcdsp v128: analyze 4/8 and scale factors bit-exact" {
  for subbands in [4, 8] {
    let consts = sr_gen(0x5BC0U + subbands.reinterpret_as_uint(), 28 * subbands, 15)
    for seed in [0x9E3779B9U, 0x5A5A5A5AU, 0x13572468U] {
      let x = sr_gen(seed, 160, 16)
      for base in [0, 3, 80] {
        let oa = FixedArray::make(16, 0)
        let ob = FixedArray::make(16, 0)
        sr_analyze(x, base, consts, subbands, oa, 5)
        sbc_analyze_v128(x, base, consts, subbands, ob, 5)
        assert_eq(ob, oa)
      }
    }
    for blocks in [1, 2, 4, 8, 15, 16] {
      let sb = sr_gen(0xC0FFEEU + blocks.reinterpret_as_uint(), 256, 16)
      let sa = FixedArray::make(16, 0)
      let sbf = FixedArray::make(16, 0)
      sr_scale(sb, 8, blocks, subbands, sa, 3)
      sbc_calc_scalefactors_v128(sb, 8, blocks, subbands, sbf, 3)
      assert_eq(sbf, sa)
    }
  }
}
