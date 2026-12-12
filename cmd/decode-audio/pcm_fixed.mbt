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
