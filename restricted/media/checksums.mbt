///|
/// Checksum tools: MD5 (RFC 1321) and CRC-32 (IEEE 802.3, the zlib/PNG
/// polynomial). Pure MoonBit so the restricted tree needs no new package
/// imports.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
let crc32_table : FixedArray[UInt32] = FixedArray::makei(256, i => {
  let mut c = i.to_uint()
  for _j in 0..<8 {
    c = if (c & 1U) != 0U { 0xEDB88320U ^ (c >> 1) } else { c >> 1 }
  }
  c
})

///|
/// CRC-32 (IEEE) of `data`, returned as an unsigned 32-bit integer.
pub fn crc32(data : Bytes) -> UInt32 {
  let mut c = 0xffffffffU
  for b in data {
    c = crc32_table[((c ^ b.to_uint()) & 0xffU).to_int()] ^ (c >> 8)
  }
  c ^ 0xffffffffU
}

///|
/// CRC-32 (IEEE) of `data`, rendered as eight lowercase hex digits.
pub fn crc32_hex(data : Bytes) -> String {
  let hex = "0123456789abcdef"
  let v = crc32(data)
  let sb = StringBuilder()
  for i in 0..<8 {
    let shift = 28 - i * 4
    match hex.get_char(((v >> shift) & 0xfU).to_int()) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
  }
  sb.to_string()
}

///|
struct Md5State {
  mut a : UInt32
  mut b : UInt32
  mut c : UInt32
  mut d : UInt32
  buf : FixedArray[Byte]
  mut buf_len : Int
  mut total_len : Int64
}

///|
let md5_k : FixedArray[UInt32] = FixedArray::makei(64, i => {
  // floor(abs(sin(i + 1)) * 2^32), precomputed
  match i {
    0 => 0xd76aa478U
    1 => 0xe8c7b756U
    2 => 0x242070dbU
    3 => 0xc1bdceeeU
    4 => 0xf57c0fafU
    5 => 0x4787c62aU
    6 => 0xa8304613U
    7 => 0xfd469501U
    8 => 0x698098d8U
    9 => 0x8b44f7afU
    10 => 0xffff5bb1U
    11 => 0x895cd7beU
    12 => 0x6b901122U
    13 => 0xfd987193U
    14 => 0xa679438eU
    15 => 0x49b40821U
    16 => 0xf61e2562U
    17 => 0xc040b340U
    18 => 0x265e5a51U
    19 => 0xe9b6c7aaU
    20 => 0xd62f105dU
    21 => 0x02441453U
    22 => 0xd8a1e681U
    23 => 0xe7d3fbc8U
    24 => 0x21e1cde6U
    25 => 0xc33707d6U
    26 => 0xf4d50d87U
    27 => 0x455a14edU
    28 => 0xa9e3e905U
    29 => 0xfcefa3f8U
    30 => 0x676f02d9U
    31 => 0x8d2a4c8aU
    32 => 0xfffa3942U
    33 => 0x8771f681U
    34 => 0x6d9d6122U
    35 => 0xfde5380cU
    36 => 0xa4beea44U
    37 => 0x4bdecfa9U
    38 => 0xf6bb4b60U
    39 => 0xbebfbc70U
    40 => 0x289b7ec6U
    41 => 0xeaa127faU
    42 => 0xd4ef3085U
    43 => 0x04881d05U
    44 => 0xd9d4d039U
    45 => 0xe6db99e5U
    46 => 0x1fa27cf8U
    47 => 0xc4ac5665U
    48 => 0xf4292244U
    49 => 0x432aff97U
    50 => 0xab9423a7U
    51 => 0xfc93a039U
    52 => 0x655b59c3U
    53 => 0x8f0ccc92U
    54 => 0xffeff47dU
    55 => 0x85845dd1U
    56 => 0x6fa87e4fU
    57 => 0xfe2ce6e0U
    58 => 0xa3014314U
    59 => 0x4e0811a1U
    60 => 0xf7537e82U
    61 => 0xbd3af235U
    62 => 0x2ad7d2bbU
    _ => 0xeb86d391U
  }
})

///|
let md5_shift : FixedArray[Int] = FixedArray::makei(64, i => match i {
  0 => 7
  1 => 12
  2 => 17
  3 => 22
  4 => 7
  5 => 12
  6 => 17
  7 => 22
  8 => 7
  9 => 12
  10 => 17
  11 => 22
  12 => 7
  13 => 12
  14 => 17
  15 => 22
  16 => 5
  17 => 9
  18 => 14
  19 => 20
  20 => 5
  21 => 9
  22 => 14
  23 => 20
  24 => 5
  25 => 9
  26 => 14
  27 => 20
  28 => 5
  29 => 9
  30 => 14
  31 => 20
  32 => 4
  33 => 11
  34 => 16
  35 => 23
  36 => 4
  37 => 11
  38 => 16
  39 => 23
  40 => 4
  41 => 11
  42 => 16
  43 => 23
  44 => 4
  45 => 11
  46 => 16
  47 => 23
  48 => 6
  49 => 10
  50 => 15
  51 => 21
  52 => 6
  53 => 10
  54 => 15
  55 => 21
  56 => 6
  57 => 10
  58 => 15
  59 => 21
  60 => 6
  61 => 10
  62 => 15
  _ => 21
})

