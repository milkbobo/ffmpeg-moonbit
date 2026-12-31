// Adapted from GNU C Library 2.43:
// Copyright (C) Free Software Foundation, Inc.
// Copyright (c) 1993 by Sun Microsystems, Inc. All rights reserved.
// Adapted from GNU C Library 2.43 (LGPL-2.1-or-later and SunPro notices).
// See LICENSE.md for upstream copyrights, attribution and license terms.
///|
/// The math functions of the reference platform (glibc 2.43, x86-64): ports
/// of its `s_sin.c`, `e_exp.c`, `e_pow.c`, `e_log.c`, `e_log10.c`, `s_tan.c`,
/// `e_atan2.c`, `e_hypot.c`, `s_atan.c`, `e_log2.c`, `s_cbrt.c`, `s_expm1.c`,
/// `s_tanh.c`, `e_sinh.c`, `e_asin.c` and `e_exp2.c` with the multiply-adds fused (or,
/// for the cube root, not fused) exactly as its build has them. MoonBit's
/// `@math` versions differ by one unit of the last place on a few percent to
/// a half of the arguments, and double precision filter coefficients carry
/// that into the samples.
/// The constants and tables are in `glibc_math_tables.mbt`.
///
/// Sine and cosine arguments of at least 105414350 and tangent arguments
/// of at least 1e8 are rare in filters; they go through `@math`.
///|
/// `a * b + c` rounded once: the exact product and sum are added in three
/// doubles, which is exact, and the last rounding is done by `s + r`. It is
/// wrong only when `r` is rounded and is many times larger than `s`, which
/// needs `a * b` and `c` to cancel to well below one unit of the last place.
fn libm_fma(a : Double, b : Double, c : Double) -> Double {
  let p = a * b
  // Dekker's product error: a * b = p + e exactly. The split would overflow
  // for huge factors; their product error is then far below one unit of the
  // last place of the result, which is about c.
  let e = if a.abs() > 1.0e292 || b.abs() > 1.0e292 {
    0.0
  } else {
    let splitter = 134217729.0
    let ca = splitter * a
    let ah = ca - (ca - a)
    let al = a - ah
    let cb = splitter * b
    let bh = cb - (cb - b)
    let bl = b - bh
    ((ah * bh - p) + ah * bl + al * bh) + al * bl
  }
  // p + c = s + f exactly.
  let mut s = 0.0
  let mut f = 0.0
  if c.abs() >= p.abs() {
    s = c + p
    f = (c - s) + p
  } else {
    s = p + c
    f = (p - s) + c
  }
  let r = e + f
  if r == 0.0 {
    s
  } else {
    s + r
  }
}

///|
/// `value` with the sign bit of `sign`, as C's `copysign`.
fn copysign(value : Double, sign : Double) -> Double {
  let bits = value.reinterpret_as_uint64() & 0x7FFFFFFFFFFFFFFFUL
  (bits | (sign.reinterpret_as_uint64() & 0x8000000000000000UL))
  .reinterpret_as_double()
}

///|
/// The low 32 bits of the binary representation.
fn libm_low_word(x : Double) -> UInt64 {
  x.reinterpret_as_uint64() & 0xFFFFFFFFUL
}

///|
/// The high 32 bits of the binary representation, without the sign.
fn libm_high_word(x : Double) -> Int {
  ((x.reinterpret_as_uint64() >> 32) & 0x7FFFFFFFUL).to_int()
}

///|
/// cos(x + dx) for |x| < 0.855469.
fn sincos_do_cos(x_ : Double, dx_ : Double) -> Double {
  let dx = if x_ < 0.0 { -dx_ } else { dx_ }
  let ax = x_.abs()
  // The table index of ax, one entry per 2^-7, is in the low word of u.
  let u = sincos_big + ax
  let x = ax - (u - sincos_big) + dx
  let xx = x * x
  let s = libm_fma(x * xx, libm_fma(xx, sincos_sn5, sincos_sn3), x)
  let c = xx * libm_fma(xx, libm_fma(xx, sincos_cs6, sincos_cs4), sincos_cs2)
  let k = (libm_low_word(u) << 2).to_int()
  let sn = sincos_table[k]
  let ssn = sincos_table[k + 1]
  let cs = sincos_table[k + 2]
  let ccs = sincos_table[k + 3]
  let cor = libm_fma(
    -sn,
    s,
    libm_fma(-cs, c, libm_fma(-s, ssn, ccs)),
  )
  cs + cor
}

///|
/// sin(x + dx) for |x| < 0.855469.
fn sincos_do_sin(x_ : Double, dx_ : Double) -> Double {
  let xold = x_
  if x_.abs() < 0.126 {
    let xx = x_ * x_
    let p = libm_fma(
      libm_fma(libm_fma(libm_fma(sincos_s5, xx, sincos_s4), xx, sincos_s3), xx, sincos_s2),
      xx,
      sincos_s1,
    )
    return x_ + libm_fma(libm_fma(p, x_, -0.5 * dx_), xx, dx_)
  }
  let dx = if x_ <= 0.0 { -dx_ } else { dx_ }
  let ax = x_.abs()
  let u = sincos_big + ax
  let x = ax - (u - sincos_big)
  let xx = x * x
  let s = x + libm_fma(x * xx, libm_fma(xx, sincos_sn5, sincos_sn3), dx)
  let c = libm_fma(x, dx, xx * libm_fma(xx, libm_fma(xx, sincos_cs6, sincos_cs4), sincos_cs2))
  let k = (libm_low_word(u) << 2).to_int()
  let sn = sincos_table[k]
  let ssn = sincos_table[k + 1]
  let cs = sincos_table[k + 2]
  let ccs = sincos_table[k + 3]
  let cor = libm_fma(cs, s, libm_fma(-sn, c, libm_fma(s, ccs, ssn)))
  copysign(sn + cor, xold)
}

///|
/// Reduces |x| < 105414350 to a + da within pi/2; the last element is the
/// quadrant.
fn sincos_reduce(x : Double) -> (Double, Double, Int) {
  let t = libm_fma(x, sincos_hpinv, sincos_toint)
  let xn = t - sincos_toint
  let y = libm_fma(-xn, sincos_mp2, libm_fma(-xn, sincos_mp1, x))
  let n = (libm_low_word(t) & 3UL).to_int()
  let mut t1 = xn * sincos_pp3
  let t2 = y - t1
  let mut db = (y - t2) - t1
  t1 = xn * sincos_pp4
  let b = t2 - t1
  db = db + ((t2 - b) - t1)
  (b, db, n)
}

///|
/// Sine or cosine of a + da in the quadrant n.
fn sincos_do(a : Double, da : Double, n : Int) -> Double {
  let value = if (n & 1) == 1 { sincos_do_cos(a, da) } else { sincos_do_sin(a, da) }
  if (n & 2) == 2 {
    -value
  } else {
    value
  }
}

///|
/// The sine of `x`, bit for bit as the reference platform's `sin` computes it.
fn av_sin(x : Double) -> Double {
  let k = libm_high_word(x)
  if k < 0x3E500000 {
    return x
  }
  if k < 0x3FEB6000 {
    return sincos_do_sin(x, 0.0)
  }
  if k < 0x400368FD {
    // The sign of the result is the sign of x, as `copysign` gives it.
    return copysign(sincos_do_cos(sincos_hp0 - x.abs(), sincos_hp1), x)
  }
  if k < 0x419921FB {
    let (a, da, n) = sincos_reduce(x)
    return sincos_do(a, da, n)
  }
  if k < 0x7FF00000 {
    return @math.sin(x)
  }
  // Infinity gives the negative quiet NaN of the reference's x / x.
  if x.abs() == 0x7FF0000000000000UL.reinterpret_as_double() {
    0xFFF8000000000000UL.reinterpret_as_double()
  } else {
    x / x
  }
}

