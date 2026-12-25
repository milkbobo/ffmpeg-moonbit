///|
/// MoonBit port of the HuffYUV decoder from FFmpeg 9.0.3
/// `libavcodec/huffyuvdec.c`, `libavcodec/huffyuv.c`, `libavcodec/huffyuvdsp.c`
/// and `libavcodec/lossless_videodsp.c` (LGPL-2.1-or-later).
/// Copyright (c) 2002-2014 Michael Niedermayer. This port keeps the same license.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Canonical Huffman tables, RLE code-length tables and the legacy fixed
/// tables of HuffYUV (`HFYU`) and FFmpeg HuffYUV (`FFVH`). FFmpeg's joint VLC
/// lookup tables only speed up pairs of symbols; the bitstream stores the
/// individual codes back to back, so this port decodes them one by one.
fn hy_classic_shift_luma() -> FixedArray[Int32] {
  [
    34, 36, 35, 69, 135, 232, 9, 16, 10, 24, 11, 23, 12, 16, 13, 10, 14, 8, 15, 8,
    16, 8, 17, 20, 16, 10, 207, 206, 205, 236, 11, 8, 10, 21, 9, 23, 8, 8, 199, 70,
    69, 68,
  ]
}

///|
fn hy_classic_shift_chroma() -> FixedArray[Int32] {
  [
    66, 36, 37, 38, 39, 40, 41, 75, 76, 77, 110, 239, 144, 81, 82, 83, 84, 85, 118,
    183, 56, 57, 88, 89, 56, 89, 154, 57, 58, 57, 26, 141, 57, 56, 58, 57, 58, 57,
    184, 119, 214, 245, 116, 83, 82, 49, 80, 79, 78, 77, 44, 75, 41, 40, 39, 38,
    37, 36, 34,
  ]
}

///|
fn hy_classic_add_luma() -> FixedArray[Int32] {
  [
    3, 9, 5, 12, 10, 35, 32, 29, 27, 50, 48, 45, 44, 41, 39, 37, 73, 70, 68, 65,
    64, 61, 58, 56, 53, 50, 49, 46, 44, 41, 38, 36, 68, 65, 63, 61, 58, 55, 53, 51,
    48, 46, 45, 43, 41, 39, 38, 36, 35, 33, 32, 30, 29, 27, 26, 25, 48, 47, 46, 44,
    43, 41, 40, 39, 37, 36, 35, 34, 32, 31, 30, 28, 27, 26, 24, 23, 22, 20, 19, 37,
    35, 34, 33, 31, 30, 29, 27, 26, 24, 23, 21, 20, 18, 17, 15, 29, 27, 26, 24, 22,
    21, 19, 17, 16, 14, 26, 25, 23, 21, 19, 18, 16, 15, 27, 25, 23, 21, 19, 17, 16,
    14, 26, 25, 23, 21, 18, 17, 14, 12, 17, 19, 13, 4, 9, 2, 11, 1, 7, 8, 0, 16,
    3, 14, 6, 12, 10, 5, 15, 18, 11, 10, 13, 15, 16, 19, 20, 22, 24, 27, 15, 18,
    20, 22, 24, 26, 14, 17, 20, 22, 24, 27, 15, 18, 20, 23, 25, 28, 16, 19, 22, 25,
    28, 32, 36, 21, 25, 29, 33, 38, 42, 45, 49, 28, 31, 34, 37, 40, 42, 44, 47, 49,
    50, 52, 54, 56, 57, 59, 60, 62, 64, 66, 67, 69, 35, 37, 39, 40, 42, 43, 45, 47,
    48, 51, 52, 54, 55, 57, 59, 60, 62, 63, 66, 67, 69, 71, 72, 38, 40, 42, 43, 46,
    47, 49, 51, 26, 28, 30, 31, 33, 34, 18, 19, 11, 13, 7, 8,
  ]
}

