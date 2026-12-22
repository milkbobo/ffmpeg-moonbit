///|
/// White-box tests for the MSMPEG4 / WMV decoder port. All bitstreams are
/// synthetic and hand-built with the helper below.

///|
priv struct WmvTestBits {
  bits : Array[Int]
}

///|
fn WmvTestBits::new() -> WmvTestBits {
  { bits: [] }
}

///|
fn WmvTestBits::put1(self : WmvTestBits, v : Int) -> Unit {
  self.bits.push(v & 1)
}

///|
fn WmvTestBits::put(self : WmvTestBits, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    self.bits.push((v >> (n - 1 - i)) & 1)
  }
}

///|
fn WmvTestBits::encode012(self : WmvTestBits, v : Int) -> Unit {
  if v == 0 {
    self.put1(0)
  } else if v == 1 {
    self.put1(1)
    self.put1(0)
  } else {
    self.put1(1)
    self.put1(1)
  }
}

///|
fn WmvTestBits::to_bytes(self : WmvTestBits) -> Bytes {
  while self.bits.length() % 8 != 0 {
    self.bits.push(0)
  }
  let out = Array::make(self.bits.length() / 8, b'\x00')
  for i in 0..<out.length() {
    let mut v = 0
    for j in 0..<8 {
      v = (v << 1) | self.bits[i * 8 + j]
    }
    out[i] = v.to_byte()
  }
  Bytes::from_array(out)
}

///|
fn wmv_test_all_128(data : Bytes) -> Bool {
  for b in data {
    if b != b'\x80' {
      return false
    }
  }
  true
}

///|
test "wmv1: synthetic I frame decodes a uniform 128 picture" {
  let b = WmvTestBits::new()
  // picture header: I, qscale 2, one slice (code 0x17)
  b.put(0, 2)
  b.put(2, 5)
  b.put(0x17, 5)
  // WMV1 ext header (budget 32 bits, 17 bits of fields)
  b.put(0, 5) // fps
  b.put(0, 11) // bit_rate = 0
  b.put1(0) // flipflop_rounding
  // bit_rate <= MBAC: per_mb_rl_table = 0
  b.encode012(2) // rl_chroma_table_index
  b.encode012(2) // rl_table_index
  b.put1(0) // dc_table_index
  // macroblock: intra CBP code 0, ac_pred = 0
  b.put1(1) // ff_msmp4_mb_i_vlc symbol 0
  b.put1(0) // ac_pred
  // 6 DC symbols: luma symbol 0 = bit 1; chroma symbol 0 = bits 00
  for _ in 0..<4 {
    b.put1(1)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  let dec = WmvDecoder::new_wmv1(16, 16)
  let frames = dec.decode(b.to_bytes())
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 16)
  assert_eq(f.height, 16)
  assert_eq(f.pix_fmt, "yuv420p")
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  assert_eq(f.data.length(), 16 * 16 + 2 * 8 * 8)
  assert_true(wmv_test_all_128(f.data))
  assert_eq(dec.error_count(), 0)
}

///|
test "wmv2: extradata and synthetic I frame decode a uniform 128 picture" {
  let ext = WmvTestBits::new()
  ext.put(0, 5) // fps
  ext.put(0, 11) // bit_rate
  ext.put1(0) // mspel_bit
  ext.put1(0) // loop_filter
  ext.put1(0) // abt_flag
  ext.put1(0) // j_type_bit
  ext.put1(0) // top_left_mv_flag
  ext.put1(0) // per_mb_rl_bit
  ext.put(1, 3) // slice code = 1
  let dec = WmvDecoder::new_wmv2(16, 16)
  dec.parse_extradata(ext.to_bytes())
  assert_eq(dec.error_count(), 0)
  let b = WmvTestBits::new()
  b.put1(0) // I frame
  b.put(0, 7) // I7
  b.put(2, 5) // qscale
  // secondary I header
  b.encode012(2) // rl_chroma
  b.encode012(2) // rl_table
  b.put1(0) // dc_table
  // macroblock: intra code 0, ac_pred 0, DC symbols
  b.put1(1)
  b.put1(0)
  for _ in 0..<4 {
    b.put1(1)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  // trailing bits for the minimum frame size check
  for _ in 0..<8 {
    b.put1(0)
  }
  let frames = dec.decode(b.to_bytes())
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 16)
  assert_eq(f.height, 16)
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  assert_true(wmv_test_all_128(f.data))
  assert_eq(dec.error_count(), 0)
}

