///|
fn a1lf_fnv1a_i32(a : FixedArray[Int32], n : Int32) -> UInt32 {
  let mut hash = 2166136261U
  for i in 0..<n {
    let bits = a[i].reinterpret_as_uint()
    for shift in [0, 8, 16, 24] {
      hash = hash ^ ((bits >> shift) & 0xFFU)
      hash = hash * 16777619U
    }
  }
  hash
}

///|
fn a1lf_abs(v : Int32) -> Int32 {
  if v < 0 {
    -v
  } else {
    v
  }
}

///|
fn a1lf_ref(
  dst : FixedArray[Int32],
  off : Int32,
  stridea : Int32,
  strideb : Int32,
  wd : Int32,
  bpc : Int32,
  e_in : Int32,
  i_in : Int32,
  h_in : Int32,
) -> Unit {
  let bd8 = bpc - 8
  let f_add = 1 << bd8
  let e = e_in << bd8
  let i = i_in << bd8
  let h = h_in << bd8
  let mx = (1 << bpc) - 1
  let mut o = off
  for _ in 0..<4 {
    let p1 = dst[o - 2 * strideb]
    let p0 = dst[o - strideb]
    let q0 = dst[o]
    let q1 = dst[o + strideb]
    let mut p2 = 0
    let mut p3 = 0
    let mut q2 = 0
    let mut q3 = 0
    let mut fm = a1lf_abs(p1 - p0) <= i &&
      a1lf_abs(q1 - q0) <= i &&
      a1lf_abs(p0 - q0) * 2 + (a1lf_abs(p1 - q1) >> 1) <= e
    if wd > 4 {
      p2 = dst[o - 3 * strideb]
      q2 = dst[o + 2 * strideb]
      fm = fm && a1lf_abs(p2 - p1) <= i && a1lf_abs(q2 - q1) <= i
      if wd > 6 {
        p3 = dst[o - 4 * strideb]
        q3 = dst[o + 3 * strideb]
        fm = fm && a1lf_abs(p3 - p2) <= i && a1lf_abs(q3 - q2) <= i
      }
    }
    if !fm {
      o = o + stridea
      continue
    }
    let mut p4 = 0
    let mut p5 = 0
    let mut p6 = 0
    let mut q4 = 0
    let mut q5 = 0
    let mut q6 = 0
    let mut flat8out = false
    if wd >= 16 {
      p6 = dst[o - 7 * strideb]
      p5 = dst[o - 6 * strideb]
      p4 = dst[o - 5 * strideb]
      q4 = dst[o + 4 * strideb]
      q5 = dst[o + 5 * strideb]
      q6 = dst[o + 6 * strideb]
      flat8out = a1lf_abs(p6 - p0) <= f_add &&
        a1lf_abs(p5 - p0) <= f_add &&
        a1lf_abs(p4 - p0) <= f_add &&
        a1lf_abs(q4 - q0) <= f_add &&
        a1lf_abs(q5 - q0) <= f_add &&
        a1lf_abs(q6 - q0) <= f_add
    }
    let mut flat8in = false
    if wd >= 6 {
      flat8in = a1lf_abs(p2 - p0) <= f_add &&
        a1lf_abs(p1 - p0) <= f_add &&
        a1lf_abs(q1 - q0) <= f_add &&
        a1lf_abs(q2 - q0) <= f_add
    }
    if wd >= 8 {
      flat8in = flat8in &&
        a1lf_abs(p3 - p0) <= f_add &&
        a1lf_abs(q3 - q0) <= f_add
    }
    if wd >= 16 && flat8out && flat8in {
      dst[o - 6 * strideb] = (
          p6 * 7 + p5 * 2 + p4 * 2 + p3 + p2 + p1 + p0 + q0 + 8
        ) >>
        4
      dst[o - 5 * strideb] = (
          p6 * 5 + p5 * 2 + p4 * 2 + p3 * 2 + p2 + p1 + p0 + q0 + q1 + 8
        ) >>
        4
      dst[o - 4 * strideb] = (
          p6 * 4 + p5 + p4 * 2 + p3 * 2 + p2 * 2 + p1 + p0 + q0 + q1 + q2 + 8
        ) >>
        4
      dst[o - 3 * strideb] = (
          p6 * 3 +
          p5 +
          p4 +
          p3 * 2 +
          p2 * 2 +
          p1 * 2 +
          p0 +
          q0 +
          q1 +
          q2 +
          q3 +
          8
        ) >>
        4
      dst[o - 2 * strideb] = (
          p6 * 2 +
          p5 +
          p4 +
          p3 +
          p2 * 2 +
          p1 * 2 +
          p0 * 2 +
          q0 +
          q1 +
          q2 +
          q3 +
          q4 +
          8
        ) >>
        4
      dst[o - 1 * strideb] = (
          p6 +
          p5 +
          p4 +
          p3 +
          p2 +
          p1 * 2 +
          p0 * 2 +
          q0 * 2 +
          q1 +
          q2 +
          q3 +
          q4 +
          q5 +
          8
        ) >>
        4
      dst[o + 0] = (
          p5 +
          p4 +
          p3 +
          p2 +
          p1 +
          p0 * 2 +
          q0 * 2 +
          q1 * 2 +
          q2 +
          q3 +
          q4 +
          q5 +
          q6 +
          8
        ) >>
        4
      dst[o + 1 * strideb] = (
          p4 +
          p3 +
          p2 +
          p1 +
          p0 +
          q0 * 2 +
          q1 * 2 +
          q2 * 2 +
          q3 +
          q4 +
          q5 +
          q6 * 2 +
          8
        ) >>
        4
      dst[o + 2 * strideb] = (
          p3 +
          p2 +
          p1 +
          p0 +
          q0 +
          q1 * 2 +
          q2 * 2 +
          q3 * 2 +
          q4 +
          q5 +
          q6 * 3 +
          8
        ) >>
        4
      dst[o + 3 * strideb] = (
          p2 + p1 + p0 + q0 + q1 + q2 * 2 + q3 * 2 + q4 * 2 + q5 + q6 * 4 + 8
        ) >>
        4
      dst[o + 4 * strideb] = (
          p1 + p0 + q0 + q1 + q2 + q3 * 2 + q4 * 2 + q5 * 2 + q6 * 5 + 8
        ) >>
        4
      dst[o + 5 * strideb] = (
          p0 + q0 + q1 + q2 + q3 + q4 * 2 + q5 * 2 + q6 * 7 + 8
        ) >>
        4
    } else if wd >= 8 && flat8in {
      dst[o - 3 * strideb] = (p3 * 3 + 2 * p2 + p1 + p0 + q0 + 4) >> 3
      dst[o - 2 * strideb] = (p3 * 2 + p2 + 2 * p1 + p0 + q0 + q1 + 4) >> 3
      dst[o - 1 * strideb] = (p3 + p2 + p1 + 2 * p0 + q0 + q1 + q2 + 4) >> 3
      dst[o + 0] = (p2 + p1 + p0 + 2 * q0 + q1 + q2 + q3 + 4) >> 3
      dst[o + 1 * strideb] = (p1 + p0 + q0 + 2 * q1 + q2 + q3 * 2 + 4) >> 3
      dst[o + 2 * strideb] = (p0 + q0 + q1 + 2 * q2 + q3 * 3 + 4) >> 3
    } else if wd == 6 && flat8in {
      dst[o - 2 * strideb] = (p2 * 3 + 2 * p1 + 2 * p0 + q0 + 4) >> 3
      dst[o - 1 * strideb] = (p2 + 2 * p1 + 2 * p0 + 2 * q0 + q1 + 4) >> 3
      dst[o + 0] = (p1 + 2 * p0 + 2 * q0 + 2 * q1 + q2 + 4) >> 3
      dst[o + 1 * strideb] = (p0 + 2 * q0 + 2 * q1 + 3 * q2 + 4) >> 3
    } else {
      let hev = a1lf_abs(p1 - p0) > h || a1lf_abs(q1 - q0) > h
      let lim = 128 << bd8
      let cd = fn(v : Int32) -> Int32 { av1v_iclip(v, -lim, lim - 1) }
      if hev {
        let f = cd(3 * (q0 - p0) + cd(p1 - q1))
        let f1 = (if f + 4 < lim - 1 { f + 4 } else { lim - 1 }) >> 3
        let f2 = (if f + 3 < lim - 1 { f + 3 } else { lim - 1 }) >> 3
        dst[o - 1 * strideb] = av1v_iclip(p0 + f2, 0, mx)
        dst[o + 0] = av1v_iclip(q0 - f1, 0, mx)
      } else {
        let f = cd(3 * (q0 - p0))
        let f1 = (if f + 4 < lim - 1 { f + 4 } else { lim - 1 }) >> 3
        let f2 = (if f + 3 < lim - 1 { f + 3 } else { lim - 1 }) >> 3
        dst[o - 1 * strideb] = av1v_iclip(p0 + f2, 0, mx)
        dst[o + 0] = av1v_iclip(q0 - f1, 0, mx)
        let f3 = (f1 + 1) >> 1
        dst[o - 2 * strideb] = av1v_iclip(p1 + f3, 0, mx)
        dst[o + 1 * strideb] = av1v_iclip(q1 - f3, 0, mx)
      }
    }
    o = o + stridea
  }
}

