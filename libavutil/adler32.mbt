///|
/// MoonBit port of FFmpeg 9.0.3 `libavutil/adler32.c`.
///
/// Original is a modified version of zlib's adler32.c by Mark Adler as shipped
/// with FFmpeg. Copyright (C) 1995 Mark Adler.
///
/// This software is provided 'as-is', without any express or implied warranty.
/// In no event will the authors be held liable for any damages arising from the
/// use of this software.
///
/// Permission is granted to anyone to use this software for any purpose,
/// including commercial applications, and to alter it and redistribute it
/// freely, subject to the following restrictions:
///
/// 1. The origin of this software must not be misrepresented; you must not claim
///    that you wrote the original software. If you use this software in a
///    product, an acknowledgment in the product documentation would be
///    appreciated but is not required.
/// 2. Altered source versions must be plainly marked as such, and must not be
///    misrepresented as being the original software.
/// 3. This notice may not be removed or altered from any source distribution.
///
/// Modified for MoonBit on 2026-12-04.
///
/// The 64-bit interleaved fast path ("HAVE_FAST_64BIT ...") is a speed
/// optimisation; the portable `DO4` loop that FFmpeg uses otherwise produces
/// the same checksum and is what this port implements.

///|
/// Largest prime smaller than 65536, `BASE` in libavutil/adler32.c. */
let adler_base : UInt64 = 65521

///|
/// `DO1`: consume one byte, updating s1 and s2. */
fn adler_do1(s1 : UInt64, s2 : UInt64, b : Byte) -> (UInt64, UInt64) {
  let s1 = s1 + b.to_uint64()
  (s1, s2 + s1)
}

///|
/// `av_adler32_update`: Adler-32 checksum of `buf[0..len)`, continuing from
/// `adler`. Pass `1` as the initial value for a fresh checksum.
#cfg(any(target="native", target="wasm"))
pub fn av_adler32_update(adler : UInt32, buf : Bytes, len : Int32) -> UInt32 {
  av_adler32_update_v128(adler, buf, len)
}

///|
#cfg(not(any(target="native", target="wasm")))
pub fn av_adler32_update(adler : UInt32, buf : Bytes, len : Int32) -> UInt32 {
  let mut s1 : UInt64 = (adler & 0xFFFF).to_uint64()
  let mut s2 : UInt64 = (adler >> 16).to_uint64()
  let mut remaining = len
  let mut p = 0
  while remaining > 0 {
    while remaining > 4 && s2 < 2147483648 {
      // DO4
      let (a1, b1) = adler_do1(s1, s2, buf[p])
      let (a2, b2) = adler_do1(a1, b1, buf[p + 1])
      let (a3, b3) = adler_do1(a2, b2, buf[p + 2])
      let (a4, b4) = adler_do1(a3, b3, buf[p + 3])
      s1 = a4
      s2 = b4
      p = p + 4
      remaining = remaining - 4
    }
    let (a, b) = adler_do1(s1, s2, buf[p])
    s1 = a
    s2 = b
    p = p + 1
    remaining = remaining - 1
    s1 = s1 % adler_base
    s2 = s2 % adler_base
  }
  ((s2 << 16) | s1).to_uint()
}