///|
test "wmv2: P frame with all MBs skipped copies the reference picture" {
  let ext = WmvTestBits::new()
  ext.put(0, 5)
  ext.put(0, 11)
  ext.put1(0) // mspel_bit
  ext.put1(0) // loop_filter
  ext.put1(0) // abt_flag
  ext.put1(0) // j_type_bit
  ext.put1(0) // top_left_mv_flag
  ext.put1(0) // per_mb_rl_bit
  ext.put(1, 3)
  let dec = WmvDecoder::new_wmv2(16, 16)
  dec.parse_extradata(ext.to_bytes())
  // I frame
  let i = WmvTestBits::new()
  i.put1(0)
  i.put(0, 7)
  i.put(2, 5)
  i.encode012(2)
  i.encode012(2)
  i.put1(0)
  i.put1(1)
  i.put1(0)
  for _ in 0..<4 {
    i.put1(1)
  }
  for _ in 0..<2 {
    i.put(0, 2)
  }
  for _ in 0..<8 {
    i.put1(0)
  }
  assert_eq(dec.decode(i.to_bytes()).length(), 1)
  // P frame: skip_type MPEG with one skip bit
  let p = WmvTestBits::new()
  p.put1(1) // P frame
  p.put(2, 5)
  p.put(1, 2) // skip_type = MPEG
  p.put1(1) // the single MB is skipped
  p.encode012(0) // cbp_index
  p.encode012(0) // rl_table_index
  p.put1(0) // dc_table
  p.put1(0) // mv_table
  for _ in 0..<32 {
    p.put1(0)
  }
  let frames = dec.decode(p.to_bytes())
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.pict_type, 2)
  assert_false(f.keyframe)
  assert_true(wmv_test_all_128(f.data))
  assert_eq(dec.error_count(), 0)
}

///|
test "msmpeg4v3: synthetic I frame decodes a uniform 128 picture" {
  let b = WmvTestBits::new()
  b.put(0, 2) // I
  b.put(2, 5) // qscale
  b.put(0x17, 5) // one slice
  b.encode012(2) // rl_chroma
  b.encode012(2) // rl_table
  b.put1(0) // dc_table
  b.put1(1) // intra code 0
  b.put1(0) // ac_pred
  for _ in 0..<4 {
    b.put1(1)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  let dec = WmvDecoder::new_msmpeg4v3(16, 16)
  let frames = dec.decode(b.to_bytes())
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 16)
  assert_eq(f.height, 16)
  assert_eq(f.pict_type, 1)
  assert_true(wmv_test_all_128(f.data))
  assert_eq(dec.error_count(), 0)
}

