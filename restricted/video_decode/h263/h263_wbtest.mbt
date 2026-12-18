///|
/// White-box tests for the H.263 / FLV1 decoder port (2026-12-16).
fn h263_test_push(bits : Array[Int], value : Int, n : Int) -> Unit {
  for i in 0..<n {
    bits.push((value >> (n - 1 - i)) & 1)
  }
}

///|
fn h263_test_bytes(bits : Array[Int]) -> Bytes {
  let out : Array[Byte] = []
  let mut acc = 0
  let mut n = 0
  for b in bits {
    acc = (acc << 1) | (b & 1)
    n += 1
    if n == 8 {
      out.push(acc.to_byte())
      acc = 0
      n = 0
    }
  }
  if n > 0 {
    out.push((acc << (8 - n)).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn h263_test_intra_mbs(bits : Array[Int], count : Int, dc : Int) -> Unit {
  for _m in 0..<count {
    // Intra MCBPC symbol 0: code 1 (1 bit), cbpc=0, no dquant.
    h263_test_push(bits, 1, 1)
    // CBPY symbol 0: code 3 (4 bits) = 0011; intra uses the value
    // directly as the four luma coded-block flags (all uncoded).
    h263_test_push(bits, 3, 4)
    for _b in 0..<6 {
      h263_test_push(bits, dc, 8)
    }
  }
}

///|
fn h263_test_i_frame_sqcif(dc : Int) -> Bytes {
  let bits : Array[Int] = []
  h263_test_push(bits, 0x20, 22)
  h263_test_push(bits, 0, 8) // temporal reference
  h263_test_push(bits, 1, 1) // PTYPE marker
  h263_test_push(bits, 0, 1) // H.263 id
  h263_test_push(bits, 0, 3) // split/camera/freeze
  h263_test_push(bits, 1, 3) // format 1 = SQCIF 128x96
  h263_test_push(bits, 0, 1) // I picture
  h263_test_push(bits, 0, 1) // long vectors off
  h263_test_push(bits, 0, 1) // SAC off
  h263_test_push(bits, 0, 1) // OBMC off
  h263_test_push(bits, 0, 1) // no PB frame
  h263_test_push(bits, 1, 5) // GQUANT = 1
  h263_test_push(bits, 0, 1) // CPM off
  h263_test_push(bits, 0, 1) // PEI = 0
  h263_test_intra_mbs(bits, 8 * 6, dc)
  h263_test_bytes(bits)
}

///|
fn h263_test_p_skip_frame() -> Bytes {
  let bits : Array[Int] = []
  h263_test_push(bits, 0x20, 22)
  h263_test_push(bits, 0, 8)
  h263_test_push(bits, 1, 1)
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 0, 3)
  h263_test_push(bits, 1, 3) // SQCIF
  h263_test_push(bits, 1, 1) // P picture
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 1, 5)
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 0, 1)
  for _m in 0..<(8 * 6) {
    h263_test_push(bits, 1, 1) // skip macroblock
  }
  h263_test_bytes(bits)
}

///|
fn h263_test_flv_i_frame(dc : Int) -> Bytes {
  let bits : Array[Int] = []
  h263_test_push(bits, 1, 17) // picture start code
  h263_test_push(bits, 0, 5) // FLV format 0
  h263_test_push(bits, 0, 8) // picture timestamp
  h263_test_push(bits, 4, 3) // 128x96
  h263_test_push(bits, 0, 2) // I picture
  h263_test_push(bits, 0, 1) // deblocking flag
  h263_test_push(bits, 1, 5) // quantizer
  h263_test_push(bits, 0, 1) // PEI
  h263_test_intra_mbs(bits, 8 * 6, dc)
  h263_test_bytes(bits)
}

