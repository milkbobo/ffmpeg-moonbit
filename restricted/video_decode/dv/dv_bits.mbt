///|
/// Bit reader/writer helpers for the DV decoder port.
///
/// Ported from the bitstream access patterns of FFmpeg 9.0.3
/// `libavcodec/get_bits.h`, `libavcodec/put_bits.h` and
/// `libavcodec/dvdec.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2002 Fabrice Bellard
/// Copyright (c) 2003, 2004 Roman Shaposhnik
/// Copyright (c) 2006 Daniel Maas <dmaas@maasdigital.com>.
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
/// A bit reader with an optional pending prefix (`pcount` bits in `pval`,
/// stored low-aligned in stream order), used to resume a VLC codeword that
/// straddled the DV block bit budget.
priv struct DvBits {
  data : Bytes
  mut pos : Int
  end : Int
  mut pcount : Int
  mut pval : Int
}

///|
fn DvBits::new(data : Bytes, bit_start : Int, bit_len : Int) -> DvBits {
  { data, pos: bit_start, end: bit_start + bit_len, pcount: 0, pval: 0 }
}

///|
fn DvBits::left(self : DvBits) -> Int {
  self.pcount + self.end - self.pos
}

///|
fn DvBits::peek(self : DvBits, n : Int) -> Int {
  if n <= 0 {
    return 0
  }
  let mut v = 0
  let take = if self.pcount < n {
    self.pcount
  } else {
    n
  }
  if take > 0 {
    v = self.pval >> (self.pcount - take)
    v = v & ((1 << take) - 1)
  }
  let mut rem = n - take
  let mut i = 0
  while rem > 0 {
    let p = self.pos + i
    let bit = if p < self.end {
      let b = self.data[p >> 3].to_int()
      (b >> (7 - (p & 7))) & 1
    } else {
      0
    }
    v = (v << 1) | bit
    i += 1
    rem -= 1
  }
  v
}

///|
fn DvBits::consume(self : DvBits, n : Int) -> Unit {
  let mut rem = n
  if self.pcount > 0 {
    let take = if self.pcount < rem {
      self.pcount
    } else {
      rem
    }
    if take == self.pcount {
      self.pval = 0
      self.pcount = 0
    } else {
      self.pcount -= take
      self.pval = self.pval & ((1 << self.pcount) - 1)
    }
    rem -= take
  }
  if rem > 0 {
    self.pos += rem
  }
}

///|
fn DvBits::get_bits(self : DvBits, n : Int) -> Int {
  let v = self.peek(n)
  self.consume(n)
  v
}

///|
fn DvBits::get_sbits(self : DvBits, n : Int) -> Int {
  let v = self.get_bits(n)
  (v << (32 - n)) >> (32 - n)
}

///|
fn DvBits::copy_remaining_to(self : DvBits, pb : DvBitWriter) -> Unit {
  while self.left() > 0 {
    let take = if self.left() < 16 {
      self.left()
    } else {
      16
    }
    let v = self.peek(take)
    pb.put_bits(v, take)
    self.consume(take)
  }
}

///|
/// A growable MSB-first bit writer.
priv struct DvBitWriter {
  data : Array[Byte]
  mut bit_count : Int
}

///|
fn DvBitWriter::new() -> DvBitWriter {
  { data: [], bit_count: 0 }
}

///|
fn DvBitWriter::put_bits(self : DvBitWriter, value : Int, n : Int) -> Unit {
  for i in 0..<n {
    let bit = (value >> (n - 1 - i)) & 1
    let idx = self.bit_count >> 3
    if idx == self.data.length() {
      self.data.push(b'\x00')
    }
    let shift = 7 - (self.bit_count & 7)
    self.data[idx] = (self.data[idx].to_int() | (bit << shift)).to_byte()
    self.bit_count += 1
  }
}

///|
fn DvBitWriter::to_bits(self : DvBitWriter) -> DvBits {
  DvBits::new(Bytes::from_array(self.data), 0, self.bit_count)
}
