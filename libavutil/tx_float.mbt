// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavutil/x86/tx_float.asm,
// libavutil/tx.c and libavutil/tx_template.c.
// Copyright (c) Lynne
// Power of two FFT (tx_template.c):
// Copyright (c) 2008 Loren Merritt
// Copyright (c) 2002 Fabrice Bellard
// Partly based on libdjbfft by D. J. Bernstein.
// MoonBit port by the project contributors, 2026-12-14: the AVX2 build of
// the float FFT codelets, emulated lane by lane so every sample is rounded
// exactly as the reference's assembly rounds it.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
// A YMM register holds eight floats, two 128-bit lanes of two doubles each.
// Register 16 holds explicit temporaries. Register 17 stages shuffle results
// so shuffles can read their original operands even when the destination aliases.
type TxRegs = Array[Array[Float]]

///|
let tx_two_lanes : Array[Int32] = [0, 4]

///|
let tx_blocks : Array[(Int32, Int32)] = [(0, 0), (1, 1), (4, 2), (5, 3)]

///|
let tx_sr_regs : Array[Int32] = [
  0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
]

///|
fn tx_regs() -> TxRegs {
  Array::makei(18, _ => Array::make(8, 0.0))
}

///|
fn tx_copy(m : TxRegs, d : Int32, s : Int32) -> Unit {
  let x = m[s]
  let y = m[d]
  for i in 0..<8 {
    y[i] = x[i]
  }
}

///|
fn tx_add(m : TxRegs, d : Int32, a : Int32, b : Int32) -> Unit {
  let x = m[a]
  let y = m[b]
  for i in 0..<8 {
    m[d][i] = x[i] + y[i]
  }
}

///|
fn tx_sub(m : TxRegs, d : Int32, a : Int32, b : Int32) -> Unit {
  let x = m[a]
  let y = m[b]
  for i in 0..<8 {
    m[d][i] = x[i] - y[i]
  }
}

///|
fn tx_mul(m : TxRegs, d : Int32, a : Int32, c : Array[Float]) -> Unit {
  let x = m[a]
  for i in 0..<8 {
    m[d][i] = x[i] * c[i]
  }
}

///|
/// `addsubps`: even lanes subtract, odd lanes add.
fn tx_addsub(m : TxRegs, d : Int32, a : Int32, b : Int32) -> Unit {
  let x = m[a]
  let y = m[b]
  for i in 0..<8 {
    m[d][i] = if (i & 1) == 0 { x[i] - y[i] } else { x[i] + y[i] }
  }
}

///|
/// `xorps` with a sign mask: the lanes whose bit is set change sign.
fn tx_flip(m : TxRegs, d : Int32, a : Int32, lanes : Int32) -> Unit {
  let x = m[a]
  for i in 0..<8 {
    m[d][i] = if ((lanes >> i) & 1) == 1 { -x[i] } else { x[i] }
  }
}

///|
/// `fmaddsubps`: even lanes `a*b - c`, odd lanes `a*b + c`.
fn tx_fma_addsub(
  m : TxRegs,
  d : Int32,
  a : Int32,
  b : Int32,
  c : Int32,
) -> Unit {
  let x = m[a]
  let y = m[b]
  let z = m[c]
  for i in 0..<8 {
    m[d][i] = if (i & 1) == 0 {
      av_fmaf(x[i], y[i], -z[i])
    } else {
      av_fmaf(x[i], y[i], z[i])
    }
  }
}

///|
/// `fmsubaddps`: even lanes `a*b + c`, odd lanes `a*b - c`.
fn tx_fma_subadd(
  m : TxRegs,
  d : Int32,
  a : Int32,
  b : Int32,
  c : Int32,
) -> Unit {
  let x = m[a]
  let y = m[b]
  let z = m[c]
  for i in 0..<8 {
    m[d][i] = if (i & 1) == 0 {
      av_fmaf(x[i], y[i], z[i])
    } else {
      av_fmaf(x[i], y[i], -z[i])
    }
  }
}

///|
/// `fmaddps` with a constant table: `a * c + b`.
fn tx_fma_mul(
  m : TxRegs,
  d : Int32,
  a : Int32,
  c : Array[Float],
  b : Int32,
) -> Unit {
  let x = m[a]
  let y = m[b]
  for i in 0..<8 {
    m[d][i] = av_fmaf(x[i], c[i], y[i])
  }
}

///|
/// The immediate of a `shufps` written `qABCD`: lane 0 takes D, lane 1 C,
/// both from the first source, lanes 2 and 3 take B and A from the second.
fn tx_q(order : String) -> Int32 {
  let d = order.to_array()
  let digit = (i : Int32) => d[i].to_int() - 48
  digit(3) | (digit(2) << 2) | (digit(1) << 4) | (digit(0) << 6)
}

///|
/// `shufps`: within each 128-bit lane the destination is
/// `[a[sel0], a[sel1], b[sel2], b[sel3]]`.
fn tx_shufps(m : TxRegs, d : Int32, a : Int32, b : Int32, imm : Int32) -> Unit {
  let s = m[17]
  let x = m[a]
  let y = m[b]
  let s0 = imm & 3
  let s1 = (imm >> 2) & 3
  let s2 = (imm >> 4) & 3
  let s3 = (imm >> 6) & 3
  for h in tx_two_lanes {
    s[h] = x[h + s0]
    s[h + 1] = x[h + s1]
    s[h + 2] = y[h + s2]
    s[h + 3] = y[h + s3]
  }
  tx_copy(m, d, 17)
}

///|
fn tx_shufps1(m : TxRegs, d : Int32, a : Int32, imm : Int32) -> Unit {
  tx_shufps(m, d, a, a, imm)
}

///|
/// `movsldup` / `movshdup`: each double is duplicated from its low or high
/// float.
fn tx_dup(m : TxRegs, d : Int32, a : Int32, high~ : Bool) -> Unit {
  let x = m[a]
  for i in 0..<8 {
    m[d][i] = x[if high { i | 1 } else { i & -2 }]
  }
}

///|
/// `vpermilps` with a control register.
fn tx_permil_reg(m : TxRegs, d : Int32, a : Int32, ctl : Array[Int32]) -> Unit {
  let s = m[17]
  let x = m[a]
  for h in tx_two_lanes {
    for j in 0..<4 {
      s[h + j] = x[h + ctl[h + j]]
    }
  }
  tx_copy(m, d, 17)
}

///|
/// `vperm2f128`: each 128-bit half comes from the low or high half of `a`
/// or `b`, two bits per half.
fn tx_perm2(m : TxRegs, d : Int32, a : Int32, b : Int32, imm : Int32) -> Unit {
  let s = m[17]
  for h in tx_two_lanes {
    let sel = (imm >> h) & 3
    let src = if sel < 2 { m[a] } else { m[b] }
    let base = if (sel & 1) == 1 { 4 } else { 0 }
    for j in 0..<4 {
      s[h + j] = src[base + j]
    }
  }
  tx_copy(m, d, 17)
}

///|
/// `unpcklpd` / `unpckhpd` across the two 128-bit lanes.
fn tx_unpck(m : TxRegs, d : Int32, a : Int32, b : Int32, high~ : Bool) -> Unit {
  let x = m[a]
  let y = m[b]
  let s = m[17]
  let k = if high { 2 } else { 0 }
  s[0] = x[k]
  s[1] = x[k + 1]
  s[2] = y[k]
  s[3] = y[k + 1]
  s[4] = x[4 + k]
  s[5] = x[5 + k]
  s[6] = y[4 + k]
  s[7] = y[5 + k]
  tx_copy(m, d, 17)
}

///|
fn tx_ld(m : TxRegs, d : Int32, buf : Array[Float], off : Int32) -> Unit {
  for i in 0..<8 {
    m[d][i] = buf[off + i]
  }
}