///|
/// The cosine of `x`, bit for bit as the reference platform's `cos` computes it.
fn av_cos(x : Double) -> Double {
  let k = libm_high_word(x)
  if k < 0x3E400000 {
    return 1.0
  }
  if k < 0x3FEB6000 {
    return sincos_do_cos(x, 0.0)
  }
  if k < 0x400368FD {
    let y = sincos_hp0 - x.abs()
    let a = y + sincos_hp1
    let da = (y - a) + sincos_hp1
    return sincos_do_sin(a, da)
  }
  if k < 0x419921FB {
    let (a, da, n) = sincos_reduce(x)
    return sincos_do(a, da, n + 1)
  }
  if k < 0x7FF00000 {
    return @math.cos(x)
  }
  // Infinity gives the negative quiet NaN of the reference's x / x.
  if x.abs() == 0x7FF0000000000000UL.reinterpret_as_double() {
    0xFFF8000000000000UL.reinterpret_as_double()
  } else {
    x / x
  }
}

///|
/// The exponential of the large arguments, where the scale's exponent does
/// not fit: `tmp` is the relative correction and `sbits` the bits of the
/// scale with the overflowed exponent.
fn exp_specialcase(tmp : Double, sbits_ : UInt64, ki : UInt64) -> Double {
  if (ki & 0x80000000UL) == 0UL {
    // The exponent overflowed by at most 1009.
    let scale = (sbits_ - (1009UL << 52)).reinterpret_as_double()
    let y = 5.486124068793689e303 * libm_fma(scale, tmp, scale)
    return y
  }
  // Subnormal results are rounded before they are scaled down.
  // Here the reference build keeps the product and the sum apart.
  let scale = (sbits_ + (1022UL << 52)).reinterpret_as_double()
  let mut y = scale + scale * tmp
  if y < 1.0 {
    let lo_ = (scale - y) + scale * tmp
    let hi = 1.0 + y
    let lo = (1.0 - hi) + y + lo_
    y = (hi + lo) - 1.0
    if y == 0.0 {
      y = 0.0
    }
  }
  2.2250738585072014e-308 * y
}

///|
/// The exponential of `x`, bit for bit as the reference platform's `exp`
/// computes it.
fn av_exp(x : Double) -> Double {
  let ux = x.reinterpret_as_uint64()
  let abstop = (ux >> 52) & 0x7FFUL
  let mut large = false
  if abstop >= 0x408UL {
    // Below 2^-54 the result is 1 + x.
    if abstop < 0x3C9UL {
      return 1.0 + x
    }
    if abstop >= 0x409UL {
      if ux == 0xFFF0000000000000UL {
        return 0.0
      }
      if abstop >= 0x7FFUL {
        return 1.0 + x
      }
      if ux >> 63 == 1UL {
        return 0.0
      }
      return 0x7FF0000000000000UL.reinterpret_as_double()
    }
    large = true
  }
  // exp(x) = 2^(k/128) * exp(r), with x = ln2/128*k + r.
  let kd = libm_fma(exp_invln2_n, x, exp_shift)
  let ki = kd.reinterpret_as_uint64()
  let kd = kd - exp_shift
  let r = libm_fma(kd, exp_negln2lo_n, libm_fma(kd, exp_negln2hi_n, x))
  let idx = 2UL * (ki % 128UL)
  let tail = exp_table[idx.to_int()].reinterpret_as_double()
  let sbits = exp_table[idx.to_int() + 1] + (ki << 45)
  let r2 = r * r
  let tmp = libm_fma(
    r2 * r2,
    libm_fma(r, exp_c5, exp_c4),
    libm_fma(r2, libm_fma(r, exp_c3, exp_c2), tail + r),
  )
  if large {
    return exp_specialcase(tmp, sbits, ki)
  }
  let scale = sbits.reinterpret_as_double()
  libm_fma(scale, tmp, scale)
}

///|
/// 2^x, bit for bit as the reference platform's `exp2` (`e_exp2.c`).
fn av_exp2(x : Double) -> Double {
  let ux = x.reinterpret_as_uint64()
  let abstop = (ux >> 52) & 0x7FFUL
  let mut special = false
  if abstop < 0x3C9UL || abstop >= 0x408UL {
    // Below 2^-54 the result is 1 + x.
    if abstop < 0x3C9UL {
      return 1.0 + x
    }
    if abstop >= 0x409UL {
      if ux == 0xFFF0000000000000UL {
        return 0.0
      }
      if abstop >= 0x7FFUL {
        return 1.0 + x
      }
      if ux >> 63 == 0UL {
        return 0x7FF0000000000000UL.reinterpret_as_double()
      } else if ux >= 0xC090DC0000000000UL {
        return 0.0
      }
    }
    if (ux << 1) > (0x408D000000000000UL << 1) {
      // |x| > 928 takes the special path.
      special = true
    }
  }
  // exp2(x) = 2^(k/N) * 2^r, with x = k/N + r and |r| <= 1/2N.
  let kd = x + exp2_shift
  let ki = kd.reinterpret_as_uint64()
  let kd = kd - exp2_shift
  let r = x - kd
  let idx = (2UL * (ki % 128UL)).to_int()
  let tail = exp_table[idx].reinterpret_as_double()
  let sbits = exp_table[idx + 1] + (ki << 45)
  let r2 = r * r
  // The reference build contracts nothing here: plain products and sums
  // in the source order.
  let tmp = tail +
    r * exp2_c1 +
    r2 * (exp2_c2 + r * exp2_c3) +
    r2 * r2 * (exp2_c4 + r * exp2_c5)
  if special {
    return exp2_specialcase(tmp, sbits, ki)
  }
  let scale = sbits.reinterpret_as_double()
  scale + scale * tmp
}

///|
/// The large and small results of `exp2`, where the scale's exponent does
/// not fit; plain arithmetic, as the reference's `specialcase` compiles.
fn exp2_specialcase(tmp : Double, sbits_ : UInt64, ki : UInt64) -> Double {
  if (ki & 0x80000000UL) == 0UL {
    // The exponent overflowed by one.
    let scale = (sbits_ - (1UL << 52)).reinterpret_as_double()
    return 2.0 * (scale + scale * tmp)
  }
  // Subnormal results are rounded before they are scaled down.
  let scale = (sbits_ + (1022UL << 52)).reinterpret_as_double()
  let mut y = scale + scale * tmp
  if y < 1.0 {
    let lo_ = (scale - y) + scale * tmp
    let hi = 1.0 + y
    let lo = (1.0 - hi) + y + lo_
    y = (hi + lo) - 1.0
    if y == 0.0 {
      y = 0.0
    }
  }
  2.2250738585072014e-308 * y
}

///|
/// log(c) + k ln 2 + log1p(z / c - 1) for `pow`: the rounded value and a
/// tail of about 15 more bits. `ix` is the bits of z scaled to
/// [0x1.69555p-1, 0x1.69555p0), with the exponent carried in `ix`.
fn pow_log_inline(ix : UInt64) -> (Double, Double) {
  let tmp = ix - 0x3FE6955500000000UL
  let i = ((tmp >> 45) % 128UL).to_int()
  // The arithmetic shift keeps the sign of the exponent.
  let k = (tmp.reinterpret_as_int64() >> 52).to_int()
  let z = (ix - (tmp & (0xFFFUL << 52))).reinterpret_as_double()
  let kd = k.to_double()
  let invc = pow_table[3 * i]
  let logc = pow_table[3 * i + 1]
  let logctail = pow_table[3 * i + 2]
  // 1/c is j/128, so z/c - 1 is exact.
  let r = libm_fma(z, invc, -1.0)
  let t1 = libm_fma(kd, pow_ln2hi, logc)
  let t2 = t1 + r
  let lo1 = libm_fma(kd, pow_ln2lo, logctail)
  let lo2 = t1 - t2 + r
  let a = pow_poly
  let ar = a[0] * r
  let ar2 = r * ar
  let ar3 = r * ar2
  let hi = t2 + ar2
  let lo3 = libm_fma(ar, r, -ar2)
  let lo4 = t2 - hi + ar2
  // p joins the low parts with one rounding.
  let lo = libm_fma(
    ar3,
    libm_fma(
      ar2,
      libm_fma(ar2, libm_fma(r, a[6], a[5]), libm_fma(r, a[4], a[3])),
      libm_fma(r, a[2], a[1]),
    ),
    lo1 + lo2 + lo3 + lo4,
  )
  let y = hi + lo
  (y, hi - y + lo)
}