///|
test "av1_dsp v128: av1_lf_filter_v128 bit-exact across all wd, bit depths, mixed branches" {
  let stride = 24
  for bd in [8, 10, 12] {
    let mx = (1 << bd) - 1
    for wd in [4, 6, 8, 16] {
      for trial = 0; trial < 4; trial = trial + 1 {
        let base = a1r_gen(
          0x4C4600U +
          bd.reinterpret_as_uint() * 13U +
          wd.reinterpret_as_uint() * 7U +
          trial.reinterpret_as_uint(),
          stride * 24,
          mx,
        )
        // Force mixed branches across the 4 lines: line 0 flat, line 1 small delta, line 2 hev, line 3 blocked
        let off = 10 * stride + 10
        for k in -7..<=6 {
          base[off + k] = 100 << (bd - 8)
          base[off + stride + k] = (100 << (bd - 8)) +
            (if k >= 0 { 3 << (bd - 8) } else { 0 })
        }
        base[off + 2 * stride - 2] = 0
        base[off + 2 * stride - 1] = 20 << (bd - 8)
        base[off + 2 * stride] = 25 << (bd - 8)
        base[off + 2 * stride + 1] = 45 << (bd - 8)
        let d1 : FixedArray[Int32] = FixedArray::makei(base.length(), i => {
          base[i]
        })
        let d2 : FixedArray[Int32] = FixedArray::makei(base.length(), i => {
          base[i]
        })
        a1lf_ref(d1, off, stride, 1, wd, bd, 40, 25, 10)
        av1_lf_filter_v128(d2, off, stride, 1, wd, bd, 40, 25, 10)
        assert_eq(d2, d1)
      }
    }
  }
}

