///|
/// Synthetic black-box tests for the VP3/Theora decoder port: minimal
/// Theora identification/comment/setup extradata and keyframe packets built
/// with an MSB-first bit packer, plus malformed-input rejection.
///
/// Original FFmpeg code (which the tested decoder ports) is
/// LGPL-2.1-or-later; see `theora.mbt`. Ported on 2026-12-16.

///|
priv struct TestBitPacker {
  bytes : Array[Byte]
  mut cur : Int
  mut nbits : Int
}

///|
fn TestBitPacker::new() -> TestBitPacker {
  { bytes: [], cur: 0, nbits: 0 }
}

///|
fn TestBitPacker::bits(self : TestBitPacker, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    let bit = (v >> (n - 1 - i)) & 1
    self.cur = (self.cur << 1) | bit
    self.nbits += 1
    if self.nbits == 8 {
      self.bytes.push(self.cur.to_byte())
      self.cur = 0
      self.nbits = 0
    }
  }
}

///|
fn TestBitPacker::ascii(self : TestBitPacker, text : String) -> Unit {
  for i in 0..<text.length() {
    self.bits(text[i].to_int(), 8)
  }
}

///|
fn TestBitPacker::finish(self : TestBitPacker) -> Bytes {
  if self.nbits > 0 {
    self.cur = self.cur << (8 - self.nbits)
    self.bytes.push(self.cur.to_byte())
    self.cur = 0
    self.nbits = 0
  }
  Bytes::from_array(self.bytes)
}

///|
fn test_theora_ident(
  fmt_code : Int,
  coded_w : Int,
  coded_h : Int,
  visible_w : Int,
  visible_h : Int,
  ox : Int,
  oy : Int,
) -> Bytes {
  let p = TestBitPacker::new()
  p.bits(0x80, 8)
  p.ascii("theora")
  p.bits(0x030201, 24)
  p.bits(coded_w / 16, 16)
  p.bits(coded_h / 16, 16)
  p.bits(visible_w, 24)
  p.bits(visible_h, 24)
  p.bits(ox, 8)
  p.bits(oy, 8)
  p.bits(30000, 32)
  p.bits(1000, 32)
  p.bits(1, 24)
  p.bits(1, 24)
  p.bits(0, 8)
  p.bits(0, 24)
  p.bits(0, 6)
  p.bits(0, 5)
  p.bits(fmt_code, 2)
  p.bits(0, 3)
  p.finish()
}

///|
fn test_theora_comment() -> Bytes {
  let p = TestBitPacker::new()
  p.bits(0x81, 8)
  p.ascii("theora")
  p.finish()
}

///|
fn test_theora_setup() -> Bytes {
  let p = TestBitPacker::new()
  p.bits(0x82, 8)
  p.ascii("theora")
  // loop filter limit table: n = 0 (leave all zeros, no loop filtering)
  p.bits(0, 3)
  // ac scale factor table: 8-bit entries
  p.bits(7, 4)
  for _ in 0..<64 {
    p.bits(100, 8)
  }
  // dc scale factor table: 8-bit entries
  p.bits(7, 4)
  for _ in 0..<64 {
    p.bits(100, 8)
  }
  // three base matrices, all 16
  p.bits(2, 9)
  for _ in 0..<3 {
    for _ in 0..<64 {
      p.bits(16, 8)
    }
  }
  // qr 0: inter 0 plane 0 (newqr = 1): matrix 0, one size 63, then
  // the terminating second base matrix index.
  p.bits(0, 2)
  p.bits(62, 6)
  p.bits(1, 2)
  // inter 0 planes 1 and 2: copy the previous table (newqr = 0)
  p.bits(0, 1)
  p.bits(0, 1)
  // inter 1 planes: newqr = 0, then copy-selector bit 0
  p.bits(0, 1)
  p.bits(0, 1)
  p.bits(0, 1)
  p.bits(0, 1)
  p.bits(0, 1)
  p.bits(0, 1)
  // 80 Huffman tables: two 1-bit leaves, both token 6 (EOB run).
  for _ in 0..<80 {
    p.bits(0, 1)
    p.bits(1, 1)
    p.bits(6, 5)
    p.bits(1, 1)
    p.bits(6, 5)
  }
  p.finish()
}

///|
fn test_theora_extradata(
  fmt_code : Int,
  coded_w : Int,
  coded_h : Int,
  visible_w : Int,
  visible_h : Int,
  ox : Int,
  oy : Int,
) -> Bytes {
  let h0 = test_theora_ident(
    fmt_code,
    coded_w,
    coded_h,
    visible_w,
    visible_h,
    ox,
    oy,
  )
  let h1 = test_theora_comment()
  let h2 = test_theora_setup()
  let out : Array[Byte] = [
    b'\x02',
    h0.length().to_byte(),
    h1.length().to_byte(),
  ]
  for i in 0..<h0.length() {
    out.push(h0[i])
  }
  for i in 0..<h1.length() {
    out.push(h1[i])
  }
  for i in 0..<h2.length() {
    out.push(h2[i])
  }
  Bytes::from_array(out)
}

