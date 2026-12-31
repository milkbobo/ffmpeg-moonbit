// Adapted from GNU C Library 2.43 and CORE-MATH:
// Copyright (C) Free Software Foundation, Inc.
// Copyright (c) 2022-2023 Alexei Sibidanov
// Copyright (c) 2022-2024 Alexei Sibidanov
// Adapted from GNU C Library 2.43 and the CORE-MATH portions it contains.
// See LICENSE.md for upstream copyrights, attribution and license terms.
///|
/// Single-precision math functions of the reference platform (glibc 2.43,
/// x86-64): ports of `sysdeps/ieee754/flt-32/` (`s_sinf.c`, `s_cosf.c`,
/// `e_expf.c`, `e_exp2f.c`, `e_logf.c`, `e_log2f.c`, `e_powf.c` from glibc,
/// LGPL-2.1-or-later; `s_tanf.c`, `s_atanf.c`, `s_tanhf.c`, `e_log10f.c`,
/// `s_erff.c` from CORE-MATH in glibc 2.43, MIT). The FMA contractions match
/// glibc's `-mfma` multiarch build on x86-64.
/// Tables are in `glibc_math_f32_tables.mbt`.

///|
fn f32_invalid(x : Float) -> Float {
  let ix = x.reinterpret_as_uint()
  if (ix & 0x7FFFFFFFU) > 0x7F800000U {
    Float::reinterpret_from_uint(ix | 0x00400000U)
  } else {
    Float::reinterpret_from_uint(0xFFC00000U)
  }
}

///|
fn f32_copysign(mag : Float, sgn : Float) -> Float {
  let u = (mag.reinterpret_as_uint() & 0x7FFFFFFFU) |
    (sgn.reinterpret_as_uint() & 0x80000000U)
  Float::reinterpret_from_uint(u)
}

///|
fn f32_copysign_d(mag : Double, sgn : Double) -> Double {
  let u = (mag.reinterpret_as_uint64() & 0x7FFFFFFFFFFFFFFFUL) |
    (sgn.reinterpret_as_uint64() & 0x8000000000000000UL)
  u.reinterpret_as_double()
}

///|
fn f32_issignaling(x : Float) -> Bool {
  let ix = x.reinterpret_as_uint()
  (ix & 0x7FFFFFFFU) > 0x7F800000U && (ix & 0x00400000U) == 0U
}

///|
fn f32_abstop12(x : Float) -> UInt {
  (x.reinterpret_as_uint() >> 20) & 0x7FFU
}

///|
fn f32_oflow(sign : UInt) -> Float {
  let u = if sign != 0U { 0xFF800000U } else { 0x7F800000U }
  Float::reinterpret_from_uint(u)
}

///|
fn f32_uflow(sign : UInt) -> Float {
  let u = if sign != 0U { 0x80000000U } else { 0x00000000U }
  Float::reinterpret_from_uint(u)
}

///|
fn f32_divzero(sign : UInt) -> Float {
  let u = if sign != 0U { 0xFF800000U } else { 0x7F800000U }
  Float::reinterpret_from_uint(u)
}

///|
fn f32_u64_mul_u128(a : UInt64, b : UInt64) -> (UInt64, UInt64) {
  let a0 = a & 0xFFFFFFFFUL
  let a1 = a >> 32
  let b0 = b & 0xFFFFFFFFUL
  let b1 = b >> 32
  let p00 = a0 * b0
  let p01 = a0 * b1
  let p10 = a1 * b0
  let p11 = a1 * b1
  let mid = (p00 >> 32) + (p01 & 0xFFFFFFFFUL) + (p10 & 0xFFFFFFFFUL)
  let lo = (p00 & 0xFFFFFFFFUL) | (mid << 32)
  let hi = p11 + (p01 >> 32) + (p10 >> 32) + (mid >> 32)
  (hi, lo)
}

///|
fn f32_u128_add_u64(hi : UInt64, lo : UInt64, v : UInt64) -> (UInt64, UInt64) {
  let nlo = lo + v
  let carry = if nlo < lo { 1UL } else { 0UL }
  (hi + carry, nlo)
}

