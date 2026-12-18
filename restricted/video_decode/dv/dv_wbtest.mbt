///|
/// White-box tests for the DV/DVCPRO decoder port (2026-12-16).
/// The frames are synthetic DV frames with DC-only blocks and EOB markers;
/// no external FFmpeg reference vectors were available in this workspace.

///|
fn dv_test_make_frame(index : Int) -> Bytes {
  let p = dv_profiles[index]
  let buf : Array[Byte] = Array::make(p.frame_size, b'\x00')
  buf[3] = ((p.dsf << 7)).to_byte()
  let mut vaux = p.video_stype
  if p.dsf == 1 {
    vaux = vaux | 0x20
  }
  if index == 2 {
    buf[4] = b'\x01' // APT != 0 selects the PAL 4:1:1 profile
  }
  buf[80 * 5 + 48 + 3] = vaux.to_byte()
  let chunks = dv_init_work_chunks(p)
  for chunk in chunks {
    for mb in 0..<5 {
      let mb_byte = chunk.buf_offset * 80 + mb * 80
      let mut slot = mb_byte + 4
      for j in 0..<p.bpm {
        // DC=0 (9 bits), dct_mode=0, class1=0 => 12 zero bits, then EOB
        // code 0110 => byte 0 is zero, low nibble of byte 1 is 6.
        buf[slot + 1] = b'\x06'
        slot += p.block_sizes[j] / 8
      }
    }
  }
  Bytes::from_array(buf)
}

///|
fn dv_test_all_equal(frame : DvFrame, value : Int) -> Bool {
  if frame.data.length() == 0 {
    return false
  }
  for i in 0..<frame.data.length() {
    if frame.data[i].to_int() != value {
      return false
    }
  }
  true
}

///|
test "DV decodes synthetic DV25 frames to flat 128" {
  let cases = [
    (0, 720, 480, "yuv411p", 2, 0),
    (1, 720, 576, "yuv420p", 1, 1),
    (2, 720, 576, "yuv411p", 2, 0),
    (4, 720, 576, "yuv422p", 1, 0),
  ]
  for c in cases {
    let (index, w, h, fmt, lw, lh) = c
    let dec = DvDecoder::new()
    let frames = dec.decode(dv_test_make_frame(index))
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].width, w)
    assert_eq(frames[0].height, h)
    assert_eq(frames[0].pix_fmt, fmt)
    assert_eq(frames[0].log2_chroma_w, lw)
    assert_eq(frames[0].log2_chroma_h, lh)
    let cw = w >> lw
    let ch = h >> lh
    assert_eq(frames[0].data.length(), w * h + 2 * cw * ch)
    assert_true(dv_test_all_equal(frames[0], 128))
    assert_eq(dec.error_count(), 0)
  }
}

///|
test "DV decodes a synthetic DV100 1080i60 frame" {
  let dec = DvDecoder::new()
  let frames = dec.decode(dv_test_make_frame(5))
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width, 1280)
  assert_eq(frames[0].height, 1080)
  assert_eq(frames[0].pix_fmt, "yuv422p")
  assert_true(dv_test_all_equal(frames[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "DV profile detection picks the frame profile and rejects bad input" {
  let f0 = dv_test_make_frame(0)
  match dv_frame_profile(None, f0, f0.length()) {
    Some(p) => {
      assert_eq(p.width, 720)
      assert_eq(p.height, 480)
      assert_eq(p.pix_fmt, "yuv411p")
    }
    None => fail("expected NTSC profile")
  }
  let f2 = dv_test_make_frame(2)
  match dv_frame_profile(None, f2, f2.length()) {
    Some(p) => assert_eq(p.height, 576)
    None => fail("expected PAL 411 profile")
  }
  let f4 = dv_test_make_frame(4)
  match dv_frame_profile(None, f4, f4.length()) {
    Some(p) => {
      assert_eq(p.video_stype, 4)
      assert_eq(p.pix_fmt, "yuv422p")
    }
    None => fail("expected DV50 PAL profile")
  }
  let dec = DvDecoder::new()
  let frames = dec.decode(Bytes::make(100, b'\x00'))
  assert_eq(frames.length(), 0)
  assert_true(dec.error_count() > 0)
  let f1 = dv_test_make_frame(1)
  let short : Array[Byte] = []
  for i in 0..<(f1.length() - 1) {
    short.push(f1[i])
  }
  let dec2 = DvDecoder::new()
  let f2frames = dec2.decode(Bytes::from_array(short))
  assert_eq(f2frames.length(), 0)
  assert_true(dec2.error_count() > 0)
}
///|
test "DV AC decoder decodes one AC coefficient and EOB" {
  let bw = DvBitWriter::new()
  bw.put_bits(0, 3) // canonical code 000: run 0, level +1
  bw.put_bits(6, 4) // EOB code 0110
  bw.put_bits(0, 16)
  let gb = bw.to_bits()
  let info = DvBlockInfo::new()
  let block : Array[Int32] = Array::make(64, 0)
  let factors = Array::make(64, 16384)
  let ok = dv_decode_ac(gb, info, block, factors)
  assert_true(ok)
  assert_eq(block[1].to_int(), 1)
  assert_eq(info.pos, 129)
}

///|
test "DV 2x4x8 IDCT produces flat 128 from DC 1024" {
  let block : Array[Int32] = Array::make(64, 0)
  block[0] = 1024
  let dest : Array[Int32] = Array::make(64, 0)
  @shared.ff_simple_idct248_put_int16_8bit(dest, 8, block)
  for i in 0..<64 {
    assert_eq(dest[i].to_int(), 128)
  }
}
