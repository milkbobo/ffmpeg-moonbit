// Moved to the restricted shared package on 2026-12-08 (decoder only, for
// the whitebox tests of the restricted audio decoders). This is the single
// decoder source: the root `libavutil/base64.mbt` facade re-exports it and
// keeps only the encoder, sharing the alphabet table below.

///|
/// MoonBit port of FFmpeg 9.0.3 `libavutil/base64.c` / `base64.h` (decode
/// path). Original FFmpeg code is LGPL-2.1-or-later, Copyright (c) 2006
/// Ryan Martell. This port keeps the same license.

///|
/// Base64 alphabet, the `b64` table in libavutil/base64.c. */
pub let b64_alphabet : Bytes = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
/// Decode table equivalent to `map2` in libavutil/base64.c: `0..63` for
/// alphabet characters, `0xFE` for `'='`, `0xFF` for everything else.
fn b64_map() -> FixedArray[Int32] {
  let map : FixedArray[Int32] = FixedArray::make(256, 0xFF)
  for k = 0; k < 64; k = k + 1 {
    map[b64_alphabet[k].to_uint().reinterpret_as_int()] = k
  }
  map[b'='.to_uint().reinterpret_as_int()] = 0xFE
  map
}

///|
/// `av_base64_decode`: decode a base64 string into at most `out_size` bytes,
/// mirroring the C `out_size` truncation. Invalid input yields `Err`.
pub fn av_base64_decode(
  in_str : Bytes,
  out_size : Int32,
) -> Result[Bytes, String] {
  let map = b64_map()
  let n = in_str.length()
  let decoded : Array[Byte] = []
  let mut i = 0
  let mut done = false
  while i + 4 <= n && !done {
    let c0 = map[in_str[i].to_uint().reinterpret_as_int()]
    let c1 = map[in_str[i + 1].to_uint().reinterpret_as_int()]
    let c2 = map[in_str[i + 2].to_uint().reinterpret_as_int()]
    let c3 = map[in_str[i + 3].to_uint().reinterpret_as_int()]
    if (c0 & 0x80) != 0 || (c1 & 0x80) != 0 {
      return Err("invalid base64")
    }
    if (c2 & 0x80) != 0 {
      // Two data characters followed by "=="; must terminate the input.
      if c2 != 0xFE || c3 != 0xFE || i + 4 != n {
        return Err("invalid base64")
      }
      let bits = (c0 << 18) | (c1 << 12)
      decoded.push((bits >> 16).to_byte())
      done = true
    } else if (c3 & 0x80) != 0 {
      // Three data characters followed by a single "="; must terminate.
      if c3 != 0xFE || i + 4 != n {
        return Err("invalid base64")
      }
      let bits = (c0 << 18) | (c1 << 12) | (c2 << 6)
      decoded.push((bits >> 16).to_byte())
      decoded.push(((bits >> 8) & 0xFF).to_byte())
      done = true
    } else {
      let bits = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3
      decoded.push((bits >> 16).to_byte())
      decoded.push(((bits >> 8) & 0xFF).to_byte())
      decoded.push((bits & 0xFF).to_byte())
    }
    i = i + 4
  }
  if !done && i != n {
    return Err("invalid base64")
  }
  let total = decoded.length()
  let keep = if out_size < 0 {
    0
  } else if out_size < total {
    out_size
  } else {
    total
  }
  let out : FixedArray[Byte] = FixedArray::make(keep, b'\x00')
  for k = 0; k < keep; k = k + 1 {
    out[k] = decoded[k]
  }
  Ok(Bytes::from_array(out[:]))
}