///|
fn f32_sinf_poly(x : Double, x2 : Double, neg_cos : Bool, n : Int) -> Float {
  if (n & 1) == 0 {
    let x3 = x * x2
    let s1 = libm_fma(x2, -0.00019517298981385725, 0.008332178146138854)
    let x7 = x3 * x2
    let s = libm_fma(x3, -0.16666654943701084, x)
    Float::from_double(libm_fma(x7, s1, s))
  } else {
    let x4 = x2 * x2
    let (c0, c1, c2, c3, c4) = if neg_cos {
      (
        -1.0,
        0.49999999725108224,
        -0.041666623324344516,
        0.001388676379437604,
        -2.4390450703564542e-05,
      )
    } else {
      (
        1.0,
        -0.49999999725108224,
        0.041666623324344516,
        -0.001388676379437604,
        2.4390450703564542e-05,
      )
    }
    let p2 = libm_fma(x2, c4, c3)
    let p1 = libm_fma(x2, c1, c0)
    let x6 = x4 * x2
    let c = libm_fma(x4, c2, p1)
    Float::from_double(libm_fma(x6, p2, c))
  }
}

///|
fn f32_sincos_sign(q : Int) -> Double {
  match q & 3 {
    0 | 3 => 1.0
    _ => -1.0
  }
}

///|
fn f32_reduce_fast(x : Double) -> (Double, Int) {
  let r = x * 10680707.430881744
  let n = (r.to_int() + 0x800000) >> 24
  (libm_fma(-n.to_double(), 1.5707963267948966, x), n)
}

///|
fn f32_reduce_large(xi_in : UInt) -> (Double, Int) {
  let base = ((xi_in >> 26) & 15U).reinterpret_as_int()
  let shift = ((xi_in >> 23) & 7U).reinterpret_as_int()
  let xi = ((xi_in & 0xFFFFFFU) | 0x800000U) << shift
  let xi64 = xi.to_uint64()
  let res0_lo = xi64 * f32_inv_pio4[base].to_uint64()
  let res1 = xi64 * f32_inv_pio4[base + 4].to_uint64()
  let res2 = xi64 * f32_inv_pio4[base + 8].to_uint64()
  let res0 = ((res2 >> 32) | (res0_lo << 32)) + res1
  let n = (res0 + (1UL << 61)) >> 62
  let rem = res0 - (n << 62)
  let x = rem.reinterpret_as_int64().to_double()
  (x * 3.4061215800865545e-19, n.to_int())
}

///|
/// Single-precision sine, matching glibc 2.43 (`s_sinf.c`, FMA build).
fn av_sinf(y : Float) -> Float {
  let x = y.to_double()
  let top = f32_abstop12(y)
  if top < 0x3F4U {
    let s = x * x
    if top < 0x398U {
      return y
    }
    return f32_sinf_poly(x, s, false, 0)
  }
  if top < 0x42FU {
    let (rx, n) = f32_reduce_fast(x)
    let s = f32_sincos_sign(n)
    return f32_sinf_poly(rx * s, rx * rx, (n & 2) != 0, n)
  }
  if top < 0x7F8U {
    let xi = y.reinterpret_as_uint()
    let sign = (xi >> 31).reinterpret_as_int()
    let (rx, n) = f32_reduce_large(xi)
    let ns = n + sign
    let s = f32_sincos_sign(ns)
    return f32_sinf_poly(rx * s, rx * rx, (ns & 2) != 0, n)
  }
  f32_invalid(y)
}

///|
/// Single-precision cosine, matching glibc 2.43 (`s_cosf.c`, FMA build).
fn av_cosf(y : Float) -> Float {
  let x = y.to_double()
  let top = f32_abstop12(y)
  if top < 0x3F4U {
    let x2 = x * x
    if top < 0x398U {
      return 1.0F
    }
    return f32_sinf_poly(x, x2, false, 1)
  }
  if top < 0x42FU {
    let (rx, n) = f32_reduce_fast(x)
    let s = f32_sincos_sign(n)
    return f32_sinf_poly(rx * s, rx * rx, (n & 2) != 0, n ^ 1)
  }
  if top < 0x7F8U {
    let xi = y.reinterpret_as_uint()
    let sign = (xi >> 31).reinterpret_as_int()
    let (rx, n) = f32_reduce_large(xi)
    let ns = n + sign
    let s = f32_sincos_sign(ns)
    return f32_sinf_poly(rx * s, rx * rx, (ns & 2) != 0, n ^ 1)
  }
  f32_invalid(y)
}

