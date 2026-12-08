///|
/// Root-package copy of `VorbisBitWriter` (the original lives in
/// `restricted/image_encode/vorbis_encode.mbt` since 2026-12-08); TTA encode
/// still lives in the root package and uses it for its CRC-annotated frame
/// sections. It writes bits LSB-first into a byte buffer.

///|
pub struct VorbisBitWriter {
  buf : Array[Byte]
  mut acc : UInt32
  mut nbits : Int32
}

///|
pub fn VorbisBitWriter::new() -> VorbisBitWriter {
  { buf: [], acc: 0, nbits: 0, }
}

///|
/// `put_bits` with the LE bit order: value bits go out LSB first.
pub fn VorbisBitWriter::put(
  self : VorbisBitWriter,
  v : UInt32,
  n : Int32,
) -> Unit {
  let mut k = 0
  while k < n {
    self.acc = self.acc | (((v >> k) & 1) << self.nbits)
    self.nbits = self.nbits + 1
    if self.nbits == 8 {
      self.buf.push(self.acc.to_byte())
      self.acc = 0
      self.nbits = 0
    }
    k = k + 1
  }
}

///|
/// `put_bits32`: 32 bits, LSB first.
pub fn VorbisBitWriter::put32(self : VorbisBitWriter, v : UInt32) -> Unit {
  self.put(v, 32)
}

///|
/// `put_bits_count` in bits.
pub fn VorbisBitWriter::bits(self : VorbisBitWriter) -> Int32 {
  self.buf.length() * 8 + self.nbits
}

///|
/// `flush_put_bits` and return the bytes.
pub fn VorbisBitWriter::finish(self : VorbisBitWriter) -> Bytes {
  if self.nbits > 0 {
    self.buf.push(self.acc.to_byte())
    self.acc = 0
    self.nbits = 0
  }
  Bytes::from_array(self.buf[:])
}