///|
/// The large and small results of `pow_exp_inline`, whose scale's exponent
/// does not fit. See `exp_specialcase`.
fn pow_specialcase(tmp : Double, sbits_ : UInt64, ki : UInt64) -> Double {
  if (ki & 0x80000000UL) == 0UL {
    let scale = (sbits_ - (1009UL << 52)).reinterpret_as_double()
    let y = libm_fma(scale, tmp, scale)
    return y * 5.486124068793689e303
  }
  // The result is subnormal: round before scaling down.
  let sbits = sbits_ + (1022UL << 52)
  let scale = sbits.reinterpret_as_double()
  let mut y = scale + scale * tmp
  if y.abs() < 1.0 {
    let lo_ = (scale - y) + scale * tmp
    let one = if y < 0.0 { -1.0 } else { 1.0 }
    let hi = one + y
    let lo = (one - hi) + y + lo_
    y = (hi + lo) - one
    if y == 0.0 {
      y = (sbits & 0x8000000000000000UL).reinterpret_as_double()
    }
  }
  2.2250738585072014e-308 * y
}

///|
/// sign * exp(x + xtail), where sign is -1 when `sign_bias` is set.
fn pow_exp_inline(x : Double, xtail : Double, sign_bias : UInt64) -> Double {
  let mut abstop = ((x.reinterpret_as_uint64() >> 52) & 0x7FFUL).to_int()
  // Below 2^-54 or from 512 on; the latter goes through `pow_specialcase`.
  if abstop >= 0x408 || abstop < 0x3C9 {
    if abstop < 0x3C9 {
      // Below 2^-54 the result is 1 + x.
      let one = 1.0 + x
      return if sign_bias != 0UL { -one } else { one }
    }
    if abstop >= 0x409 {
      return if x.reinterpret_as_uint64() >> 63 == 1UL {
        if sign_bias != 0UL { -0.0 } else { 0.0 }
      } else if sign_bias != 0UL {
        0xFFF0000000000000UL.reinterpret_as_double()
      } else {
        0x7FF0000000000000UL.reinterpret_as_double()
      }
    }
    abstop = 0
  }
  let kd = libm_fma(exp_invln2_n, x, exp_shift)
  let ki = kd.reinterpret_as_uint64()
  let kd = kd - exp_shift
  let r = libm_fma(kd, exp_negln2lo_n, libm_fma(kd, exp_negln2hi_n, x)) + xtail
  let idx = 2UL * (ki % 128UL)
  let tail = exp_table[idx.to_int()].reinterpret_as_double()
  let sbits = exp_table[idx.to_int() + 1] + ((ki + sign_bias) << 45)
  let r2 = r * r
  let tmp = libm_fma(
    r2 * r2,
    libm_fma(r, exp_c5, exp_c4),
    libm_fma(r2, libm_fma(r, exp_c3, exp_c2), tail + r),
  )
  if abstop == 0 {
    return pow_specialcase(tmp, sbits, ki)
  }
  let scale = sbits.reinterpret_as_double()
  libm_fma(scale, tmp, scale)
}

///|
/// 0 if `iy` is not an integer, 1 if odd, 2 if even. `iy` is the bits of a
/// finite non-zero value.
fn pow_checkint(iy : UInt64) -> Int {
  let e = ((iy >> 52) & 0x7FFUL).to_int()
  if e < 0x3FF {
    return 0
  }
  if e > 0x3FF + 52 {
    return 2
  }
  let shift = (0x3FF + 52 - e).to_int()
  if (iy & ((1UL << shift) - 1UL)) != 0UL {
    return 0
  }
  if (iy & (1UL << shift)) != 0UL {
    1
  } else {
    2
  }
}

///|
/// `x` raised to `y`, bit for bit as the reference platform's `pow`
/// computes it.
fn av_pow(x : Double, y : Double) -> Double {
  let mut ix = x.reinterpret_as_uint64()
  let iy = y.reinterpret_as_uint64()
  let mut topx = (ix >> 52).to_int()
  let topy = (iy >> 52).to_int()
  let inf = 0x7FF0000000000000UL
  let mut sign_bias = 0UL
  // Zero, infinity and NaN double to at least 2*inf.
  let infnan_x = 2UL * ix - 1UL >= 2UL * inf - 1UL
  let infnan_y = 2UL * iy - 1UL >= 2UL * inf - 1UL
  // x is below 2^-126 or not finite, or y is below 2^-65 in absolute value,
  // from 2^63, or not finite.
  if topx == 0 || topx >= 0x7FF || (topy & 0x7FF) - 0x3BE >= 0x80 {
    if infnan_y {
      if 2UL * iy == 0UL {
        return 1.0
      }
      if ix == 0x3FF0000000000000UL {
        return 1.0
      }
      if 2UL * ix > 2UL * inf || 2UL * iy > 2UL * inf {
        return x + y
      }
      // x is -1 and y is infinite.
      if 2UL * ix == 2UL * 0x3FF0000000000000UL {
        return 1.0
      }
      // |x| < 1 and y is +inf, or |x| > 1 and y is -inf.
      if (2UL * ix < 2UL * 0x3FF0000000000000UL) == (iy >> 63 == 0UL) {
        return 0.0
      }
      return y * y
    }
    if infnan_x {
      let mut x2 = x * x
      if ix >> 63 == 1UL && pow_checkint(iy) == 1 {
        x2 = -x2
        sign_bias = 1UL
      }
      if iy >> 63 == 1UL {
        return 1.0 / x2
      }
      return x2
    }
    if ix >> 63 == 1UL {
      let yint = pow_checkint(iy)
      if yint == 0 {
        // The reference's (x - x) / (x - x).
        return 0xFFF8000000000000UL.reinterpret_as_double()
      }
      if yint == 1 {
        sign_bias = 0x40000UL
      }
      ix = ix & 0x7FFFFFFFFFFFFFFFUL
      topx = topx & 0x7FF
    }
    if (topy & 0x7FF) - 0x3BE >= 0x80 {
      if ix == 0x3FF0000000000000UL {
        return 1.0
      }
      if (topy & 0x7FF) < 0x3BE {
        return if ix > 0x3FF0000000000000UL { 1.0 + y } else { 1.0 - y }
      }
      return if (ix > 0x3FF0000000000000UL) == (topy < 0x800) {
        inf.reinterpret_as_double()
      } else {
        0.0
      }
    }
    if topx == 0 {
      // Normalize a subnormal x.
      ix = ((x * 4503599627370496.0).reinterpret_as_uint64() &
        0x7FFFFFFFFFFFFFFFUL) -
        (52UL << 52)
    }
  }
  let (hi, lo) = pow_log_inline(ix)
  let ehi = y * hi
  let elo = libm_fma(y, lo, libm_fma(y, hi, -ehi))
  pow_exp_inline(ehi, elo, sign_bias)
}

