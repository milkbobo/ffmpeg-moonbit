// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// G.711 A-law / µ-law decoders, ported from the `alaw2linear` /
/// `ulaw2linear` helpers in FFmpeg's `libavcodec/pcm_tablegen.h`.
/// Copyright (c) 2010 Reimar Döffinger <Reimar.Doeffinger@gmx.de>
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Convert a byte stream of A-law to signed 16-bit PCM.
pub fn pcm_alaw_decode(data : Bytes) -> Array[Int32] {
  let out : Array[Int32] = []
  for byte in data {
    out.push(@shared.g711_alaw_to_linear(byte.to_int()))
  }
  out
}

///|
/// Convert a byte stream of µ-law to signed 16-bit PCM.
pub fn pcm_mulaw_decode(data : Bytes) -> Array[Int32] {
  let out : Array[Int32] = []
  for byte in data {
    out.push(@shared.g711_ulaw_to_linear(byte.to_int()))
  }
  out
}
