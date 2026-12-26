// Moved to the restricted shared package on 2026-12-08.
///|
/// QOA LMS predictor & dequantization primitives shared by both decoder and
/// encoder, ported from FFmpeg 9.0.3 `libavcodec/qoadec.c` (LGPL-2.1-or-later).
/// Upstream libavcodec/qoadec.c carries no copyright line (LGPL-2.1-or-later only).

///|
/// Magnitudes from FFmpeg `qoa_dequant_tab`. The low code bit selects sign.
pub let qoa_dequant : FixedArray[Int32] = [
  1, 3, 5, 7, 5, 18, 32, 49, 16, 53, 95, 147, 34, 113, 203, 315, 63, 210, 378, 588,
  104, 345, 621, 966, 158, 528, 950, 1477, 228, 760, 1368, 2128, 316, 1053, 1895,
  2947, 422, 1405, 2529, 3934, 548, 1828, 3290, 5117, 696, 2320, 4176, 6496, 868,
  2893, 5207, 8099, 1064, 3548, 6386, 9933, 1286, 4288, 7718, 12005, 1536, 5120,
  9216, 14336,
]

///|
pub fn qoa_predict(
  history : FixedArray[Int32],
  weights : FixedArray[Int32],
  base : Int32,
) -> Int32 {
  let mut prediction = 0
  for tap in base..<(base + 4) {
    // QOA accumulates using wrapped 32-bit arithmetic.
    prediction += history[tap] * weights[tap]
  }
  prediction >> 13
}

///|
pub fn qoa_update(
  history : FixedArray[Int32],
  weights : FixedArray[Int32],
  base : Int32,
  sample : Int32,
  residual : Int32,
) -> Unit {
  let delta = residual >> 4
  for tap in base..<(base + 4) {
    weights[tap] += if history[tap] < 0 { -delta } else { delta }
  }
  for tap in base..<(base + 3) {
    history[tap] = history[tap + 1]
  }
  history[base + 3] = sample
}