///|
fn md5_new() -> Md5State {
  {
    a: 0x67452301U,
    b: 0xefcdab89U,
    c: 0x98badcfeU,
    d: 0x10325476U,
    buf: FixedArray::make(64, b'\x00'),
    buf_len: 0,
    total_len: 0L,
  }
}

///|
fn md5_rotate(x : UInt32, n : Int) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
fn md5_block(st : Md5State, block : FixedArray[Byte]) -> Unit {
  let m : FixedArray[UInt32] = FixedArray::make(16, 0U)
  for i in 0..<16 {
    m[i] = block[i * 4].to_uint() |
      (block[i * 4 + 1].to_uint() << 8) |
      (block[i * 4 + 2].to_uint() << 16) |
      (block[i * 4 + 3].to_uint() << 24)
  }
  let mut a = st.a
  let mut b = st.b
  let mut c = st.c
  let mut d = st.d
  for i in 0..<64 {
    let (f, g) = if i < 16 {
      ((b & c) | ((0xffffffffU - b) & d), i)
    } else if i < 32 {
      ((d & b) | ((0xffffffffU - d) & c), (5 * i + 1) % 16)
    } else if i < 48 {
      (b ^ c ^ d, (3 * i + 5) % 16)
    } else {
      (c ^ (b | (0xffffffffU - d)), (7 * i) % 16)
    }
    let tmp = d
    d = c
    c = b
    let sum = a + f + m[g] + md5_k[i]
    b = b + md5_rotate(sum, md5_shift[i])
    a = tmp
  }
  st.a = st.a + a
  st.b = st.b + b
  st.c = st.c + c
  st.d = st.d + d
}

///|
fn md5_update(st : Md5State, data : Bytes) -> Unit {
  st.total_len += data.length().to_int64()
  let mut pos = 0
  if st.buf_len > 0 {
    let take = 64 - st.buf_len
    let take = if take > data.length() { data.length() } else { take }
    for i in 0..<take {
      st.buf[st.buf_len + i] = data[i]
    }
    st.buf_len += take
    pos = take
    if st.buf_len == 64 {
      md5_block(st, st.buf)
      st.buf_len = 0
    }
  }
  while pos + 64 <= data.length() {
    let block : FixedArray[Byte] = FixedArray::make(64, b'\x00')
    for i in 0..<64 {
      block[i] = data[pos + i]
    }
    md5_block(st, block)
    pos += 64
  }
  let rest = data.length() - pos
  for i in 0..<rest {
    st.buf[st.buf_len + i] = data[pos + i]
  }
  st.buf_len += rest
}

///|
fn md5_finish(st : Md5State) -> FixedArray[Byte] {
  let bits = st.total_len * 8L
  // 0x80 then zeros, then the 64-bit little-endian bit length.
  let pad_len = if st.buf_len < 56 { 56 - st.buf_len } else { 120 - st.buf_len }
  let tail : FixedArray[Byte] = FixedArray::make(pad_len + 8, b'\x00')
  tail[0] = b'\x80'
  for i in 0..<8 {
    tail[pad_len + i] = ((bits >> (8 * i)) & 0xffL).to_byte()
  }
  let padded = Bytes::makei(st.buf_len + pad_len + 8, i => if i < st.buf_len {
    st.buf[i]
  } else {
    tail[i - st.buf_len]
  })
  let mut pos = 0
  while pos + 64 <= padded.length() {
    let block : FixedArray[Byte] = FixedArray::make(64, b'\x00')
    for i in 0..<64 {
      block[i] = padded[pos + i]
    }
    md5_block(st, block)
    pos += 64
  }
  let digest : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  let words : Array[UInt32] = [st.a, st.b, st.c, st.d]
  for i in 0..<4 {
    let word = words[i]
    for j in 0..<4 {
      digest[i * 4 + j] = ((word >> (8 * j)) & 0xffU).to_byte()
    }
  }
  digest
}

///|
/// MD5 of `data`, rendered as 32 lowercase hex digits (RFC 1321).
pub fn md5_hex(data : Bytes) -> String {
  let st = md5_new()
  md5_update(st, data)
  let digest = md5_finish(st)
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for b in digest {
    match hex.get_char((b.to_int() >> 4) & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
    match hex.get_char(b.to_int() & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
  }
  sb.to_string()
}