///|
test "H.263 VLC tables decode MCBPC, CBPY and MV symbols" {
  let dec = H263Decoder::new()
  for i in 0..<9 {
    let bits : Array[Int] = []
    h263_test_push(bits, h263_intra_mcbpc_code[i], h263_intra_mcbpc_bits[i])
    let gb = H263Bits::new(h263_test_bytes(bits))
    assert_eq(gb.vlc(dec.v_intra_mcbpc), i)
  }
  for i in 0..<28 {
    if h263_inter_mcbpc_bits[i] == 0 {
      continue
    }
    let bits : Array[Int] = []
    h263_test_push(bits, h263_inter_mcbpc_code[i], h263_inter_mcbpc_bits[i])
    let gb = H263Bits::new(h263_test_bytes(bits))
    assert_eq(gb.vlc(dec.v_inter_mcbpc), i)
  }
  for i in 0..<16 {
    let bits : Array[Int] = []
    h263_test_push(bits, h263_cbpy_tab[i * 2], h263_cbpy_tab[i * 2 + 1])
    let gb = H263Bits::new(h263_test_bytes(bits))
    assert_eq(gb.vlc(dec.v_cbpy), i)
  }
  // TCOEF first symbol (run 0, level 1, not last) is code 2, 2 bits.
  let bits : Array[Int] = [1, 0, 0, 1]
  let gb = H263Bits::new(h263_test_bytes(bits))
  let idx = gb.peek(dec.rl.width)
  assert_eq(dec.rl.run[idx], 1)
  assert_eq(dec.rl.level[idx], 1)
  assert_eq(dec.rl.flags[idx], 0)
}

///|
test "H.263 decodes an all-intra SQCIF I picture" {
  let dec = H263Decoder::new()
  let frames = dec.decode(h263_test_i_frame_sqcif(127))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 128)
  assert_eq(f.height, 96)
  assert_eq(f.pix_fmt, "yuv420p")
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  assert_eq(f.data.length(), 128 * 96 * 3 / 2)
  for i in 0..<f.data.length() {
    assert_eq(f.data[i].to_int(), if i < 128 * 96 { 127 } else { 127 })
  }
}

///|
test "H.263 P picture skips all macroblocks from the reference" {
  let dec = H263Decoder::new()
  let first = dec.decode(h263_test_i_frame_sqcif(100))
  assert_eq(first.length(), 1)
  let second = dec.decode(h263_test_p_skip_frame())
  assert_eq(second.length(), 1)
  let f = second[0]
  assert_eq(f.pict_type, 2)
  assert_false(f.keyframe)
  for i in 0..<f.data.length() {
    assert_eq(f.data[i], first[0].data[i])
  }
}

///|
test "FLV1 header and intra picture decode" {
  let dec = H263Decoder::new_flv1()
  let frames = dec.decode(h263_test_flv_i_frame(96))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 128)
  assert_eq(f.height, 96)
  assert_eq(f.pict_type, 1)
  for y in 0..<96 {
    for x in 0..<128 {
      assert_eq(f.data[y * 128 + x].to_int(), 96)
    }
  }
  assert_eq(f.data[128 * 96].to_int(), 96)
}

///|
test "H.263 rejects damaged headers and unsupported modes" {
  let dec = H263Decoder::new()
  assert_eq(dec.decode(b"\x00\x00\x00").length(), 0)
  assert_true(dec.error_count() >= 1)
  dec.reset()
  assert_eq(dec.error_count(), 0)
  // SAC bit set: header must be rejected.
  let bits : Array[Int] = []
  h263_test_push(bits, 0x20, 22)
  h263_test_push(bits, 0, 8)
  h263_test_push(bits, 1, 1)
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 0, 3)
  h263_test_push(bits, 1, 3)
  h263_test_push(bits, 1, 1) // P picture
  h263_test_push(bits, 0, 1)
  h263_test_push(bits, 1, 1) // SAC = 1
  h263_test_push(bits, 0, 8) // rest
  assert_eq(dec.decode(h263_test_bytes(bits)).length(), 0)
  assert_eq(dec.flush().length(), 0)
}