///|
fn f32_tan_rltl(z : Float) -> (Double, Int) {
  let x = z.to_double()
  let idl = -3.944788223297384e-10 * x
  let idh = 0.6366197727620602 * x
  let magic = 6755399441055744.0
  let id = (idh + magic) - magic
  ((idh - id) + idl, id.to_int64().to_int())
}

///|
fn f32_tan_rbig(u : UInt) -> (Double, Int) {
  let e = ((u >> 23) & 0xFFU).reinterpret_as_int()
  let m = ((u & 0x7FFFFFU) | (1U << 23)).to_uint64()
  let (p0h, _) = f32_u64_mul_u128(m, f32_tan_ipi[0])
  let (p1h0, p1l0) = f32_u64_mul_u128(m, f32_tan_ipi[1])
  let (p1h, p1l) = f32_u128_add_u64(p1h0, p1l0, p0h)
  let (p2h0, p2l0) = f32_u64_mul_u128(m, f32_tan_ipi[2])
  let (p2h, p2l) = f32_u128_add_u64(p2h0, p2l0, p1h)
  let (p3h0, p3l0) = f32_u64_mul_u128(m, f32_tan_ipi[3])
  let (p3h, p3l) = f32_u128_add_u64(p3h0, p3l0, p2h)
  let s = e - 150
  let (i0, a_u) = if s < 64 {
    let iv = ((p3h << s) | (p3l >> (64 - s))).to_int()
    let av = (p3l << s) | (p2l >> (64 - s))
    (iv, av)
  } else if s == 64 {
    (p3l.to_int(), p2l)
  } else {
    let iv = ((p3l << (s - 64)) | (p2l >> (128 - s))).to_int()
    let av = (p2l << (s - 64)) | (p1l >> (128 - s))
    (iv, av)
  }
  let a = a_u.reinterpret_as_int64()
  let sgn32 = u.reinterpret_as_int() >> 31
  let sgn64 = sgn32.to_int64()
  let sm = (a >> 63).to_int()
  let i1 = i0 - sm
  let z = (a ^ sgn64).to_double() * 5.421010862427522e-20
  let q = (i1 ^ sgn32) - sgn32
  (z, q)
}

///|
/// Single-precision tangent, matching glibc 2.43 (`s_tanf.c`, CORE-MATH).
fn av_tanf(x : Float) -> Float {
  let t = x.reinterpret_as_uint()
  let e = ((t >> 23) & 0xFFU).reinterpret_as_int()
  let (z, i) = if e < 155 {
    if e < 115 {
      if e < 102 {
        return x
      }
      let x2 = x * x
      let c = Float::reinterpret_from_uint(0x3EAAAAABU)
      let p = c * x2
      return Float::from_double(libm_fma(x.to_double(), p.to_double(), x.to_double()))
    }
    f32_tan_rltl(x)
  } else if e < 0xFF {
    f32_tan_rbig(t)
  } else {
    if (t << 9) != 0U {
      return Float::reinterpret_from_uint(t | 0x00400000U)
    }
    return f32_invalid(x)
  }
  let z2 = z * z
  let z4 = z2 * z2
  let mut n = f32_tan_cn[0] + z2 * f32_tan_cn[1]
  let n2 = f32_tan_cn[2] + z2 * f32_tan_cn[3]
  n += z4 * n2
  let mut d = f32_tan_cd[0] + z2 * f32_tan_cd[1]
  let d2 = f32_tan_cd[2] + z2 * f32_tan_cd[3]
  d += z4 * d2
  n *= z
  let r1 = if (i & 1) == 0 { n / d } else { -d / n }
  let tail = (r1.reinterpret_as_uint64() + 7UL) & 0x1FFFFFFFUL
  if tail <= 14UL {
    let ax = t & 0x7FFFFFFFU
    let sgn = t >> 31
    for j in 0..<8 {
      if f32_tan_st[j * 3] == ax {
        let rh = Float::reinterpret_from_uint(f32_tan_st[j * 3 + 1])
        let rl = Float::reinterpret_from_uint(f32_tan_st[j * 3 + 2])
        return if sgn != 0U { -rh - rl } else { rh + rl }
      }
    }
  }
  Float::from_double(r1)
}

