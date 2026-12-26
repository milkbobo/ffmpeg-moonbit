// Moved to the restricted format_shared package on 2026-12-08.
///|
/// Small pure container helpers shared across decode and encode format packages.

///|
/// `av_rescale(a, b, c)` (round to nearest, half away from zero) for positive b, c.
///
/// Copyright (c) 2005-2012 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2003 Fabrice Bellard
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn fmt_rescale(a : Int64, b : Int64, c : Int64) -> Int64 {
  if c <= 0L { return 0L }
  let r = c / 2L
  if a >= 0L { (a * b + r) / c } else { -((-a * b + r) / c) }
}

///|
/// `ff_id3v2_match` at a byte offset. */
pub fn probe_id3v2_match_at(buf : Bytes, off : Int32) -> Bool {
  if buf.length() - off < 10 {
    return false
  }
  pb_match(buf, off, "ID3") &&
  pb_u8(buf, off + 3) != 0xFFU &&
  pb_u8(buf, off + 4) != 0xFFU &&
  (pb_u8(buf, off + 6) & 0x80U) == 0U &&
  (pb_u8(buf, off + 7) & 0x80U) == 0U &&
  (pb_u8(buf, off + 8) & 0x80U) == 0U &&
  (pb_u8(buf, off + 9) & 0x80U) == 0U
}


///|
/// `ff_id3v2_tag_len` at a byte offset. */
pub fn probe_id3v2_tag_len_at(buf : Bytes, off : Int32) -> Int32 {
  if buf.length() - off < 10 {
    return 0
  }
  let mut len = ((pb_u8(buf, off + 6).reinterpret_as_int() & 0x7F) << 21) +
    ((pb_u8(buf, off + 7).reinterpret_as_int() & 0x7F) << 14) +
    ((pb_u8(buf, off + 8).reinterpret_as_int() & 0x7F) << 7) +
    (pb_u8(buf, off + 9).reinterpret_as_int() & 0x7F) +
    10
  if (pb_u8(buf, off + 5).reinterpret_as_int() & 0x10) != 0 {
    len = len + 10
  }
  len
}


///|
pub fn aiff_mux_u16be(dst : Array[Byte], v : Int32) -> Unit {
  dst.push(((v >> 8) & 0xFF).to_byte())
  dst.push((v & 0xFF).to_byte())
}


///|
pub fn aiff_mux_u32be(dst : Array[Byte], v : UInt32) -> Unit {
  dst.push(((v >> 24) & 0xFFU).to_byte())
  dst.push(((v >> 16) & 0xFFU).to_byte())
  dst.push(((v >> 8) & 0xFFU).to_byte())
  dst.push((v & 0xFFU).to_byte())
}


///|
pub fn aiff_mux_tag(dst : Array[Byte], tag : String) -> Unit {
  for c in tag {
    dst.push(c.to_int().to_byte())
  }
}


///|
/// Bytes → MoonBit string, lenient UTF-8 (U+FFFD on malformed input). */
pub fn mkv_utf8_to_string_bytes(data : Bytes) -> String {
  let chars : Array[Char] = []
  let mut i = 0
  while i < data.length() {
    let b0 = data[i].to_int()
    let mut cp : Int32 = 0xFFFD
    let mut extra = 0
    if b0 < 0x80 {
      cp = b0
    } else if b0 >= 0xC2 && b0 < 0xE0 {
      cp = b0 & 0x1F
      extra = 1
    } else if b0 >= 0xE0 && b0 < 0xF0 {
      cp = b0 & 0x0F
      extra = 2
    } else if b0 >= 0xF0 && b0 < 0xF5 {
      cp = b0 & 0x07
      extra = 3
    }
    let mut ok = true
    if extra > 0 {
      let mut j = 0
      while j < extra && i + 1 + j < data.length() {
        let b = data[i + 1 + j].to_int()
        if (b & 0xC0) == 0x80 {
          cp = (cp << 6) | (b & 0x3F)
        } else {
          ok = false
        }
        j = j + 1
      }
      if ok == false || j != extra {
        cp = 0xFFFD
        extra = 0
      }
    }
    if cp <= 0xFFFF {
      chars.push(cp.unsafe_to_char())
    } else {
      let v = cp - 0x10000
      chars.push((0xD800 + (v >> 10)).unsafe_to_char())
      chars.push((0xDC00 + (v & 0x3FF)).unsafe_to_char())
    }
    i = i + 1 + extra
  }
  String::from_array(chars[:])
}

