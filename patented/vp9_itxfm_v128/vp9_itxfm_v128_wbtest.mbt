///|
fn v9r_gen(seed : UInt32, n : Int32) -> FixedArray[Int32] {
  let a : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = s.reinterpret_as_int() >> 18
  }
  a
}

///|
fn v9r_idct4(inp : FixedArray[Int32], ibase : Int32, istride : Int32, out : FixedArray[Int32], obase : Int32) -> Unit {
  let i0 = inp[ibase].to_int64()
  let i1 = inp[ibase + istride].to_int64()
  let i2 = inp[ibase + 2 * istride].to_int64()
  let i3 = inp[ibase + 3 * istride].to_int64()
  let t0 = ((i0 + i2) * 11585L + (1L << 13)) >> 14
  let t1 = ((i0 - i2) * 11585L + (1L << 13)) >> 14
  let t2 = (i1 * 6270L - i3 * 15137L + (1L << 13)) >> 14
  let t3 = (i1 * 15137L + i3 * 6270L + (1L << 13)) >> 14
  out[obase] = (t0 + t3).to_int()
  out[obase + 1] = (t1 + t2).to_int()
  out[obase + 2] = (t1 - t2).to_int()
  out[obase + 3] = (t0 - t3).to_int()
}

///|
fn v9r_iadst4(inp : FixedArray[Int32], ibase : Int32, istride : Int32, out : FixedArray[Int32], obase : Int32) -> Unit {
  let i0 = inp[ibase].to_int64()
  let i1 = inp[ibase + istride].to_int64()
  let i2 = inp[ibase + 2 * istride].to_int64()
  let i3 = inp[ibase + 3 * istride].to_int64()
  let t0 = 5283L * i0 + 15212L * i2 + 9929L * i3
  let t1 = 9929L * i0 - 5283L * i2 - 15212L * i3
  let t2 = 13377L * (i0 - i2 + i3)
  let t3 = 13377L * i1
  out[obase] = ((t0 + t3 + (1L << 13)) >> 14).to_int()
  out[obase + 1] = ((t1 + t3 + (1L << 13)) >> 14).to_int()
  out[obase + 2] = ((t2 + (1L << 13)) >> 14).to_int()
  out[obase + 3] = ((t0 + t1 - t3 + (1L << 13)) >> 14).to_int()
}

///|
fn v9r_iwht4(inp : FixedArray[Int32], ibase : Int32, istride : Int32, out : FixedArray[Int32], obase : Int32, pass : Int32) -> Unit {
  let g = (x : Int32) => inp[ibase + x * istride]
  let mut t0 = if pass == 0 { g(0) >> 2 } else { g(0) }
  let mut t1 = if pass == 0 { g(3) >> 2 } else { g(3) }
  let mut t2 = if pass == 0 { g(1) >> 2 } else { g(1) }
  let mut t3 = if pass == 0 { g(2) >> 2 } else { g(2) }
  t0 += t2
  t3 -= t1
  let t4 = (t0 - t3) >> 1
  t1 = t4 - t1
  t2 = t4 - t2
  t0 -= t1
  t3 += t2
  out[obase] = t0
  out[obase + 1] = t1
  out[obase + 2] = t2
  out[obase + 3] = t3
}

///|
fn v9r_idct8(inp : FixedArray[Int32], ibase : Int32, istride : Int32, out : FixedArray[Int32], obase : Int32) -> Unit {
  let inp1 = (x : Int32) => inp[ibase + x * istride].to_int64()
  let t0a = ((inp1(0) + inp1(4)) * 11585L + (1L << 13)) >> 14
  let t1a = ((inp1(0) - inp1(4)) * 11585L + (1L << 13)) >> 14
  let t2a = (inp1(2) * 6270L - inp1(6) * 15137L + (1L << 13)) >> 14
  let t3a = (inp1(2) * 15137L + inp1(6) * 6270L + (1L << 13)) >> 14
  let t4a = (inp1(1) * 3196L - inp1(7) * 16069L + (1L << 13)) >> 14
  let t5a = (inp1(5) * 13623L - inp1(3) * 9102L + (1L << 13)) >> 14
  let t6a = (inp1(5) * 9102L + inp1(3) * 13623L + (1L << 13)) >> 14
  let t7a = (inp1(1) * 16069L + inp1(7) * 3196L + (1L << 13)) >> 14
  let t0 = t0a + t3a
  let t1 = t1a + t2a
  let t2 = t1a - t2a
  let t3 = t0a - t3a
  let t4 = t4a + t5a
  let t5a2 = t4a - t5a
  let t7 = t7a + t6a
  let t6a2 = t7a - t6a
  let t5 = ((t6a2 - t5a2) * 11585L + (1L << 13)) >> 14
  let t6 = ((t6a2 + t5a2) * 11585L + (1L << 13)) >> 14
  out[obase] = (t0 + t7).to_int()
  out[obase + 1] = (t1 + t6).to_int()
  out[obase + 2] = (t2 + t5).to_int()
  out[obase + 3] = (t3 + t4).to_int()
  out[obase + 4] = (t3 - t4).to_int()
  out[obase + 5] = (t2 - t5).to_int()
  out[obase + 6] = (t1 - t6).to_int()
  out[obase + 7] = (t0 - t7).to_int()
}

