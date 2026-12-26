// Moved to patented/shared on 2026-12-08.
///|
/// AAC window sequence constants and PNS LCG PRNG shared by both
/// `patented/audio_decode` and `patented/audio_encode`, ported from FFmpeg
/// 9.0.3 `libavcodec/aac.h` (LGPL-2.1-or-later).
/// Copyright (c) 2005-2006 Oded Shimon ( ods15 ods15 dyndns org )
/// Copyright (c) 2006-2007 Maxim Gavrilov ( maxim.gavrilov gmail com )

///|
pub let aac_only_long : Int32 = 0

///|
pub let aac_long_start : Int32 = 1

///|
pub let aac_eight_short : Int32 = 2

///|
pub let aac_long_stop : Int32 = 3

///|
pub let aac_noise_pre : Int32 = 256

///|
pub let aac_noise_pre_bits : Int32 = 9

///|
pub let aac_noise_offset : Int32 = 90

///|
pub fn aac_lcg_random(prev : Int32) -> Int32 {
  (prev.reinterpret_as_uint() * 1664525U + 1013904223U).reinterpret_as_int()
}
