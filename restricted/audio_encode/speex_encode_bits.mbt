// Speex 1.2.1 encoder ported into the restricted audio_encode package
// (floating-point build, matching the reference speexenc).
// Bit packing follows libspeex `bits.c`: bits are appended MSB-first.
// `speex_bits_write` inserts a terminator bit pattern (one 0 bit followed by 1
// bits to the next byte boundary) into the final partial byte; a byte-aligned
// stream is written unchanged.
///|
/// Speex packet bit writer (`SpeexBits` write side).
priv struct SpeexEncBits {
  buf : Array[Byte]
  mut pos : Int32
}

///|
fn SpeexEncBits::new() -> SpeexEncBits {
  { buf: [], pos: 0 }
}

///|
/// `speex_bits_pack`: append the low `nb` bits of `data`, MSB first.
fn SpeexEncBits::pack(self : SpeexEncBits, data : Int32, nb : Int32) -> Unit {
  let mut i = nb
  while i > 0 {
    i -= 1
    let bit = (data >> i) & 1
    let byte_idx = self.pos >> 3
    if (self.pos & 7) == 0 {
      self.buf.push(0)
    }
    if bit != 0 {
      let cur = self.buf[byte_idx].to_int()
      self.buf[byte_idx] = (cur | (1 << (7 - (self.pos & 7)))).to_byte()
    }
    self.pos += 1
  }
}

///|
/// Number of bytes that `speex_bits_write` would emit.
fn SpeexEncBits::nbytes(self : SpeexEncBits) -> Int32 {
  (self.pos + 7) >> 3
}

///|
/// `speex_bits_write`: the accumulated bytes with the libspeex terminator
/// pattern in the final partial byte (the bit counter itself is unchanged).
fn SpeexEncBits::to_bytes(self : SpeexEncBits) -> Bytes {
  let out : Array[Byte] = []
  for i in 0..<self.buf.length() {
    out.push(self.buf[i])
  }
  let rem = self.pos & 7
  if rem != 0 && out.length() > 0 {
    let idx = out.length() - 1
    let cur = out[idx].to_int()
    let keep_mask = (0xFF << (8 - rem)) & 0xFF
    let ones_mask = (1 << (7 - rem)) - 1
    out[idx] = ((cur & keep_mask) | ones_mask).to_byte()
  }
  Bytes::from_array(out)
}

///|
/// Number of bits written so far.
fn SpeexEncBits::bits(self : SpeexEncBits) -> Int32 {
  self.pos
}