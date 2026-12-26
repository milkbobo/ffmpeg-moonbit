///|
/// MoonBit port of the MSB-first subset of FFmpeg 9.0.3
/// `libavcodec/get_bits.h` and `libavcodec/golomb.h`. This is a copy of the
/// root `bitstream.mbt` for the restricted packages (FLAC, Blu-ray LPCM,
/// SMPTE 302M and D-Cinema PCM); the root original stays with the H.264 /
/// HEVC / AAC header parsers on 2026-12-08.
/// Copyright (c) 2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2003 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2004 Alex Beregszaszi
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.

///|
/// `GetBitContext`: `bytes` is the underlying buffer, `size_bits` is
/// `size_in_bits` from the C (which callers shrink to the NAL's SODB).
pub(all) struct BitReader {
  bytes : Bytes
  byte_offset : Int32
  mut pos : Int32
  size_bits : Int32
}

///|
/// `init_get_bits8`: whole bytes.
pub fn BitReader::new(bytes : Bytes) -> BitReader {
  { bytes, byte_offset: 0, pos: 0, size_bits: bytes.length() * 8, }
}

///|
/// `init_get_bits`: explicit bit size (e.g. a NAL's SODB).
pub fn BitReader::with_size(bytes : Bytes, size_bits : Int32) -> BitReader {
  { bytes, byte_offset: 0, pos: 0, size_bits, }
}

///|
/// `get_bits_count`. */
pub fn BitReader::count(self : BitReader) -> Int32 {
  self.pos
}

///|
/// `get_bits_left`: may go negative on overread, as in the C. */
pub fn BitReader::bits_left(self : BitReader) -> Int32 {
  self.size_bits - self.pos
}

///|
/// `get_bits_bytesize`. With `round_up` this is the byte size of the buffer
/// described by `size_in_bits`, independent of the current position. */
pub fn BitReader::bytesize(self : BitReader, round_up : Bool) -> Int32 {
  (self.size_bits + (if round_up { 7 } else { 0 })) >> 3
}

///|
/// `size_in_bits` (the C field), needed for `get_bits_bytesize` semantics. */
pub fn BitReader::size_bits(self : BitReader) -> Int32 {
  self.size_bits
}

///|
/// Raw bit at an absolute position; zero past the end. */
fn BitReader::bit_at(self : BitReader, bitpos : Int32) -> UInt32 {
  let index = self.byte_offset + bitpos / 8
  if bitpos < 0 || index >= self.bytes.length() {
    return 0
  }
  (self.bytes[index].to_uint() >> (7 - bitpos % 8)) & 1
}

///|
/// `get_bits`: `n` bits MSB-first, `0 <= n <= 32`. */
pub fn BitReader::read(self : BitReader, n : Int32) -> UInt32 {
  let mut v : UInt32 = 0
  for i = 0; i < n; i = i + 1 {
    v = (v << 1) | self.bit_at(self.pos + i)
  }
  self.pos = self.pos + n
  v
}

///|
/// `get_bits1`. */
pub fn BitReader::read1(self : BitReader) -> UInt32 {
  self.read(1)
}

///|
/// `show_bits`: peek `n` bits without consuming them. */
pub fn BitReader::show(self : BitReader, n : Int32) -> UInt32 {
  let mut v : UInt32 = 0
  for i = 0; i < n; i = i + 1 {
    v = (v << 1) | self.bit_at(self.pos + i)
  }
  v
}

///|
/// `skip_bits`. Unlike the C (which clamps at `size_in_bits + 8`), the cursor
/// is allowed to run past the end; callers detect overread via `bits_left() < 0`. */
pub fn BitReader::skip(self : BitReader, n : Int32) -> Unit {
  self.pos = self.pos + n
}

///|
/// Absolute bit position (MP3's bit-reservoir reader needs this). */
pub fn BitReader::set_pos(self : BitReader, pos : Int32) -> Unit {
  self.pos = pos
}

///|
/// `align_get_bits`: round the cursor up to the next byte boundary. */
pub fn BitReader::align(self : BitReader) -> Unit {
  self.pos = (self.pos + 7) >> 3 << 3
}

///|
/// `get_ue_golomb`: unsigned Exp-Golomb, 0..8190. Returns INT32_MIN when the
/// code does not fit the 32-bit window (C returns AVERROR_INVALIDDATA); the
/// sentinel is outside the valid value range and survives `read_se`.
pub fn BitReader::read_ue(self : BitReader) -> Int32 {
  let mut zeros = 0
  while zeros < 32 && self.bit_at(self.pos + zeros) == 0 {
    zeros = zeros + 1
  }
  if zeros >= 32 {
    return -2147483648
  }
  self.pos = self.pos + zeros + 1
  let suffix = if zeros == 0 { 0U } else { self.read(zeros) }
  suffix.reinterpret_as_int() + (1 << zeros) - 1
}

///|
/// `get_ue_golomb_long`: unsigned Exp-Golomb over the full 32-bit range.
pub fn BitReader::read_ue_long(self : BitReader) -> UInt64 {
  let window = self.show(32)
  let mut log = 0
  while log < 31 && ((window >> (31 - log)) & 1) == 0 {
    log = log + 1
  }
  self.skip(log)
  self.read(log + 1).to_uint64() - 1UL
}

///|
/// `get_ue_golomb_31`: like `read_ue` with 0..31 range checked by callers.
pub fn BitReader::read_ue31(self : BitReader) -> Int32 {
  self.read_ue()
}

///|
/// `get_se_golomb`: signed Exp-Golomb. The C operates on `code_num = ue + 1`;
/// the resulting mapping is 0→0, 1→1, 2→-1, 3→2, 4→-2, ... */
pub fn BitReader::read_se(self : BitReader) -> Int32 {
  let v = self.read_ue()
  if v < 0 {
    return v
  }
  if (v & 1) != 0 {
    (v + 1) >> 1
  } else {
    -(v >> 1)
  }
}

///|
/// `get_se_golomb_long`.
pub fn BitReader::read_se_long(self : BitReader) -> Int32 {
  let v = self.read_ue_long()
  let mag = (v >> 1).to_int()
  if (v & 1UL) != 0 {
    mag + 1
  } else {
    -mag
  }
}

///|
/// LSB-first `GetBitContext` (`TtaBits`), a copy of the root `tta.mbt`
/// original (TTA stays in the root with the other lossless codecs) — the
/// GSM WAV49 packing reads its frames with it on 2026-12-08.
pub struct TtaBits {
  data : BytesView
  mut pos : Int32
}

///|
pub fn TtaBits::new(data : BytesView) -> TtaBits {
  { data, pos: 0, }
}

///|
pub fn TtaBits::bits_left(self : TtaBits) -> Int32 {
  self.data.length() * 8 - self.pos
}

///|
/// One LSB-first bit; zero past the end.
pub fn TtaBits::bit(self : TtaBits) -> UInt32 {
  let p = self.pos
  self.pos = p + 1
  if p < 0 || p >= self.data.length() * 8 {
    return 0U
  }
  (self.data[p / 8].to_uint() >> (p % 8)) & 1U
}

///|
/// `get_bits` for the little-endian reader: the first bit is the LSB.
pub fn TtaBits::read(self : TtaBits, n : Int32) -> UInt32 {
  let mut v : UInt32 = 0
  for i = 0; i < n; i = i + 1 {
    v = v | (self.bit() << i)
  }
  v
}