///|
/// Single-precision arc tangent, matching glibc 2.43 (`s_atanf.c`, CORE-MATH).
fn av_atanf(x : Float) -> Float {
  let t = x.reinterpret_as_uint()
  let e = ((t >> 23) & 0xFFU).reinterpret_as_int()
  let gt = e >= 127
  let ta = t & 0x7FFFFFFFU
  if ta >= 0x4C700518U {
    if ta > 0x7F800000U {
      return Float::reinterpret_from_uint(t | 0x00400000U)
    }
    return Float::from_double(f32_copysign_d(1.5707963267948966, x.to_double()))
  }
  if e < 114 {
    if e < 102 {
      return x
    }
    let c = Float::reinterpret_from_uint(0xBEAAAAABU)
    let a = c * x
    let b = x * x
    return Float::from_double(libm_fma(a.to_double(), b.to_double(), x.to_double()))
  }
  let mut z = x.to_double()
  if gt {
    z = 1.0 / z
  }
  let z2 = z * z
  let z4 = z2 * z2
  let z8 = z4 * z4
  let mut cn0 = f32_atan_cn[0] + z2 * f32_atan_cn[1]
  let cn2 = f32_atan_cn[2] + z2 * f32_atan_cn[3]
  let mut cn4 = f32_atan_cn[4] + z2 * f32_atan_cn[5]
  cn0 += z4 * cn2
  cn4 += z4 * f32_atan_cn[6]
  cn0 += z8 * cn4
  cn0 *= z
  let mut cd0 = f32_atan_cd[0] + z2 * f32_atan_cd[1]
  let cd2 = f32_atan_cd[2] + z2 * f32_atan_cd[3]
  let mut cd4 = f32_atan_cd[4] + z2 * f32_atan_cd[5]
  cd0 += z4 * cd2
  cd4 += z4 * f32_atan_cd[6]
  cd0 += z8 * cd4
  let mut r = cn0 / cd0
  if !gt {
    return Float::from_double(r)
  }
  r = f32_copysign_d(0.008296326794896619, z) - r + f32_copysign_d(1.5625, z)
  Float::from_double(r)
}

///|
/// Single-precision hyperbolic tangent, matching glibc 2.43 (`s_tanhf.c`, CORE-MATH).
fn av_tanhf(x : Float) -> Float {
  let z = x.to_double()
  let ux = x.reinterpret_as_uint()
  let e = ((ux >> 23) & 0xFFU).reinterpret_as_int()
  if e == 0xFF {
    if (ux << 9) != 0U {
      return Float::reinterpret_from_uint(ux | 0x00400000U)
    }
    return if (ux >> 31) != 0U { -1.0F } else { 1.0F }
  }
  if e < 115 {
    if e < 102 {
      return x
    }
    let x2 = x * x
    let c = Float::reinterpret_from_uint(0xBEAAAAABU)
    let p = c * x2
    return Float::from_double(libm_fma(x.to_double(), p.to_double(), x.to_double()))
  }
  if (ux << 1) > (0x41102CB3U << 1) {
    let one = f32_copysign(1.0F, x)
    let eps = f32_copysign(Float::reinterpret_from_uint(0x33000000U), x)
    return one - eps
  }
  let z2 = z * z
  let z4 = z2 * z2
  let z8 = z4 * z4
  let mut n0 = f32_tanh_cn[0] + z2 * f32_tanh_cn[1]
  let n2 = f32_tanh_cn[2] + z2 * f32_tanh_cn[3]
  let mut n4 = f32_tanh_cn[4] + z2 * f32_tanh_cn[5]
  let n6 = f32_tanh_cn[6] + z2 * f32_tanh_cn[7]
  n0 += z4 * n2
  n4 += z4 * n6
  n0 += z8 * n4
  let mut d0 = f32_tanh_cd[0] + z2 * f32_tanh_cd[1]
  let d2 = f32_tanh_cd[2] + z2 * f32_tanh_cd[3]
  let mut d4 = f32_tanh_cd[4] + z2 * f32_tanh_cd[5]
  let d6 = f32_tanh_cd[6] + z2 * f32_tanh_cd[7]
  d0 += z4 * d2
  d4 += z4 * d6
  d0 += z8 * d4
  Float::from_double(z * n0 / d0)
}