///|
fn hy_classic_add_chroma() -> FixedArray[Int32] {
  [
    3, 1, 2, 2, 2, 2, 3, 3, 7, 5, 7, 5, 8, 6, 11, 9, 7, 13, 11, 10, 9, 8, 7, 5, 9,
    7, 6, 4, 7, 5, 8, 7, 11, 8, 13, 11, 19, 15, 22, 23, 20, 33, 32, 28, 27, 29, 51,
    77, 43, 45, 76, 81, 46, 82, 75, 55, 56, 144, 58, 80, 60, 74, 147, 63, 143, 65,
    66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85,
    86, 87, 88, 89, 90, 91, 27, 30, 21, 22, 17, 14, 5, 6, 100, 54, 47, 50, 51, 53,
    106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 4, 117, 118, 92, 94, 121, 122,
    3, 124, 103, 2, 1, 0, 129, 130, 131, 120, 119, 126, 125, 136, 137, 138, 139,
    140, 141, 142, 134, 135, 132, 133, 104, 64, 101, 62, 57, 102, 95, 93, 59, 61,
    28, 97, 96, 52, 49, 48, 29, 32, 25, 24, 46, 23, 98, 45, 44, 43, 20, 42, 41, 19,
    18, 99, 40, 15, 39, 38, 16, 13, 12, 11, 37, 10, 9, 8, 36, 7, 128, 127, 105, 123,
    116, 35, 34, 33, 145, 31, 79, 42, 146, 78, 26, 83, 48, 49, 50, 44, 47, 26, 31,
    30, 18, 17, 19, 21, 24, 25, 13, 14, 16, 17, 18, 20, 21, 12, 14, 15, 9, 10, 6,
    9, 6, 5, 8, 6, 12, 8, 10, 7, 9, 6, 4, 6, 2, 2, 3, 3, 3, 3, 2,
  ]
}

///|
priv struct HyCursor {
  data : Bytes
  len : Int32
  mut pos : Int32
}

///|
fn HyCursor::new(data : Bytes, start : Int32) -> HyCursor {
  { data, len: data.length(), pos: start, }
}

///|
fn HyCursor::peek(self : HyCursor) -> Int32? {
  if self.pos < 0 || self.pos >= self.len {
    None
  } else {
    Some(self.data[self.pos].to_int())
  }
}

///|
fn HyCursor::get(self : HyCursor) -> Int32? {
  if self.pos < 0 || self.pos >= self.len {
    None
  } else {
    let v = self.data[self.pos].to_int()
    self.pos += 1
    Some(v)
  }
}

///|
/// `read_len_table`: unpack `n` Huffman code lengths from an RLE stream.
/// Each byte packs a 3-bit repeat count and a 5-bit length; a zero repeat
/// count is followed by one byte holding the repeat count.
fn hy_read_len_table(
  dst : FixedArray[Int32],
  n : Int32,
  cur : HyCursor,
) -> Bool {
  let mut i = 0
  while i < n {
    guard cur.peek() is Some(peek) else { return false }
    let mut repeat = peek >> 5
    guard cur.get() is Some(byte) else { return false }
    let val = byte & 0x1F
    if repeat == 0 {
      guard cur.get() is Some(extra) else { return false }
      repeat = extra
    }
    if repeat <= 0 || i + repeat > n {
      return false
    }
    for _ in 0..<repeat {
      dst[i] = val
      i += 1
    }
  }
  true
}

///|
/// `ff_huffyuv_generate_bits_table`: canonical codes from code lengths.
/// The returned codes are MSB-first bit patterns of `len[s]` bits.
fn hy_generate_bits(len : FixedArray[Int32], n : Int32) -> FixedArray[UInt64]? {
  let lens : FixedArray[UInt64] = FixedArray::make(33, 0UL)
  for i in 0..<n {
    let l = len[i]
    if l < 0 || l > 32 {
      return None
    }
    lens[l] = lens[l] + 1UL
  }
  let codes : FixedArray[UInt64] = FixedArray::make(33, 0UL)
  let mut i = 32
  while i > 0 {
    let sum = lens[i] + codes[i]
    if (sum & 1UL) != 0UL {
      return None
    }
    codes[i - 1] = sum >> 1
    i -= 1
  }
  let bits : FixedArray[UInt64] = FixedArray::make(n, 0UL)
  for s in 0..<n {
    let l = len[s]
    if l > 0 {
      bits[s] = codes[l]
      codes[l] = codes[l] + 1UL
    }
  }
  Some(bits)
}

///|
pub struct HyHuff {
  left : Array[Int32]
  right : Array[Int32]
  sym : Array[Int32]
  valid : Bool
}

///|
fn hy_huff_empty() -> HyHuff {
  { left: [], right: [], sym: [], valid: false, }
}

