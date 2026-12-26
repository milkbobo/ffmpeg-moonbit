// Moved to the restricted shared package on 2026-12-08 (copy of the naive
// forward MDCT from the root libavcodec wma_encode.mbt; the restricted
// Vorbis encoder uses it today, WMA encode will switch to it when it moves
// in a later batch).
/// Copyright (c) Lynne
/// Copyright (c) 2008 Loren Merritt
/// Copyright (c) 2002 Fabrice Bellard
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// `ff_tx_mdct_naive_fwd` (scale 1): `X[i] = sum_{j<2N} x[j] *
/// cos(pi/(4N)*(2j+1+N)*(2i+1))`, evaluated with a per-output rotation
/// recurrence (`step` is exact arithmetic; the drift stays ~1e-13 relative
/// over 2N steps). */
pub fn ff_tx_mdct_naive_fwd(x : Array[Double], len : Int32) -> Array[Double] {
  let out : Array[Double] = Array::make(len, 0.0)
  let phase = 3.14159265358979323846 / (4.0 * len.to_double())
  for i = 0; i < len; i = i + 1 {
    let m = (2 * i + 1).to_double()
    let step = 2.0 * m * phase
    let cs = @math.cos(step)
    let sn = @math.sin(step)
    let mut c = @math.cos((1.0 + len.to_double()) * m * phase)
    let mut s = @math.sin((1.0 + len.to_double()) * m * phase)
    let mut sum = 0.0
    for j = 0; j < 2 * len; j = j + 1 {
      sum = sum + x[j] * c
      let nc = c * cs - s * sn
      s = s * cs + c * sn
      c = nc
    }
    out[i] = sum
  }
  out
}