///|
/// Single-precision exponential, matching glibc 2.43 (`e_expf.c`, FMA build).
fn av_expf(x : Float) -> Float {
  let xd = x.to_double()
  let abstop = f32_abstop12(x)
  if abstop >= 0x42BU {
    if x.reinterpret_as_uint() == 0xFF800000U {
      return 0.0F
    }
    if abstop >= 0x7F8U {
      let ix = x.reinterpret_as_uint()
      return if ix == 0x7F800000U {
        x
      } else {
        Float::reinterpret_from_uint(ix | 0x00400000U)
      }
    }
    if x > Float::reinterpret_from_uint(0x42B17217U) {
      return f32_oflow(0U)
    }
    if x < Float::reinterpret_from_uint(0xC2CFF1B4U) {
      return f32_uflow(0U)
    }
  }
  let invln2_n = 46.16624130844683
  let shift = 6755399441055744.0
  let mut kd = libm_fma(invln2_n, xd, shift)
  let ki = kd.reinterpret_as_uint64()
  kd -= shift
  let r = libm_fma(invln2_n, xd, -kd)
  let t = f32_exp2_tab[(ki & 31UL).to_int()] + (ki << 47)
  let s = t.reinterpret_as_double()
  let z = libm_fma(f32_exp2_poly_scaled[0], r, f32_exp2_poly_scaled[1])
  let r2 = r * r
  let mut y = libm_fma(f32_exp2_poly_scaled[2], r, 1.0)
  y = libm_fma(z, r2, y)
  Float::from_double(y * s)
}

///|
/// Single-precision base-2 exponential, matching glibc 2.43 (`e_exp2f.c`).
fn av_exp2f(x : Float) -> Float {
  let xd = x.to_double()
  let abstop = f32_abstop12(x)
  if abstop >= 0x430U {
    if x.reinterpret_as_uint() == 0xFF800000U {
      return 0.0F
    }
    if abstop >= 0x7F8U {
      let ix = x.reinterpret_as_uint()
      return if ix == 0x7F800000U {
        x
      } else {
        Float::reinterpret_from_uint(ix | 0x00400000U)
      }
    }
    if x > 0.0F {
      return f32_oflow(0U)
    }
    if x <= -150.0F {
      return f32_uflow(0U)
    }
  }
  let shift = 211106232532992.0
  let mut kd = xd + shift
  let ki = kd.reinterpret_as_uint64()
  kd -= shift
  let r = xd - kd
  let t = f32_exp2_tab[(ki & 31UL).to_int()] + (ki << 47)
  let s = t.reinterpret_as_double()
  let z = f32_exp2_poly[0] * r + f32_exp2_poly[1]
  let r2 = r * r
  let mut y = f32_exp2_poly[2] * r + 1.0
  y = z * r2 + y
  Float::from_double(y * s)
}