///|
test "wmv: malformed headers count errors without emitting frames" {
  let dec = WmvDecoder::new_wmv1(16, 16)
  assert_eq(dec.decode(Bytes::make(1, b'\x00')).length(), 0)
  assert_true(dec.error_count() > 0)
  let bad = WmvDecoder::new_wmv1(0, 16)
  assert_eq(bad.decode(Bytes::make(8, b'\x00')).length(), 0)
  assert_true(bad.error_count() > 0)
  let w2 = WmvDecoder::new_wmv2(16, 16)
  w2.parse_extradata(b"\x00\x00\x00\x00")
  assert_true(w2.error_count() > 0)
}
///|
test "msmpeg4v2: synthetic I frame decodes a uniform 128 picture" {
  let b = WmvTestBits::new()
  b.put(0, 2) // I
  b.put(2, 5) // qscale
  b.put(0x17, 5) // one slice
  // V2 I: intra MCBPC symbol 0 (code 1/1), ac_pred 0, CBPY symbol 0
  b.put1(1)
  b.put1(0)
  b.put(3, 4) // ff_h263_cbpy_tab[0] = code 3, len 4
  // V2 DC: luma level 0 = code 4/3; chroma level 0 = code 0/2
  for _ in 0..<4 {
    b.put(4, 3)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  let dec = WmvDecoder::new_msmpeg4v2(16, 16)
  let frames = dec.decode(b.to_bytes())
  assert_eq(frames.length(), 1)
  assert_true(wmv_test_all_128(frames[0].data))
  assert_eq(dec.error_count(), 0)
}

///|
test "wmv1: P frame with zero motion and no residual copies the reference" {
  let b = WmvTestBits::new()
  // I frame
  b.put(0, 2)
  b.put(2, 5)
  b.put(0x17, 5)
  b.put(0, 5)
  b.put(0, 11)
  b.put1(0)
  b.encode012(2)
  b.encode012(2)
  b.put1(0)
  b.put1(1) // intra code 0
  b.put1(0) // ac_pred
  for _ in 0..<4 {
    b.put1(1)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  let dec = WmvDecoder::new_wmv1(16, 16)
  assert_eq(dec.decode(b.to_bytes()).length(), 1)
  // P frame
  let p = WmvTestBits::new()
  p.put(1, 2) // P
  p.put(2, 5) // qscale
  p.put1(0) // use_skip_mb_code = 0
  p.encode012(2) // rl_table_index
  p.put1(0) // dc_table
  p.put1(0) // mv_table
  p.put(1, 2) // mb_non_intra symbol 64: not intra, cbp 0
  p.put(0, 8) // MV escape symbol 0 (code 0, len 8)
  p.put(32, 6) // raw mx = 32 -> delta 0
  p.put(32, 6) // raw my = 32 -> delta 0
  let frames = dec.decode(p.to_bytes())
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].pict_type, 2)
  assert_false(frames[0].keyframe)
  assert_true(wmv_test_all_128(frames[0].data))
  assert_eq(dec.error_count(), 0)
}
///|
test "WMV motion VLC tables preserve the escape code positions" {
  let decoder = WmvDecoder::new_wmv1(16, 16)
  for table, escape_length in [8, 4] {
    let bits = WmvTestBits::new()
    let escape = if table == 0 { 0 } else { 0xB }
    bits.put(escape, escape_length)
    bits.put(35, 6)
    bits.put(30, 6)
    decoder.mv_table_index = table
    decoder.gb = WmvBits::new(bits.to_bytes())
    assert_eq(decoder.decode_motion_msmp4(4, 1), Some((7, -1)))
    assert_eq(decoder.gb.pos, escape_length + 12)
  }
}
///|
fn wmv_test_put_vlc_symbol(
  b : WmvTestBits,
  pairs : Array[Int],
  count : Int,
  symbol : Int,
) -> Unit raise {
  let mut code : UInt64 = 0UL
  for i in 0..<count {
    let sym = pairs[i * 2]
    let len = pairs[i * 2 + 1]
    if len > 0 {
      if sym == symbol {
        b.put((code >> (32 - len)).to_int(), len)
        return
      }
      code = code + (1UL << (32 - len))
    }
  }
  fail("symbol \{symbol} is not in the VLC table")
}

///|
test "wmv2: synthetic IntraX8 I frame decodes a uniform 128 picture" {
  let ext = WmvTestBits::new()
  ext.put(0, 5) // fps
  ext.put(0, 11) // bit_rate
  ext.put1(0) // mspel_bit
  ext.put1(0) // loop_filter
  ext.put1(0) // abt_flag
  ext.put1(1) // j_type_bit
  ext.put1(0) // top_left_mv_flag
  ext.put1(0) // per_mb_rl_bit
  ext.put(1, 3) // slice code = 1
  let dec = WmvDecoder::new_wmv2(16, 16)
  dec.parse_extradata(ext.to_bytes())
  assert_eq(dec.error_count(), 0)
  let b = WmvTestBits::new()
  b.put1(0) // I frame
  b.put(0, 7) // I7
  b.put(2, 5) // qscale 2 (lowquant tables)
  b.put1(1) // j_type = 1
  b.put1(0) // IntraX8 use_quant_matrix
  // DC-only blocks with DC level 0 and final = 1 (symbol 17), table index 0.
  b.put(0, 3) // first luma block uses DC mode 1
  wmv_test_put_vlc_symbol(b, x8_dc_list[1][0], 34, 17)
  b.put(0, 3) // the remaining luma blocks use DC mode 0
  wmv_test_put_vlc_symbol(b, x8_dc_list[1][0], 34, 17)
  for _ in 0..<2 {
    wmv_test_put_vlc_symbol(b, x8_dc_list[1][0], 34, 17)
  }
  b.put(0, 3) // chroma blocks use DC mode 2
  wmv_test_put_vlc_symbol(b, x8_dc_list[1][0], 34, 17)
  wmv_test_put_vlc_symbol(b, x8_dc_list[1][0], 34, 17)
  let frames = dec.decode(b.to_bytes())
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 16)
  assert_eq(f.height, 16)
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  assert_true(dec.j_type)
  assert_true(wmv_test_all_128(f.data))
}