///|
/// The natural logarithm of `x`, bit for bit as the reference platform's
/// `log` computes it.
fn av_log(x : Double) -> Double {
  let mut ix = x.reinterpret_as_uint64()
  let top = (ix >> 48).to_int()
  if ix - 0x3FEE000000000000UL < 0x3FF1090000000000UL - 0x3FEE000000000000UL {
    // Close to 1, where the result is tiny.
    if ix == 0x3FF0000000000000UL {
      return 0.0
    }
    let b = log_poly1
    let r = x - 1.0
    let r2 = r * r
    let r3 = r * r2
    let q1 = libm_fma(
      r3,
      b[10],
      libm_fma(r2, b[9], libm_fma(r, b[8], b[7])),
    )
    let q2 = libm_fma(
      r3,
      q1,
      libm_fma(r2, b[6], libm_fma(r, b[5], b[4])),
    )
    let q3 = libm_fma(
      r3,
      q2,
      libm_fma(r2, b[3], libm_fma(r, b[2], b[1])),
    )
    let mut y = r3 * q3
    let w = r * 134217728.0
    let rhi = r + w - w
    let rlo = r - rhi
    let hi = libm_fma(rhi * rhi, b[0], r)
    let mut lo = libm_fma(rhi * rhi, b[0], r - hi)
    lo = libm_fma(b[0] * rlo, rhi + r, lo)
    y = y + lo
    return y + hi
  }
  // Below 2^-1022, infinity or NaN.
  if top < 0x0010 || top >= 0x7FF0 {
    if ix * 2UL == 0UL {
      return 0xFFF0000000000000UL.reinterpret_as_double()
    }
    if (top & 0x7FF0) == 0x7FF0 {
      return x + x
    }
    if (top & 0x8000) != 0 {
      // The reference's (x - x) / (x - x).
      return 0xFFF8000000000000UL.reinterpret_as_double()
    }
    // Normalize a subnormal x.
    ix = (x * 4503599627370496.0).reinterpret_as_uint64() - (52UL << 52)
  }
  let tmp = ix - 0x3FE6000000000000UL
  let i = ((tmp >> 45) % 128UL).to_int()
  let k = (tmp.reinterpret_as_int64() >> 52).to_int()
  let z = (ix - (tmp & (0xFFFUL << 52))).reinterpret_as_double()
  let invc = log_table[2 * i]
  let logc = log_table[2 * i + 1]
  let r = libm_fma(z, invc, -1.0)
  let kd = k.to_double()
  let w = libm_fma(kd, log_ln2hi, logc)
  let hi = w + r
  let lo = libm_fma(kd, log_ln2lo, (w - hi) + r)
  let r2 = r * r
  let a = log_poly
  libm_fma(
    r * r2,
    libm_fma(r2, libm_fma(r, a[4], a[3]), libm_fma(r, a[2], a[1])),
    libm_fma(r2, a[0], lo),
  ) +
  hi
}

///|
/// The base-10 logarithm of `x`, bit for bit as the reference platform's
/// `log10` computes it.
fn av_log10(x_ : Double) -> Double {
  let mut x = x_
  let mut hx = x.reinterpret_as_int64()
  let mut k = 0
  if hx < 0x0010000000000000L {
    if (hx & 0x7FFFFFFFFFFFFFFFL) == 0L {
      return 0xFFF0000000000000UL.reinterpret_as_double()
    }
    if hx < 0L {
      return 0x7FF8000000000000UL.reinterpret_as_double()
    }
    // Scale a subnormal x up.
    k = k - 54
    x = x * log10_two54
    hx = x.reinterpret_as_int64()
  }
  if hx >= 0x7FF0000000000000L {
    return x + x
  }
  k = k + (((hx >> 52) & 0x7FFL) - 1023L).to_int()
  let i = if k < 0 { 1 } else { 0 }
  hx = (hx & 0x000FFFFFFFFFFFFFL) | ((0x3FFL - i.to_int64()) << 52)
  let y = (k + i).to_double()
  let z = libm_fma(
    y,
    log10_log10_2lo,
    log10_ivln10 * av_log(hx.reinterpret_as_double()),
  )
  libm_fma(y, log10_log10_2hi, z)
}

///|
/// The first tangent polynomial in `v` = x squared, as the reference
/// evaluates it.
fn tan_poly1(v : Double) -> Double {
  libm_fma(
    v,
    libm_fma(v, libm_fma(v, libm_fma(v, tan_d11, tan_d9), tan_d7), tan_d5),
    tan_d3,
  )
}

///|
/// z + z^3 (e0 + z^2 e1), the argument correction of the table intervals.
fn tan_pz(z : Double) -> Double {
  let z2 = z * z
  libm_fma(z * z2, libm_fma(z2, tan_e1, tan_e0), z)
}

///|
/// tan(z + tail) from the table interval i, for 0.0608 < z <= 0.787.
fn tan_table_part(i : Int, z : Double) -> Double {
  let pz = tan_pz(z)
  let fi = tan_table[4 * i + 1]
  let gi = tan_table[4 * i + 2]
  let t2 = pz * (gi + fi) / (gi - pz)
  fi + t2
}

///|
/// 1 / (y + yy) as a double-length number: `y` and its tail `yy` are added
/// to the quotient, as `DIV2` of the reference does.
fn tan_div2(y : Double, yy : Double) -> Double {
  let c = 1.0 / y
  let u = c * y
  let uu = libm_fma(c, y, -u)
  let cc = libm_fma(-c, yy, (1.0 - u) - uu) / y
  let z = c + cc
  z + (c - z + cc)
}

///|
/// The tangent of `x`, bit for bit as the reference platform's `tan`
/// computes it.
///
/// Arguments of at least 100000000 are rare in filters; they go through
/// `@math`.
fn av_tan(x : Double) -> Double {
  let ux = (x.reinterpret_as_int64() >> 32).to_int()
  if (ux & 0x7ff00000) == 0x7ff00000 {
    // Infinity gives the negative quiet NaN of the reference's x - x.
    if x.abs() == 0x7FF0000000000000UL.reinterpret_as_double() {
      return 0xFFF8000000000000UL.reinterpret_as_double()
    }
    return x + x
  }
  let w = x.abs()
  if w <= tan_g1 {
    return x
  }
  if w <= tan_g2 {
    let x2 = x * x
    return libm_fma(x * x2, tan_poly1(x2), x)
  }
  if w <= tan_g3 {
    let i = libm_fma(256.0, w, tan_mfftnhf).to_int()
    let y = tan_table_part(i, w - tan_table[4 * i])
    return if x < 0.0 { -y } else { y }
  }
  if w > tan_g5 {
    return @math.tan(x)
  }
  // x = n pi/2 + a, with the tail da.
  let t = libm_fma(x, tan_hpinv, tan_toint)
  let xn = t - tan_toint
  let n = (libm_low_word(t) & 1UL).to_int()
  let t1 = libm_fma(-xn, tan_mp2, libm_fma(-xn, tan_mp1, x))
  let mut a = 0.0
  let mut da = 0.0
  if w <= tan_g4 {
    a = libm_fma(-xn, tan_mp3, t1)
    da = libm_fma(-xn, tan_mp3, t1 - a)
  } else {
    let t = libm_fma(-xn, tan_pp3, t1)
    da = libm_fma(-xn, tan_pp3, t1 - t)
    a = libm_fma(-xn, tan_pp4, t)
    da = libm_fma(-xn, tan_pp4, t - a) + da
    // EADD.
    let z = a + da
    da = if a.abs() > da.abs() { (a - z) + da } else { (da - z) + a }
    a = z
  }
  let sy = if a < 0.0 { -1.0 } else { 1.0 }
  let ya = a.abs()
  let yya = sy * da
  if ya <= tan_gy2 {
    let a2 = a * a
    let t2 = libm_fma(a * a2, tan_poly1(a2), da)
    if n != 0 {
      // -cot: 1 / (a + t2).
      let b = a + t2
      let db = if a.abs() > t2.abs() { (a - b) + t2 } else { (t2 - b) + a }
      return -tan_div2(b, db)
    }
    return a + t2
  }
  let i = libm_fma(256.0, ya, tan_mfftnhf).to_int()
  let pz = tan_pz((ya - tan_table[4 * i]) + yya)
  let fi = tan_table[4 * i + 1]
  let gi = tan_table[4 * i + 2]
  if n != 0 {
    // -cot.
    let t2 = pz * (fi + gi) / (fi + pz)
    return -(sy * (gi - t2))
  }
  let t2 = pz * (gi + fi) / (gi - pz)
  sy * (fi + t2)
}

