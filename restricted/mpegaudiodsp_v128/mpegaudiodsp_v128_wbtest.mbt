// Moved to the restricted mpegaudiodsp_v128 package on 2026-12-08.
///|
fn mpr_gen(seed : UInt32, n : Int32, mask : Int32) -> Array[Int32] {
  let a = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    let v = (s >> 8).reinterpret_as_int() & mask
    a[i] = v - (mask >> 1)
  }
  a
}

///|
fn mpr_mul64(a : Int32, b : Int32) -> Int64 {
  a.to_int64() * b.to_int64()
}

///|
fn mpr_mulh3(x : Int32, y : Int32, s : Int32) -> Int32 {
  (mpr_mul64(s * x, y) >> 32).to_int()
}

///|
fn mpr_round(sum : Int64) -> (Int32, Int64) {
  let v = (sum >> 24).to_int()
  let c = if v < -32768 { -32768 } else if v > 32767 { 32767 } else { v }
  (c, sum & ((1L << 24) - 1L))
}

///|
fn mpr_apply_window_ref(
  synth_buf : Array[Int32],
  offset : Int32,
  window : Array[Int32],
  dither : Int32,
  samples : Array[Int32],
  sample_base : Int32,
  incr : Int32,
) -> Int32 {
  for i = 0; i < 32; i = i + 1 {
    synth_buf[offset + 512 + i] = synth_buf[offset + i]
  }
  let mut sum : Int64 = dither.to_int64()
  let mut samples2 = sample_base + 31 * incr
  let mut w = 0
  let mut w2 = 31
  for k = 0; k < 8; k = k + 1 {
    sum = sum + mpr_mul64(window[w + k * 64], synth_buf[offset + 16 + k * 64])
  }
  for k = 0; k < 8; k = k + 1 {
    sum = sum - mpr_mul64(window[w + 32 + k * 64], synth_buf[offset + 48 + k * 64])
  }
  let (s0, r0) = mpr_round(sum)
  samples[sample_base] = s0
  sum = r0
  let mut sample_pos = sample_base + incr
  w = w + 1
  for j = 1; j < 16; j = j + 1 {
    let mut sum2 : Int64 = 0
    for k = 0; k < 8; k = k + 1 {
      let tmp = synth_buf[offset + 16 + j + k * 64]
      sum = sum + mpr_mul64(window[w + k * 64], tmp)
      sum2 = sum2 - mpr_mul64(window[w2 + k * 64], tmp)
    }
    for k = 0; k < 8; k = k + 1 {
      let tmp = synth_buf[offset + 48 - j + k * 64]
      sum = sum - mpr_mul64(window[w + 32 + k * 64], tmp)
      sum2 = sum2 - mpr_mul64(window[w2 + 32 + k * 64], tmp)
    }
    let (a, ra) = mpr_round(sum)
    samples[sample_pos] = a
    sample_pos = sample_pos + incr
    sum = ra + sum2
    let (b, rb) = mpr_round(sum)
    samples[samples2] = b
    sum = rb
    samples2 = samples2 - incr
    w = w + 1
    w2 = w2 - 1
  }
  for k = 0; k < 8; k = k + 1 {
    sum = sum - mpr_mul64(window[w + 32 + k * 64], synth_buf[offset + 32 + k * 64])
  }
  let (last, remainder) = mpr_round(sum)
  samples[sample_pos] = last
  remainder.to_int()
}

