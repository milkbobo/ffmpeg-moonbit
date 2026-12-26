// Basic sample conversions from FFmpeg libswresample/audioconvert.c's
// scalar path: lrintf under the default round-half-to-even mode and
// av_clip_int16.
// Copyright (c) 2006 Michael Niedermayer <michaelni@gmx.at>

///|
/// `lrintf` under the default rounding mode: round half to even. `x` is
/// already scaled to the s16 range by the caller.
fn swr_lrintf(x : Double) -> Int32 {
  let f = x.floor()
  let frac = x - f
  if frac > 0.5 {
    (f + 1.0).to_int()
  } else if frac < 0.5 {
    f.to_int()
  } else if f.to_int() % 2 == 0 {
    f.to_int()
  } else {
    (f + 1.0).to_int()
  }
}

///|
/// `av_clip_int16`.
fn swr_clip_int16(v : Int32) -> Int32 {
  if v < -32768 {
    -32768
  } else if v > 32767 {
    32767
  } else {
    v
  }
}

///|
/// One float sample to s16, FFmpeg's exact semantics.
pub fn swr_flt_to_s16(x : Double) -> Int32 {
  swr_clip_int16(swr_lrintf(x * 32768.0))
}
