///|
/// Fixed-point helpers that stayed in the root libavcodec after the MPEG
/// audio DSP moved to `restricted/shared/mp3_dsp.mbt` on 2026-12-08: the
/// remaining root codecs (ADX, GSM, Opus/Silk, QOA, SBC) still use them.
/// The full MPEG audio synthesis/MDCT DSP lives in the restricted package.

///|
/// `MUL64(a, b) = (int64)a * b`. */
pub fn mul64(a : Int32, b : Int32) -> Int64 {
  a.to_int64() * b.to_int64()
}

///|
/// `MULH(a, b)`: the high 32 bits of the 64-bit product. */
pub fn mulh(a : Int32, b : Int32) -> Int32 {
  let v = (a.to_int64() * b.to_int64()) >> 32
  v.to_int()
}

///|
/// `MULL(a, b, s) = (MUL64(a,b) >> s)`. */
pub fn mull(a : Int32, b : Int32, s : Int32) -> Int32 {
  (mul64(a, b) >> s).to_int()
}

///|
/// `av_clip_int16`. */
pub fn clip_int16(v : Int32) -> Int32 {
  if v < -32768 {
    -32768
  } else if v > 32767 {
    32767
  } else {
    v
  }
}

///|
/// `opus_rc_isqrt`: floor square root by bounded binary search (copy of the
/// implementation in restricted/shared/opus_celt_math.mbt; RA144 still
/// lives in the root package and uses it for its adaptive tables). */
pub fn opus_rc_isqrt(value : UInt32) -> UInt32 {
  for low = 0U, high = 65536U; low + 1U < high; {
    let mid = (low + high) >> 1
    if mid <= value / mid {
      continue mid, high
    } else {
      continue low, mid
    }
  } nobreak {
    low
  }
}
