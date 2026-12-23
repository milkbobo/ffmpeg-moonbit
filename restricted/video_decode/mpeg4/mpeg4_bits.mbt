///|
/// Bit reader and small helpers for the MPEG-4 Part 2 Visual decoder port.
///
/// Ported from the bitstream access patterns of FFmpeg 9.0.3
/// `libavcodec/mpeg4videodec.c`, `libavcodec/ituh263dec.c` and
/// `libavcodec/get_bits.h`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2010 Michael Niedermayer.
/// This port keeps the same license and notices.
/// Ported on 2026-12-16.

///|
priv struct M4Bits {
  data : Bytes
  mut pos : Int
  size : Int
}

///|
fn M4Bits::new_at(data : Bytes, byte_offset : Int) -> M4Bits {
  { data, pos: byte_offset * 8, size: data.length() * 8 }
}

///|
fn M4Bits::left(self : M4Bits) -> Int {
  self.size - self.pos
}

///|
fn M4Bits::byte_pos(self : M4Bits) -> Int {
  (self.pos + 7) / 8
}

///|
fn M4Bits::set_pos(self : M4Bits, p : Int) -> Unit {
  self.pos = p
}

///|
fn M4Bits::skip(self : M4Bits, n : Int) -> Unit {
  self.pos += n
}

///|
fn M4Bits::peek(self : M4Bits, n : Int) -> Int {
  if n == 0 {
    return 0
  }
  let p = self.pos >> 3
  let sh = self.pos & 7
  let mut v : UInt64 = 0
  for i in 0..<8 {
    let b = if p + i < self.data.length() {
      self.data[p + i].to_int()
    } else {
      0
    }
    v = (v << 8) | b.to_uint64()
  }
  ((v << sh) >> (64 - n)).to_int()
}

///|
fn M4Bits::bit(self : M4Bits) -> Int {
  let v = self.peek(1)
  self.pos += 1
  v
}

///|
fn M4Bits::bits(self : M4Bits, n : Int) -> Int {
  let v = self.peek(n)
  self.pos += n
  v
}

///|
fn M4Bits::sbits(self : M4Bits, n : Int) -> Int {
  let v = self.bits(n)
  (v << (32 - n)) >> (32 - n)
}

///|
fn M4Vlc::decode(self : M4Vlc, gb : M4Bits) -> Int {
  let idx = gb.peek(self.width)
  let e = self.lut[idx]
  if e == 0 {
    return -1
  }
  let len = e >> 16
  if gb.pos + len > gb.size {
    return -1
  }
  gb.pos += len
  (e & 0xFFFF) - 1
}

///|
fn m4_sign_extend(v : Int, n : Int) -> Int {
  (v << (32 - n)) >> (32 - n)
}

///|
/// `get_xbits`: the MPEG DC differential category decoder. A leading 1 bit
/// selects values in `[2^(n-1), 2^n - 1]`; a leading 0 selects the mirrored
/// negative range.
fn m4_get_xbits(gb : M4Bits, n : Int) -> Int {
  if n <= 0 {
    return 0
  }
  let v = gb.bits(n)
  let mask = (1 << n) - 1
  if (v & (1 << (n - 1))) != 0 {
    v
  } else {
    v - mask
  }
}