///|
fn mpr_imdct36_ref(
  out : Array[Int32],
  out_off : Int32,
  buf : Array[Int32],
  buf_off : Int32,
  src : Array[Int32],
  in_off : Int32,
  win : Array[Int32],
) -> Unit {
  let mut i = 17
  while i >= 1 {
    src[in_off + i] = src[in_off + i] + src[in_off + i - 1]
    i = i - 1
  }
  i = 17
  while i >= 3 {
    src[in_off + i] = src[in_off + i] + src[in_off + i - 2]
    i = i - 2
  }
  let tmp = Array::make(18, 0)
  for j = 0; j < 2; j = j + 1 {
    let t2 = src[in_off + 2 * 4 + j] + src[in_off + 2 * 8 + j] - src[in_off + 2 * 2 + j]
    let t3 = src[in_off + 2 * 0 + j] + (src[in_off + 2 * 6 + j] >> 1)
    let t1 = src[in_off + 2 * 0 + j] - src[in_off + 2 * 6 + j]
    tmp[6 + j] = t1 - (t2 >> 1)
    tmp[16 + j] = t1 + t2
    let t0 = mpr_mulh3(src[in_off + 2 * 2 + j] + src[in_off + 2 * 4 + j], mpa_cos_c2, 2)
    let t1b = mpr_mulh3(src[in_off + 2 * 4 + j] - src[in_off + 2 * 8 + j], -2 * mpa_cos_c8, 1)
    let t2b = mpr_mulh3(src[in_off + 2 * 2 + j] + src[in_off + 2 * 8 + j], -mpa_cos_c4, 2)
    tmp[10 + j] = t3 - t0 - t2b
    tmp[2 + j] = t3 + t0 + t1b
    tmp[14 + j] = t3 + t2b - t1b
    tmp[4 + j] = mpr_mulh3(
      src[in_off + 2 * 5 + j] + src[in_off + 2 * 7 + j] - src[in_off + 2 * 1 + j],
      -mpa_cos_c3,
      2,
    )
    let t2c = mpr_mulh3(src[in_off + 2 * 1 + j] + src[in_off + 2 * 5 + j], mpa_cos_c1, 2)
    let t3c = mpr_mulh3(src[in_off + 2 * 5 + j] - src[in_off + 2 * 7 + j], -2 * mpa_cos_c7, 1)
    let t0c = mpr_mulh3(src[in_off + 2 * 3 + j], mpa_cos_c3, 2)
    let t1c = mpr_mulh3(src[in_off + 2 * 1 + j] + src[in_off + 2 * 7 + j], -mpa_cos_c5, 2)
    tmp[0 + j] = t2c + t3c + t0c
    tmp[12 + j] = t2c + t1c - t0c
    tmp[8 + j] = t3c - t1c - t0c
  }
  let mut idx = 0
  for j = 0; j < 4; j = j + 1 {
    let t0 = tmp[idx]
    let t1 = tmp[idx + 2]
    let s0 = t1 + t0
    let s2 = t1 - t0
    let t2 = tmp[idx + 1]
    let t3 = tmp[idx + 3]
    let s1 = mpr_mulh3(t3 + t2, mpa_icos36h[j], 2)
    let s3 = (mpr_mul64(t3 - t2, mpa_icos36[8 - j]) >> 23).to_int()
    let mut t0b = s0 + s1
    let mut t1b = s0 - s1
    out[out_off + (9 + j) * 32] = mpr_mulh3(t1b, win[9 + j], 1) + buf[buf_off + 4 * (9 + j)]
    out[out_off + (8 - j) * 32] = mpr_mulh3(t1b, win[8 - j], 1) + buf[buf_off + 4 * (8 - j)]
    buf[buf_off + 4 * (9 + j)] = mpr_mulh3(t0b, win[18 + 9 + j], 1)
    buf[buf_off + 4 * (8 - j)] = mpr_mulh3(t0b, win[18 + 8 - j], 1)
    t0b = s2 + s3
    t1b = s2 - s3
    out[out_off + (17 - j) * 32] = mpr_mulh3(t1b, win[17 - j], 1) + buf[buf_off + 4 * (17 - j)]
    out[out_off + j * 32] = mpr_mulh3(t1b, win[j], 1) + buf[buf_off + 4 * j]
    buf[buf_off + 4 * (17 - j)] = mpr_mulh3(t0b, win[18 + 17 - j], 1)
    buf[buf_off + 4 * j] = mpr_mulh3(t0b, win[18 + j], 1)
    idx = idx + 4
  }
  let s0 = tmp[16]
  let s1 = mpr_mulh3(tmp[17], mpa_icos36h[4], 2)
  let t0 = s0 + s1
  let t1 = s0 - s1
  out[out_off + 13 * 32] = mpr_mulh3(t1, win[13], 1) + buf[buf_off + 4 * 13]
  out[out_off + 4 * 32] = mpr_mulh3(t1, win[4], 1) + buf[buf_off + 4 * 4]
  buf[buf_off + 4 * 13] = mpr_mulh3(t0, win[18 + 13], 1)
  buf[buf_off + 4 * 4] = mpr_mulh3(t0, win[18 + 4], 1)
}

///|
fn mpr_bf(v : Array[Int32], a : Int32, b : Int32, c : Int32, s : Int32) -> Unit {
  let t0 = v[a] + v[b]
  let t1 = v[a] - v[b]
  v[a] = t0
  v[b] = mpr_mulh3(t1, c, 1 << s)
}

///|
fn mpr_bf0(v : Array[Int32], tab : Array[Int32], a : Int32, b : Int32, c : Int32, s : Int32) -> Unit {
  let t0 = tab[a] + tab[b]
  let t1 = tab[a] - tab[b]
  v[a] = t0
  v[b] = mpr_mulh3(t1, c, 1 << s)
}

///|
fn mpr_bf1(v : Array[Int32], a : Int32, b : Int32, c : Int32, d : Int32) -> Unit {
  mpr_bf(v, a, b, 0x5A82799A, 1)
  mpr_bf(v, c, d, -0x5A82799A, 1)
  v[c] = v[c] + v[d]
}