///|
/// Single-precision natural logarithm, matching glibc 2.43 (`e_logf.c`).
fn av_logf(x : Float) -> Float {
  let mut ix = x.reinterpret_as_uint()
  if ix == 0x3F800000U {
    return 0.0F
  }
  if ix - 0x00800000U >= 0x7F000000U {
    if (ix << 1) == 0U {
      return f32_divzero(1U)
    }
    if ix == 0x7F800000U {
      return x
    }
    if (ix & 0x80000000U) != 0U || (ix << 1) >= 0xFF000000U {
      return f32_invalid(x)
    }
    ix = (x * Float::reinterpret_from_uint(0x4B000000U)).reinterpret_as_uint()
    ix -= 23U << 23
  }
  let tmp = ix - 0x3F330000U
  let i = ((tmp >> 19) & 15U).reinterpret_as_int()
  let k = tmp.reinterpret_as_int() >> 23
  let iz = ix - (tmp & 0xFF800000U)
  let invc = f32_log_tab[i * 2]
  let logc = f32_log_tab[i * 2 + 1]
  let z = Float::reinterpret_from_uint(iz).to_double()
  let r = z * invc - 1.0
  let y0 = logc + k.to_double() * 0.6931471805599453
  let r2 = r * r
  let mut y = f32_log_poly[1] * r + f32_log_poly[2]
  y = f32_log_poly[0] * r2 + y
  y = y * r2 + (y0 + r)
  Float::from_double(y)
}

///|
/// Single-precision base-2 logarithm, matching glibc 2.43 (`e_log2f.c`).
fn av_log2f(x : Float) -> Float {
  let mut ix = x.reinterpret_as_uint()
  if ix == 0x3F800000U {
    return 0.0F
  }
  if ix - 0x00800000U >= 0x7F000000U {
    if (ix << 1) == 0U {
      return f32_divzero(1U)
    }
    if ix == 0x7F800000U {
      return x
    }
    if (ix & 0x80000000U) != 0U || (ix << 1) >= 0xFF000000U {
      return f32_invalid(x)
    }
    ix = (x * Float::reinterpret_from_uint(0x4B000000U)).reinterpret_as_uint()
    ix -= 23U << 23
  }
  let tmp = ix - 0x3F330000U
  let i = ((tmp >> 19) & 15U).reinterpret_as_int()
  let top = tmp & 0xFF800000U
  let iz = ix - top
  let k = tmp.reinterpret_as_int() >> 23
  let invc = f32_log2_tab[i * 2]
  let logc = f32_log2_tab[i * 2 + 1]
  let z = Float::reinterpret_from_uint(iz).to_double()
  let r = z * invc - 1.0
  let y0 = logc + k.to_double()
  let r2 = r * r
  let mut y = f32_log2_poly[1] * r + f32_log2_poly[2]
  y = f32_log2_poly[0] * r2 + y
  let p = f32_log2_poly[3] * r + y0
  y = y * r2 + p
  Float::from_double(y)
}

///|
/// Single-precision base-10 logarithm, matching glibc 2.43 (`e_log10f.c`, CORE-MATH).
fn av_log10f(x : Float) -> Float {
  let mut ux = x.reinterpret_as_uint()
  if ux < 0x00800000U || ux >= 0x7F800000U {
    if ux == 0U || ux >= 0x7F800000U {
      if ux == 0x7F800000U {
        return x
      }
      let ax = ux << 1
      if ax == 0U {
        return f32_divzero(1U)
      }
      if ax > 0xFF000000U {
        return Float::reinterpret_from_uint(ux | 0x00400000U)
      }
      return f32_invalid(x)
    }
    let n = ux.clz() - 8
    ux = ux << n
    ux -= n.reinterpret_as_uint() << 23
  }
  let m = ux & 0x007FFFFFU
  let j = ((m + (1U << 16)) >> 17).reinterpret_as_int()
  let ix = f32_log10_tr[j]
  let l = f32_log10_tl[j]
  let e = (ux.reinterpret_as_int() >> 23) - 127
  let je0 = (e + 1).reinterpret_as_uint()
  let je = ((je0 * 0x4D104D4U) >> 28).reinterpret_as_int()
  if ux == f32_log10_st[je] {
    return Float::from_int(je)
  }
  let tz = ((m.to_uint64() | (1023UL << 23)) << 29).reinterpret_as_double()
  let z = tz * ix - 1.0
  let z2 = z * z
  let mut r = ((e.to_double() * 0.3010299956639812 + l) + z * f32_log10_b[0]) +
    z2 * (f32_log10_b[1] + z * f32_log10_b[2])
  let mut ub = Float::from_double(r)
  let lb = Float::from_double(r + 9.823253321883385e-11)
  if ub != lb {
    let mut f = z *
      ((f32_log10_c[0] + z * f32_log10_c[1]) +
      z2 *
      ((f32_log10_c[2] + z * f32_log10_c[3]) +
      z2 * (f32_log10_c[4] + z * f32_log10_c[5] + z2 * f32_log10_c[6])))
    f -= 5.8314879359043e-17 * e.to_double()
    f += l - f32_log10_tl[0]
    let el = e.to_double() * 0.30102999566398125
    r = el + f
    ub = Float::from_double(r)
    if (r.reinterpret_as_uint64() & 0x0FFFFFFFUL) == 0UL {
      let dr = (el - r) + f
      r += dr * 32.0
      ub = Float::from_double(r)
    }
  }
  ub
}

