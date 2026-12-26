///|
/// The GIF flavour of LZW (`lzw.c` and `lzwenc.c` of libavcodec): codes of 9
/// to 12 bits packed least significant bit first, over one whole buffer.
/// Copyright (c) 2003 Fabrice Bellard
/// Copyright (c) 2006 Konstantin Shishkov
/// Copyright (c) 2007 Bartlomiej Wolowiec
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted common package on 2026-12-08.

///|
const LZW_MAXBITS : Int = 12

///|
let lzw_masks : Array[Int] = [
  0x0000, 0x0001, 0x0003, 0x0007, 0x000F, 0x001F, 0x003F, 0x007F, 0x00FF,
  0x01FF, 0x03FF, 0x07FF, 0x0FFF, 0x1FFF, 0x3FFF, 0x7FFF, 0xFFFF,
]

///|
/// The decoder state of one LZW stream (`struct LZWState`).
pub struct LzwReader {
  data : Bytes
  mut pos : Int
  mut bbits : Int
  mut bbuf : Int
  codesize : Int
  mut cursize : Int
  mut curmask : Int
  clear_code : Int
  end_code : Int
  newcodes : Int
  mut top_slot : Int
  mut slot : Int
  mut fc : Int
  mut oc : Int
  /// the bytes of the string being unwound, and how many are pending
  stack : Array[Byte]
  mut sp : Int
  suffix : Array[Byte]
  prefix : Array[Int]
  mut ended : Bool
}

///|
/// `ff_lzw_decode_init`: `csize` is the minimum code size (1 to 11).
pub fn lzw_reader_new(csize : Int, data : Bytes) -> Result[LzwReader, String] {
  if csize < 1 || csize >= LZW_MAXBITS {
    return Err("EINVAL: LZW init failed")
  }
  let cursize = csize + 1
  let stack : Array[Byte] = Array::make(1 << LZW_MAXBITS, 0)
  let clear_code = 1 << csize
  Ok({
    data,
    pos: 0,
    bbits: 0,
    bbuf: 0,
    codesize: csize,
    cursize,
    curmask: lzw_masks[cursize],
    clear_code,
    end_code: clear_code + 1,
    newcodes: clear_code + 2,
    top_slot: 1 << cursize,
    slot: clear_code + 2,
    fc: -1,
    oc: -1,
    stack,
    sp: 0,
    suffix: Array::make(1 << LZW_MAXBITS, 0),
    prefix: Array::make(1 << LZW_MAXBITS, 0),
    ended: false,
  })
}

///|
fn LzwReader::get_code(self : LzwReader) -> Int {
  let n = self.data.length()
  if self.bbits < self.cursize && self.pos >= n {
    return self.end_code
  }
  // a byte past the end of the data reads as zero
  while self.bbits < self.cursize {
    let b = if self.pos < n { self.data[self.pos].to_int() } else { 0 }
    self.pos = self.pos + 1
    self.bbuf = self.bbuf | (b << self.bbits)
    self.bbits = self.bbits + 8
  }
  let c = self.bbuf
  self.bbuf = self.bbuf >> self.cursize
  self.bbits = self.bbits - self.cursize
  c & self.curmask
}

///|
/// `ff_lzw_decode`: up to `len` bytes of the picture. Fewer come back when
/// the stream ends first.
pub fn LzwReader::read(self : LzwReader, len : Int) -> Bytes {
  if self.ended {
    return b""
  }
  let out : Array[Byte] = []
  while out.length() < len {
    // the pending string first, last byte first
    while self.sp > 0 {
      self.sp = self.sp - 1
      out.push(self.stack[self.sp])
      if out.length() == len {
        return Bytes::from_array(out)
      }
    }
    let c = self.get_code()
    if c == self.end_code {
      self.ended = true
      return Bytes::from_array(out)
    } else if c == self.clear_code {
      self.cursize = self.codesize + 1
      self.curmask = lzw_masks[self.cursize]
      self.slot = self.newcodes
      self.top_slot = 1 << self.cursize
      self.fc = -1
      self.oc = -1
    } else {
      let mut code = c
      if code == self.slot && self.fc >= 0 {
        self.stack[self.sp] = self.fc.to_byte()
        self.sp = self.sp + 1
        code = self.oc
      } else if code >= self.slot {
        self.ended = true
        return Bytes::from_array(out)
      }
      while code >= self.newcodes {
        self.stack[self.sp] = self.suffix[code]
        self.sp = self.sp + 1
        code = self.prefix[code]
      }
      self.stack[self.sp] = code.to_byte()
      self.sp = self.sp + 1
      if self.slot < self.top_slot && self.oc >= 0 {
        self.suffix[self.slot] = code.to_byte()
        self.prefix[self.slot] = self.oc
        self.slot = self.slot + 1
      }
      self.fc = code
      self.oc = c
      // (GIF has no extra slot)
      if self.slot >= self.top_slot {
        if self.cursize < LZW_MAXBITS {
          self.top_slot = self.top_slot << 1
          self.cursize = self.cursize + 1
          self.curmask = lzw_masks[self.cursize]
        }
      }
    }
  }
  Bytes::from_array(out)
}