///|
fn v9r_iadst8(inp : FixedArray[Int32], ibase : Int32, istride : Int32, out : FixedArray[Int32], obase : Int32) -> Unit {
  let inp1 = (x : Int32) => inp[ibase + x * istride].to_int64()
  let t0a = 16305L * inp1(7) + 1606L * inp1(0)
  let t1a = 1606L * inp1(7) - 16305L * inp1(0)
  let t2a = 14449L * inp1(5) + 7723L * inp1(2)
  let t3a = 7723L * inp1(5) - 14449L * inp1(2)
  let t4a = 10394L * inp1(3) + 12665L * inp1(4)
  let t5a = 12665L * inp1(3) - 10394L * inp1(4)
  let t6a = 4756L * inp1(1) + 15679L * inp1(6)
  let t7a = 15679L * inp1(1) - 4756L * inp1(6)
  let t0 = (t0a + t4a + (1L << 13)) >> 14
  let t1 = (t1a + t5a + (1L << 13)) >> 14
  let t2 = (t2a + t6a + (1L << 13)) >> 14
  let t3 = (t3a + t7a + (1L << 13)) >> 14
  let t4 = (t0a - t4a + (1L << 13)) >> 14
  let t5 = (t1a - t5a + (1L << 13)) >> 14
  let t6 = (t2a - t6a + (1L << 13)) >> 14
  let t7 = (t3a - t7a + (1L << 13)) >> 14
  let u4a = 15137L * t4 + 6270L * t5
  let u5a = 6270L * t4 - 15137L * t5
  let u6a = 15137L * t7 - 6270L * t6
  let u7a = 6270L * t7 + 15137L * t6
  out[obase] = (t0 + t2).to_int()
  out[obase + 7] = (-(t1 + t3)).to_int()
  let t2b = t0 - t2
  let t3b = t1 - t3
  out[obase + 1] = (-(((1L << 13) + u4a + u6a) >> 14)).to_int()
  out[obase + 6] = (((1L << 13) + u5a + u7a) >> 14).to_int()
  let t6b = ((1L << 13) + u4a - u6a) >> 14
  let t7b = ((1L << 13) + u5a - u7a) >> 14
  out[obase + 3] = (-(((t2b + t3b) * 11585L + (1L << 13)) >> 14)).to_int()
  out[obase + 4] = (((t2b - t3b) * 11585L + (1L << 13)) >> 14).to_int()
  out[obase + 2] = (((t6b + t7b) * 11585L + (1L << 13)) >> 14).to_int()
  out[obase + 5] = (-(((t6b - t7b) * 11585L + (1L << 13)) >> 14)).to_int()
}

///|
test "vp9_itxfm v128: idct4/8, iadst4/8, iwht4, dc_add and add_col bit-exact" {
  // 4x4
  let b4 = v9r_gen(0x9404U, 16)
  for pass in [0, 1] {
    let w1 = FixedArray::make(16, 0)
    let w2 = FixedArray::make(16, 0)
    for i in 0..<4 { v9r_iwht4(b4, i, 4, w1, i * 4, pass) }
    vp9_iwht4_4x_v128(b4, 0, w2, pass)
    assert_eq(w2, w1)
  }
  let c1 = FixedArray::make(16, 0)
  let c2 = FixedArray::make(16, 0)
  let a1 = FixedArray::make(16, 0)
  let a2 = FixedArray::make(16, 0)
  for i in 0..<4 {
    v9r_idct4(b4, i, 4, c1, i * 4)
    v9r_iadst4(b4, i, 4, a1, i * 4)
  }
  vp9_idct4_2x_v128(b4, 0, 1, 4, c2, 0, 4)
  vp9_idct4_2x_v128(b4, 2, 3, 4, c2, 8, 12)
  vp9_iadst4_2x_v128(b4, 0, 1, 4, a2, 0, 4)
  vp9_iadst4_2x_v128(b4, 2, 3, 4, a2, 8, 12)
  assert_eq(c2, c1)
  assert_eq(a2, a1)

  // 8x8
  let b8 = v9r_gen(0x9808U, 64)
  let d1 = FixedArray::make(64, 0)
  let d2 = FixedArray::make(64, 0)
  let e1 = FixedArray::make(64, 0)
  let e2 = FixedArray::make(64, 0)
  for i in 0..<8 {
    v9r_idct8(b8, i, 8, d1, i * 8)
    v9r_iadst8(b8, i, 8, e1, i * 8)
  }
  for i = 0; i < 8; i = i + 2 {
    vp9_idct8_2x_v128(b8, i, i + 1, 8, d2, i * 8, (i + 1) * 8)
    vp9_iadst8_2x_v128(b8, i, i + 1, 8, e2, i * 8, (i + 1) * 8)
  }
  assert_eq(d2, d1)
  assert_eq(e2, e1)

  // DC add + add_col
  let p1 : FixedArray[Int32] = FixedArray::makei(128, i => (i * 17) & 255)
  let p2 : FixedArray[Int32] = FixedArray::makei(128, i => p1[i])
  for j in 0..<8 {
    for i in 0..<8 {
      let o = 8 + j * 12 + i
      let v = p1[o] + 37
      p1[o] = if v < 0 { 0 } else if v > 255 { 255 } else { v }
    }
  }
  vp9_dc_add_v128(p2, 8, 12, 8, 37, 255)
  assert_eq(p2, p1)

  let q1 = FixedArray::makei(128, i => p1[i])
  let q2 = FixedArray::makei(128, i => p1[i])
  let col_out : FixedArray[Int32] = [100, -500, 3000, 17, -12, 65000, -33000, 0]
  for j in 0..<8 {
    let t = (col_out[j] << 16) >> 16
    let add = (t + 16) >> 5
    let o = 8 + 3 + j * 12
    let v = q1[o] + add
    q1[o] = if v < 0 { 0 } else if v > 255 { 255 } else { v }
  }
  vp9_add_col_v128(q2, 8, 12, 3, col_out, 8, 5, 8, 255)
  assert_eq(q2, q1)
}