///|
fn tx_st(m : TxRegs, s : Int32, buf : Array[Float], off : Int32) -> Unit {
  let x = m[s]
  for i in 0..<8 {
    buf[off + i] = x[i]
  }
}

///|
/// `vextractf128 [mem], reg, half`.
fn tx_ext(
  buf : Array[Float],
  off : Int32,
  m : TxRegs,
  s : Int32,
  half : Int32,
) -> Unit {
  let x = m[s]
  for i in 0..<4 {
    buf[off + i] = x[4 * half + i]
  }
}

///|
/// `LOAD64_LUT`: four complex values picked by four map entries, in order.
fn tx_gather(
  m : TxRegs,
  d : Int32,
  src : Array[Float],
  lut : Array[Int32],
  off : Int32,
) -> Unit {
  let y = m[d]
  for k in 0..<4 {
    let base = 2 * lut[off + k]
    y[2 * k] = src[base]
    y[2 * k + 1] = src[base + 1]
  }
}

// Codelet constants of `tx_float.asm`, rounded to float as the assembler does.

///|
let tx_d8_mult_odd : Array[Float] = [
  0.7071067811865476, -0.7071067811865476, -0.7071067811865476, 0.7071067811865476,
  0.7071067811865476, -0.7071067811865476, -0.7071067811865476, 0.7071067811865476,
]

///|
let tx_s8_mult_odd : Array[Float] = [
  1.0, 1.0, -1.0, 1.0, -0.7071067811865476, -0.7071067811865476, 0.7071067811865476,
  0.7071067811865476,
]

///|
let tx_s8_perm_even : Array[Int32] = [1, 3, 0, 2, 1, 3, 2, 0]

///|
let tx_s8_perm_odd1 : Array[Int32] = [3, 3, 1, 1, 1, 1, 3, 3]

///|
let tx_s8_perm_odd2 : Array[Int32] = [1, 2, 0, 3, 1, 0, 0, 1]

///|
let tx_s16_mult_even : Array[Float] = [
  1.0, 1.0, 0.7071067811865476, 0.7071067811865476, 1.0, -1.0, 0.7071067811865476,
  -0.7071067811865476,
]

///|
let tx_s16_mult_odd1 : Array[Float] = [
  0.9238795042037964, 0.9238795042037964, 0.3826834261417389, 0.3826834261417389,
  0.9238795042037964, -0.9238795042037964, 0.3826834261417389, -0.3826834261417389,
]

///|
let tx_s16_mult_odd2 : Array[Float] = [
  0.3826834261417389, -0.3826834261417389, 0.9238795042037964, -0.9238795042037964,
  -0.3826834261417389, -0.3826834261417389, -0.9238795042037964, -0.9238795042037964,
]

///|
let tx_s16_perm : Array[Int32] = [0, 1, 2, 3, 1, 0, 3, 2]

// Sign masks as lane bit sets.

///|
let tx_mask_pmmppmmp : Int32 = 0b01100110

///|
let tx_mask_mmmmpppm : Int32 = 0b10001111

///|
let tx_mask_ppmpmmpm : Int32 = 0b10110100

///|
let tx_mask_mppmmpmp : Int32 = 0b01011001

///|
let tx_mask_mpmppmpm : Int32 = 0b10100101

///|
let tx_mask_pmpmpmpm : Int32 = 0b10101010

///|
/// `a * b + c` on floats rounded once, as `vfmaddps` rounds it. The product
/// of two floats is exact in a double; the sum is rounded to a float, and
/// when it lands on a float midpoint the error of the sum picks the side.
fn av_fmaf(a : Float, b : Float, c : Float) -> Float {
  let p = a.to_double() * b.to_double()
  let cd = c.to_double()
  let s = p + cd
  if (s.reinterpret_as_uint64() & 0xFFFFFFFFFUL) == 0x100000000UL {
    let y = s - p
    let err = p - (s - y) + (cd - y)
    if err != 0.0 {
      let side = if (err < 0.0) == (s < 0.0) { 1.0 } else { -1.0 }
      let size = (if s < 0.0 { -s } else { s }) * 2.220446049250313e-16
      return Float::from_double(s + side * size)
    }
  }
  Float::from_double(s)
}

///|
/// `FFT2` on the four low lanes.
fn tx_fft2(m : TxRegs, a : Int32) -> Unit {
  tx_shufps1(m, 15, a, tx_q("3322"))
  tx_shufps1(m, a, a, tx_q("1100"))
  tx_addsub(m, a, a, 15)
  tx_shufps1(m, a, a, tx_q("2031"))
}

///|
/// `FFT4`: `a` and `b` hold two complex values each.
fn tx_fft4(m : TxRegs, a : Int32, b : Int32, t : Int32) -> Unit {
  tx_sub(m, t, a, b)
  tx_add(m, a, a, b)
  tx_shufps(m, b, a, t, tx_q("1010"))
  tx_shufps(m, a, a, t, tx_q("2332"))
  tx_sub(m, t, b, a)
  tx_add(m, b, b, a)
  tx_shufps(m, a, b, t, tx_q("1010"))
  tx_shufps(m, b, b, t, tx_q("2332"))
  tx_shufps1(m, b, b, tx_q("1320"))
}

///|
/// `FFT8`: two 8-point transforms at once.
fn tx_fft8(
  m : TxRegs,
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  t5 : Int32,
  t6 : Int32,
) -> Unit {
  tx_add(m, t5, a, c)
  tx_add(m, t6, b, d)
  tx_sub(m, a, a, c)
  tx_sub(m, b, b, d)
  tx_shufps1(m, d, a, tx_q("2323"))
  tx_shufps(m, c, t5, t6, tx_q("3032"))
  tx_shufps1(m, a, a, tx_q("1010"))
  tx_shufps(m, t5, t5, t6, tx_q("1210"))
  tx_flip(m, d, d, tx_mask_pmmppmmp)
  tx_add(m, t6, t5, c)
  tx_mul(m, b, b, tx_d8_mult_odd)
  tx_sub(m, t5, t5, c)
  tx_add(m, c, a, d)
  tx_unpck(m, a, t6, t5, high=false)
  tx_shufps1(m, d, b, tx_q("2301"))
  tx_shufps(m, t6, t6, t5, tx_q("2332"))
  tx_addsub(m, b, b, d)
  tx_shufps1(m, t5, b, tx_q("0123"))
  tx_addsub(m, t5, t5, b)
  tx_sub(m, b, a, t6)
  tx_sub(m, d, c, t5)
  tx_add(m, a, a, t6)
  tx_add(m, c, c, t5)
}

///|
/// `FFT8_AVX`: one 8-point transform.
fn tx_fft8_avx(
  m : TxRegs,
  a : Int32,
  b : Int32,
  t3 : Int32,
  t4 : Int32,
) -> Unit {
  tx_sub(m, t3, a, b)
  tx_add(m, a, a, b)
  tx_permil_reg(m, b, t3, tx_s8_perm_odd1)
  tx_shufps1(m, t4, a, tx_q("3322"))
  tx_dup(m, t3, t3, high=false)
  tx_shufps1(m, a, a, tx_q("1100"))
  tx_addsub(m, t3, t3, b)
  tx_addsub(m, a, a, t4)
  tx_mul(m, t3, t3, tx_s8_mult_odd)
  tx_permil_reg(m, a, a, tx_s8_perm_even)
  tx_shufps1(m, b, t3, tx_q("2332"))
  tx_flip(m, t4, a, tx_mask_mmmmpppm)
  tx_permil_reg(m, t3, t3, tx_s8_perm_odd2)
  tx_perm2(m, a, a, t4, 0x03)
  tx_addsub(m, b, b, t3)
  tx_sub(m, a, a, t4)
  tx_perm2(m, b, b, b, 0x11)
  tx_perm2(m, t3, t3, t3, 0x00)
  tx_flip(m, b, b, tx_mask_ppmpmmpm)
  tx_add(m, b, t3, b)
}