///|
/// The `atan2` polynomial in `v` = u squared, as the reference evaluates it.
fn atan2_poly(v : Double) -> Double {
  libm_fma(
    v,
    libm_fma(
      v,
      libm_fma(v, libm_fma(v, libm_fma(v, atan2_d13, atan2_d11), atan2_d9), atan2_d7),
      atan2_d5,
    ),
    atan2_d3,
  )
}

///|
/// The table interval of u: c0 + v (c2 + v (c3 + v (c4 + v (c5 + v c6)))).
fn atan2_table_poly(i : Int, v : Double) -> Double {
  let t = atan2_table
  let q = libm_fma(
    v,
    libm_fma(v, libm_fma(v, t[7 * i + 6], t[7 * i + 5]), t[7 * i + 4]),
    t[7 * i + 3],
  )
  libm_fma(v, q, t[7 * i + 2])
}

///|
/// The angle of the point (`x`, `y`), bit for bit as the reference
/// platform's `atan2` computes it.
fn av_atan2(y : Double, x : Double) -> Double {
  let xb = x.reinterpret_as_uint64()
  let yb = y.reinterpret_as_uint64()
  let ux = (xb.reinterpret_as_int64() >> 32).to_int()
  let uy = (yb.reinterpret_as_int64() >> 32).to_int()
  if (ux & 0x7ff00000) == 0x7ff00000 && (ux & 0xFFFFF) != 0 {
    return x + y
  }
  if (uy & 0x7ff00000) == 0x7ff00000 && (uy & 0xFFFFF) != 0 {
    return y + y
  }
  let xnegative = xb >> 63 == 1UL
  if y == 0.0 {
    if yb >> 63 == 0UL {
      return if xnegative { atan2_opi } else { 0.0 }
    }
    return if xnegative { atan2_mopi } else { -0.0 }
  }
  if x == 0.0 {
    return if y > 0.0 { atan2_hpi } else { atan2_mhpi }
  }
  let xinf = (xb & 0x7FFFFFFFFFFFFFFFUL) == 0x7FF0000000000000UL
  let yinf = (yb & 0x7FFFFFFFFFFFFFFFUL) == 0x7FF0000000000000UL
  if xinf {
    let a = if x > 0.0 { atan2_qpi } else { atan2_tqpi }
    let b = if x > 0.0 { atan2_mqpi } else { atan2_mtqpi }
    if yinf {
      return if y > 0.0 { a } else { b }
    }
    if x > 0.0 {
      return if y > 0.0 { 0.0 } else { -0.0 }
    }
    return if y > 0.0 { atan2_opi } else { atan2_mopi }
  }
  if yinf {
    return if y > 0.0 { atan2_hpi } else { atan2_mhpi }
  }
  let mut ax = x.abs()
  let mut ay = y.abs()
  // 57 * 16^5.
  let de = (uy & 0x7ff00000) - (ux & 0x7ff00000)
  if de >= 59768832 {
    return if y > 0.0 { atan2_hpi } else { atan2_mhpi }
  }
  if de <= -59768832 {
    if x <= 0.0 {
      return if y > 0.0 { atan2_opi } else { atan2_mopi }
    }
    return copysign(ay / ax, y)
  }
  if ax < atan2_twom500 || ay < atan2_twom500 {
    ax = ax * atan2_two500
    ay = ay * atan2_two500
  }
  if ax > atan2_two500 || ay > atan2_two500 {
    ax = ax * atan2_twom500
    ay = ay * atan2_twom500
  }
  // u = the smaller over the larger, with the tail du.
  let small_over_large = ay < ax
  let (u, du) = if small_over_large {
    let u = ay / ax
    let v = u * ax
    (u, ((ay - v) - libm_fma(ax, u, -v)) / ax)
  } else {
    let u = ax / ay
    let v = u * ay
    (u, ((ax - v) - libm_fma(ay, u, -v)) / ay)
  }
  // atan(u) + du / (1 + u^2) + the polynomial tail, without the tail when
  // the tail variable is set instead.
  // 2^52 + 256 u is rounded to an integer by the addition itself.
  let table_index = fn() -> Int {
    (libm_fma(256.0, u, 4503599627370496.0) - 4503599627370496.0).to_int() - 16
  }
  if x > 0.0 {
    if small_over_large {
      if u < atan2_inv16 {
        let v = u * u
        let z = u + libm_fma(u * v, atan2_poly(v), du)
        return copysign(z, y)
      }
      let i = table_index()
      let t3 = u - atan2_table[7 * i]
      // EADD.
      let v = t3 + du
      let dv = if t3.abs() > du.abs() { (t3 - v) + du } else { (du - v) + t3 }
      let t2 = atan2_table[7 * i + 2]
      let zz = libm_fma(
        t2,
        v,
        libm_fma(t2, dv, v * v * atan2_table_tail(i, v)),
      )
      return copysign(atan2_table[7 * i + 1] + zz, y)
    }
    if u < atan2_inv16 {
      let v = u * u
      let zz = (u * v) * atan2_poly(v)
      // ESUB.
      let t2 = atan2_hpi - u
      let cor = if atan2_hpi.abs() > u.abs() {
        (atan2_hpi - t2) - u
      } else {
        atan2_hpi - (u + t2)
      }
      let t3 = ((atan2_hpi1 + cor) - du) - zz
      return copysign(t2 + t3, y)
    }
    let i = table_index()
    let v = (u - atan2_table[7 * i]) + du
    let zz = libm_fma(-v, atan2_table_poly(i, v), atan2_hpi1)
    return copysign((atan2_hpi - atan2_table[7 * i + 1]) + zz, y)
  }
  if small_over_large {
    if u < atan2_inv16 {
      let v = u * u
      let zz = (u * v) * atan2_poly(v)
      // ESUB.
      let t2 = atan2_opi - u
      let cor = if atan2_opi.abs() > u.abs() {
        (atan2_opi - t2) - u
      } else {
        atan2_opi - (u + t2)
      }
      let t3 = ((atan2_opi1 + cor) - du) - zz
      return copysign(t2 + t3, y)
    }
    let i = table_index()
    let v = (u - atan2_table[7 * i]) + du
    let zz = libm_fma(-v, atan2_table_poly(i, v), atan2_opi1)
    return copysign((atan2_opi - atan2_table[7 * i + 1]) + zz, y)
  }
  if u < atan2_inv16 {
    let v = u * u
    let zz = (u * v) * atan2_poly(v)
    // EADD.
    let t2 = atan2_hpi + u
    let cor = if atan2_hpi.abs() > u.abs() {
      (atan2_hpi - t2) + u
    } else {
      (u - t2) + atan2_hpi
    }
    let t3 = ((atan2_hpi1 + cor) + du) + zz
    return copysign(t2 + t3, y)
  }
  let i = table_index()
  let v = (u - atan2_table[7 * i]) + du
  let zz = libm_fma(v, atan2_table_poly(i, v), atan2_hpi1)
  copysign((atan2_hpi + atan2_table[7 * i + 1]) + zz, y)
}

///|
/// c3 + v (c4 + v (c5 + v c6)) of the table interval.
fn atan2_table_tail(i : Int, v : Double) -> Double {
  let t = atan2_table
  libm_fma(v, libm_fma(v, libm_fma(v, t[7 * i + 6], t[7 * i + 5]), t[7 * i + 4]), t[7 * i + 3])
}

