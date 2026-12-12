// Format a finite double like C's `%.*f`: the one decimal that is
// nearest to the exact binary value, ties to even.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_fixed(x : Double, digits : Int) -> String {
  let mut scale = 1.0
  for _ in 0..<digits {
    scale = scale * 10.0
  }
  let q = 2 * scale.to_int()
  let a = x.abs()
  // `a * q` as an exact double double (Dekker's split), so that the
  // comparison with the odd integer midpoint 2k+1 is exact.
  let split = (v : Double) => {
    let c = 8193.0 * v
    (c - (c - v), v - (c - (c - v)))
  }
  let product = () => {
    let p = a * q.to_double()
    let (ah, al) = split(a)
    let (bh, bl) = split(q.to_double())
    (p, ((ah * bh - p) + ah * bl + al * bh) + al * bl)
  }
  // -1 when a < (2k+1)/q, 0 when equal, 1 when above.
  let compare = (k : Int) => {
    let (hi, lo) = product()
    let c = (2 * k + 1).to_double()
    if hi < c {
      -1
    } else if hi > c {
      1
    } else if lo < 0.0 {
      -1
    } else if lo > 0.0 {
      1
    } else {
      0
    }
  }
  let mut m = @math.floor(a * scale).to_int()
  while compare(m) >= 0 {
    m += 1
  }
  while m > 0 && compare(m - 1) < 0 {
    m -= 1
  }
  let mut n = m
  // A value sitting exactly on a midpoint rounds to the even neighbour.
  if m > 0 && compare(m - 1) == 0 && (m & 1) == 1 {
    n = m - 1
  }
  let whole = n / scale.to_int()
  let frac = n % scale.to_int()
  // printf keeps the sign of a negative zero.
  let sign = if x < 0.0 || (x == 0.0 && (1.0 / x) < 0.0) { "-" } else { "" }
  if digits == 0 {
    "\{sign}\{whole}"
  } else {
    let mut text = frac.to_string()
    while text.length() < digits {
      text = "0\{text}"
    }
    "\{sign}\{whole}.\{text}"
  }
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
    let mut e = @math.floor(@math.log10(a)).to_int()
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