///|
/// `FFT16`. `t7` is the fourth temporary of the embedded `FFT8_AVX`; pass
/// `t5` for the six-argument form. `fma` selects the FMA3 build.
fn tx_fft16(
  m : TxRegs,
  a : Int32,
  b : Int32,
  c : Int32,
  d : Int32,
  t5 : Int32,
  t6 : Int32,
  t7 : Int32,
  fma : Bool,
) -> Unit {
  tx_fft4(m, c, d, t5)
  tx_fft8_avx(m, a, b, t6, t7)
  for i in 0..<8 {
    m[t5][i] = 0.0
  }
  tx_shufps1(m, t6, d, tx_q("2301"))
  tx_shufps(m, t5, t5, c, tx_q("2301"))
  tx_mul(m, d, d, tx_s16_mult_odd1)
  tx_flip(m, t5, t5, tx_mask_mppmmpmp)
  if fma {
    tx_fma_mul(m, t6, t6, tx_s16_mult_odd2, d)
    tx_add(m, t5, c, t5)
  } else {
    tx_mul(m, t6, t6, tx_s16_mult_odd2)
    tx_add(m, t5, c, t5)
    tx_add(m, t6, d, t6)
  }
  tx_mul(m, t5, t5, tx_s16_mult_even)
  tx_flip(m, d, t6, tx_mask_mpmppmpm)
  tx_flip(m, c, t5, tx_mask_mpmppmpm)
  tx_perm2(m, d, d, d, 0x01)
  tx_perm2(m, c, c, c, 0x01)
  tx_add(m, t6, t6, d)
  tx_add(m, t5, t5, c)
  tx_permil_reg(m, t6, t6, tx_s16_perm)
  tx_permil_reg(m, t5, t5, tx_s16_perm)
  tx_sub(m, d, b, t6)
  tx_add(m, c, b, t6)
  tx_sub(m, b, a, t5)
  tx_add(m, a, a, t5)
}

///|
/// `SPLIT_RADIX_COMBINE`. `r` lists the registers `%2`..`%17`:
/// eight data registers, two twiddle registers and six temporaries.
fn tx_sr_combine(m : TxRegs, r : Array[Int32], flag : Bool, fma : Bool) -> Unit {
  let r0 = r[0]
  let r1 = r[1]
  let r2 = r[2]
  let r3 = r[3]
  let r4 = r[4]
  let r5 = r[5]
  let r6 = r[6]
  let r7 = r[7]
  let tw_e = r[8]
  let tw_o = r[9]
  let t12 = r[10]
  let t13 = r[11]
  let t14 = r[12]
  let t15 = r[13]
  let t16 = r[14]
  let t17 = r[15]
  if flag {
    tx_perm2(m, t14, r4, r5, 0x20)
    tx_perm2(m, t16, r7, r6, 0x20)
    tx_perm2(m, t15, r4, r5, 0x31)
    tx_perm2(m, t17, r7, r6, 0x31)
  }
  tx_shufps1(m, t12, tw_e, tx_q("2200"))
  tx_shufps1(m, t13, tw_o, tx_q("1133"))
  tx_dup(m, tw_e, tw_e, high=true)
  tx_shufps1(m, tw_o, tw_o, tx_q("0022"))
  if flag {
    tx_shufps1(m, r4, t14, tx_q("2301"))
    tx_shufps1(m, r6, t16, tx_q("2301"))
    tx_shufps1(m, r5, t15, tx_q("2301"))
    tx_shufps1(m, r7, t17, tx_q("2301"))
    tx_mul(m, t14, t14, m[t13])
    tx_mul(m, t16, t16, m[tw_o])
    tx_mul(m, t15, t15, m[t13])
    tx_mul(m, t17, t17, m[tw_o])
  } else {
    tx_mul(m, t14, r4, m[t13])
    tx_mul(m, t16, r6, m[tw_o])
    tx_mul(m, t15, r5, m[t13])
    tx_mul(m, t17, r7, m[tw_o])
    tx_shufps1(m, r4, r4, tx_q("2301"))
    tx_shufps1(m, r6, r6, tx_q("2301"))
    tx_shufps1(m, r5, r5, tx_q("2301"))
    tx_shufps1(m, r7, r7, tx_q("2301"))
  }
  if fma {
    tx_fma_addsub(m, r4, r4, t12, t14)
    tx_fma_addsub(m, r6, r6, tw_e, t16)
    tx_fma_subadd(m, r5, r5, t12, t15)
    tx_fma_subadd(m, r7, r7, tw_e, t17)
  } else {
    tx_mul(m, r4, r4, m[t12])
    tx_mul(m, r6, r6, m[tw_e])
    tx_mul(m, r5, r5, m[t12])
    tx_mul(m, r7, r7, m[tw_e])
    tx_addsub(m, r4, r4, t14)
    tx_addsub(m, r6, r6, t16)
    tx_flip(m, t15, t15, tx_mask_pmpmpmpm)
    tx_flip(m, t17, t17, tx_mask_pmpmpmpm)
    tx_add(m, r5, r5, t15)
    tx_add(m, r7, r7, t17)
  }
  tx_add(m, t14, r4, r5)
  tx_add(m, t16, r6, r7)
  tx_sub(m, t15, r4, r5)
  tx_sub(m, t17, r6, r7)
  tx_shufps1(m, t14, t14, tx_q("2301"))
  tx_shufps1(m, t16, t16, tx_q("2301"))
  tx_flip(m, t15, t15, tx_mask_pmpmpmpm)
  tx_flip(m, t17, t17, tx_mask_pmpmpmpm)
  tx_sub(m, r4, r0, t14)
  tx_sub(m, r6, r2, t16)
  tx_sub(m, r5, r1, t15)
  tx_sub(m, r7, r3, t17)
  tx_add(m, r0, r0, t14)
  tx_add(m, r2, r2, t16)
  tx_add(m, r1, r1, t15)
  tx_add(m, r3, r3, t17)
}

///|
/// `SPLIT_RADIX_COMBINE_HALF`. `r` lists `%2`..`%10`.
fn tx_sr_combine_half(
  m : TxRegs,
  r : Array[Int32],
  flag : Bool,
  fma : Bool,
) -> Unit {
  let r0 = r[0]
  let r1 = r[1]
  let r4 = r[2]
  let r5 = r[3]
  let tw_e = r[4]
  let tw_o = r[5]
  let t8 = r[6]
  let t9 = r[7]
  let t10 = r[8]
  if flag {
    tx_shufps1(m, t8, tw_e, tx_q("2200"))
    tx_shufps1(m, t9, tw_o, tx_q("1133"))
  } else {
    tx_shufps1(m, t8, tw_e, tx_q("3311"))
    tx_shufps1(m, t9, tw_o, tx_q("0022"))
  }
  tx_mul(m, t10, r4, m[t9])
  tx_mul(m, t9, t9, m[r5])
  tx_shufps1(m, r4, r4, tx_q("2301"))
  tx_shufps1(m, r5, r5, tx_q("2301"))
  if fma {
    tx_fma_addsub(m, r4, r4, t8, t10)
    tx_fma_subadd(m, r5, r5, t8, t9)
  } else {
    tx_mul(m, r4, r4, m[t8])
    tx_mul(m, r5, r5, m[t8])
    tx_addsub(m, r4, r4, t10)
    tx_flip(m, t9, t9, tx_mask_pmpmpmpm)
    tx_add(m, r5, r5, t9)
  }
  tx_add(m, t8, r4, r5)
  tx_sub(m, t9, r4, r5)
  tx_shufps1(m, t8, t8, tx_q("2301"))
  tx_flip(m, t9, t9, tx_mask_pmpmpmpm)
  tx_sub(m, r4, r0, t8)
  tx_sub(m, r5, r1, t9)
  tx_add(m, r0, r0, t8)
  tx_add(m, r1, r1, t9)
}