///|
fn test_theora_keyframe(qp : Int) -> Bytes {
  let p = TestBitPacker::new()
  // data frame (0), keyframe flag inverted (0 = keyframe)
  p.bits(0, 1)
  p.bits(0, 1)
  p.bits(qp, 6)
  // no second quantizer (Theora >= 0x030200 reads the continuation bit)
  p.bits(0, 1)
  // keyframe coding type flag + 2 reserved bits
  p.bits(0, 1)
  p.bits(0, 2)
  // DC coefficient VLC table indices
  p.bits(0, 4)
  p.bits(0, 4)
  // one token 6 (single 1-bit code 0) plus 12 extra bits = 0 -> EOB run
  // covers every coded block in every plane and level.
  p.bits(0, 1)
  p.bits(0, 12)
  // AC table indices (8 bits) and padding
  p.bits(0, 16)
  p.finish()
}

///|
test "theora extradata and synthetic 4:2:0 keyframe" {
  let dec = TheoraDecoder::new()
  assert_true(!dec.is_initialized())
  dec.parse_extradata(
    test_theora_extradata(0, 32, 32, 32, 32, 0, 0),
  )
  assert_eq(dec.error_count(), 0)
  assert_true(dec.is_initialized())
  assert_eq(dec.coded_width(), 32)
  assert_eq(dec.coded_height(), 32)
  assert_eq(dec.pix_fmt(), "yuv420p")
  let frames = dec.decode(test_theora_keyframe(10))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 32)
  assert_eq(f.height, 32)
  assert_eq(f.coded_width, 32)
  assert_eq(f.coded_height, 32)
  assert_eq(f.pix_fmt, "yuv420p")
  assert_eq(f.log2_chroma_w, 1)
  assert_eq(f.log2_chroma_h, 1)
  assert_eq(f.offset_x, 0)
  assert_eq(f.offset_y, 0)
  assert_true(f.keyframe)
  assert_eq(f.data.length(), 32 * 32 + 2 * 16 * 16)
  let mut flat = true
  for i in 0..<f.data.length() {
    if f.data[i].to_int() != 128 {
      flat = false
    }
  }
  assert_true(flat)
}

///|
test "theora 4:2:2 and 4:4:4 with visible cropping" {
  // yuv422p, coded 32x32, visible 24x20 cropped at (4, 4 from bottom)
  let dec422 = TheoraDecoder::new()
  dec422.parse_extradata(
    test_theora_extradata(2, 32, 32, 24, 20, 4, 4),
  )
  assert_eq(dec422.error_count(), 0)
  assert_eq(dec422.pix_fmt(), "yuv422p")
  let f422 = dec422.decode(test_theora_keyframe(5))[0]
  assert_eq(f422.width, 24)
  assert_eq(f422.height, 20)
  assert_eq(f422.offset_x, 4)
  assert_eq(f422.offset_y, 32 - 20 - 4)
  assert_eq(f422.pix_fmt, "yuv422p")
  assert_eq(f422.log2_chroma_w, 1)
  assert_eq(f422.log2_chroma_h, 0)
  assert_eq(f422.data.length(), 24 * 20 + 2 * 12 * 20)
  // yuv444p, coded 32x32, full visible frame
  let dec444 = TheoraDecoder::new()
  dec444.parse_extradata(
    test_theora_extradata(3, 32, 32, 32, 32, 0, 0),
  )
  assert_eq(dec444.error_count(), 0)
  assert_eq(dec444.pix_fmt(), "yuv444p")
  let f444 = dec444.decode(test_theora_keyframe(5))[0]
  assert_eq(f444.width, 32)
  assert_eq(f444.height, 32)
  assert_eq(f444.data.length(), 32 * 32 * 3)
  for i in 0..<f444.data.length() {
    assert_eq(f444.data[i].to_int(), 128)
  }
}

///|
test "theora header packets in the packet stream reconfigure" {
  let dec = TheoraDecoder::new()
  // ident packet, then setup packet, then a keyframe
  ignore(dec.decode(test_theora_ident(0, 32, 32, 32, 32, 0, 0)))
  assert_eq(dec.error_count(), 0)
  assert_true(dec.is_initialized())
  ignore(dec.decode(test_theora_setup()))
  assert_eq(dec.error_count(), 0)
  assert_true(dec.is_initialized())
  let frames = dec.decode(test_theora_keyframe(1))
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].data.length(), 1536)
  for i in 0..<frames[0].data.length() {
    assert_eq(frames[0].data[i].to_int(), 128)
  }
}

