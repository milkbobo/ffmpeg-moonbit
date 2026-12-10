///|
/// MoonBit port of FFmpeg 9.0.3 `libavutil/crc.c` / `crc.h`.
///
/// Original FFmpeg code is LGPL-2.1-or-later, Copyright (c) 2006
/// Michael Niedermayer <michaelni@gmx.at>. This port keeps the same license.
/// Distributed without warranty, including implied merchantability or fitness
/// for a particular purpose. See LICENSE.md.
/// The table builder and CRC update loop moved to the common MoonBit package
/// on 2026-12-08.
///
/// The 1024-entry (4-way) table used by the C fast path is a pure speed
/// optimisation and is omitted here: the 257-entry table plus the byte-at-a-time
/// loop yields identical CRC values. `av_crc_init` therefore always produces a
/// 257-entry table whose element 256 carries the same `1` sentinel that the C
/// hardcoded tables contain.

///|
/// `av_bswap32`: byte-swap a 32-bit value. */
fn crc_bswap32(x : UInt32) -> UInt32 {
  (x >> 24) | ((x >> 8) & 0xFF00) | ((x << 8) & 0xFF0000) | (x << 24)
}

///|
/// `av_crc_init`: build a 257-entry CRC lookup table.
/// Returns `Err` for out-of-range parameters, mirroring `AVERROR(EINVAL)`.
pub fn av_crc_init(
  le : Bool,
  bits : Int32,
  poly : UInt32,
) -> Result[FixedArray[UInt32], String] {
  let one : UInt64 = 1
  if bits < 8 || bits > 32 || poly.to_uint64() >= one << bits {
    return Err("EINVAL")
  }
  let ctx : FixedArray[UInt32] = FixedArray::make(257, 0)
  for i = 0; i < 256; i = i + 1 {
    if le {
      let mut c : UInt32 = i.reinterpret_as_uint()
      for j = 0; j < 8; j = j + 1 {
        let mask : UInt32 = if (c & 1) != 0 { 0xFFFFFFFF } else { 0 }
        c = (c >> 1) ^ (poly & mask)
      }
      ctx[i] = c
    } else {
      let mut c : UInt32 = i.reinterpret_as_uint() << 24
      for j = 0; j < 8; j = j + 1 {
        let mask : UInt32 = if c.reinterpret_as_int() < 0 {
          0xFFFFFFFF
        } else {
          0
        }
        c = (c << 1) ^ ((poly << (32 - bits)) & mask)
      }
      ctx[i] = crc_bswap32(c)
    }
  }
  ctx[256] = 1
  Ok(ctx)
}

///|
/// `av_crc`: update `crc` with `buffer`, byte at a time.
pub fn av_crc(ctx : FixedArray[UInt32], crc : UInt32, buffer : Bytes) -> UInt32 {
  let mut crc = crc
  for i = 0; i < buffer.length(); i = i + 1 {
    let idx = (crc ^ buffer[i].to_uint()) & 0xFF
    crc = ctx[idx.reinterpret_as_int()] ^ (crc >> 8)
  }
  crc
}