///|
/// `SPLIT_RADIX_COMBINE_LITE`. `r` lists `%2`..`%9`.
fn tx_sr_combine_lite(
  m : TxRegs,
  r : Array[Int32],
  flag : Bool,
  fma : Bool,
) -> Unit {
  let r0 = r[0]
  let r1 = r[1]
  let r4 = r[2]
  let r5 = r[3]
  let tw_e = r[4]
  let tw_o = r[5]
  let t8 = r[6]
  let t9 = r[7]
  if flag {
    tx_shufps1(m, t8, tw_e, tx_q("2200"))
    tx_shufps1(m, t9, tw_o, tx_q("1133"))
  } else {
    tx_shufps1(m, t8, tw_e, tx_q("3311"))
    tx_shufps1(m, t9, tw_o, tx_q("0022"))
  }
  tx_mul(m, t9, t9, m[r4])
  tx_shufps1(m, r4, r4, tx_q("2301"))
  if fma {
    tx_fma_addsub(m, r4, r4, t8, t9)
  } else {
    tx_mul(m, r4, r4, m[t8])
    tx_addsub(m, r4, r4, t9)
  }
  if flag {
    tx_shufps1(m, t9, tw_o, tx_q("1133"))
  } else {
    tx_shufps1(m, t9, tw_o, tx_q("0022"))
  }
  tx_mul(m, t9, t9, m[r5])
  tx_shufps1(m, r5, r5, tx_q("2301"))
  if fma {
    tx_fma_subadd(m, r5, r5, t8, t9)
  } else {
    tx_mul(m, r5, r5, m[t8])
    tx_flip(m, t9, t9, tx_mask_pmpmpmpm)
    tx_add(m, r5, r5, t9)
  }
  tx_add(m, t8, r4, r5)
  tx_sub(m, t9, r4, r5)
  tx_shufps1(m, t8, t8, tx_q("2301"))
  tx_flip(m, t9, t9, tx_mask_pmpmpmpm)
  tx_sub(m, r4, r0, t8)
  tx_sub(m, r5, r1, t9)
  tx_add(m, r0, r0, t8)
  tx_add(m, r1, r1, t9)
}

///|
let tx_64_combine_regs : Array[Int32] = [
  0, 2, 1, 3, 5, 9, 7, 11, 12, 13, 14, 15, 10, 6, 8, 4,
]

///|
let tx_64_even_regs : Array[Int32] = [0, 1, 4, 8, 12, 13, 14, 15]

///|
/// The running split-radix transform: the registers, the output and input
/// buffers, the map, and the pointers the assembly keeps in registers.
priv struct TxSplitRadix {
  m : TxRegs
  out : Array[Float]
  inp : Array[Float]
  lut : Array[Int32]
  mut tab : Array[Float]
  mut len : Int32
  tgt : Int32
  mut o : Int32
  mut l : Int32
  mut rt : Int32
  mut it : Int32
}

///|
/// `SPLIT_RADIX_LOAD_COMBINE_4`: one block of the combine loop. `half` is
/// `len/2` in floats, `k` and `s` the block and step, `oc`, `or` and `oi`
/// the loop offsets.
fn TxSplitRadix::combine_block(
  self : TxSplitRadix,
  half : Int32,
  k : Int32,
  s : Int32,
  oc : Int32,
  oroff : Int32,
  oi : Int32,
) -> Unit {
  let m = self.m
  let out = self.out
  let o = self.o + oc + 8 * k
  let rt = self.rt + oroff + 8 * s
  let it = self.it + oi - 8 * s
  tx_ld(m, 8, self.tab, rt)
  tx_ld(m, 16, self.tab, it)
  tx_perm2(m, 9, 9, 16, 0x23)
  tx_ld(m, 0, out, o)
  tx_ld(m, 2, out, o + 16)
  tx_ld(m, 1, out, o + half)
  tx_ld(m, 3, out, o + half + 16)
  tx_ld(m, 4, out, o + 2 * half)
  tx_ld(m, 6, out, o + 2 * half + 16)
  tx_ld(m, 5, out, o + 3 * half)
  tx_ld(m, 7, out, o + 3 * half + 16)
  tx_sr_combine(m, tx_sr_regs, false, true)
  tx_st(m, 0, out, o)
  tx_st(m, 2, out, o + 16)
  tx_st(m, 1, out, o + half)
  tx_st(m, 3, out, o + half + 16)
  tx_st(m, 4, out, o + 2 * half)
  tx_st(m, 6, out, o + 2 * half + 16)
  tx_st(m, 5, out, o + 3 * half)
  tx_st(m, 7, out, o + 3 * half + 16)
}

///|
/// `SPLIT_RADIX_LOAD_COMBINE_FULL`.
fn TxSplitRadix::combine_full(
  self : TxSplitRadix,
  n : Int32,
  oc : Int32,
  oroff : Int32,
  oi : Int32,
) -> Unit {
  for pair in tx_blocks {
    self.combine_block(n / 2, pair.0, pair.1, oc, oroff, oi)
  }
}

///|
/// `SPLIT_RADIX_COMBINE_64`.
fn TxSplitRadix::combine_64(self : TxSplitRadix) -> Unit {
  let m = self.m
  let out = self.out
  let o = self.o
  tx_sr_combine_lite(m, tx_64_even_regs, true, true)
  tx_st(m, 0, out, o)
  tx_st(m, 1, out, o + 32)
  tx_st(m, 4, out, o + 64)
  tx_st(m, 8, out, o + 96)
  tx_sr_combine_half(m, [2, 3, 6, 10, 12, 13, 14, 15, 0], false, true)
  tx_st(m, 2, out, o + 16)
  tx_st(m, 3, out, o + 48)
  tx_st(m, 6, out, o + 80)
  tx_st(m, 10, out, o + 112)
  tx_ld(m, 12, self.tab, 8)
  tx_ld(m, 16, self.tab, 1)
  tx_perm2(m, 13, 13, 16, 0x23)
  tx_ld(m, 0, out, o + 8)
  tx_ld(m, 1, out, o + 24)
  tx_ld(m, 2, out, o + 40)
  tx_ld(m, 3, out, o + 56)
  tx_sr_combine(m, tx_64_combine_regs, false, true)
  tx_st(m, 0, out, o + 8)
  tx_st(m, 1, out, o + 24)
  tx_st(m, 2, out, o + 40)
  tx_st(m, 3, out, o + 56)
  tx_st(m, 5, out, o + 72)
  tx_st(m, 7, out, o + 88)
  tx_st(m, 9, out, o + 104)
  tx_st(m, 11, out, o + 120)
}

