// Moved to the restricted shared package on 2026-12-08.
///|
/// WavPack adaptive median & rate primitives shared by both decoder and
/// encoder, ported from FFmpeg 9.0.3 `libavcodec/wavpack.c` (LGPL-2.1-or-later).
/// Copyright (c) 2006,2011 Konstantin Shishkov
/// Copyright (c) 2020 David Bryant

///|
/// `wv_rates`.
pub let wavpack_rates : FixedArray[Int32] = [
  6000, 8000, 9600, 11025, 12000, 16000, 22050, 24000, 32000, 44100, 48000, 64000,
  88200, 96000, 192000, 0,
]

///|
/// `av_log2` for positive values.
pub fn wavpack_log2(v : Int32) -> Int32 {
  let mut n = 0
  let mut x = v
  while x > 1 {
    x = x >> 1
    n = n + 1
  }
  n
}

///|
/// Per-channel adaptive median state (`WvChannel`).
pub(all) struct WavpackChannel {
  median : FixedArray[Int32]
}

///|
pub fn wavpack_channel_new() -> WavpackChannel {
  { median: FixedArray::make(3, 0), }
}

///|
/// `GET_MED`.
pub fn wavpack_get_med(c : WavpackChannel, n : Int32) -> Int32 {
  (c.median[n] >> 4) + 1
}

///|
/// `DEC_MED`.
pub fn wavpack_dec_med(c : WavpackChannel, n : Int32) -> Unit {
  let d = 128U >> n
  let sum = c.median[n].reinterpret_as_uint() + d - 2U
  let q = (sum / d).reinterpret_as_int()
  c.median[n] = c.median[n] - q * 2
}

///|
/// `INC_MED`.
pub fn wavpack_inc_med(c : WavpackChannel, n : Int32) -> Unit {
  let d = 128U >> n
  let sum = c.median[n].reinterpret_as_uint() + d
  let q = (sum / d).reinterpret_as_int()
  c.median[n] = c.median[n] + q * 5
}