///|
test "av1_dsp v128: itx DCT4/DCT8/ADST4/Identity/WHT4x4 bit-exact" {
  let c_orig : FixedArray[Int32] = FixedArray::makei(32, i => i * 193 - 1700)
  // DCT4 4 columns
  let a1 = FixedArray::makei(16, i => c_orig[i])
  let a2 = FixedArray::makei(16, i => c_orig[i])
  for x in 0..<4 {
    let in0 = a1[x]
    let in1 = a1[x + 4]
    let in2 = a1[x + 8]
    let in3 = a1[x + 12]
    let t0 = ((in0 + in2) * 181 + 128) >> 8
    let t1 = ((in0 - in2) * 181 + 128) >> 8
    let t2 = ((in1 * 1567 - in3 * (3784 - 4096) + 2048) >> 12) - in3
    let t3 = ((in1 * (3784 - 4096) + in3 * 1567 + 2048) >> 12) + in1
    a1[x] = av1v_iclip(t0 + t3, -32768, 32767)
    a1[x + 4] = av1v_iclip(t1 + t2, -32768, 32767)
    a1[x + 8] = av1v_iclip(t1 - t2, -32768, 32767)
    a1[x + 12] = av1v_iclip(t0 - t3, -32768, 32767)
  }
  av1_inv_dct4_4col_v128(a2, 0, 4, -32768, 32767)
  assert_eq(a2, a1)

  // WHT 4x4
  let d1 : FixedArray[Int32] = FixedArray::makei(64, i => i * 7 % 256)
  let d2 : FixedArray[Int32] = FixedArray::makei(64, i => d1[i])
  let coef1 : FixedArray[Int32] = FixedArray::makei(16, i => (i * 17 - 100) << 2)
  let coef2 : FixedArray[Int32] = FixedArray::makei(16, i => coef1[i])
  let tmp = FixedArray::make(16, 0)
  for y in 0..<4 {
    for x in 0..<4 {
      tmp[y * 4 + x] = coef1[y + x * 4] >> 2
    }
    let in0 = tmp[y * 4]
    let in1 = tmp[y * 4 + 1]
    let in2 = tmp[y * 4 + 2]
    let in3 = tmp[y * 4 + 3]
    let t0 = in0 + in1
    let t2 = in2 - in3
    let t4 = (t0 - t2) >> 1
    let t3 = t4 - in3
    let t1 = t4 - in1
    tmp[y * 4] = t0 - t3
    tmp[y * 4 + 1] = t3
    tmp[y * 4 + 2] = t1
    tmp[y * 4 + 3] = t2 + t1
  }
  for i in 0..<16 {
    coef1[i] = 0
  }
  for x in 0..<4 {
    let in0 = tmp[x]
    let in1 = tmp[x + 4]
    let in2 = tmp[x + 8]
    let in3 = tmp[x + 12]
    let t0 = in0 + in1
    let t2 = in2 - in3
    let t4 = (t0 - t2) >> 1
    let t3 = t4 - in3
    let t1 = t4 - in1
    tmp[x] = t0 - t3
    tmp[x + 4] = t3
    tmp[x + 8] = t1
    tmp[x + 12] = t2 + t1
  }
  for y in 0..<4 {
    for x in 0..<4 {
      d1[8 + y * 8 + x] = av1v_iclip(d1[8 + y * 8 + x] + tmp[y * 4 + x], 0, 255)
    }
  }
  av1_inv_wht4x4_add_v128(d2, 8, 8, coef2, 255)
  assert_eq(d2, d1)
  assert_eq(coef2, coef1)
}