///|
/// `.64pt_deint`: the 64-point transform ends with deinterleaving.
fn TxSplitRadix::deint_64(self : TxSplitRadix) -> Unit {
  let m = self.m
  let out = self.out
  let o = self.o
  tx_sr_combine_lite(m, tx_64_even_regs, true, true)
  tx_sr_combine_half(m, [2, 3, 6, 10, 12, 13, 14, 15, 12], false, true)
  tx_unpck(m, 14, 0, 2, high=false)
  tx_unpck(m, 15, 1, 3, high=false)
  tx_unpck(m, 13, 4, 6, high=false)
  tx_unpck(m, 12, 8, 10, high=false)
  tx_unpck(m, 0, 0, 2, high=true)
  tx_unpck(m, 1, 1, 3, high=true)
  tx_unpck(m, 4, 4, 6, high=true)
  tx_unpck(m, 8, 8, 10, high=true)
  tx_ext(out, o, m, 14, 0)
  tx_ext(out, o + 4, m, 0, 0)
  tx_ext(out, o + 32, m, 15, 0)
  tx_ext(out, o + 36, m, 1, 0)
  tx_ext(out, o + 64, m, 13, 0)
  tx_ext(out, o + 68, m, 4, 0)
  tx_ext(out, o + 72, m, 13, 1)
  tx_ext(out, o + 76, m, 4, 1)
  tx_perm2(m, 14, 14, 0, 0x31)
  tx_perm2(m, 15, 15, 1, 0x31)
  tx_ext(out, o + 96, m, 12, 0)
  tx_ext(out, o + 100, m, 8, 0)
  tx_ext(out, o + 104, m, 12, 1)
  tx_ext(out, o + 108, m, 8, 1)
  tx_ld(m, 12, self.tab, 8)
  tx_ld(m, 16, self.tab, 1)
  tx_perm2(m, 13, 13, 16, 0x23)
  tx_ld(m, 0, out, o + 8)
  tx_ld(m, 1, out, o + 24)
  tx_ld(m, 2, out, o + 40)
  tx_ld(m, 3, out, o + 56)
  tx_st(m, 14, out, o + 8)
  tx_st(m, 15, out, o + 40)
  tx_sr_combine(m, tx_64_combine_regs, false, true)
  tx_unpck(m, 14, 0, 1, high=false)
  tx_unpck(m, 15, 2, 3, high=false)
  tx_unpck(m, 12, 5, 7, high=false)
  tx_unpck(m, 13, 9, 11, high=false)
  tx_unpck(m, 0, 0, 1, high=true)
  tx_unpck(m, 2, 2, 3, high=true)
  tx_unpck(m, 5, 5, 7, high=true)
  tx_unpck(m, 9, 9, 11, high=true)
  tx_ext(out, o + 16, m, 14, 0)
  tx_ext(out, o + 20, m, 0, 0)
  tx_ext(out, o + 24, m, 14, 1)
  tx_ext(out, o + 28, m, 0, 1)
  tx_ext(out, o + 48, m, 15, 0)
  tx_ext(out, o + 52, m, 2, 0)
  tx_ext(out, o + 56, m, 15, 1)
  tx_ext(out, o + 60, m, 2, 1)
  tx_ext(out, o + 80, m, 12, 0)
  tx_ext(out, o + 84, m, 5, 0)
  tx_ext(out, o + 88, m, 12, 1)
  tx_ext(out, o + 92, m, 5, 1)
  tx_ext(out, o + 112, m, 13, 0)
  tx_ext(out, o + 116, m, 9, 0)
  tx_ext(out, o + 120, m, 13, 1)
  tx_ext(out, o + 124, m, 9, 1)
}

///|
fn TxSplitRadix::set_tab(self : TxSplitRadix, n : Int32) -> Unit {
  self.tab = tx_tab(n)
  self.rt = 0
  self.it = n / 4 - 7
}

///|
/// `.32pt`: one 32-point transform, then on to the larger stages.
fn TxSplitRadix::stage32(self : TxSplitRadix) -> Unit {
  let m = self.m
  let out = self.out
  let inp = self.inp
  let lut = self.lut
  let o = self.o
  let l = self.l
  let t32 = tx_tab(32)
  tx_gather(m, 4, inp, lut, l + 16)
  tx_gather(m, 5, inp, lut, l + 20)
  tx_gather(m, 6, inp, lut, l + 24)
  tx_gather(m, 7, inp, lut, l + 28)
  tx_fft8(m, 4, 5, 6, 7, 8, 9)
  tx_gather(m, 0, inp, lut, l)
  tx_gather(m, 1, inp, lut, l + 4)
  tx_gather(m, 2, inp, lut, l + 8)
  tx_gather(m, 3, inp, lut, l + 12)
  tx_ld(m, 8, t32, 0)
  tx_ld(m, 16, t32, 1)
  tx_perm2(m, 9, 9, 16, 0x23)
  tx_fft16(m, 0, 1, 2, 3, 10, 11, 12, true)
  tx_sr_combine(m, tx_sr_regs, true, true)
  tx_st(m, 1, out, o + 8)
  tx_st(m, 3, out, o + 24)
  tx_st(m, 5, out, o + 40)
  tx_st(m, 7, out, o + 56)
  self.l = l + 32
  if self.len <= 32 {
    tx_st(m, 0, out, o)
    tx_st(m, 2, out, o + 16)
    tx_st(m, 4, out, o + 32)
    tx_st(m, 6, out, o + 48)
    return
  }
  // .64pt
  tx_copy(m, 16, 4)
  tx_copy(m, 4, 1)
  tx_copy(m, 1, 16)
  tx_copy(m, 16, 6)
  tx_copy(m, 6, 3)
  tx_copy(m, 3, 16)
  let l64 = self.l
  tx_gather(m, 4, inp, lut, l64)
  tx_gather(m, 5, inp, lut, l64 + 4)
  tx_gather(m, 6, inp, lut, l64 + 8)
  tx_gather(m, 7, inp, lut, l64 + 12)
  tx_fft16(m, 4, 5, 6, 7, 12, 13, 10, true)
  tx_gather(m, 8, inp, lut, l64 + 16)
  tx_gather(m, 9, inp, lut, l64 + 20)
  tx_gather(m, 10, inp, lut, l64 + 24)
  tx_gather(m, 11, inp, lut, l64 + 28)
  tx_fft16(m, 8, 9, 10, 11, 14, 15, 12, true)
  self.set_tab(64)
  tx_ld(m, 12, self.tab, 0)
  tx_ld(m, 16, self.tab, 9)
  tx_perm2(m, 13, 13, 16, 0x23)
  self.l = l64 + 32
  if self.tgt == 64 {
    self.deint_64()
    return
  }
  self.combine_64()
  if self.len > 64 {
    self.stage128()
  }
}

///|
/// `.128pt`.
fn TxSplitRadix::stage128(self : TxSplitRadix) -> Unit {
  let saved = self.len
  self.len = 32
  self.o += 128
  self.stage32()
  self.o += 64
  self.stage32()
  self.len = saved
  self.o -= 192
  self.set_tab(128)
  if self.tgt == 128 {
    self.deinterleave()
    return
  }
  self.combine_full(128, 0, 0, 0)
  if self.len > 128 {
    self.stage256()
  }
}

///|
fn TxSplitRadix::stage256(self : TxSplitRadix) -> Unit {
  let saved = self.len
  self.len = 64
  self.o += 256
  self.stage32()
  self.o += 128
  self.stage32()
  self.len = saved
  self.o -= 384
  self.set_tab(256)
  if self.tgt == 256 {
    self.deinterleave()
    return
  }
  self.combine_full(256, 0, 0, 0)
  self.combine_full(256, 64, 32, -32)
  if self.len > 256 {
    self.stage512()
  }
}

///|
fn TxSplitRadix::stage512(self : TxSplitRadix) -> Unit {
  let saved = self.len
  self.len = 128
  self.o += 512
  self.stage32()
  self.o += 256
  self.stage32()
  self.len = saved
  self.o -= 768
  self.set_tab(512)
  if self.tgt == 512 {
    self.deinterleave()
    return
  }
  self.synth(512, 4)
  if self.len > 512 {
    self.stage1024()
  }
}

///|
fn TxSplitRadix::stage1024(self : TxSplitRadix) -> Unit {
  let saved = self.len
  self.len = 256
  self.o += 768
  self.stage32()
  self.o += 512
  self.stage32()
  self.len = saved
  self.o -= 1536
  self.set_tab(1024)
  if self.tgt == 1024 {
    self.deinterleave()
    return
  }
  self.synth(1024, 8)
  if self.len > 1024 {
    self.stage_generic(2048)
  }
}