///|
/// Build a binary decode tree from code lengths and canonical codes.
fn hy_build_huff(
  len : FixedArray[Int32],
  bits : FixedArray[UInt64],
  n : Int32,
) -> HyHuff {
  let left : Array[Int32] = [-1]
  let right : Array[Int32] = [-1]
  let sym : Array[Int32] = [-1]
  let mut ok = true
  let mut codes_seen = 0
  for s in 0..<n {
    if !ok {
      break
    }
    let l = len[s]
    if l == 0 {
      continue
    }
    if l < 0 || l > 32 {
      ok = false
      break
    }
    let code = bits[s]
    let mut node = 0
    let mut k = 0
    let mut walk = true
    while k < l && walk {
      if sym[node] >= 0 {
        walk = false
        break
      }
      let bit = ((code >> (l - 1 - k)) & 1UL).to_int()
      let mut nxt = if bit == 0 { left[node] } else { right[node] }
      if nxt < 0 {
        nxt = sym.length()
        if bit == 0 {
          left[node] = nxt
        } else {
          right[node] = nxt
        }
        left.push(-1)
        right.push(-1)
        sym.push(-1)
      }
      node = nxt
      k += 1
    }
    if !walk || sym[node] >= 0 || left[node] >= 0 || right[node] >= 0 {
      ok = false
      break
    }
    sym[node] = s
    codes_seen += 1
  }
  if !ok || codes_seen == 0 {
    hy_huff_empty()
  } else {
    { left, right, sym, valid: true, }
  }
}

///|
/// Decode one symbol from the MSB-first reader. Invalid or truncated codes
/// return zero and increment `errors`.
fn hy_huff_decode(
  h : HyHuff,
  br : @shared.BitReader,
  errors : Ref[Int32],
) -> Int32 {
  if !h.valid {
    errors.val += 1
    return 0
  }
  let mut node = 0
  let mut steps = 0
  while h.sym[node] < 0 {
    if steps >= 32 {
      errors.val += 1
      return 0
    }
    let bit = br.read1().reinterpret_as_int()
    let nxt = if bit == 0 { h.left[node] } else { h.right[node] }
    if nxt < 0 {
      errors.val += 1
      return 0
    }
    node = nxt
    steps += 1
  }
  h.sym[node]
}

///|
/// Read `count` Huffman tables from `data[start..]` and return them with the
/// number of consumed bytes, or `None` when a table is malformed.
fn hy_read_tables(
  data : Bytes,
  start : Int32,
  count : Int32,
  vlc_n : Int32,
) -> (Array[HyHuff], Int32)? {
  let cur = HyCursor::new(data, start)
  let out : Array[HyHuff] = []
  for _ in 0..<count {
    let len = FixedArray::make(vlc_n, 0)
    if !hy_read_len_table(len, vlc_n, cur) {
      return None
    }
    guard hy_generate_bits(len, vlc_n) is Some(bits) else { return None }
    out.push(hy_build_huff(len, bits, vlc_n))
  }
  Some((out, cur.pos - start))
}

///|
fn hy_bytes_from_ints(values : FixedArray[Int32]) -> Bytes {
  let out : Array[Byte] = Array::make(values.length(), b'\x00')
  for i in 0..<values.length() {
    out[i] = values[i].to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Build the three legacy tables from the fixed classic arrays (version 0/1).
fn hy_classic_tables(bitstream_bpp : Int32) -> Array[HyHuff]? {
  let luma_len = FixedArray::make(256, 0)
  let chroma_len = FixedArray::make(256, 0)
  let cur_luma = HyCursor::new(hy_bytes_from_ints(hy_classic_shift_luma()), 0)
  let cur_chroma = HyCursor::new(
    hy_bytes_from_ints(hy_classic_shift_chroma()),
    0,
  )
  if !hy_read_len_table(luma_len, 256, cur_luma) {
    return None
  }
  if !hy_read_len_table(chroma_len, 256, cur_chroma) {
    return None
  }
  let luma_bits : FixedArray[UInt64] = FixedArray::make(256, 0UL)
  let chroma_bits : FixedArray[UInt64] = FixedArray::make(256, 0UL)
  let add_luma = hy_classic_add_luma()
  let add_chroma = hy_classic_add_chroma()
  for i in 0..<256 {
    luma_bits[i] = add_luma[i].to_uint64()
    chroma_bits[i] = add_chroma[i].to_uint64()
  }
  let len0 = luma_len
  let bits0 = luma_bits
  let len1 = if bitstream_bpp >= 24 { luma_len } else { chroma_len }
  let bits1 = if bitstream_bpp >= 24 { luma_bits } else { chroma_bits }
  let len2 = len1
  let bits2 = bits1
  // The C copies len/bits[1] into [2] after replacing table 1 for >= 24 bpp;
  // all three tables are identical for RGB classic streams.
  let first = hy_build_huff(len0, bits0, 256)
  let second = hy_build_huff(len1, bits1, 256)
  let third = hy_build_huff(len2, bits2, 256)
  Some([first, second, third])
}
