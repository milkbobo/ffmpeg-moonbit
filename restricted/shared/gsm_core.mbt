// Moved to the restricted shared package on 2026-12-08.
// GSM 06.10 pieces used by BOTH directions: the fixed-point multiply and
// the LAR/APCM machinery (`image_decode/gsm.mbt` decoder and
// `image_encode/gsm_encode.mbt` encoder share the quantization tables).

///|
/// GSM 06.10 fixed-point multiply: `(a * b + 0x4000) >> 15` with rounding.
///
/// Copyright (c) 2010 Reimar Döffinger <Reimar.Doeffinger@gmx.de>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn gsm_mult(a : Int32, b : Int32) -> Int32 {
  (a * b + 16384) >> 15
}

///|
pub let gsm_lar_parameters : FixedArray[(Int32, Int32, Int32)] = [
  (6, 13107, 32768),
  (6, 13107, 32768),
  (5, 13107, 20480),
  (5, 13107, 11264),
  (4, 19223, 8380),
  (4, 17476, 4608),
  (3, 31454, 3414),
  (3, 29708, 1808),
]

///|
pub let gsm_long_term_gains : FixedArray[Int32] = [3277, 11469, 21299, 32767]

///|
pub let gsm_apcm_factors : FixedArray[Int32] = [
  18431, 20479, 22527, 24575, 26623, 28671, 30719, 32767,
]

///|
/// Reconstruct one row of ff_gsm_dequant_tab from the APCM exponent and
/// mantissa. The two roundings also reproduce asymmetric high-amplitude rows.
pub fn gsm_apcm_scale(maximum : Int32) -> (Int32, Int32) {
  let mut exp = if maximum > 15 { (maximum >> 3) - 1 } else { 0 }
  let mut mantissa = maximum - (exp << 3)
  if mantissa == 0 {
    exp = -4
    mantissa = 7
  } else {
    while mantissa <= 7 {
      mantissa = (mantissa << 1) | 1
      exp -= 1
    }
    mantissa -= 8
  }
  (6 - exp, mantissa)
}

///|
pub fn gsm_apcm_row(maximum : Int32) -> FixedArray[Int32] {
  let (shift, mantissa) = gsm_apcm_scale(maximum)
  let rounding = if shift > 0 { 1 << (shift - 1) } else { 0 }
  FixedArray::makei(8, code => {
    let pulse = (code * 2 - 7) << 12
    (gsm_mult(gsm_apcm_factors[mantissa], pulse) + rounding) >> shift
  })
}

///|
pub let gsm_apcm_rows : FixedArray[FixedArray[Int32]] = FixedArray::makei(
  64, gsm_apcm_row,
)

///|
pub fn gsm_reflection_coefficient(lar : Int32) -> Int32 {
  let magnitude = lar.abs()
  let coefficient = if magnitude < 11059 {
    magnitude << 1
  } else if magnitude < 20070 {
    magnitude + 11059
  } else {
    (magnitude >> 2) + 26112
  }
  if lar < 0 {
    -coefficient
  } else {
    coefficient
  }
}

///|
pub fn gsm_lar_decode(index : Int32, code : Int32) -> Int32 {
  let (_, factor, offset) = gsm_lar_parameters[index]
  gsm_mult((code << 10) - offset, factor) * 2
}

///|
pub let gsm_lar_boundaries : FixedArray[Int32] = [0, 13, 27, 40, 160]

///|
pub fn gsm_lar_interpolate(
  previous : Int32,
  current : Int32,
  segment : Int32,
) -> Int32 {
  match segment {
    0 => (previous >> 2) + (previous >> 1) + (current >> 2)
    1 => (previous >> 1) + (current >> 1)
    2 => (previous >> 2) + (current >> 1) + (current >> 2)
    _ => current
  }
}