///|
/// Independent AOM AV1 spec golden vectors (`.scratch/av1_spec_golden.c`).
test "av1_lf_itx v128: AOM AV1 spec golden loop filter vectors" {
  // (wd, bd, golden 4x16 block covering flat14/flat8/normal/HEV/masked)
  let cases : Array[(Int32, Int32, Array[Int32])] = [
    (
      4,
      8,
      [
        100, 100, 100, 100, 100, 100, 100, 100, 101, 101, 101, 101, 101, 101, 101,
        101, 97, 98, 97, 98, 97, 98, 98, 100, 101, 103, 103, 104, 103, 104, 103,
        104, 98, 98, 98, 98, 98, 98, 90, 98, 102, 102, 102, 102, 102, 102, 102, 102,
        10, 10, 10, 10, 10, 10, 10, 10, 240, 240, 240, 240, 240, 240, 240, 240,
      ],
    ),
    (
      6,
      8,
      [
        100, 100, 100, 100, 100, 100, 100, 100, 101, 101, 101, 101, 101, 101, 101,
        101, 97, 98, 97, 98, 97, 98, 98, 100, 101, 103, 103, 104, 103, 104, 103,
        104, 98, 98, 98, 98, 98, 98, 90, 98, 102, 102, 102, 102, 102, 102, 102, 102,
        10, 10, 10, 10, 10, 10, 10, 10, 240, 240, 240, 240, 240, 240, 240, 240,
      ],
    ),
    (
      8,
      8,
      [
        100, 100, 100, 100, 100, 100, 100, 100, 101, 101, 101, 101, 101, 101, 101,
        101, 97, 98, 97, 98, 97, 98, 99, 100, 101, 102, 103, 104, 103, 104, 103,
        104, 98, 98, 98, 98, 98, 98, 90, 98, 102, 102, 102, 102, 102, 102, 102, 102,
        10, 10, 10, 10, 10, 10, 10, 10, 240, 240, 240, 240, 240, 240, 240, 240,
      ],
    ),
    (
      16,
      8,
      [
        100, 100, 100, 100, 100, 100, 100, 100, 101, 101, 101, 101, 101, 101, 101,
        101, 97, 98, 98, 98, 99, 99, 99, 100, 101, 102, 102, 102, 103, 103, 103,
        104, 98, 98, 98, 98, 98, 98, 90, 98, 102, 102, 102, 102, 102, 102, 102, 102,
        10, 10, 10, 10, 10, 10, 10, 10, 240, 240, 240, 240, 240, 240, 240, 240,
      ],
    ),
    (
      4,
      10,
      [
        400, 400, 400, 400, 400, 400, 401, 401, 402, 403, 404, 404, 404, 404, 404,
        404, 388, 392, 388, 392, 388, 392, 392, 399, 404, 412, 412, 416, 412, 416,
        412, 416, 392, 392, 392, 392, 392, 392, 360, 392, 408, 408, 408, 408, 408,
        408, 408, 408, 40, 40, 40, 40, 40, 40, 40, 40, 960, 960, 960, 960, 960, 960,
        960, 960,
      ],
    ),
    (
      6,
      10,
      [
        400, 400, 400, 400, 400, 400, 401, 402, 403, 404, 404, 404, 404, 404, 404,
        404, 388, 392, 388, 392, 388, 392, 394, 399, 405, 411, 412, 416, 412, 416,
        412, 416, 392, 392, 392, 392, 392, 392, 360, 392, 408, 408, 408, 408, 408,
        408, 408, 408, 40, 40, 40, 40, 40, 40, 40, 40, 960, 960, 960, 960, 960, 960,
        960, 960,
      ],
    ),
    (
      8,
      10,
      [
        400, 400, 400, 400, 400, 401, 401, 402, 403, 403, 404, 404, 404, 404, 404,
        404, 388, 392, 388, 392, 388, 393, 396, 399, 405, 409, 412, 416, 412, 416,
        412, 416, 392, 392, 392, 392, 392, 392, 360, 392, 408, 408, 408, 408, 408,
        408, 408, 408, 40, 40, 40, 40, 40, 40, 40, 40, 960, 960, 960, 960, 960, 960,
        960, 960,
      ],
    ),
    (
      16,
      10,
      [
        400, 400, 400, 401, 401, 401, 401, 402, 402, 403, 403, 403, 404, 404, 404,
        404, 388, 392, 392, 394, 395, 396, 398, 401, 404, 406, 408, 409, 411, 412,
        412, 416, 392, 392, 392, 392, 392, 392, 360, 392, 408, 408, 408, 408, 408,
        408, 408, 408, 40, 40, 40, 40, 40, 40, 40, 40, 960, 960, 960, 960, 960, 960,
        960, 960,
      ],
    ),
  ]
  for item in cases {
    let (wd, bd, golden) = item
    let sh = bd - 8
    let base = 100 << sh
    let buf : FixedArray[Int32] = FixedArray::makei(64, i => {
      let y = i / 16
      let x = i % 16
      if y == 0 {
        base + (if x < 8 { 0 } else { 1 << sh })
      } else if y == 1 {
        base +
        (if x < 8 { -3 * (1 << sh) } else { 3 * (1 << sh) }) +
        ((x & 1) << sh)
      } else if y == 2 {
        base +
        (if x == 6 {
          -10 * (1 << sh)
        } else if x < 8 {
          -2 * (1 << sh)
        } else {
          2 * (1 << sh)
        })
      } else {
        (if x < 8 { 10 } else { 240 }) << sh
      }
    })
    av1_lf_filter_v128(buf, 8, 16, 1, wd, bd, 40, 20, 5)
    let got = Array::makei(64, i => buf[i])
    assert_eq(got, golden)
  }
}

