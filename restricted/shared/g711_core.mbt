// Moved to the restricted shared package on 2026-12-08.
///|
/// G.711 A-law / µ-law conversion primitives, ported from `alaw2linear` /
/// `ulaw2linear` in FFmpeg's `libavcodec/pcm_tablegen.h`.
/// Copyright (c) 2010 Reimar Döffinger <Reimar.Doeffinger@gmx.de>
/// Shared by both `audio_decode` and `audio_encode` so the two directions
/// remain mutually independent.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// `alaw2linear`: A-law byte to signed 16-bit PCM.
pub fn g711_alaw_to_linear(byte : Int32) -> Int32 {
  let a = byte ^ 0x55
  let quant = a & 0x0F
  let seg = (a & 0x70) >> 4
  let t = if seg != 0 {
    (quant + quant + 1 + 32) << (seg + 2)
  } else {
    (quant + quant + 1) << 3
  }
  if (a & 0x80) != 0 {
    t
  } else {
    -t
  }
}

///|
/// `ulaw2linear`: µ-law byte to signed 16-bit PCM.
pub fn g711_ulaw_to_linear(byte : Int32) -> Int32 {
  let u = (byte ^ 0xFF) & 0xFF
  let mut t = ((u & 0x0F) << 3) + 0x84
  t = t << ((u & 0x70) >> 4)
  if (u & 0x80) != 0 {
    0x84 - t
  } else {
    t - 0x84
  }
}
