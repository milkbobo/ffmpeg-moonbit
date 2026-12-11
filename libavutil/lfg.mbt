// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavutil/lfg.c / lfg.h.
// Copyright (c) 2008 Michael Niedermayer
// MoonBit port by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The lagged Fibonacci generator context: 64 state words and the rolling
/// index.
pub struct AVLFG {
  mut index : UInt32
  state : FixedArray[UInt32]
}

///|
/// A zeroed generator, ready for `av_lfg_init`.
pub fn av_lfg_new() -> AVLFG {
  { index: 0U, state: FixedArray::make(64, 0U) }
}

///|
/// Initialize the state table: for every 4-word slot from index 8 on, hash
/// the seed and the slot number through MD5 and read the digest back as
/// little-endian words.
pub fn av_lfg_init(c : AVLFG, seed : UInt32) -> Unit {
  let tmp : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  let mut i = 8
  while i < 64 {
    tmp[0] = (seed & 0xFFU).to_byte()
    tmp[1] = ((seed >> 8) & 0xFFU).to_byte()
    tmp[2] = ((seed >> 16) & 0xFFU).to_byte()
    tmp[3] = ((seed >> 24) & 0xFFU).to_byte()
    tmp[4] = i.to_byte()
    av_md5_sum(tmp, Bytes::from_array(tmp[:]), 16)
    c.state[i] = lfg_rl32(tmp, 0)
    c.state[i + 1] = lfg_rl32(tmp, 4)
    c.state[i + 2] = lfg_rl32(tmp, 8)
    c.state[i + 3] = lfg_rl32(tmp, 12)
    i += 4
  }
  c.index = 0
}

///|
/// The next 32-bit number: a Fibonacci sum of the entries 24 and 55 steps
/// behind the rolling index.
pub fn av_lfg_get(c : AVLFG) -> UInt32 {
  let a = c.state[((c.index - 24U) & 63U).reinterpret_as_int()] +
    c.state[((c.index - 55U) & 63U).reinterpret_as_int()]
  c.state[(c.index & 63U).reinterpret_as_int()] = a
  c.index += 1U
  a
}

///|
fn lfg_rl32(src : FixedArray[Byte], off : Int) -> UInt32 {
  src[off].to_uint() |
  (src[off + 1].to_uint() << 8) |
  (src[off + 2].to_uint() << 16) |
  (src[off + 3].to_uint() << 24)
}
