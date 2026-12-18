///|
/// White-box tests for the legacy video decoder ports (2026-12-16).
fn legacy_test_push_u8(out : Array[Byte], v : Int) -> Unit {
  out.push(v.to_byte())
}

///|
fn legacy_test_push_be16(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn legacy_test_push_be24(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn legacy_test_push_be32(out : Array[Byte], v : UInt64) -> Unit {
  out.push(((v >> 24) & 0xFFUL).to_int().to_byte())
  out.push(((v >> 16) & 0xFFUL).to_int().to_byte())
  out.push(((v >> 8) & 0xFFUL).to_int().to_byte())
  out.push((v & 0xFFUL).to_int().to_byte())
}

///|
fn legacy_test_bytes(out : Array[Byte]) -> Bytes {
  Bytes::from_array(out)
}

///|
fn legacy_test_pixel(frame : LegacyFrame, x : Int, y : Int) -> (Int, Int, Int) {
  let off = (y * frame.width + x) * 3
  (
    frame.data[off].to_int(),
    frame.data[off + 1].to_int(),
    frame.data[off + 2].to_int(),
  )
}

///|
fn legacy_test_cinepak_v1_frame() -> Bytes {
  let cb : Array[Byte] = []
  // Each 32-entry flag word is followed by the present entries' bytes.
  legacy_test_push_be32(cb, 0x80000000UL)
  legacy_test_push_u8(cb, 10)
  legacy_test_push_u8(cb, 20)
  legacy_test_push_u8(cb, 30)
  legacy_test_push_u8(cb, 40)
  legacy_test_push_u8(cb, 0)
  legacy_test_push_u8(cb, 0)
  for _i in 0..<7 {
    legacy_test_push_be32(cb, 0UL)
  }
  let strip : Array[Byte] = []
  legacy_test_push_u8(strip, 0x23)
  legacy_test_push_be24(strip, 4 + cb.length())
  for b in cb {
    strip.push(b)
  }
  legacy_test_push_u8(strip, 0x30)
  legacy_test_push_be24(strip, 9)
  for _i in 0..<4 {
    legacy_test_push_u8(strip, 0)
  }
  legacy_test_push_u8(strip, 0)
  let out : Array[Byte] = []
  let total = 10 + 12 + strip.length()
  legacy_test_push_u8(out, 0)
  legacy_test_push_be24(out, total)
  for _i in 0..<4 {
    legacy_test_push_u8(out, 0)
  }
  legacy_test_push_be16(out, 1)
  legacy_test_push_u8(out, 0x10)
  legacy_test_push_be24(out, 12 + strip.length())
  legacy_test_push_be16(out, 0)
  legacy_test_push_be16(out, 0)
  legacy_test_push_be16(out, 4)
  legacy_test_push_be16(out, 4)
  for b in strip {
    out.push(b)
  }
  legacy_test_bytes(out)
}

///|
test "Cinepak decodes a V1 vector with a sparse codebook" {
  let dec = CinepakDecoder::new(4, 4)
  let frames = dec.decode(legacy_test_cinepak_v1_frame())
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 4)
  assert_eq(f.height, 4)
  assert_eq(f.pix_fmt, "rgb24")
  assert_eq(f.data.length(), 48)
  assert_eq(legacy_test_pixel(f, 0, 0), (10, 10, 10))
  assert_eq(legacy_test_pixel(f, 2, 0), (20, 20, 20))
  assert_eq(legacy_test_pixel(f, 0, 2), (30, 30, 30))
  assert_eq(legacy_test_pixel(f, 3, 3), (40, 40, 40))
  assert_eq(dec.error_count(), 0)
}

///|
test "Cinepak rejects truncated packets and keeps its error count" {
  let dec = CinepakDecoder::new(4, 4)
  let frames = dec.decode(Bytes::make(9, b'\x00'))
  assert_eq(frames.length(), 0)
  assert_eq(dec.error_count(), 1)
}

///|
test "QTRLE decodes 24-bit run lengths and duplicates unchanged frames" {
  let dec = QtrleDecoder::new(4, 1, bits_per_pixel=24)
  let pkt : Array[Byte] = []
  legacy_test_push_be32(pkt, 12UL)
  legacy_test_push_be16(pkt, 0)
  legacy_test_push_u8(pkt, 1)
  legacy_test_push_u8(pkt, 0xFC)
  legacy_test_push_u8(pkt, 0x11)
  legacy_test_push_u8(pkt, 0x22)
  legacy_test_push_u8(pkt, 0x33)
  legacy_test_push_u8(pkt, 0xFF)
  let frames = dec.decode(legacy_test_bytes(pkt))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 4)
  assert_eq(f.height, 1)
  assert_eq(legacy_test_pixel(f, 0, 0), (0x11, 0x22, 0x33))
  assert_eq(legacy_test_pixel(f, 3, 0), (0x11, 0x22, 0x33))
  // A packet shorter than 8 bytes repeats the previous frame.
  let dup = dec.decode(Bytes::make(4, b'\x00'))
  assert_eq(dup.length(), 1)
  assert_eq(dup[0].data, f.data)
  assert_eq(dec.error_count(), 0)
}