///|
fn mpr_bf2(v : Array[Int32], a : Int32, b : Int32, c : Int32, d : Int32) -> Unit {
  mpr_bf(v, a, b, 0x5A82799A, 1)
  mpr_bf(v, c, d, -0x5A82799A, 1)
  v[c] = v[c] + v[d]
  v[a] = v[a] + v[c]
  v[c] = v[c] + v[b]
  v[b] = v[b] + v[d]
}

///|
fn mpr_dct32_ref(out : Array[Int32], out_off : Int32, tab : Array[Int32], tab_off : Int32) -> Unit {
  let v = Array::make(32, 0)
  let t = Array::makei(32, i => tab[tab_off + i])
  let c = mpa_dct32_consts
  mpr_bf0(v, t, 0, 31, c[0], 1)
  mpr_bf0(v, t, 15, 16, c[15], 5)
  mpr_bf(v, 0, 15, c[16], 1)
  mpr_bf(v, 16, 31, -c[16], 1)
  mpr_bf0(v, t, 7, 24, c[7], 1)
  mpr_bf0(v, t, 8, 23, c[8], 1)
  mpr_bf(v, 7, 8, c[23], 4)
  mpr_bf(v, 23, 24, -c[23], 4)
  mpr_bf(v, 0, 7, c[24], 1)
  mpr_bf(v, 8, 15, -c[24], 1)
  mpr_bf(v, 16, 23, c[24], 1)
  mpr_bf(v, 24, 31, -c[24], 1)
  mpr_bf0(v, t, 3, 28, c[3], 1)
  mpr_bf0(v, t, 12, 19, c[12], 2)
  mpr_bf(v, 3, 12, c[19], 1)
  mpr_bf(v, 19, 28, -c[19], 1)
  mpr_bf0(v, t, 4, 27, c[4], 1)
  mpr_bf0(v, t, 11, 20, c[11], 2)
  mpr_bf(v, 4, 11, c[20], 1)
  mpr_bf(v, 20, 27, -c[20], 1)
  mpr_bf(v, 3, 4, c[27], 3)
  mpr_bf(v, 11, 12, -c[27], 3)
  mpr_bf(v, 19, 20, c[27], 3)
  mpr_bf(v, 27, 28, -c[27], 3)
  mpr_bf(v, 0, 3, c[28], 1)
  mpr_bf(v, 4, 7, -c[28], 1)
  mpr_bf(v, 8, 11, c[28], 1)
  mpr_bf(v, 12, 15, -c[28], 1)
  mpr_bf(v, 16, 19, c[28], 1)
  mpr_bf(v, 20, 23, -c[28], 1)
  mpr_bf(v, 24, 27, c[28], 1)
  mpr_bf(v, 28, 31, -c[28], 1)
  mpr_bf0(v, t, 1, 30, c[1], 1)
  mpr_bf0(v, t, 14, 17, c[14], 3)
  mpr_bf(v, 1, 14, c[17], 1)
  mpr_bf(v, 17, 30, -c[17], 1)
  mpr_bf0(v, t, 6, 25, c[6], 1)
  mpr_bf0(v, t, 9, 22, c[9], 1)
  mpr_bf(v, 6, 9, c[22], 2)
  mpr_bf(v, 22, 25, -c[22], 2)
  mpr_bf(v, 1, 6, c[25], 1)
  mpr_bf(v, 9, 14, -c[25], 1)
  mpr_bf(v, 17, 22, c[25], 1)
  mpr_bf(v, 25, 30, -c[25], 1)
  mpr_bf0(v, t, 2, 29, c[2], 1)
  mpr_bf0(v, t, 13, 18, c[13], 3)
  mpr_bf(v, 2, 13, c[18], 1)
  mpr_bf(v, 18, 29, -c[18], 1)
  mpr_bf0(v, t, 5, 26, c[5], 1)
  mpr_bf0(v, t, 10, 21, c[10], 1)
  mpr_bf(v, 5, 10, c[21], 2)
  mpr_bf(v, 21, 26, -c[21], 2)
  mpr_bf(v, 2, 5, c[26], 1)
  mpr_bf(v, 10, 13, -c[26], 1)
  mpr_bf(v, 18, 21, c[26], 1)
  mpr_bf(v, 26, 29, -c[26], 1)
  mpr_bf(v, 1, 2, c[29], 2)
  mpr_bf(v, 5, 6, -c[29], 2)
  mpr_bf(v, 9, 10, c[29], 2)
  mpr_bf(v, 13, 14, -c[29], 2)
  mpr_bf(v, 17, 18, c[29], 2)
  mpr_bf(v, 21, 22, -c[29], 2)
  mpr_bf(v, 25, 26, c[29], 2)
  mpr_bf(v, 29, 30, -c[29], 2)
  mpr_bf1(v, 0, 1, 2, 3)
  mpr_bf2(v, 4, 5, 6, 7)
  mpr_bf1(v, 8, 9, 10, 11)
  mpr_bf2(v, 12, 13, 14, 15)
  mpr_bf1(v, 16, 17, 18, 19)
  mpr_bf2(v, 20, 21, 22, 23)
  mpr_bf1(v, 24, 25, 26, 27)
  mpr_bf2(v, 28, 29, 30, 31)
  v[8] = v[8] + v[12]
  v[12] = v[12] + v[10]
  v[10] = v[10] + v[14]
  v[14] = v[14] + v[9]
  v[9] = v[9] + v[13]
  v[13] = v[13] + v[11]
  v[11] = v[11] + v[15]
  out[out_off + 0] = v[0]
  out[out_off + 16] = v[1]
  out[out_off + 8] = v[2]
  out[out_off + 24] = v[3]
  out[out_off + 4] = v[4]
  out[out_off + 20] = v[5]
  out[out_off + 12] = v[6]
  out[out_off + 28] = v[7]
  out[out_off + 2] = v[8]
  out[out_off + 18] = v[9]
  out[out_off + 10] = v[10]
  out[out_off + 26] = v[11]
  out[out_off + 6] = v[12]
  out[out_off + 22] = v[13]
  out[out_off + 14] = v[14]
  out[out_off + 30] = v[15]
  v[24] = v[24] + v[28]
  v[28] = v[28] + v[26]
  v[26] = v[26] + v[30]
  v[30] = v[30] + v[25]
  v[25] = v[25] + v[29]
  v[29] = v[29] + v[27]
  v[27] = v[27] + v[31]
  out[out_off + 1] = v[16] + v[24]
  out[out_off + 17] = v[17] + v[25]
  out[out_off + 9] = v[18] + v[26]
  out[out_off + 25] = v[19] + v[27]
  out[out_off + 5] = v[20] + v[28]
  out[out_off + 21] = v[21] + v[29]
  out[out_off + 13] = v[22] + v[30]
  out[out_off + 29] = v[23] + v[31]
  out[out_off + 3] = v[24] + v[20]
  out[out_off + 19] = v[25] + v[21]
  out[out_off + 11] = v[26] + v[22]
  out[out_off + 27] = v[27] + v[23]
  out[out_off + 7] = v[28] + v[18]
  out[out_off + 23] = v[29] + v[19]
  out[out_off + 15] = v[30] + v[17]
  out[out_off + 31] = v[31]
}