///|
/// sqrt(a^2 + b^2) with a >= b >= 0 in a safe range, corrected as the
/// reference's kernel does (its build without fused multiply-adds).
fn hypot_kernel(ax : Double, ay : Double) -> Double {
  let mut h = (ax * ax + ay * ay).sqrt()
  if h <= 2.0 * ay {
    let delta = h - ay
    let t1 = ax * (2.0 * delta - ax)
    let t2 = (delta - 2.0 * (ax - ay)) * delta
    h = h - (t1 + t2) / (2.0 * h)
    return h
  }
  let delta = h - ax
  let t1 = 2.0 * delta * (ax - 2.0 * ay)
  let t2 = (4.0 * delta - ay) * ay + delta * delta
  h = h - (t1 + t2) / (2.0 * h)
  h
}

///|
/// The length of the vector (`x`, `y`), bit for bit as the reference
/// platform's `hypot` computes it.
fn av_hypot(x : Double, y : Double) -> Double {
  let xb = x.reinterpret_as_uint64()
  let yb = y.reinterpret_as_uint64()
  let xinf = (xb & 0x7FFFFFFFFFFFFFFFUL) == 0x7FF0000000000000UL
  let yinf = (yb & 0x7FFFFFFFFFFFFFFFUL) == 0x7FF0000000000000UL
  if xinf || yinf {
    return 0x7FF0000000000000UL.reinterpret_as_double()
  }
  if xb >> 52 == 0x7FFUL || yb >> 52 == 0x7FFUL {
    // NaN.
    return x + y
  }
  let x = x.abs()
  let y = y.abs()
  let ax = if x < y { y } else { x }
  let ay = if x < y { x } else { y }
  // 2^511, 2^-459 and 2^-54.
  let large = 6.703903964971299e+153
  let tiny = 6.717876107567089e-139
  let eps = 5.551115123125783e-17
  // If ax is huge, scale both down.
  if ax > large {
    if ay <= ax * eps {
      return ax + ay
    }
    let scale = 2.409919865102884e-181
    return hypot_kernel(ax * scale, ay * scale) / scale
  }
  // If ay is tiny, scale both up.
  if ay < tiny {
    if ax >= ay / eps {
      return ax + ay
    }
    let scale = 2.409919865102884e-181
    return hypot_kernel(ax / scale, ay / scale) * scale
  }
  if ay <= ax * eps {
    return ax + ay
  }
  hypot_kernel(ax, ay)
}






///|
/// The index of the table interval holding `v` in [1/16, 16): the reference
/// rounds 2^52 + 256 v to an integer, then drops 2^52 and 16.
fn atan_table_index(v : Double) -> Int {
  (libm_fma(256.0, v, 4503599627370496.0) - 4503599627370496.0).to_int() - 16
}

///|
/// The polynomial of the inverse tangent for arguments below 1/16.
fn atan_poly(v : Double) -> Double {
  let mut yy = libm_fma(v, atan2_d13, atan2_d11)
  yy = libm_fma(v, yy, atan2_d9)
  yy = libm_fma(v, yy, atan2_d7)
  libm_fma(v, yy, atan2_d5)
}

///|
/// `c[2] + z * (c[3] + ... + z * c[6])` on the table interval `i`.
fn atan_table_chain(i : Int, z : Double) -> Double {
  let mut yy = atan2_table[7 * i + 6]
  for j in [5, 4, 3, 2] {
    yy = libm_fma(z, yy, atan2_table[7 * i + j])
  }
  yy
}

///|
/// The inverse tangent, as the reference platform computes it (`s_atan.c`).
fn av_atan(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  if (bits & 0x7FF0000000000000UL) == 0x7FF0000000000000UL &&
    (bits & 0xFFFFFFFFFFFFFUL) != 0 {
    return x + x
  }
  let u = if x < 0.0 { -x } else { x }
  if u < atan_c {
    if u < atan_b {
      if u < atan_a {
        return x
      }
      let v = x * x
      let yy = libm_fma(v, atan_poly(v), atan2_d3)
      return libm_fma(yy, x * v, x)
    }
    let i = atan_table_index(u)
    let z = u - atan2_table[7 * i]
    return copysign(libm_fma(z, atan_table_chain(i, z), atan2_table[7 * i + 1]), x)
  }
  if u < atan_d {
    let w = 1.0 / u
    let t1 = w * u
    let t2 = libm_fma(u, w, -t1)
    let i = atan_table_index(w)
    // z = (w - c) + w * ((1 - w u) - t2), the product fused.
    let z = libm_fma((1.0 - t1) - t2, w, w - atan2_table[7 * i])
    let yy = -libm_fma(z, atan_table_chain(i, z), -atan2_hpi1)
    return copysign((atan2_hpi - atan2_table[7 * i + 1]) + yy, x)
  }
  if u < atan_e {
    let w = 1.0 / u
    let v = w * w
    let mut yy = libm_fma(v, atan_poly(v), atan2_d3) * (w * v)
    let t1 = w * u
    let t2 = libm_fma(u, w, -t1)
    let ww = w * ((1.0 - t1) - t2)
    let t3 = atan2_hpi - w
    let cor = (atan2_hpi - t3) - w
    yy = ((atan2_hpi1 + cor) - ww) - yy
    return copysign(t3 + yy, x)
  }
  if x > 0.0 { atan2_hpi } else { atan2_mhpi }
}

///|
/// The base-2 logarithm, as the reference platform computes it (`e_log2.c`).
fn av_log2_double(x : Double) -> Double {
  let mut ix = x.reinterpret_as_uint64()
  let top = ix >> 48
  // Close to 1, where the result is small.
  if ix - 0x3FEEA4AF00000000UL < 0x3FF0B55900000000UL - 0x3FEEA4AF00000000UL {
    if ix == 0x3FF0000000000000UL {
      return 0.0
    }
    let b = log2_poly1
    let r = x - 1.0
    let hi = r * log2_invln2hi
    let mut lo = libm_fma(r, log2_invln2lo, libm_fma(log2_invln2hi, r, -hi))
    let r2 = r * r
    let r4 = r2 * r2
    let q1 = libm_fma(r, b[1], b[0])
    let y = libm_fma(r2, q1, hi)
    lo = lo + libm_fma(r2, q1, hi - y)
    let q = libm_fma(r2, libm_fma(r, b[5], b[4]), libm_fma(r, b[3], b[2]))
    let t = libm_fma(r2, libm_fma(r, b[9], b[8]), libm_fma(r, b[7], b[6]))
    lo = libm_fma(r4, q + r4 * t, lo)
    return lo + y
  }
  // Below 2^-1022, infinity or NaN.
  if top - 0x10UL >= 0x7FF0UL - 0x10UL {
    if ix * 2UL == 0UL {
      return 0xFFF0000000000000UL.reinterpret_as_double()
    }
    if ix == 0x7FF0000000000000UL {
      return x
    }
    // A negative NaN, as x86-64 gives for 0 / 0; a NaN argument comes back
    // as x - x gives it, quieted.
    if ((top & 0x7FF0UL) == 0x7FF0UL) {
      return (ix | 0x0008000000000000UL).reinterpret_as_double()
    }
    if (top & 0x8000UL) != 0 {
      return 0xFFF8000000000000UL.reinterpret_as_double()
    }
    // Subnormal: normalize.
    ix = (x * 4503599627370496.0).reinterpret_as_uint64() -
      (52UL << 52)
  }
  // x = 2^k z, z in [0x1.6p-1, 1.6) and exact.
  let tmp = ix - 0x3FE6000000000000UL
  let i = ((tmp >> 46) & 63UL).to_int()
  let k = (tmp.reinterpret_as_int64() >> 52).to_int()
  let z = (ix - (tmp & 0xFFF0000000000000UL)).reinterpret_as_double()
  let a = log2_poly
  let r = libm_fma(z, log2_table[2 * i], -1.0)
  let t1 = log2_invln2hi * r
  let t2 = libm_fma(r, log2_invln2lo, libm_fma(log2_invln2hi, r, -t1))
  let t3 = k.to_double() + log2_table[2 * i + 1]
  let hi = t3 + t1
  let lo = ((t3 - hi) + t1) + t2
  let r2 = r * r
  let p = libm_fma(
    r2 * r2,
    libm_fma(r, a[5], a[4]),
    libm_fma(r2, libm_fma(r, a[3], a[2]), libm_fma(r, a[1], a[0])),
  )
  libm_fma(r2, p, lo) + hi
}