///|
test "QTRLE expands 16-bit RGB555 and 8-bit palette runs" {
  let dec16 = QtrleDecoder::new(2, 1, bits_per_pixel=16)
  let p16 : Array[Byte] = []
  legacy_test_push_be32(p16, 11UL)
  legacy_test_push_be16(p16, 0)
  legacy_test_push_u8(p16, 1)
  legacy_test_push_u8(p16, 0xFE)
  legacy_test_push_be16(p16, 0x7C00)
  legacy_test_push_u8(p16, 0xFF)
  let f16 = dec16.decode(legacy_test_bytes(p16))
  assert_eq(f16.length(), 1)
  assert_eq(legacy_test_pixel(f16[0], 0, 0), (255, 0, 0))
  assert_eq(legacy_test_pixel(f16[0], 1, 0), (255, 0, 0))

  let dec8 = QtrleDecoder::new(4, 1, bits_per_pixel=8)
  let p8 : Array[Byte] = []
  legacy_test_push_be32(p8, 13UL)
  legacy_test_push_be16(p8, 0)
  legacy_test_push_u8(p8, 1)
  legacy_test_push_u8(p8, 1)
  legacy_test_push_u8(p8, 1)
  legacy_test_push_u8(p8, 2)
  legacy_test_push_u8(p8, 3)
  legacy_test_push_u8(p8, 4)
  legacy_test_push_u8(p8, 0xFF)
  let f8 = dec8.decode(legacy_test_bytes(p8))
  assert_eq(f8.length(), 1)
  assert_eq(legacy_test_pixel(f8[0], 0, 0), (1, 1, 1))
  assert_eq(legacy_test_pixel(f8[0], 3, 0), (4, 4, 4))
}

///|
test "QTRLE rejects an unchanged frame before any picture exists" {
  let dec = QtrleDecoder::new(4, 1, bits_per_pixel=24)
  let frames = dec.decode(Bytes::make(4, b'\x00'))
  assert_eq(frames.length(), 0)
  assert_eq(dec.error_count(), 1)
}

///|
fn legacy_test_rpza_frame(payload : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  legacy_test_push_u8(out, 0xE1)
  legacy_test_push_be24(out, 4 + payload.length())
  for b in payload {
    out.push(b)
  }
  legacy_test_bytes(out)
}

///|
test "RPZA decodes one-colour blocks and preserves skipped blocks" {
  let dec = RpzaDecoder::new(4, 4)
  let fill : Array[Byte] = []
  legacy_test_push_u8(fill, 0xA0)
  legacy_test_push_be16(fill, 0x7C00)
  let frames = dec.decode(legacy_test_rpza_frame(fill))
  assert_eq(frames.length(), 1)
  assert_eq(legacy_test_pixel(frames[0], 0, 0), (255, 0, 0))
  assert_eq(legacy_test_pixel(frames[0], 3, 3), (255, 0, 0))
  // Skip the only block: the previous red picture stays unchanged.
  let skip : Array[Byte] = [0x80]
  let skipped = dec.decode(legacy_test_rpza_frame(skip))
  assert_eq(skipped.length(), 1)
  assert_eq(legacy_test_pixel(skipped[0], 0, 0), (255, 0, 0))
  assert_eq(dec.error_count(), 0)
}