///|
test "mpegaudiodsp v128: apply_window bit-exact across offsets and strides" {
  let window = mpr_gen(0x4D503301U, 512, 0xFFFFF)
  for off in [0, 32, 128, 480] {
    for incr in [1, 2] {
      let sb1 = mpr_gen(0x112233U + off.reinterpret_as_uint(), 1024, 0x7FFFFF)
      let sb2 = Array::makei(1024, i => sb1[i])
      let out1 = Array::make(128, 0)
      let out2 = Array::make(128, 0)
      let dither = 0x123456
      let r1 = mpr_apply_window_ref(sb1, off, window, dither, out1, 4, incr)
      let r2 = mpa_apply_window_v128(sb2, off, window, dither, out2, 4, incr)
      assert_eq(r2, r1)
      assert_eq(out2, out1)
      assert_eq(sb2, sb1)
    }
  }
}

///|
test "mpegaudiodsp v128: imdct36 and dct32 bit-exact" {
  let win = mpr_gen(0x494D3336U, 36, 0x7FFFFFFF)
  for trial = 0; trial < 8; trial = trial + 1 {
    let seed = 0x55AA0000U + trial.reinterpret_as_uint() * 97U
    let src1 = mpr_gen(seed, 36, 0xFFFFFF)
    let src2 = Array::makei(36, i => src1[i])
    let buf1 = mpr_gen(seed + 1U, 100, 0xFFFFFF)
    let buf2 = Array::makei(100, i => buf1[i])
    let out1 = Array::make(700, 0)
    let out2 = Array::make(700, 0)
    mpr_imdct36_ref(out1, 5, buf1, 3, src1, 4, win)
    mpa_imdct36_v128(out2, 5, buf2, 3, src2, 4, win)
    assert_eq(out2, out1)
    assert_eq(buf2, buf1)
    assert_eq(src2, src1)

    let tab = mpr_gen(seed + 2U, 40, 0xFFFFFF)
    let d1 = Array::make(40, 0)
    let d2 = Array::make(40, 0)
    mpr_dct32_ref(d1, 3, tab, 5)
    mpa_dct32_v128(d2, 3, tab, 5)
    assert_eq(d2, d1)
  }
}