///|
/// The cube root, as the reference platform computes it (`s_cbrt.c`, which its
/// build compiles without fused multiply-adds; with them 17% of the arguments
/// differ in the last bit).
fn av_cbrt(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  let top = (bits >> 52) & 0x7FFUL
  // Infinity; a NaN argument comes back as the arithmetic of the reference
  // gives it, quieted.
  if top == 0x7FFUL {
    if (bits & 0xFFFFFFFFFFFFFUL) != 0 {
      return (bits | 0x0008000000000000UL).reinterpret_as_double()
    }
    return x
  }
  if bits << 1 == 0 {
    return x + x
  }
  // frexp(|x|): xm in [0.5, 1) and e, with |x| = xm * 2^e.
  let small = top < 0x10UL
  let mb = if small {
    (((bits & 0x7FFFFFFFFFFFFFFFUL).reinterpret_as_double()) *
    18014398509481984.0)
    .reinterpret_as_uint64()
  } else {
    bits & 0x7FFFFFFFFFFFFFFFUL
  }
  let e = (mb >> 52).to_int() - 1022 - (if small { 54 } else { 0 })
  let xm = ((mb & 0x800FFFFFFFFFFFFFUL) | 0x3FE0000000000000UL)
    .reinterpret_as_double()
  let c = cbrt_poly
  let mut u = c[6]
  for j in [5, 4, 3, 2, 1, 0] {
    u = c[j] + u * xm
  }
  let t2 = u * u * u
  let ym = u * (t2 + 2.0 * xm) / (2.0 * t2 + xm) * cbrt_factor[2 + e % 3]
  let y = if x > 0.0 { ym } else { -ym }
  // ldexp(y, e / 3): one multiplication by a power of two.
  let k = e / 3
  y * ((1023 + k).to_uint64() << 52).reinterpret_as_double()
}

///|
/// The exponential minus one, as the reference platform computes it
/// (`s_expm1.c`). The hyperbolic functions are built on it.
fn av_expm1(x_ : Double) -> Double {
  let bits = x_.reinterpret_as_uint64()
  let negative = (bits >> 63) != 0
  let mut x = x_
  let hx = (bits >> 32) & 0x7FFFFFFFUL
  if hx >= 0x4043687AUL {
    if hx >= 0x40862E42UL {
      if hx >= 0x7FF00000UL {
        if (bits & 0xFFFFFFFFFFFFFUL) != 0 {
          return x_ + x_
        }
        return if negative { -1.0 } else { x_ }
      }
      if x_ > expm1_o_threshold {
        return 0x7FF0000000000000UL.reinterpret_as_double()
      }
    }
    if negative {
      return -1.0
    }
  }
  let mut k = 0
  let mut c = 0.0
  if hx > 0x3FD62E42UL {
    let mut hi = 0.0
    let mut lo = 0.0
    if hx < 0x3FF0A2B2UL {
      if !negative {
        hi = x - expm1_ln2_hi
        lo = expm1_ln2_lo
        k = 1
      } else {
        hi = x + expm1_ln2_hi
        lo = -expm1_ln2_lo
        k = -1
      }
    } else {
      k = (expm1_invln2 * x + (if negative { -0.5 } else { 0.5 })).to_int()
      let t = k.to_double()
      hi = libm_fma(-t, expm1_ln2_hi, x)
      lo = t * expm1_ln2_lo
    }
    x = hi - lo
    c = (hi - x) - lo
  } else if hx < 0x3C900000UL {
    let t = expm1_huge + x
    return x - (t - (expm1_huge + x))
  }
  let q = expm1_q
  let hfx = 0.5 * x
  let hxs = x * hfx
  let h2 = hxs * hxs
  let r1 = libm_fma(
    h2 * h2,
    libm_fma(hxs, q[5], q[4]),
    libm_fma(h2, libm_fma(hxs, q[3], q[2]), libm_fma(hxs, q[1], q[0])),
  )
  let t = -libm_fma(hfx, r1, -3.0)
  let mut e = hxs * ((r1 - t) / -libm_fma(x, t, -6.0))
  if k == 0 {
    return x - libm_fma(e, x, -hxs)
  }
  e = libm_fma(e - c, x, -c) - hxs
  if k == -1 {
    return libm_fma(x - e, 0.5, -0.5)
  }
  if k == 1 {
    if x < -0.25 {
      return -2.0 * (e - (x + 0.5))
    }
    return libm_fma(x - e, 2.0, 1.0)
  }
  // `y` with k added to its exponent.
  let scale = fn(y : Double) -> Double {
    let b = y.reinterpret_as_uint64()
    let high = ((b >> 32) + (k.to_uint64() << 20)) & 0xFFFFFFFFUL
    ((high << 32) | (b & 0xFFFFFFFFUL)).reinterpret_as_double()
  }
  if k <= -2 || k > 56 {
    return scale(1.0 - (e - x)) - 1.0
  }
  if k < 20 {
    let t = (((0x3FF00000UL - (0x200000UL >> k)) << 32))
      .reinterpret_as_double()
    return scale(t - (e - x))
  }
  let t = (((1023 - k).to_uint64() << 20) << 32).reinterpret_as_double()
  scale(x - (e + t) + 1.0)
}

///|
/// The hyperbolic tangent, as the reference platform computes it
/// (`s_tanh.c`).
fn av_tanh(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  let jx = (bits >> 32).reinterpret_as_int64().to_int()
  let ix = jx & 0x7FFFFFFF
  if ix >= 0x7FF00000 {
    if jx >= 0 {
      return 1.0 / x + 1.0
    }
    return 1.0 / x - 1.0
  }
  let z = if ix < 0x40360000 {
    if ((ix.to_uint64() << 32) | (bits & 0xFFFFFFFFUL)) == 0UL {
      return x
    }
    if ix < 0x3C800000 {
      return x * (1.0 + x)
    } else if ix >= 0x3FF00000 {
      let t = av_expm1(2.0 * x.abs())
      1.0 - 2.0 / (t + 2.0)
    } else {
      let t = av_expm1(-2.0 * x.abs())
      -t / (t + 2.0)
    }
  } else {
    1.0 - 1.0e-300
  }
  if jx >= 0 {
    z
  } else {
    -z
  }
}

///|
/// The hyperbolic sine, as the reference platform computes it (`e_sinh.c`).
fn av_sinh(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  let jx = (bits >> 32).reinterpret_as_int64().to_int()
  let ix = jx & 0x7FFFFFFF
  if ix >= 0x7FF00000 {
    return x + x
  }
  let h = if jx < 0 { -0.5 } else { 0.5 }
  let ax = x.abs()
  if ix < 0x40360000 {
    if ix < 0x3E300000 {
      return x
    }
    let t = av_expm1(ax)
    if ix < 0x3FF00000 {
      return h * (2.0 * t - t * t / (t + 1.0))
    }
    return h * (t + t / (t + 1.0))
  }
  if ix < 0x40862E42 {
    return h * av_exp(ax)
  }
  let lx = bits & 0xFFFFFFFFUL
  if ix < 0x408633CE ||
    (ix == 0x408633CE && lx <= 0x8FB9F87DUL) {
    let w = av_exp(0.5 * ax)
    let t = h * w
    return t * w
  }
  x * sinh_shuge
}

