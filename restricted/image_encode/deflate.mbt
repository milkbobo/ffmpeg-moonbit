///|
/// A zlib compressor (RFC 1950 and 1951): every block is a final one with the
/// fixed Huffman code, matches come from a hash chain of three-byte prefixes.
/// The output is valid zlib data, not byte for byte what zlib writes itself.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct DeflateBits {
  out : Array[Byte]
  mut buf : Int32
  mut cnt : Int32
}

///|
/// `n` bits of `v`, least significant bit first.
fn DeflateBits::put(self : DeflateBits, n : Int32, v : Int32) -> Unit {
  self.buf = self.buf | (v << self.cnt)
  self.cnt = self.cnt + n
  while self.cnt >= 8 {
    self.out.push((self.buf & 0xFF).to_byte())
    self.buf = self.buf >> 8
    self.cnt = self.cnt - 8
  }
}

///|
/// A Huffman code, most significant bit first.
fn DeflateBits::put_code(self : DeflateBits, code : Int32, n : Int32) -> Unit {
  let mut code = code
  let mut c = 0
  for _ in 0..<n {
    c = (c << 1) | (code & 1)
    code = code >> 1
  }
  self.put(n, c)
}

///|
fn DeflateBits::flush(self : DeflateBits) -> Unit {
  if self.cnt > 0 {
    self.out.push((self.buf & 0xFF).to_byte())
    self.buf = 0
    self.cnt = 0
  }
}

///|
/// A literal, the end of block (256) or a length code, in the fixed code.
fn DeflateBits::put_lit(self : DeflateBits, c : Int32) -> Unit {
  if c < 144 {
    self.put_code(0x30 + c, 8)
  } else if c < 256 {
    self.put_code(0x190 + c - 144, 9)
  } else if c < 280 {
    self.put_code(c - 256, 7)
  } else {
    self.put_code(0xC0 + c - 280, 8)
  }
}

///|
let deflate_len_base : Array[Int32] = [
  3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83,
  99, 115, 131, 163, 195, 227, 258,
]

///|
let deflate_len_extra : Array[Int32] = [
  0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5,
  5, 0,
]

///|
let deflate_dist_base : Array[Int32] = [
  1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769,
  1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
]

///|
let deflate_dist_extra : Array[Int32] = [
  0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11,
  12, 12, 13, 13,
]

///|
/// The longest code whose base value is not greater than `v`.
fn deflate_code_of(base : Array[Int32], v : Int32) -> Int32 {
  let mut i = base.length() - 1
  while base[i] > v {
    i = i - 1
  }
  i
}

///|
/// Compress `data` into a zlib stream. `chains` bounds the search of every
/// position (0 to 256); the result always inflates back to `data`.
pub fn av_zlib_compress(data : Bytes, chains~ : Int32 = 128) -> Bytes {
  let out : Array[Byte] = [0x78, 0x9C]
  let bits : DeflateBits = { out, buf: 0, cnt: 0, }
  // one final block with the fixed code
  bits.put(1, 1)
  bits.put(2, 1)
  let n = data.length()
  let head = Array::make(32768, -1)
  let prev = Array::make(32768, -1)
  let mut i = 0
  while i < n {
    let limit = if n - i < 258 { n - i } else { 258 }
    let mut best = 0
    let mut best_dist = 0
    if limit >= 3 {
      let h = (
          (data[i].to_int() << 10) ^
          (data[i + 1].to_int() << 5) ^
          data[i + 2].to_int()
        ) &
        0x7FFF
      let mut cand = head[h]
      let mut tries = if chains < 256 { chains } else { 256 }
      while cand >= 0 && tries > 0 && i - cand <= 32768 {
        let dist = i - cand
        let mut len = 0
        // a match may overlap its own start: the decoder copies byte by byte
        while len < limit && data[cand + len] == data[i + len] {
          len = len + 1
        }
        if len > best {
          best = len
          best_dist = dist
          if len == limit {
            break
          }
        }
        cand = prev[cand & 0x7FFF]
        tries = tries - 1
      }
    }
    if best >= 3 {
      let lc = deflate_code_of(deflate_len_base, best)
      bits.put_lit(257 + lc)
      bits.put(deflate_len_extra[lc], best - deflate_len_base[lc])
      let dc = deflate_code_of(deflate_dist_base, best_dist)
      bits.put_code(dc, 5)
      bits.put(deflate_dist_extra[dc], best_dist - deflate_dist_base[dc])
    } else {
      best = 1
      bits.put_lit(data[i].to_int())
    }
    // every position of the match enters the hash chain
    for p in i..<(i + best) {
      if p + 2 < n {
        let h = (
            (data[p].to_int() << 10) ^
            (data[p + 1].to_int() << 5) ^
            data[p + 2].to_int()
          ) &
          0x7FFF
        prev[p & 0x7FFF] = head[h]
        head[h] = p
      }
    }
    i = i + best
  }
  bits.put_lit(256)
  bits.flush()
  let adler = inflate_adler32(data)
  out.push(((adler >> 24) & 0xFF).to_byte())
  out.push(((adler >> 16) & 0xFF).to_byte())
  out.push(((adler >> 8) & 0xFF).to_byte())
  out.push((adler & 0xFF).to_byte())
  Bytes::from_array(out)
}