///|
/// `FFT_SPLIT_RADIX_DEF` for 2048 points and above.
fn TxSplitRadix::stage_generic(self : TxSplitRadix, n : Int32) -> Unit {
  let saved = self.len
  self.len = n / 4
  self.o += 3 * n / 4
  self.stage32()
  self.o += 3 * n / 8
  self.stage32()
  self.len = saved
  self.o -= 13 * n / 8
  self.set_tab(n)
  if self.tgt == n {
    self.deinterleave()
    return
  }
  self.synth(n, n / 128)
  if self.len > n && n < 131072 {
    self.stage_generic(2 * n)
  }
}

///|
/// A `.synth_N` loop; the pointer ends one step past the last block, as
/// the callers of the assembly expect.
fn TxSplitRadix::synth(self : TxSplitRadix, n : Int32, count : Int32) -> Unit {
  for _ in 0..<count {
    self.combine_full(n, 0, 0, 0)
    self.o += 64
    self.rt += 32
    self.it -= 32
  }
}

///|
/// `.deinterleave`: the final synthesis plus deinterleaving.
fn TxSplitRadix::deinterleave(self : TxSplitRadix) -> Unit {
  let half = self.len / 2
  let step = 2 * half
  for _ in 0..<(self.len / 128) {
    self.deint_block(half, step, 0, 0)
    self.deint_block(half, step, 4, 2)
    self.o += 64
    self.rt += 32
    self.it -= 32
  }
}

///|
/// `SPLIT_RADIX_COMBINE_DEINTERLEAVE_2`.
fn TxSplitRadix::deint_block(
  self : TxSplitRadix,
  half : Int32,
  step : Int32,
  k : Int32,
  s : Int32,
) -> Unit {
  let m = self.m
  let out = self.out
  let tab = self.tab
  let o = self.o + 8 * k
  let rt = self.rt + 8 * s
  let it = self.it - 8 * s
  tx_ld(m, 8, tab, rt)
  tx_ld(m, 16, tab, it)
  tx_perm2(m, 9, 9, 16, 0x23)
  tx_ld(m, 0, out, o)
  tx_ld(m, 2, out, o + 16)
  tx_ld(m, 1, out, o + half)
  tx_ld(m, 3, out, o + half + 16)
  tx_ld(m, 4, out, o + step)
  tx_ld(m, 6, out, o + step + 16)
  tx_ld(m, 5, out, o + step + half)
  tx_ld(m, 7, out, o + step + half + 16)
  tx_sr_combine(m, tx_sr_regs, false, true)
  tx_unpck(m, 10, 0, 2, high=true)
  tx_unpck(m, 11, 1, 3, high=true)
  tx_unpck(m, 12, 4, 6, high=true)
  tx_unpck(m, 13, 5, 7, high=true)
  tx_unpck(m, 0, 0, 2, high=false)
  tx_unpck(m, 1, 1, 3, high=false)
  tx_unpck(m, 4, 4, 6, high=false)
  tx_unpck(m, 5, 5, 7, high=false)
  tx_ext(out, o, m, 0, 0)
  tx_ext(out, o + 4, m, 10, 0)
  tx_ext(out, o + half, m, 1, 0)
  tx_ext(out, o + half + 4, m, 11, 0)
  tx_ext(out, o + step, m, 4, 0)
  tx_ext(out, o + step + 4, m, 12, 0)
  tx_ext(out, o + step + half, m, 5, 0)
  tx_ext(out, o + step + half + 4, m, 13, 0)
  tx_perm2(m, 10, 10, 0, 0x13)
  tx_perm2(m, 11, 11, 1, 0x13)
  tx_perm2(m, 12, 12, 4, 0x13)
  tx_perm2(m, 13, 13, 5, 0x13)
  tx_ld(m, 8, tab, rt + 8)
  tx_ld(m, 16, tab, it - 8)
  tx_perm2(m, 9, 9, 16, 0x23)
  tx_ld(m, 0, out, o + 8)
  tx_ld(m, 2, out, o + 24)
  tx_ld(m, 1, out, o + half + 8)
  tx_ld(m, 3, out, o + half + 24)
  tx_st(m, 10, out, o + 8)
  tx_st(m, 11, out, o + half + 8)
  tx_ld(m, 4, out, o + step + 8)
  tx_ld(m, 6, out, o + step + 24)
  tx_ld(m, 5, out, o + step + half + 8)
  tx_ld(m, 7, out, o + step + half + 24)
  tx_st(m, 12, out, o + step + 8)
  tx_st(m, 13, out, o + step + half + 8)
  tx_sr_combine(m, tx_sr_regs, false, true)
  tx_unpck(m, 8, 0, 2, high=false)
  tx_unpck(m, 9, 1, 3, high=false)
  tx_unpck(m, 10, 4, 6, high=false)
  tx_unpck(m, 11, 5, 7, high=false)
  tx_unpck(m, 0, 0, 2, high=true)
  tx_unpck(m, 1, 1, 3, high=true)
  tx_unpck(m, 4, 4, 6, high=true)
  tx_unpck(m, 5, 5, 7, high=true)
  tx_ext(out, o + 16, m, 8, 0)
  tx_ext(out, o + 20, m, 0, 0)
  tx_ext(out, o + 24, m, 8, 1)
  tx_ext(out, o + 28, m, 0, 1)
  tx_ext(out, o + half + 16, m, 9, 0)
  tx_ext(out, o + half + 20, m, 1, 0)
  tx_ext(out, o + half + 24, m, 9, 1)
  tx_ext(out, o + half + 28, m, 1, 1)
  tx_ext(out, o + step + 16, m, 10, 0)
  tx_ext(out, o + step + 20, m, 4, 0)
  tx_ext(out, o + step + 24, m, 10, 1)
  tx_ext(out, o + step + 28, m, 4, 1)
  tx_ext(out, o + step + half + 16, m, 11, 0)
  tx_ext(out, o + step + half + 20, m, 5, 0)
  tx_ext(out, o + step + half + 24, m, 11, 1)
  tx_ext(out, o + step + half + 28, m, 5, 1)
}

///|
/// `ff_tx_fft_sr_float_avx2`.
fn tx_fft_sr(
  m : TxRegs,
  out : Array[Float],
  inp : Array[Float],
  lut : Array[Int32],
  len : Int32,
) -> Unit {
  let s : TxSplitRadix = {
    m,
    out,
    inp,
    lut,
    tab: tx_tab(32),
    len,
    tgt: len,
    o: 0,
    l: 0,
    rt: 0,
    it: 1,
  }
  s.stage32()
}

///|
/// `fft2_float_sse3`.
fn tx_fft2_codelet(m : TxRegs, out : Array[Float], inp : Array[Float]) -> Unit {
  for i in 0..<4 {
    m[0][i] = inp[i]
  }
  tx_fft2(m, 0)
  for i in 0..<4 {
    out[i] = m[0][i]
  }
}

///|
/// `fft4_fwd_float_sse2` / `fft4_inv_float_sse2`.
fn tx_fft4_codelet(
  m : TxRegs,
  out : Array[Float],
  inp : Array[Float],
  inv : Bool,
) -> Unit {
  for i in 0..<4 {
    m[0][i] = inp[i]
    m[1][i] = inp[4 + i]
  }
  if inv {
    tx_shufps(m, 2, 1, 0, tx_q("3210"))
    tx_shufps(m, 0, 0, 1, tx_q("3210"))
    tx_copy(m, 1, 2)
  }
  tx_fft4(m, 0, 1, 2)
  tx_unpck(m, 2, 0, 1, high=false)
  tx_unpck(m, 0, 0, 1, high=true)
  tx_ext(out, 0, m, 2, 0)
  tx_ext(out, 4, m, 0, 0)
}