///|
const LZW_HASH_SIZE : Int = 16411

///|
/// The encoder state of one LZW stream (`struct LZWEncodeState`): a hash
/// table of (prefix code, suffix byte) pairs and the bit writer.
pub struct LzwWriter {
  out : Array[Byte]
  mut bitbuf : Int
  mut bitcnt : Int
  hash_prefix : Array[Int]
  code : Array[Int]
  suffix : Array[Byte]
  mut tabsize : Int
  mut bits : Int
  /// the code of the string being extended, -1 when none
  mut last_code : Int
  maxcode : Int
}

///|
pub fn LzwWriter::new() -> LzwWriter {
  ({
    out: [],
    bitbuf: 0,
    bitcnt: 0,
    hash_prefix: Array::make(LZW_HASH_SIZE, 0),
    code: Array::make(LZW_HASH_SIZE, 0),
    suffix: Array::make(LZW_HASH_SIZE, 0),
    tabsize: 0,
    bits: 9,
    last_code: -1,
    maxcode: 1 << 12,
  } : LzwWriter)
}

///|
/// `put_bits_le`: a code of `bits` bits, least significant bit first.
fn LzwWriter::write_code(self : LzwWriter, c : Int) -> Unit {
  for i in 0..<self.bits {
    let bit = (c >> i) & 1
    self.bitbuf = self.bitbuf | (bit << self.bitcnt)
    self.bitcnt = self.bitcnt + 1
    if self.bitcnt == 8 {
      self.out.push(self.bitbuf.to_byte())
      self.bitbuf = 0
      self.bitcnt = 0
    }
  }
}

///|
fn lzw_hash(head : Int, add : Int) -> Int {
  let head = head ^ (add << 6)
  if head >= LZW_HASH_SIZE {
    head - LZW_HASH_SIZE
  } else {
    head
  }
}

///|
fn lzw_hash_offset(head : Int) -> Int {
  if head == 0 {
    1
  } else {
    LZW_HASH_SIZE - head
  }
}

///|
/// The table slot of (prefix, byte): the one holding it, or a free one.
fn LzwWriter::find_code(self : LzwWriter, c : Int, hash_prefix : Int) -> Int {
  let head = if hash_prefix > 0 { hash_prefix } else { 0 }
  let mut h = lzw_hash(head, c)
  let offset = lzw_hash_offset(h)
  // -2 marks a free slot
  while self.hash_prefix[h] != -2 {
    if self.suffix[h].to_int() == c && self.hash_prefix[h] == hash_prefix {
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
fn LzwWriter::clear_table(self : LzwWriter) -> Unit {
  self.write_code(256)
  self.bits = 9
  for i in 0..<LZW_HASH_SIZE {
    self.hash_prefix[i] = -2
  }
  for i in 0..<256 {
    let h = lzw_hash(0, i)
    self.code[h] = i
    self.suffix[h] = i.to_byte()
    self.hash_prefix[h] = -1
  }
  self.tabsize = 258
}

///|
fn LzwWriter::add_code(self : LzwWriter, c : Int, hash_prefix : Int, at : Int) -> Unit {
  self.code[at] = self.tabsize
  self.suffix[at] = c.to_byte()
  self.hash_prefix[at] = hash_prefix
  self.tabsize = self.tabsize + 1
  // the code size grows one entry early in the GIF flavour
  if self.tabsize >= (1 << self.bits) + 1 {
    self.bits = self.bits + 1
  }
}

///|
/// `ff_lzw_encode` (called line by line by the GIF encoder, which keeps one
/// stream over the lines of a picture).
pub fn LzwWriter::encode(self : LzwWriter, data : Bytes) -> Unit {
  if self.last_code == -1 {
    self.clear_table()
  }
  for b in data {
    let c = b.to_int()
    let mut at = self.find_code(c, self.last_code)
    if self.hash_prefix[at] == -2 {
      self.write_code(self.last_code)
      self.add_code(c, self.last_code, at)
      at = lzw_hash(0, c)
    }
    self.last_code = self.code[at]
    if self.tabsize >= self.maxcode - 1 {
      self.clear_table()
    }
  }
}

///|
/// `ff_lzw_encode_flush`: the pending code, the end code, then a zero bit
/// and zero padding up to the byte.
pub fn LzwWriter::finish(self : LzwWriter) -> Bytes {
  if self.last_code != -1 {
    self.write_code(self.last_code)
  }
  self.write_code(257)
  // one zero bit, then the rest of the byte
  self.bitcnt = self.bitcnt + 1
  if self.bitcnt == 8 {
    self.out.push(self.bitbuf.to_byte())
  } else if self.bitcnt > 0 {
    self.out.push(self.bitbuf.to_byte())
  }
  self.last_code = -1
  Bytes::from_array(self.out)
}