///|
test "RPZA decodes four-colour interpolation blocks" {
  let dec = RpzaDecoder::new(4, 4)
  let payload : Array[Byte] = []
  legacy_test_push_u8(payload, 0xC0)
  legacy_test_push_be16(payload, 0x7C00) // colorA = red
  legacy_test_push_be16(payload, 0x001F) // colorB = blue
  for _y in 0..<4 {
    legacy_test_push_u8(payload, 0x00)
  }
  let frames = dec.decode(legacy_test_rpza_frame(payload))
  assert_eq(frames.length(), 1)
  assert_eq(legacy_test_pixel(frames[0], 0, 0), (0, 0, 255))
  assert_eq(legacy_test_pixel(frames[0], 3, 3), (0, 0, 255))
}

///|
test "SMC decodes one-colour, two-colour and sixteen-colour blocks" {
  let dec = SmcDecoder::new(4, 4)
  let one : Array[Byte] = [
    0, 0, 0, 0, 0x60, 0xFF,
  ]
  let f1 = dec.decode(legacy_test_bytes(one))
  assert_eq(f1.length(), 1)
  assert_eq(legacy_test_pixel(f1[0], 0, 0), (255, 255, 255))

  let two : Array[Byte] = [
    0, 0, 0, 0, 0x80, 0, 255, 0x80, 0x00,
  ]
  let f2 = dec.decode(legacy_test_bytes(two))
  assert_eq(f2.length(), 1)
  assert_eq(legacy_test_pixel(f2[0], 0, 0), (255, 255, 255))
  assert_eq(legacy_test_pixel(f2[0], 1, 0), (0, 0, 0))

  let sixteen : Array[Byte] = [0, 0, 0, 0, 0xE0]
  for i in 0..<16 {
    legacy_test_push_u8(sixteen, i)
  }
  let f3 = dec.decode(legacy_test_bytes(sixteen))
  assert_eq(f3.length(), 1)
  assert_eq(legacy_test_pixel(f3[0], 0, 0), (0, 0, 0))
  assert_eq(legacy_test_pixel(f3[0], 3, 3), (15, 15, 15))
  assert_eq(dec.error_count(), 0)
}

///|
test "SMC repeats the previous block and skips without clearing" {
  let dec = SmcDecoder::new(8, 4)
  let fill_all : Array[Byte] = [
    0, 0, 0, 0, 0x60, 100, 0x20,
  ]
  let f = dec.decode(legacy_test_bytes(fill_all))
  assert_eq(f.length(), 1)
  assert_eq(legacy_test_pixel(f[0], 0, 0), (100, 100, 100))
  assert_eq(legacy_test_pixel(f[0], 4, 0), (100, 100, 100))

  let dec2 = SmcDecoder::new(4, 4)
  let pkt1 : Array[Byte] = [0, 0, 0, 0, 0x60, 100]
  let f1 = dec2.decode(legacy_test_bytes(pkt1))
  assert_eq(legacy_test_pixel(f1[0], 0, 0), (100, 100, 100))
  let pkt2 : Array[Byte] = [0, 0, 0, 0, 0x00]
  let f2 = dec2.decode(legacy_test_bytes(pkt2))
  assert_eq(f2.length(), 1)
  assert_eq(legacy_test_pixel(f2[0], 0, 0), (100, 100, 100))
  assert_eq(dec2.error_count(), 0)
}
///|
fn legacy_test_adler32(data : Array[Byte]) -> UInt {
  let mut a : UInt = 1U
  let mut b : UInt = 0U
  for byte in data {
    a = (a + byte.to_uint()) % 65521U
    b = (b + a) % 65521U
  }
  (b << 16) | a
}

///|
fn legacy_test_zlib_stored(raw : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  out.push(0x78)
  out.push(0x01)
  out.push(0x01) // final stored block
  let len = raw.length()
  out.push((len & 0xFF).to_byte())
  out.push(((len >> 8) & 0xFF).to_byte())
  let nlen = len ^ 0xFFFF
  out.push((nlen & 0xFF).to_byte())
  out.push(((nlen >> 8) & 0xFF).to_byte())
  for b in raw {
    out.push(b)
  }
  let ad = legacy_test_adler32(raw)
  out.push((((ad >> 24) & 0xFFU).reinterpret_as_int()).to_byte())
  out.push((((ad >> 16) & 0xFFU).reinterpret_as_int()).to_byte())
  out.push((((ad >> 8) & 0xFFU).reinterpret_as_int()).to_byte())
  out.push(((ad & 0xFFU).reinterpret_as_int()).to_byte())
  Bytes::from_array(out)
}

