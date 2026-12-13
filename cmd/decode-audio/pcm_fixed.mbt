// Format a finite double like C's `%.*f`: the one decimal that is
// nearest to the exact binary value, ties to even.
// The midpoint test is exact while `|x| * 10^digits * 2` fits an Int64;
// whole doubles from 2^53 on are printed without a fraction.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `%.*f` of any double: `nan` and `inf` keep their sign bit, like the
/// C library prints them.
fn pcm_fixed_any(x : Double, digits : Int) -> String {
  if x != x {
    if (x.reinterpret_as_uint64() >> 63) == 0UL { "nan" } else { "-nan" }
  } else if x == 1.0 / 0.0 {
    "inf"
  } else if x == -1.0 / 0.0 {
    "-inf"
  } else {
    pcm_fixed(x, digits)
  }
}

///|
fn pcm_fixed(x : Double, digits_count : Int) -> String {
  let mut scale = 1.0
  for _ in 0..<digits_count {
    scale = scale * 10.0
  }
  let q = 2L * scale.to_int64()
  let a = x.abs()
  // `a * q` as an exact double double (Dekker's split), so that the
  // comparison with the odd integer midpoint 2k+1 is exact.
  let split = (v : Double) => {
    let c = 134217729.0 * v
    (c - (c - v), v - (c - (c - v)))
  }
  let product = () => {
    let p = a * q.to_double()
    let (ah, al) = split(a)
    let (bh, bl) = split(q.to_double())
    (p, ((ah * bh - p) + ah * bl + al * bh) + al * bl)
  }
  // -1 when a < (2k+1)/q, 0 when equal, 1 when above. Past 2^53 the
  // odd midpoint itself needs two doubles.
  let compare = (k : Int64) => {
    let (hi, lo) = product()
    let odd = 2L * k + 1L
    let c = odd.to_double()
    let cl = (odd - c.to_int64()).to_double()
    if hi < c {
      -1
    } else if hi > c {
      1
    } else if lo < cl {
      -1
    } else if lo > cl {
      1
    } else {
      0
    }
  }
  // Above 2^53 every double is a whole number; the scaled value would
  // not fit an Int64, and there is nothing to round.
  let whole : String = if a >= 9007199254740992.0 {
    let digits = pcm_fixed_whole(a)
    if digits_count == 0 {
      digits
    } else {
      "\{digits}.\{pcm_fixed_zeros(digits_count, "0")}"
    }
  } else {
    let mut m = @math.floor(a * scale).to_int64()
    while compare(m) >= 0 {
      m += 1L
    }
    while m > 0L && compare(m - 1L) < 0 {
      m -= 1L
    }
    let mut n = m
    // A value sitting exactly on a midpoint rounds to the even
    // neighbour.
    if m > 0L && compare(m - 1L) == 0 && (m & 1L) == 1L {
      n = m - 1L
    }
    let unit = scale.to_int64()
    let whole = n / unit
    if digits_count == 0 {
      whole.to_string()
    } else {
      "\{whole}.\{pcm_fixed_zeros(digits_count, (n % unit).to_string())}"
    }
  }
  // printf keeps the sign of a negative zero.
  let sign = if x < 0.0 || (x == 0.0 && (1.0 / x) < 0.0) { "-" } else { "" }
  "\{sign}\{whole}"
}

///|
fn pcm_fixed_zeros(digits : Int, low : String) -> String {
  let mut text = low
  while text.length() < digits {
    text = "0\{text}"
  }
  text
}

///|
/// The decimal digits of a whole double of 2^53 or more, exactly.
fn pcm_fixed_whole(a : Double) -> String {
  // `a` is `mantissa * 2^power` with a mantissa below 2^53.
  let mut mantissa = a
  let mut power = 0
  while mantissa >= 9007199254740992.0 {
    mantissa = mantissa / 2.0
    power += 1
  }
  // Little-endian limbs in base 10^9, doubled 29 bits at a time.
  let base = 1000000000UL
  let limbs : Array[UInt64] = []
  let mut rest = mantissa.to_uint64()
  while rest > 0UL {
    limbs.push(rest % base)
    rest = rest / base
  }
  while power > 0 {
    let bits = if power < 29 { power } else { 29 }
    power -= bits
    let factor = 1UL << bits
    let mut carry = 0UL
    for i in 0..<limbs.length() {
      let product = limbs[i] * factor + carry
      limbs[i] = product % base
      carry = product / base
    }
    if carry != 0UL {
      limbs.push(carry)
    }
  }
  let mut text = limbs[limbs.length() - 1].to_string()
  let mut i = limbs.length() - 2
  while i >= 0 {
    text = "\{text}\{pcm_fixed_zeros(9, limbs[i].to_string())}"
    i -= 1
  }
  text
}

///|
fn pcm_general_trim(text : String) -> String {
  // Only the fractional part loses its zeros.
  if !text.contains(".") {
    return text
  }
  let text = if text.has_suffix(".0") { text[:text.length() - 2].to_owned() } else { text }
  let mut text = text
  while text.has_suffix("0") {
    text = text[:text.length() - 1].to_owned()
  }
  if text.has_suffix(".") {
    text[:text.length() - 1].to_owned()
  } else {
    text
  }
}

///|
fn pcm_general_pow10(e : Int) -> Double {
  let mut value = 1.0
  for _ in 0..<(if e < 0 { -e } else { e }) {
    value = value * 10.0
  }
  if e < 0 { 1.0 / value } else { value }
}

///|
/// Format a finite double like C's `%g` with the default precision of
/// six significant digits: `%f` below 1e6 and down to 1e-4, `%e` outside
/// that, trailing zeros dropped.
fn pcm_general(x : Double) -> String {
  if x != x {
    if (x.reinterpret_as_uint64() >> 63) == 0UL { "nan" } else { "-nan" }
  } else if x == 1.0 / 0.0 {
    "inf"
  } else if x == -1.0 / 0.0 {
    "-inf"
  } else if x == 0.0 {
    if (1.0 / x) < 0.0 { "-0" } else { "0" }
  } else {
    let sign = if x < 0.0 { "-" } else { "" }
    let a = x.abs()
    // The decimal exponent of the value once rounded to six digits.
    let mut e = @math.floor(@avu.av_log10(a)).to_int()
    // In the fixed range the decimals are counted exactly, so a carry
    // of all nine digits is visible in the printed integer part.
    let mut carried = false
    if e >= -4 && e < 6 {
      let fixed = pcm_fixed(a, 5 - e)
      let digits = 5 - e
      let integer = if digits > 0 { fixed.length() - digits - 1 } else { fixed.length() }
      // Below one the leading zero is not a digit.
      if integer > (if e >= 0 { e + 1 } else { 1 }) {
        e += 1
        carried = true
      }
    } else {
      let mantissa = fn() -> String {
        pcm_general_trim(pcm_fixed(a / pcm_general_pow10(e), 5))
      }
      let mut text = mantissa()
      while text.has_prefix("10") {
        e += 1
        text = mantissa()
      }
      while text.has_prefix("0.") {
        e -= 1
        text = mantissa()
      }
    }
    if e < -4 || e >= 6 {
      let digits = if e.abs() < 10 { "0\{e.abs()}" } else { "\{e.abs()}" }
      let exponent = if e < 0 { "-\{digits}" } else { "+\{digits}" }
      let text = if carried {
        "1"
      } else {
        pcm_general_trim(pcm_fixed(a / pcm_general_pow10(e), 5))
      }
      "\{sign}\{text}e\{exponent}"
    } else {
      "\{sign}\{pcm_general_trim(pcm_fixed(a, 5 - e))}"
    }
  }
}
