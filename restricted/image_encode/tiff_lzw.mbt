///|
/// The strip coders of the TIFF encoder: the LZW encoder of `lzwenc.c`, the
/// RLE of `rle.c` as PackBits, and the YCbCr line layout of `tiffenc.c`.
/// Copyright (c) 2007 Bartlomiej Wolowiec
/// Copyright (c) 2007 Bobby Bingham
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Moved to the restricted encoder package on 2026-12-08.

///|
/// `ff_rle_count_pixels`: the length of the run of equal (or unequal) bytes
/// at `start`, at most 127.
fn tiff_rle_count(src : Bytes, start : Int, len : Int, same : Bool) -> Int {
  let limit = if len < 127 { len } else { 127 }
  let mut count = 1
  let mut pos = start + 1
  while count < limit {
    let equal = src[pos - 1] == src[pos]
    if same != equal {
      if !same {
        // 0 1 1 0 is shorter as one raw block: go on
        if count + 1 < limit && src[pos] != src[pos + 1] {
          pos = pos + 1
          count = count + 1
          continue
        }
        // leave all the equal bytes to the run that follows
        count = count - 1
      }
      break
    }
    pos = pos + 1
    count = count + 1
  }
  count
}

///|
/// `ff_rle_encode` with the arguments of the TIFF encoder: PackBits, a run
/// of `n` bytes at `from` of `src`, appended to `out`.
fn tiff_packbits(out : Array[Byte], src : Bytes, from : Int, n : Int) -> Unit {
  let mut x = 0
  let mut at = from
  while x < n {
    let mut count = tiff_rle_count(src, at, n - x, true)
    if count > 1 {
      out.push((257 - count).to_byte())
      out.push(src[at])
    } else {
      count = tiff_rle_count(src, at, n - x, false)
      out.push((count - 1).to_byte())
      for k in 0..<count {
        out.push(src[at + k])
      }
    }
    x = x + count
    at = at + count
  }
}

///|
/// The LZW encoder of `lzwenc.c` in TIFF mode: a hash table of (prefix,
/// suffix) pairs, codes of 9 up to 12 bits written most significant bit first.
priv struct TiffLzwEnc {
  out : Array[Byte]
  hash_prefix : Array[Int]
  code : Array[Int]
  suffix : Array[Byte]
  mut tabsize : Int
  mut bits : Int
  mut bitbuf : Int
  mut bitcnt : Int
  mut output_bytes : Int
  mut last_code : Int
}

///|
const LZW_HASH_SIZE : Int = 16411

///|
fn tiff_lzw_hash(head : Int, add : Int) -> Int {
  let mut h = head ^ (add << 6)
  if h >= LZW_HASH_SIZE {
    h = h - LZW_HASH_SIZE
  }
  h
}

///|
fn TiffLzwEnc::write_code(self : TiffLzwEnc, c : Int) -> Unit {
  self.bitbuf = (self.bitbuf << self.bits) | c
  self.bitcnt = self.bitcnt + self.bits
  while self.bitcnt >= 8 {
    self.bitcnt = self.bitcnt - 8
    self.out.push(((self.bitbuf >> self.bitcnt) & 0xFF).to_byte())
  }
  self.bitbuf = self.bitbuf & ((1 << self.bitcnt) - 1)
}

///|
fn TiffLzwEnc::written(self : TiffLzwEnc) -> Int {
  let n = self.out.length() - self.output_bytes
  self.output_bytes = self.output_bytes + n
  n
}

///|
/// `findCode`: the slot of the pair, or the free slot it goes into.
fn TiffLzwEnc::find_code(self : TiffLzwEnc, c : Byte, hash_prefix : Int) -> Int {
  let head = if hash_prefix > 0 { hash_prefix } else { 0 }
  let mut h = tiff_lzw_hash(head, c.to_int())
  let offset = if h != 0 { LZW_HASH_SIZE - h } else { 1 }
  while self.hash_prefix[h] != -2 {
    if self.suffix[h] == c && self.hash_prefix[h] == hash_prefix {
      return h
    }
    h = h - offset
    if h < 0 {
      h = h + LZW_HASH_SIZE
    }
  }
  h
}

///|
fn TiffLzwEnc::clear_table(self : TiffLzwEnc) -> Unit {
  self.write_code(256)
  self.bits = 9
  for i in 0..<LZW_HASH_SIZE {
    self.hash_prefix[i] = -2
  }
  for i in 0..<256 {
    let h = tiff_lzw_hash(0, i)
    self.code[h] = i
    self.suffix[h] = i.to_byte()
    self.hash_prefix[h] = -1
  }
  self.tabsize = 258
}

///|
/// `ff_lzw_encode`: `n` bytes at `from` of `src`; gives the bytes written.
fn TiffLzwEnc::encode(self : TiffLzwEnc, src : Bytes, from : Int, n : Int) -> Int {
  if self.last_code == -1 {
    self.clear_table()
  }
  for i in 0..<n {
    let c = src[from + i]
    let mut slot = self.find_code(c, self.last_code)
    if self.hash_prefix[slot] == -2 {
      self.write_code(self.last_code)
      self.code[slot] = self.tabsize
      self.suffix[slot] = c
      self.hash_prefix[slot] = self.last_code
      self.tabsize = self.tabsize + 1
      if self.tabsize >= (1 << self.bits) {
        self.bits = self.bits + 1
      }
      slot = tiff_lzw_hash(0, c.to_int())
    }
    self.last_code = self.code[slot]
    if self.tabsize >= 4095 {
      self.clear_table()
    }
  }
  self.written()
}

///|
/// `ff_lzw_encode_flush`: the pending code, the end code and the last bits.
fn TiffLzwEnc::flush(self : TiffLzwEnc) -> Int {
  if self.last_code != -1 {
    self.write_code(self.last_code)
  }
  self.write_code(257)
  // the bits left in the buffer are padded with zeros
  if self.bitcnt > 0 {
    self.out.push(((self.bitbuf << (8 - self.bitcnt)) & 0xFF).to_byte())
  }
  self.bitbuf = 0
  self.bitcnt = 0
  self.last_code = -1
  self.written()
}

///|
/// `ff_lzw_encode_init` for the next strip over the same output buffer.
fn TiffLzwEnc::reset(self : TiffLzwEnc) -> Unit {
  self.tabsize = 258
  self.bits = 9
  self.bitbuf = 0
  self.bitcnt = 0
  // the bytes before this strip belong to the file, not to the code stream
  self.output_bytes = self.out.length()
  self.last_code = -1
}

///|
/// A new encoder state over the output buffer.
fn tiff_lzw_enc(out : Array[Byte]) -> TiffLzwEnc {
  {
    out,
    hash_prefix: Array::make(LZW_HASH_SIZE, 0),
    code: Array::make(LZW_HASH_SIZE, 0),
    suffix: Array::make(LZW_HASH_SIZE, b'\x00'),
    tabsize: 258,
    bits: 9,
    bitbuf: 0,
    bitcnt: 0,
    output_bytes: 0,
    last_code: -1,
  }
}