///|
/// `fft8_float_avx`.
fn tx_fft8_codelet(
  m : TxRegs,
  out : Array[Float],
  inp : Array[Float],
  lut : Array[Int32],
) -> Unit {
  tx_gather(m, 0, inp, lut, 0)
  tx_gather(m, 1, inp, lut, 4)
  tx_fft8_avx(m, 0, 1, 2, 3)
  tx_unpck(m, 2, 0, 1, high=false)
  tx_unpck(m, 0, 0, 1, high=true)
  tx_ext(out, 0, m, 2, 0)
  tx_ext(out, 4, m, 0, 0)
  tx_ext(out, 8, m, 2, 1)
  tx_ext(out, 12, m, 0, 1)
}

///|
/// `fft16_float_fma3`.
fn tx_fft16_codelet(
  m : TxRegs,
  out : Array[Float],
  inp : Array[Float],
  lut : Array[Int32],
) -> Unit {
  for k in 0..<4 {
    tx_gather(m, k, inp, lut, 4 * k)
  }
  tx_fft16(m, 0, 1, 2, 3, 4, 5, 6, true)
  tx_unpck(m, 5, 1, 3, high=false)
  tx_unpck(m, 4, 0, 2, high=false)
  tx_unpck(m, 1, 1, 3, high=true)
  tx_unpck(m, 0, 0, 2, high=true)
  for half in 0..<2 {
    tx_ext(out, 8 * half, m, 4, half)
    tx_ext(out, 8 * half + 4, m, 0, half)
    tx_ext(out, 8 * half + 16, m, 5, half)
    tx_ext(out, 8 * half + 20, m, 1, half)
  }
}

///|
/// `fft32_float_fma3`.
fn tx_fft32_codelet(
  m : TxRegs,
  out : Array[Float],
  inp : Array[Float],
  lut : Array[Int32],
) -> Unit {
  for k in 4..<8 {
    tx_gather(m, k, inp, lut, 4 * k)
  }
  tx_fft8(m, 4, 5, 6, 7, 8, 9)
  for k in 0..<4 {
    tx_gather(m, k, inp, lut, 4 * k)
  }
  let t32 = tx_tab(32)
  tx_ld(m, 8, t32, 0)
  tx_ld(m, 16, t32, 1)
  tx_perm2(m, 9, 9, 16, 0x23)
  tx_fft16(m, 0, 1, 2, 3, 10, 11, 12, true)
  tx_sr_combine(m, tx_sr_regs, true, true)
  tx_unpck(m, 9, 1, 3, high=false)
  tx_unpck(m, 10, 5, 7, high=false)
  tx_unpck(m, 8, 0, 2, high=false)
  tx_unpck(m, 11, 4, 6, high=false)
  tx_unpck(m, 1, 1, 3, high=true)
  tx_unpck(m, 5, 5, 7, high=true)
  tx_unpck(m, 0, 0, 2, high=true)
  tx_unpck(m, 4, 4, 6, high=true)
  for half in 0..<2 {
    tx_ext(out, 8 * half, m, 8, half)
    tx_ext(out, 8 * half + 4, m, 0, half)
    tx_ext(out, 8 * half + 16, m, 9, half)
    tx_ext(out, 8 * half + 20, m, 1, half)
    tx_ext(out, 8 * half + 32, m, 11, half)
    tx_ext(out, 8 * half + 36, m, 4, half)
    tx_ext(out, 8 * half + 48, m, 10, half)
    tx_ext(out, 8 * half + 52, m, 5, half)
  }
}

///|
/// `split_radix_permutation` of `tx.c`.
fn tx_split_radix_permutation(i : Int32, len : Int32, inv : Bool) -> Int32 {
  let half = len >> 1
  if half <= 1 {
    return i & 1
  }
  if (i & half) == 0 {
    return tx_split_radix_permutation(i, half, inv) * 2
  }
  let quarter = half >> 1
  let flip = (if (i & quarter) == 0 { 1 } else { 0 }) ^
    (if inv { 1 } else { 0 })
  tx_split_radix_permutation(i, quarter, inv) * 4 + 1 - 2 * flip
}

///|
/// `ff_tx_gen_ptwo_revtab`.
fn tx_ptwo_revtab(len : Int32, inv : Bool) -> Array[Int32] {
  Array::makei(len, i => -tx_split_radix_permutation(i, len, inv) & (len - 1))
}

///|
/// `parity_revtab_generator`.
fn tx_parity_revtab(
  revtab : Array[Int32],
  n : Int32,
  inv : Bool,
  offset : Int32,
  is_dual : Bool,
  dual_high : Bool,
  len : Int32,
  basis : Int32,
  dual_stride : Int32,
) -> Unit {
  let len = len >> 1
  if len <= basis {
    let is_dual = is_dual && dual_stride != 0
    let dual_high = is_dual && dual_high
    let stride = if is_dual {
      if dual_stride < len {
        dual_stride
      } else {
        len
      }
    } else {
      0
    }
    let mut even_idx = offset + (if dual_high { stride - 2 * len } else { 0 })
    let mut odd_idx = even_idx +
      len +
      (if is_dual && !dual_high { len } else { 0 }) +
      (if dual_high { len } else { 0 })
    for i in 0..<len {
      let k1 = -tx_split_radix_permutation(offset + 2 * i, n, inv) & (n - 1)
      let k2 = -tx_split_radix_permutation(offset + 2 * i + 1, n, inv) & (n - 1)
      revtab[even_idx] = k1
      revtab[odd_idx] = k2
      even_idx += 1
      odd_idx += 1
      if stride != 0 && (i + 1) % stride == 0 {
        even_idx += stride
        odd_idx += stride
      }
    }
    return
  }
  tx_parity_revtab(
    revtab, n, inv, offset, false, false, len, basis, dual_stride,
  )
  tx_parity_revtab(
    revtab,
    n,
    inv,
    offset + len,
    true,
    false,
    len >> 1,
    basis,
    dual_stride,
  )
  tx_parity_revtab(
    revtab,
    n,
    inv,
    offset + len + (len >> 1),
    true,
    true,
    len >> 1,
    basis,
    dual_stride,
  )
}

///|
/// `ff_tx_gen_split_radix_parity_revtab` with basis 8.
fn tx_parity_revtab_map(
  len : Int32,
  inv : Bool,
  dual_stride : Int32,
) -> Array[Int32] {
  let map = Array::make(len, 0)
  tx_parity_revtab(map, len, inv, 0, false, false, len, 4, dual_stride)
  map
}

///|
// The cosine tables `ff_tx_tab_N_float`, by log2 of the length.
let tx_tabs : Array[Array[Float]?] = Array::make(18, None)

///|
/// `ff_tx_tab_N_float`: `cos(2*pi*i/N)` for `i < N/4`, then a zero.
fn tx_tab(n : Int32) -> Array[Float] {
  let log = av_log2(n.reinterpret_as_uint()).to_int()
  let cached = tx_tabs[log]
  if cached is Some(tab) {
    return tab
  }
  let tab : Array[Float] = Array::make(n / 4 + 1, 0.0)
  let freq = 2.0 * @math.PI / n.to_double()
  for i in 0..<(n / 4) {
    tab[i] = Float::from_double(av_cos(i.to_double() * freq))
  }
  tx_tabs[log] = Some(tab)
  tab
}

///|
pub(all) enum AvTxFloatType {
  AvTxFFT
  AvTxRDFT
}

///|
/// A float transform of `av_tx` as the reference's AVX2 build dispatches
/// it: the complex FFT, or the real DFT on top of it. Complex values are
/// interleaved in float arrays.
pub(all) struct AvTxFloat {
  kind : AvTxFloatType
  len : Int32
  inv : Bool
  // The FFT's input permutation, the RDFT's factor and twiddle table.
  map : Array[Int32]
  fact : Array[Float]
  sub : AvTxFloat?
  work : Array[Float]
}