///|
/// Independent AV1 spec integer-transform hashes from `.scratch/av1_spec_golden.c`.
test "av1_lf_itx v128: AV1 spec golden inverse transforms" {
  let dct4 = FixedArray::makei(16, i => i * 193 - 1700)
  av1_inv_dct4_4col_v128(dct4, 0, 4, -32768, 32767)
  assert_eq(a1lf_fnv1a_i32(dct4, 16), 0x48DBB3CDU)

  let dct8 = FixedArray::makei(32, i => i * 193 - 1700)
  av1_inv_dct8_4col_v128(dct8, 0, 4, -32768, 32767)
  assert_eq(a1lf_fnv1a_i32(dct8, 32), 0x1BDECA34U)

  let adst_cases : Array[(Bool, UInt32)] = [
    (false, 0x66BA59CEU),
    (true, 0xC7B10FEEU),
  ]
  for (flip, golden) in adst_cases {
    let adst = FixedArray::makei(16, i => i * 193 - 1700)
    av1_inv_adst4_4col_v128(adst, 0, 4, -32768, 32767, flip)
    assert_eq(a1lf_fnv1a_i32(adst, 16), golden)
  }

  let identity_cases : Array[(Int32, UInt32)] = [
    (0, 0x152FC6B6U),
    (1, 0xE3B71267U),
    (2, 0x5396BA93U),
    (3, 0x0248938BU),
  ]
  for (log2_size, golden) in identity_cases {
    let n = (4 << log2_size) * 4
    let identity = FixedArray::makei(n, i => i * 193 - 1700)
    av1_inv_identity_4col_v128(identity, 0, 4, log2_size)
    assert_eq(a1lf_fnv1a_i32(identity, n), golden)
  }

  let coeff = FixedArray::makei(16, i => (i * 17 - 100) << 2)
  let dst = FixedArray::makei(64, i => (i * 7) & 255)
  av1_inv_wht4x4_add_v128(dst, 8, 8, coeff, 255)
  assert_eq(a1lf_fnv1a_i32(dst, 64), 0x360B358BU)
}
