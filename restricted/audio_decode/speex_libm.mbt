// Adapted from GNU C Library 2.43 `sysdeps/ieee754/flt-32/s_cosf.c` (LGPL-2.1-or-later).
// Copyright (C) 2018-2026 Free Software Foundation, Inc.
// See LICENSE.md for upstream copyrights and license terms.

// Moved to the restricted image_decode package on 2026-12-08.
///|
/// glibc 2.43's `cosf` (the ARM optimized-routines version in
/// `sysdeps/ieee754/flt-32/s_cosf.c`), ported so the LSP-to-LPC conversion
/// reproduces the reference decoder bit for bit. Speex only feeds
/// frequencies in [0.002, PI - 0.002], so the two fast paths cover every
/// input; the general large-argument reduction is not ported and returns
/// NaN, which is unreachable for Speex frequencies.
///
/// The double constants are the exact decimal forms of the C hex literals
/// (`__sincosf_table` with TOINT_INTRINSICS = 0).

///|
/// `abstop12`: top 12 bits of the float representation, sign cleared.
fn speex_abstop12(y : Float) -> Int32 {
  ((y.reinterpret_as_uint() >> 20) & 0x7ffU).reinterpret_as_int()
}

///|
let speex_cosf_pio4_stop : Int32 = speex_abstop12(
  Float::from_double(0.7853981852531433),
)

///|
let speex_cosf_tiny_stop : Int32 = speex_abstop12(
  Float::from_double(0.000244140625),
)

///|
let speex_cosf_120_stop : Int32 = speex_abstop12(Float::from_double(120.0))

///|
let speex_cosf_hpi_inv : Double = 10680707.430881744

///|
let speex_cosf_hpi : Double = 1.5707963267948966

///|
/// The cosine polynomial constants; entry 1 computes -cos(x).
let speex_cosf_c0p : FixedArray[Double] = [1.0, -1.0]

///|
let speex_cosf_c1p : FixedArray[Double] = [
  -0.49999999725108224, 0.49999999725108224,
]

///|
let speex_cosf_c2p : FixedArray[Double] = [
  0.041666623324344516, -0.041666623324344516,
]

///|
let speex_cosf_c3p : FixedArray[Double] = [
  -0.001388676379437604, 0.001388676379437604,
]

///|
let speex_cosf_c4p : FixedArray[Double] = [
  2.4390450703564542e-05, -2.4390450703564542e-05,
]

///|
let speex_cosf_sign : FixedArray[Double] = [1.0, -1.0, -1.0, 1.0]

///|
let speex_cosf_s1 : Double = -0.16666654943701084

///|
let speex_cosf_s2 : Double = 0.008332178146138854

///|
let speex_cosf_s3 : Double = -0.00019517298981385725

///|
/// `reduce_fast`: single-multiply range reduction; returns the argument
/// reduced to [-PI/4, PI/4] and the quadrant.
fn speex_reduce_fast(x : Double) -> (Double, Int32) {
  let r = x * speex_cosf_hpi_inv
  let n = (r.to_int() + 0x800000) >> 24
  (x - n.to_double() * speex_cosf_hpi, n)
}

///|
/// `sinf_poly` for an odd quadrant index: the cosine polynomial of x^2.
fn speex_cosf_cos_poly(x2 : Double, entry : Int32) -> Float {
  let x4 = x2 * x2
  let c2 = speex_cosf_c3p[entry] + x2 * speex_cosf_c4p[entry]
  let c1 = speex_cosf_c0p[entry] + x2 * speex_cosf_c1p[entry]
  let x6 = x4 * x2
  let c = c1 + x4 * speex_cosf_c2p[entry]
  Float::from_double(c + x6 * c2)
}

///|
/// glibc `cosf` for finite inputs (the large-argument path is unreachable
/// for Speex frequencies; infinities and NaN return NaN like the C).
pub fn speex_cosf(y : Float) -> Float {
  let x = y.to_double()
  let stop = speex_abstop12(y)
  if stop < speex_cosf_pio4_stop {
    if stop < speex_cosf_tiny_stop {
      return 1.0
    }
    speex_cosf_cos_poly(x * x, 0)
  } else if stop < speex_cosf_120_stop {
    let (xr, n) = speex_reduce_fast(x)
    let s = speex_cosf_sign[n & 3]
    if (n & 1) == 1 {
      // sinf_poly(xr * s, xr * xr, p, n ^ 1) with an even quadrant index:
      // the sine polynomial of the signed reduced value.
      let x2 = xr * xr
      let xs = xr * s
      let x3 = xs * x2
      let s1v = speex_cosf_s2 + x2 * speex_cosf_s3
      let sv = xs + x3 * speex_cosf_s1
      let x7 = x3 * x2
      Float::from_double(sv + x7 * s1v)
    } else {
      speex_cosf_cos_poly(xr * xr, if (n & 2) == 2 { 1 } else { 0 })
    }
  } else if y != y || y.abs() > 3.4028234663852886e38 {
    Float::from_double(0.0 / 0.0)
  } else {
    // |y| >= 120: the general reduction; unreachable for Speex.
    Float::from_double(0.0 / 0.0)
  }
}
