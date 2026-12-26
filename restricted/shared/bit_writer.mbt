// Moved to the restricted shared package on 2026-12-08.
///|
/// Bit writer, MSB-first (the `put_bits` order used by FFmpeg): shared across
/// `image_encode` and `audio_encode`.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub struct BitWriter {
  buf : Array[Byte]
  mut acc : UInt32
  mut nbits : Int32
}

///|
pub fn BitWriter::new() -> BitWriter {
  { buf: [], acc: 0, nbits: 0, }
}

///|
pub fn BitWriter::put_bit(self : BitWriter, b : Int32) -> Unit {
  self.acc = (self.acc << 1) | (b & 1).reinterpret_as_uint()
  self.nbits = self.nbits + 1
  if self.nbits == 8 {
    self.buf.push((self.acc & 0xFF).to_byte())
    self.acc = 0
    self.nbits = 0
  }
}

///|
pub fn BitWriter::put(self : BitWriter, value : UInt32, n : Int32) -> Unit {
  for k = n - 1; k >= 0; k = k - 1 {
    self.put_bit(((value >> k) & 1).reinterpret_as_int())
  }
}

///|
pub fn BitWriter::align(self : BitWriter) -> Unit {
  while self.nbits != 0 {
    self.put_bit(0)
  }
}

///|
pub fn BitWriter::finish(self : BitWriter) -> Bytes {
  if self.nbits > 0 {
    self.buf.push(((self.acc << (8 - self.nbits)) & 0xFF).to_byte())
  }
  Bytes::from_array(self.buf[:])
}