///|
fn f32_pow_log2_inline(ix : UInt) -> Double {
  let tmp = ix - 0x3F330000U
  let i = ((tmp >> 19) & 15U).reinterpret_as_int()
  let top = tmp & 0xFF800000U
  let iz = ix - top
  let k = top.reinterpret_as_int() >> 23
  let invc = f32_pow_log2_tab[i * 2]
  let logc = f32_pow_log2_tab[i * 2 + 1]
  let z = Float::reinterpret_from_uint(iz).to_double()
  let r = libm_fma(z, invc, -1.0)
  let y0 = logc + k.to_double()
  let r2 = r * r
  let y = libm_fma(f32_pow_log2_poly[0], r, f32_pow_log2_poly[1])
  let p = libm_fma(f32_pow_log2_poly[2], r, f32_pow_log2_poly[3])
  let r4 = r2 * r2
  let mut q = libm_fma(f32_pow_log2_poly[4], r, y0)
  q = libm_fma(p, r2, q)
  libm_fma(y, r4, q)
}

///|
fn f32_pow_exp2_inline(xd : Double, sign_bias : UInt) -> Double {
  let shift = 211106232532992.0
  let mut kd = xd + shift
  let ki = kd.reinterpret_as_uint64()
  kd -= shift
  let r = xd - kd
  let t0 = f32_exp2_tab[(ki & 31UL).to_int()]
  let ski = ki + sign_bias.to_uint64()
  let s = (t0 + (ski << 47)).reinterpret_as_double()
  let z = libm_fma(f32_exp2_poly[0], r, f32_exp2_poly[1])
  let r2 = r * r
  let mut y = libm_fma(f32_exp2_poly[2], r, 1.0)
  y = libm_fma(z, r2, y)
  y * s
}

///|
fn f32_pow_checkint(iy : UInt) -> Int {
  let e = ((iy >> 23) & 0xFFU).reinterpret_as_int()
  if e < 0x7F {
    return 0
  }
  if e > 0x7F + 23 {
    return 2
  }
  let shift = 0x7F + 23 - e
  if (iy & ((1U << shift) - 1U)) != 0U {
    return 0
  }
  if (iy & (1U << shift)) != 0U {
    return 1
  }
  2
}

///|
fn f32_zeroinfnan(ix : UInt) -> Bool {
  (ix << 1) - 1U >= 0xFEFFFFFFU
}