///|
/// The polynomial f1 + z * (f2 + ... + z * f6) of the inverse sine and cosine.
fn asin_poly(z : Double) -> Double {
  let f = asin_f
  let mut p = f[0]
  for j in 1..<6 {
    p = libm_fma(z, p, f[j])
  }
  p
}

///|
/// The interval of the table for the argument with `k` as the magnitude of
/// its high word: the start index, the last polynomial coefficient and the
/// entry that holds the result at the start.
fn asin_interval(k : Int) -> (Int, Int, Int) {
  if k < 0x3FE00000 {
    if k < 0x3FD00000 {
      (11 * ((k & 0xFFFFF) >> 15), 6, 8)
    } else {
      (11 * ((k & 0xFFFFF) >> 14) + 352, 6, 8)
    }
  } else if k < 0x3FE80000 {
    (1056 + ((k & 0xFE000) >> 11) * 3, 7, 9)
  } else if k < 0x3FED8000 {
    (992 + ((k & 0xFE000) >> 13) * 13, 8, 10)
  } else if k < 0x3FEE8000 {
    (884 + ((k & 0xFE000) >> 13) * 14, 9, 11)
  } else {
    (768 + ((k & 0xFE000) >> 13) * 15, 10, 12)
  }
}

///|
/// `c[1] xx + xx * (c[2] + ... + xx * c[top]) + c[top + 1]` on the interval
/// that starts at `n`: the product with `xx^2` and the one with `c[1]` are
/// fused, the polynomial is evaluated from `c[top]` down to `c[2]`.
fn asin_table_part(n : Int, top : Int, xx : Double) -> Double {
  let t = asin_table
  let mut yy = t[n + top]
  let mut j = top - 1
  while j >= 2 {
    yy = libm_fma(xx, yy, t[n + j])
    j = j - 1
  }
  let p = libm_fma(yy, xx * xx, t[n + top + 1])
  libm_fma(xx, t[n + 1], p)
}

///|
/// The start of the inverse root of `z` in (0, 2^-6]: 1/sqrt(z) to about
/// 40 bits, as the reference's tables give it.
fn asin_inroot_start(z : Double) -> Double {
  let kz = (z.reinterpret_as_uint64() >> 32).to_int()
  asin_inroot[(kz & 0x1FFFFF) >> 14] * asin_powtwo[511 - (kz >> 21)]
}

///|
/// The refinement r = 1 - t^2 z to the polynomial degree of the tables.
fn asin_rt_poly(r : Double) -> Double {
  let rt = asin_rt
  let mut p = rt[0]
  for j in 1..<4 {
    p = libm_fma(r, p, rt[j])
  }
  p
}

///|
/// The inverse sine, as the reference platform computes it (`e_asin.c`).
fn av_asin(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  let m = (bits >> 32).reinterpret_as_int64().to_int()
  let k = m & 0x7FFFFFFF
  let positive = m > 0
  if k < 0x3E500000 {
    return x
  }
  let f = asin_f
  let t = asin_table
  if k < 0x3FC00000 {
    let x2 = x * x
    let mut p = f[0]
    for j in 1..<6 {
      p = libm_fma(x2, p, f[j])
    }
    return libm_fma(p, x2 * x, x)
  }
  if k < 0x3FF00000 {
    if k >= 0x3FEF0000 {
      let (z, c, tc, p) = asin_near_parts(x, positive)
      let y = (c + asin_t24) - asin_t24
      let cc = libm_fma(-y, y, z) / libm_fma(tc, c, y)
      let cor = -libm_fma(2.0 * (y + cc), p, -(sincos_hp1 - 2.0 * cc))
      let res = (sincos_hp0 - 2.0 * y) + cor
      return if positive { res } else { -res }
    }
    let (n, top, tail) = asin_interval(k)
    let xx = (if positive { x } else { -x }) - t[n]
    let res = t[n + tail] + asin_table_part(n, top, xx)
    return if positive { res } else { -res }
  }
  if k == 0x3FF00000 && (bits & 0xFFFFFFFFUL) == 0 {
    return if positive { sincos_hp0 } else { -sincos_hp0 }
  }
  // NaN comes back as x - x gives it, quieted; the rest is
  // (x - x) / (x - x), the negative quiet NaN of x86-64's 0 / 0.
  if ((bits >> 52) & 0x7FFUL) == 0x7FFUL && (bits & 0xFFFFFFFFFFFFFUL) != 0 {
    return (bits | 0x0008000000000000UL).reinterpret_as_double()
  }
  0x7FF8000000000000UL.reinterpret_as_double()
}

///|
/// The near-1 part shared by the inverse sine and cosine: the argument is in
/// [31/32, 1). Returns z, c = t z with t the refined start of 1/sqrt(z), the
/// `1.5 - t c / 2` of the next refinement and the small polynomial p.
fn asin_near_parts(x : Double, positive : Bool) -> (Double, Double, Double, Double) {
  let z = 0.5 * (if positive { 1.0 - x } else { 1.0 + x })
  let t0 = asin_inroot_start(z)
  let r = -libm_fma(t0 * t0, z, -1.0)
  let t = t0 * asin_rt_poly(r)
  let c = t * z
  let tc = -libm_fma(0.5 * t, c, -1.5)
  (z, c, tc, asin_poly(z) * z)
}

///|
/// The inverse cosine, as the reference platform computes it (`e_asin.c`).
fn av_acos(x : Double) -> Double {
  let bits = x.reinterpret_as_uint64()
  let m = (bits >> 32).reinterpret_as_int64().to_int()
  let k = m & 0x7FFFFFFF
  let positive = m > 0
  if k < 0x3C880000 {
    return sincos_hp0
  }
  let f = asin_f
  let t = asin_table
  if k < 0x3FC00000 {
    let x2 = x * x
    let mut p = f[0]
    for j in 1..<6 {
      p = libm_fma(x2, p, f[j])
    }
    let r = sincos_hp0 - x
    let cor = ((sincos_hp0 - r) - x) + sincos_hp1
    return r + libm_fma(-p, x2 * x, cor)
  }
  if k < 0x3FF00000 {
    if k < 0x3FEF0000 {
      let (n, top, tail) = asin_interval(k)
      let xx = (if positive { x } else { -x }) - t[n]
      let v = asin_table_part(n, top, xx)
      let c = t[n + tail]
      let (a, b) = if positive {
        (sincos_hp1 - v, sincos_hp0 - c)
      } else {
        (sincos_hp1 + v, sincos_hp0 + c)
      }
      return a + b
    }
    let (z, c, tc, p) = asin_near_parts(x, positive)
    // y = (t27 c + c) - t27 c, the root rounded to 27 bits.
    let y = -libm_fma(asin_t27, c, -libm_fma(asin_t27, c, c))
    let cc = libm_fma(-y, y, z) / libm_fma(tc, c, y)
    if m >= 0 {
      return (y + libm_fma(p, y + cc, cc)) * 2.0
    }
    let res = (sincos_hp0 - y) + ((sincos_hp1 - cc) - (y + cc) * p)
    return res + res
  }
  if k == 0x3FF00000 && (bits & 0xFFFFFFFFUL) == 0 {
    return if m >= 0 { 0.0 } else { 2.0 * sincos_hp0 }
  }
  // NaN comes back as x - x gives it, quieted; the rest is
  // (x - x) / (x - x), the negative quiet NaN of x86-64's 0 / 0.
  if ((bits >> 52) & 0x7FFUL) == 0x7FFUL && (bits & 0xFFFFFFFFFFFFFUL) != 0 {
    return (bits | 0x0008000000000000UL).reinterpret_as_double()
  }
  0x7FF8000000000000UL.reinterpret_as_double()
}