///|
test "theora malformed input is rejected and counted" {
  let dec = TheoraDecoder::new()
  dec.parse_extradata(b"not theora extradata")
  assert_true(dec.error_count() > 0)
  assert_true(!dec.is_initialized())
  let before = dec.error_count()
  let frames = dec.decode(test_theora_keyframe(0))
  assert_eq(frames.length(), 0)
  assert_true(dec.error_count() > before)
  let dec2 = TheoraDecoder::new()
  assert_eq(dec2.decode(b"").length(), 0)
  assert_true(dec2.error_count() > 0)
  // VP3 rejects a coded width below 18 (after 16-byte alignment: 16)
  let vp3 = TheoraDecoder::new_vp3(16, 32)
  assert_true(vp3.error_count() > 0)
  assert_eq(vp3.decode(test_theora_keyframe(0)).length(), 0)
}
///|
fn test_find_vlc_leaf(
  v : Vlc,
  node : Int,
  code : Int,
  depth : Int,
  target : Int,
) -> (Int, Int)? {
  if v.sym[node] == target {
    return Some((code, depth))
  }
  if v.sym[node] != vlc_invalid {
    return None
  }
  if v.c0[node] >= 0 {
    match test_find_vlc_leaf(v, v.c0[node], code << 1, depth + 1, target) {
      Some(r) => return Some(r)
      None => ()
    }
  }
  if v.c1[node] >= 0 {
    match
      test_find_vlc_leaf(v, v.c1[node], (code << 1) | 1, depth + 1, target) {
      Some(r) => return Some(r)
      None => ()
    }
  }
  None
}

///|
test "VP3 synthetic keyframe decodes flat 128" {
  let dec = TheoraDecoder::new_vp3(32, 32)
  assert_eq(dec.error_count(), 0)
  let p = TestBitPacker::new()
  // keyframe (0 = key), skipped bit, q index
  p.bits(0, 1)
  p.bits(0, 1)
  p.bits(10, 6)
  // VP3 keyframe header: width/height codes, 5-bit version, coding type
  // flag and 2 reserved bits.
  p.bits(0, 4)
  p.bits(0, 4)
  p.bits(1, 5)
  p.bits(0, 1)
  p.bits(0, 2)
  // DC table indices (both use fixed table 0)
  p.bits(0, 4)
  p.bits(0, 4)
  let code = test_find_vlc_leaf(dec.coeff_vlcs[0], 0, 0, 0, 6)
  guard code is Some((token_code, token_len)) else {
    fail("token 6 not present in DC table 0")
  }
  p.bits(token_code, token_len)
  p.bits(0, 12)
  p.bits(0, 16)
  let frames = dec.decode(p.finish())
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width, 32)
  assert_eq(frames[0].height, 32)
  assert_eq(frames[0].pix_fmt, "yuv420p")
  assert_eq(frames[0].data.length(), 1536)
  for i in 0..<frames[0].data.length() {
    assert_eq(frames[0].data[i].to_int(), 128)
  }
}

///|
test "VP3 IDCT and DC-add DSP paths" {
  // idct_dc_add with block[0] = 64 -> dc = (64 + 15) >> 5 = 2
  let plane = Array::make(64, b'\x10')
  let block = Array::make(64, 0)
  block[0] = 64
  vp3_idct_dc_add(plane, 0, 8, block)
  assert_eq(block[0], 0)
  for i in 0..<64 {
    assert_eq(plane[i].to_int(), 18)
  }
  // idct_put with all-zero block fills 128 and clears the block
  let plane2 = Array::make(64, b'\x00')
  let block2 = Array::make(64, 0)
  vp3_idct_put(plane2, 0, 8, block2)
  for i in 0..<64 {
    assert_eq(plane2[i].to_int(), 128)
    assert_eq(block2[i], 0)
  }
  // DC-only idct_put gives a uniform block brighter than 128
  let plane3 = Array::make(64, b'\x00')
  let block3 = Array::make(64, 0)
  block3[0] = 4096
  vp3_idct_put(plane3, 0, 8, block3)
  let v0 = plane3[0].to_int()
  assert_true(v0 > 128)
  for i in 0..<64 {
    assert_eq(plane3[i].to_int(), v0)
    assert_eq(block3[i], 0)
  }
}

///|
test "Theora VLC decodes signed motion vector components" {
  let (_, _, _, motion, invalid_tables) = build_static_vlcs()
  assert_eq(invalid_tables, 0)
  // The first three length-3 codewords are 000, 001, and 010.
  let bits = TheoraBits::new(b"\x05\x00")
  assert_eq(motion.decode(bits), 0)
  assert_eq(motion.decode(bits), 1)
  assert_eq(motion.decode(bits), -1)
}