///|
/// Single-precision power `x^y`, matching glibc 2.43 (`e_powf.c`, FMA build).
fn av_powf(x : Float, y : Float) -> Float {
  let mut sign_bias = 0U
  let mut ix = x.reinterpret_as_uint()
  let iy = y.reinterpret_as_uint()
  if ix - 0x00800000U >= 0x7F000000U || f32_zeroinfnan(iy) {
    if f32_zeroinfnan(iy) {
      if (iy << 1) == 0U {
        return if f32_issignaling(x) {
          Float::reinterpret_from_uint(ix | 0x00400000U)
        } else {
          1.0F
        }
      }
      if ix == 0x3F800000U {
        return if f32_issignaling(y) {
          Float::reinterpret_from_uint(iy | 0x00400000U)
        } else {
          1.0F
        }
      }
      if (ix << 1) > 0xFF000000U || (iy << 1) > 0xFF000000U {
        return if (ix << 1) > 0xFF000000U {
          Float::reinterpret_from_uint(ix | 0x00400000U)
        } else {
          Float::reinterpret_from_uint(iy | 0x00400000U)
        }
      }
      if (ix << 1) == 0x7F000000U {
        return 1.0F
      }
      if ((ix << 1) < 0x7F000000U) == ((iy & 0x80000000U) == 0U) {
        return 0.0F
      }
      return y * y
    }
    if f32_zeroinfnan(ix) {
      let mut x2 = x * x
      if (ix & 0x80000000U) != 0U && f32_pow_checkint(iy) == 1 {
        x2 = -x2
        sign_bias = 1U
      }
      if (ix << 1) == 0U && (iy & 0x80000000U) != 0U {
        return f32_divzero(sign_bias)
      }
      return if (iy & 0x80000000U) != 0U { 1.0F / x2 } else { x2 }
    }
    if (ix & 0x80000000U) != 0U {
      let yint = f32_pow_checkint(iy)
      if yint == 0 {
        return f32_invalid(x)
      }
      if yint == 1 {
        sign_bias = 1U << 16
      }
      ix = ix & 0x7FFFFFFFU
    }
    if ix < 0x00800000U {
      ix = (x * Float::reinterpret_from_uint(0x4B000000U)).reinterpret_as_uint()
      ix = (ix & 0x7FFFFFFFU) - (23U << 23)
    }
  }
  let ylogx = y.to_double() * f32_pow_log2_inline(ix)
  if ((ylogx.reinterpret_as_uint64() >> 47) & 0xFFFFUL) >= 0x80BFUL {
    if ylogx <= -150.0 {
      return f32_uflow(sign_bias)
    }
    if ylogx > 127.99999991400867 {
      if ylogx > 127.99999995700433 {
        return f32_oflow(sign_bias)
      }
      return if sign_bias != 0U {
        Float::from_double(-3.4028234663852886e+38)
      } else {
        Float::from_double(3.4028234663852886e+38)
      }
    }
  }
  Float::from_double(f32_pow_exp2_inline(ylogx, sign_bias))
}

///|
/// Single-precision error function, matching glibc 2.43 (`s_erff.c`, CORE-MATH).
fn av_erff(x : Float) -> Float {
  let ax = x.abs()
  let ux = ax.reinterpret_as_uint()
  let s = x.to_double()
  let mut z = ax.to_double()
  if ux > 0x407AD444U {
    let os = f32_copysign(1.0F, x)
    if ux > 0x7F800000U {
      return Float::reinterpret_from_uint(x.reinterpret_as_uint() | 0x00400000U)
    }
    if ux == 0x7F800000U {
      return os
    }
    return os - Float::reinterpret_from_uint(0x33000000U) * os
  }
  let v = (16.0 * z).floor()
  let i = v.to_int()
  if ux < 0x3EE00000U {
    let z2 = s * s
    let z4 = z2 * z2
    let z8 = z4 * z4
    let mut c0 = f32_erf_small[0] + z2 * f32_erf_small[1]
    let c2 = f32_erf_small[2] + z2 * f32_erf_small[3]
    let mut c4 = f32_erf_small[4] + z2 * f32_erf_small[5]
    let c6 = f32_erf_small[6] + z2 * f32_erf_small[7]
    c0 += z4 * c2
    c4 += z4 * c6
    c0 += z8 * c4
    return Float::from_double(s * c0)
  }
  z = (z - 0.03125) - 0.0625 * v
  let base = (i - 7) * 8
  let z2 = z * z
  let z4 = z2 * z2
  let mut c0 = f32_erf_big[base] + z * f32_erf_big[base + 1]
  let c2 = f32_erf_big[base + 2] + z * f32_erf_big[base + 3]
  let mut c4 = f32_erf_big[base + 4] + z * f32_erf_big[base + 5]
  let c6 = f32_erf_big[base + 6] + z * f32_erf_big[base + 7]
  c0 += z2 * c2
  c4 += z2 * c6
  c0 += z4 * c4
  Float::from_double(f32_copysign_d(c0, s))
}
