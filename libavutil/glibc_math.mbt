///|
/// The sine, cosine and exponential of the reference platform (glibc 2.43,
/// x86-64): ports of its `s_sin.c` and `e_exp.c` with the multiply-adds fused
/// exactly as its FMA build fuses them. MoonBit's `@math.sin`, `@math.cos`
/// and `@math.exp` differ from them by one unit of the last place on a few
/// percent of the arguments, and double precision filter coefficients carry
/// that into the samples.
/// The constants and tables are in `glibc_math_tables.mbt`.
///
/// Sine and cosine arguments of at least 105414350 are rare in filters; they
/// go through `@math`.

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
pub fn av_sin(x : Double) -> Double {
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
pub fn av_cos(x : Double) -> Double {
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
pub fn av_exp(x : Double) -> Double {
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