///|
/// `av_tx_init` for `AV_TX_FLOAT_FFT` and `AV_TX_FLOAT_RDFT`. The length
/// must be a power of two, up to 131072. The minimum is 2 for FFT and 8 for
/// RDFT. The FFT ignores scale and the RDFT incorporates it into its factors.
///
/// ```mbt check
/// test {
///   let fft = @libavutil.AvTxFloat::init(kind=AvTxFFT, inv=false, len=2).unwrap()
///   let output : Array[Float] = Array::make(4, 0.0)
///   fft.run(output, [1.0, 0.0, 0.0, 0.0])
///   assert_eq(output, [1.0, 0.0, 1.0, 0.0])
/// }
/// ```
pub fn AvTxFloat::init(
  kind~ : AvTxFloatType,
  inv~ : Bool,
  len~ : Int32,
  scale~ : Float = 1.0,
) -> Result[AvTxFloat, String] {
  let is_pow2 = len >= 2 && len <= 131072 && (len & (len - 1)) == 0
  if kind is AvTxFFT {
    if !is_pow2 {
      return Err("unsupported FFT length \{len}")
    }
    let map = match len {
      2 => tx_ptwo_revtab(len, inv)
      4 => []
      8 => tx_parity_revtab_map(len, inv, 0)
      _ => tx_parity_revtab_map(len, inv, 2)
    }
    return Ok({ kind, len, inv, map, fact: [], sub: None, work: [], })
  }
  if !is_pow2 || len < 8 {
    return Err("unsupported RDFT length \{len}")
  }
  let sub = AvTxFloat::init(kind=AvTxFFT, inv~, len=len >> 1, scale=1.0).unwrap()
  let len4 = len / 4
  let fact : Array[Float] = Array::make(8 + 2 * len4, 0.0)
  let f = 2.0 * @math.PI / len.to_double()
  let m = if inv { 2.0 * scale.to_double() } else { scale.to_double() }
  let inv_factor = if inv { 1.0 } else { 0.0 }
  fact[0] = Float::from_double((if inv { 0.5 } else { 1.0 }) * m)
  fact[1] = Float::from_double((if inv { 0.5 } else { 1.0 }) * m)
  fact[2] = Float::from_double(m)
  fact[3] = Float::from_double(-m)
  fact[4] = Float::from_double((0.5 - 0.0) * m)
  fact[5] = Float::from_double((0.0 - 0.5) * m)
  fact[6] = Float::from_double((0.5 - inv_factor) * m)
  fact[7] = Float::from_double(-(0.5 - inv_factor) * m)
  for i in 0..<len4 {
    fact[8 + i] = Float::from_double(av_cos(i.to_double() * f))
  }
  for i in 0..<len4 {
    let arg = (len - 4 * i).to_double() / 4.0 * f
    let sign : Float = if inv { 1.0 } else { -1.0 }
    fact[8 + len4 + i] = Float::from_double(av_cos(arg)) * sign
  }
  Ok({
    kind,
    len,
    inv,
    map: [],
    fact,
    sub: Some(sub),
    work: (Array::make(len + 2, 0.0) : Array[Float]),
  })
}

///|
fn AvTxFloat::run_fft(
  self : AvTxFloat,
  out : Array[Float],
  inp : Array[Float],
) -> Unit {
  let m = tx_regs()
  match self.len {
    2 => tx_fft2_codelet(m, out, inp)
    4 => tx_fft4_codelet(m, out, inp, self.inv)
    8 => tx_fft8_codelet(m, out, inp, self.map)
    16 => tx_fft16_codelet(m, out, inp, self.map)
    32 => tx_fft32_codelet(m, out, inp, self.map)
    _ => tx_fft_sr(m, out, inp, self.map, self.len)
  }
}

///|
/// `ff_tx_rdft_r2c_float_c`.
fn AvTxFloat::run_r2c(
  self : AvTxFloat,
  out : Array[Float],
  inp : Array[Float],
) -> Unit {
  let d = out
  self.sub.unwrap().run_fft(d, inp)
  let len2 = self.len / 2
  let len4 = self.len / 4
  let fact = self.fact
  let tcos = 8
  let tsin = 8 + len4
  let re0 = d[0]
  d[0] = re0 + d[1]
  d[1] = re0 - d[1]
  d[0] = d[0] * fact[0]
  d[1] = d[1] * fact[1]
  d[2 * len4] = d[2 * len4] * fact[2]
  d[2 * len4 + 1] = d[2 * len4 + 1] * fact[3]
  for i in 1..<len4 {
    let j = len2 - i
    let t0re = fact[4] * (d[2 * i] + d[2 * j])
    let t0im = fact[5] * (d[2 * i + 1] - d[2 * j + 1])
    let t1re = fact[6] * (d[2 * i + 1] + d[2 * j + 1])
    let t1im = fact[7] * (d[2 * i] - d[2 * j])
    let t2re = t1re * fact[tcos + i] - t1im * fact[tsin + i]
    let t2im = t1re * fact[tsin + i] + t1im * fact[tcos + i]
    d[2 * i] = t0re + t2re
    d[2 * i + 1] = t2im - t0im
    d[2 * j] = t0re - t2re
    d[2 * j + 1] = t2im + t0im
  }
  d[2 * len2] = d[1]
  d[1] = 0.0
  d[2 * len2 + 1] = 0.0
}

///|
/// `ff_tx_rdft_c2r_float_c`. Upstream rewrites its input in place; here the
/// input is copied to the work buffer first.
fn AvTxFloat::run_c2r(
  self : AvTxFloat,
  out : Array[Float],
  inp : Array[Float],
) -> Unit {
  let d = self.work
  let len2 = self.len / 2
  let len4 = self.len / 4
  let fact = self.fact
  let tcos = 8
  let tsin = 8 + len4
  for i in 0..<(self.len + 2) {
    d[i] = inp[i]
  }
  d[1] = d[2 * len2]
  let re0 = d[0]
  d[0] = re0 + d[1]
  d[1] = re0 - d[1]
  d[0] = d[0] * fact[0]
  d[1] = d[1] * fact[1]
  d[2 * len4] = d[2 * len4] * fact[2]
  d[2 * len4 + 1] = d[2 * len4 + 1] * fact[3]
  for i in 1..<len4 {
    let j = len2 - i
    let t0re = fact[4] * (d[2 * i] + d[2 * j])
    let t0im = fact[5] * (d[2 * i + 1] - d[2 * j + 1])
    let t1re = fact[6] * (d[2 * i + 1] + d[2 * j + 1])
    let t1im = fact[7] * (d[2 * i] - d[2 * j])
    let t2re = t1re * fact[tcos + i] - t1im * fact[tsin + i]
    let t2im = t1re * fact[tsin + i] + t1im * fact[tcos + i]
    d[2 * i] = t0re + t2re
    d[2 * i + 1] = t2im - t0im
    d[2 * j] = t0re - t2re
    d[2 * j + 1] = t2im + t0im
  }
  self.sub.unwrap().run_fft(out, d)
}

///|
/// Run the transform with separate input and output arrays. A complex FFT
/// in either direction reads `2*len` floats of `inp` and
/// writes `2*len` to `out`; the forward RDFT reads `len` and writes
/// `len + 2`, the inverse RDFT reads `len + 2` and writes `len`.
pub fn AvTxFloat::run(
  self : AvTxFloat,
  out : Array[Float],
  inp : Array[Float],
) -> Unit {
  match self.kind {
    AvTxFFT => self.run_fft(out, inp)
    AvTxRDFT =>
      if self.inv {
        self.run_c2r(out, inp)
      } else {
        self.run_r2c(out, inp)
      }
  }
}