///|
test "MSRLE decodes RLE8 and 4-bit streams with persistent canvas" {
  let dec = MsrleDecoder::new(4, 2, bits_per_pixel=8)
  let pkt : Array[Byte] = [
    4, 1, 0, 0,
    4, 2, 0, 0,
    0, 1,
  ]
  let frames = dec.decode(Bytes::from_array(pkt))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 4)
  assert_eq(f.height, 2)
  assert_eq(legacy_test_pixel(f, 0, 0), (2, 2, 2))
  assert_eq(legacy_test_pixel(f, 3, 1), (1, 1, 1))
  assert_eq(dec.error_count(), 0)

  // Uncompressed path: bottom row first in the AVI chunk.
  let decu = MsrleDecoder::new(4, 2, bits_per_pixel=8)
  let raw : Array[Byte] = [1, 1, 1, 1, 2, 2, 2, 2]
  let fu = decu.decode(Bytes::from_array(raw))
  assert_eq(fu.length(), 1)
  assert_eq(legacy_test_pixel(fu[0], 0, 0), (2, 2, 2))
  assert_eq(legacy_test_pixel(fu[0], 0, 1), (1, 1, 1))

  // 4-bit copy command (8 nibbles) on an 8x1 image.
  let dec4 = MsrleDecoder::new(8, 1, bits_per_pixel=4)
  let p4 : Array[Byte] = [0, 8, 0x12, 0x34, 0x56, 0x78, 0, 0]
  let f4 = dec4.decode(Bytes::from_array(p4))
  assert_eq(f4.length(), 1)
  assert_eq(legacy_test_pixel(f4[0], 0, 0), (1, 1, 1))
  assert_eq(legacy_test_pixel(f4[0], 4, 0), (5, 5, 5))
  assert_eq(legacy_test_pixel(f4[0], 7, 0), (8, 8, 8))
  assert_eq(dec4.error_count(), 0)

  // Truncated packet is rejected and counted.
  let bad = MsrleDecoder::new(4, 4, bits_per_pixel=8)
  assert_eq(bad.decode(b"\x04").length(), 0)
  assert_eq(bad.error_count(), 1)
}

///|
test "MSVideo1 decodes 8-bit and 16-bit 4x4 blocks" {
  let dec8 = Msvideo1Decoder::new(4, 4, bits_per_pixel=8)
  let f8 = dec8.decode(Bytes::from_array([5, 0x80]))
  assert_eq(f8.length(), 1)
  assert_eq(f8[0].width, 4)
  assert_eq(f8[0].height, 4)
  assert_eq(legacy_test_pixel(f8[0], 0, 0), (5, 5, 5))
  assert_eq(legacy_test_pixel(f8[0], 3, 3), (5, 5, 5))
  assert_eq(dec8.error_count(), 0)

  // 16-bit one-colour block: 0xFC00 is RGB555 pure red.
  let dec16 = Msvideo1Decoder::new(4, 4, bits_per_pixel=16)
  let f16 = dec16.decode(Bytes::from_array([0x00, 0xFC]))
  assert_eq(f16.length(), 1)
  assert_eq(legacy_test_pixel(f16[0], 0, 3), (255, 0, 0))
  assert_eq(legacy_test_pixel(f16[0], 3, 0), (255, 0, 0))

  // 16-bit two-colour block with all flag bits selecting colour 1.
  let dec16b = Msvideo1Decoder::new(4, 4, bits_per_pixel=16)
  let pkt2 : Array[Byte] = [0, 0, 0x1F, 0x00, 0x00, 0x7C]
  let f16b = dec16b.decode(Bytes::from_array(pkt2))
  assert_eq(f16b.length(), 1)
  assert_eq(legacy_test_pixel(f16b[0], 1, 1), (255, 0, 0))

  let bad = Msvideo1Decoder::new(2, 2, bits_per_pixel=8)
  assert_eq(bad.decode(b"\x00\x80").length(), 0)
  assert_eq(bad.error_count(), 1)
}

///|
test "8BPS decodes planar palette and 24-bit pictures" {
  let out8 : Array[Byte] = []
  legacy_test_push_be16(out8, 3)
  legacy_test_push_be16(out8, 3)
  out8.push(1)
  out8.push(10)
  out8.push(20)
  out8.push(1)
  out8.push(30)
  out8.push(40)
  let dec8 = EightBpsDecoder::new(2, 2, bits_per_pixel=8)
  let f8 = dec8.decode(Bytes::from_array(out8))
  assert_eq(f8.length(), 1)
  assert_eq(legacy_test_pixel(f8[0], 0, 0), (10, 10, 10))
  assert_eq(legacy_test_pixel(f8[0], 1, 0), (20, 20, 20))
  assert_eq(legacy_test_pixel(f8[0], 1, 1), (40, 40, 40))
  assert_eq(dec8.error_count(), 0)

  let out24 : Array[Byte] = []
  for _p in 0..<3 {
    legacy_test_push_be16(out24, 3)
    legacy_test_push_be16(out24, 3)
  }
  let planes : Array[Array[Int]] = [
    [10, 20, 30, 40],
    [50, 60, 70, 80],
    [90, 100, 110, 120],
  ]
  for p in 0..<3 {
    for row in 0..<2 {
      out24.push(1)
      out24.push(planes[p][row * 2].to_byte())
      out24.push(planes[p][row * 2 + 1].to_byte())
    }
  }
  let dec24 = EightBpsDecoder::new(2, 2, bits_per_pixel=24)
  let f24 = dec24.decode(Bytes::from_array(out24))
  assert_eq(f24.length(), 1)
  assert_eq(legacy_test_pixel(f24[0], 0, 0), (10, 50, 90))
  assert_eq(legacy_test_pixel(f24[0], 1, 1), (40, 80, 120))
  assert_eq(dec24.error_count(), 0)

  let bad = EightBpsDecoder::new(2, 2, bits_per_pixel=8)
  assert_eq(bad.decode(b"\x00\x00").length(), 0)
  assert_eq(bad.error_count(), 1)
}

///|
test "TSCC decodes zlib-compressed RLE8 and 24-bit deltas" {
  // 4x4 solid colour index 1: four run-4 rows, EOL after each, then EOP.
  let raw8 : Array[Byte] = [
    4, 1, 0, 0,
    4, 1, 0, 0,
    4, 1, 0, 0,
    4, 1, 0, 0,
    0, 1,
  ]
  let dec8 = TsccDecoder::new(4, 4, bits_per_pixel=8)
  let f8 = dec8.decode(legacy_test_zlib_stored(raw8))
  assert_eq(f8.length(), 1)
  assert_eq(f8[0].width, 4)
  assert_eq(f8[0].height, 4)
  assert_eq(legacy_test_pixel(f8[0], 0, 0), (1, 1, 1))
  assert_eq(legacy_test_pixel(f8[0], 3, 3), (1, 1, 1))
  assert_eq(dec8.error_count(), 0)

  // 24-bit solid BGR colour 0x332211 gives RGB (0x33, 0x22, 0x11).
  let raw24 : Array[Byte] = [
    4, 0x11, 0x22, 0x33, 0, 0,
    4, 0x11, 0x22, 0x33, 0, 0,
    4, 0x11, 0x22, 0x33, 0, 0,
    4, 0x11, 0x22, 0x33, 0, 0,
    0, 1,
  ]
  let dec24 = TsccDecoder::new(4, 4, bits_per_pixel=24)
  let f24 = dec24.decode(legacy_test_zlib_stored(raw24))
  assert_eq(f24.length(), 1)
  assert_eq(legacy_test_pixel(f24[0], 0, 0), (0x33, 0x22, 0x11))
  assert_eq(dec24.error_count(), 0)

  let bad = TsccDecoder::new(4, 4, bits_per_pixel=8)
  assert_eq(bad.decode(b"bad").length(), 0)
  assert_eq(bad.error_count(), 1)
}
