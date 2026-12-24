///|
/// White-box tests for the MPEG-4 Part 2 Visual decoder port (2026-12-16).
/// Bitstreams here are synthetic and self-constructed; no external reference
/// decoder or FFmpeg bit-exact vectors were available in this workspace.
/// The tables exercised here are LGPL-2.1-or-later FFmpeg ports (see
/// `mpeg4_tables.mbt`); this test file is original test code.
priv struct Mpeg4TestBits {
  data : Array[Byte]
  mut cur : Int
  mut count : Int
}

///|
fn Mpeg4TestBits::new() -> Mpeg4TestBits {
  { data: [], cur: 0, count: 0 }
}

///|
fn Mpeg4TestBits::put(
  self : Mpeg4TestBits,
  value : Int,
  n : Int,
) -> Unit {
  for i in 0..<n {
    let bit = (value >> (n - 1 - i)) & 1
    self.cur = (self.cur << 1) | bit
    self.count += 1
    if self.count == 8 {
      self.data.push(self.cur.to_byte())
      self.cur = 0
      self.count = 0
    }
  }
}

///|
fn Mpeg4TestBits::finish(self : Mpeg4TestBits) -> Array[Byte] {
  while self.count != 0 {
    self.put(0, 1)
  }
  self.data.copy()
}

///|
fn mpeg4_test_push_start(out : Array[Byte], code : Int) -> Unit {
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x01')
  out.push(code.to_byte())
}

///|
fn mpeg4_test_vol_payload(
  width : Int32,
  height : Int32,
  vol_control : Bool,
  low_delay : Bool,
  res : Int32,
  vo_type : Int32,
  resync_markers~ : Bool = false,
) -> Array[Byte] {
  let b = Mpeg4TestBits::new()
  b.put(0, 1) // random_accessible_vol
  b.put(vo_type, 8)
  b.put(0, 1) // is_ol_id = 0 => vo_ver_id = 1
  b.put(1, 4) // aspect ratio
  if vol_control {
    b.put(1, 1)
    b.put(1, 2) // 4:2:0
    let ld = if low_delay { 1 } else { 0 }
    b.put(ld, 1)
    b.put(0, 1) // no vbv parameters
  } else {
    b.put(0, 1)
  }
  b.put(0, 2) // RECT shape
  b.put(1, 1) // marker
  b.put(res, 16)
  b.put(1, 1) // marker
  b.put(0, 1) // fixed_vop_rate = 0
  b.put(1, 1) // marker before width
  b.put(width, 13)
  b.put(1, 1) // marker before height
  b.put(height, 13)
  b.put(1, 1) // marker after height
  b.put(0, 1) // progressive_sequence
  b.put(1, 1) // obmc_disable
  b.put(0, 1) // vol_sprite_usage = 0
  b.put(0, 1) // not_8_bit
  b.put(0, 1) // H.263 quantization
  b.put(1, 1) // complexity_estimation_disable
  b.put(if resync_markers { 0 } else { 1 }, 1) // resync_marker_disabled
  b.put(0, 1) // data_partitioning
  b.put(0, 1) // scalability
  b.finish()
}

///|
fn mpeg4_test_i_vop_payload(
  qscale : Int32,
  sliced~ : Bool = false,
) -> Array[Byte] {
  let b = Mpeg4TestBits::new()
  b.put(0, 2) // I
  b.put(0, 1) // time_incr terminator
  b.put(1, 1) // marker before time_increment
  b.put(0, 4) // time_increment = 0
  b.put(1, 1) // marker before vop_coded
  b.put(1, 1) // vop_coded
  b.put(0, 3) // intra_dc_threshold index 0 => 99
  b.put(qscale, 5)
  mpeg4_test_write_i_mb(b)
  if sliced {
    let stuffing = 8 - b.count
    b.put((1 << (stuffing - 1)) - 1, stuffing)
    b.put(1, 17) // I-VOP resync marker
    b.put(1, 2) // First macroblock in the new slice.
    b.put(3, 5) // Packet qscale.
    b.put(0, 1) // No header extension.
    for _ in 0..<3 {
      mpeg4_test_write_i_mb(b)
    }
  }
  b.finish()
}

///|
fn mpeg4_test_write_i_mb(b : Mpeg4TestBits) -> Unit {
  // One 16x16 intra macroblock with DC-only, uncoded AC blocks.
  b.put(1, 1) // intra MCBPC symbol 0 (code 1, 1 bit)
  b.put(0, 1) // ac_pred = 0
  b.put(3, 4) // cbpy symbol 0 (code 3, 4 bits)
  for _i in 0..<4 {
    b.put(3, 3) // luma DC category 0
  }
  for _i in 0..<2 {
    b.put(3, 2) // chroma DC category 0
  }
}

///|
test "MPEG-4 I-VOP resumes from a video packet inside a macroblock row" {
  let decoder = Mpeg4Decoder::new()
  let vol = mpeg4_test_vol_payload(
    32,
    32,
    true,
    true,
    16,
    1,
    resync_markers=true,
  )
  let frames = decoder.decode(
    mpeg4_test_stream(vol, mpeg4_test_i_vop_payload(1, sliced=true)),
  )
  assert_eq(decoder.errors, 0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width, 32)
  assert_eq(frames[0].height, 32)
  assert_true(mpeg4_test_all_equal(frames[0], 128))
}

///|
fn mpeg4_test_p_vop_payload(
  skip : Bool,
  time_increment : Int,
) -> Array[Byte] {
  let b = Mpeg4TestBits::new()
  b.put(1, 2) // P
  b.put(0, 1) // time_incr terminator
  b.put(1, 1) // marker
  b.put(time_increment, 4)
  b.put(1, 1) // marker
  b.put(1, 1) // vop_coded
  b.put(0, 1) // no_rounding
  b.put(0, 3) // intra_dc_threshold
  b.put(1, 5) // qscale = 1
  b.put(1, 3) // f_code = 1
  if skip {
    b.put(1, 1) // skipped macroblock
  } else {
    b.put(0, 1) // not skipped
    b.put(1, 1) // inter MCBPC symbol 0
    b.put(3, 2) // cbpy symbol 15 -> luma cbp 0
    b.put(1, 1) // mv x code 0
    b.put(1, 1) // mv y code 0
  }
  b.finish()
}

///|
fn mpeg4_test_b_direct_vop_payload(time_increment : Int) -> Array[Byte] {
  let b = Mpeg4TestBits::new()
  b.put(2, 2) // B
  b.put(0, 1) // time_incr terminator
  b.put(1, 1) // marker
  b.put(time_increment, 4)
  b.put(1, 1) // marker
  b.put(1, 1) // vop_coded
  b.put(0, 3) // intra_dc_threshold
  b.put(1, 5) // qscale = 1
  b.put(1, 3) // f_code = 1
  b.put(1, 3) // b_code = 1
  b.put(0, 1) // modb1 = 0
  b.put(1, 1) // modb2 = 1 => cbp = 0
  b.put(1, 1) // mb_type direct symbol 0
  b.put(1, 1) // direct mv x code 0
  b.put(1, 1) // direct mv y code 0
  b.finish()
}

///|
fn mpeg4_test_vop_packet(payload : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  mpeg4_test_push_start(out, 0xB6)
  for b in payload {
    out.push(b)
  }
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
fn mpeg4_test_vol_extradata(payload : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  mpeg4_test_push_start(out, 0x20)
  for b in payload {
    out.push(b)
  }
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
fn mpeg4_test_stream(
  vol_payload : Array[Byte],
  vop_payload : Array[Byte],
) -> Bytes {
  let out : Array[Byte] = []
  mpeg4_test_push_start(out, 0x20)
  for b in vol_payload {
    out.push(b)
  }
  mpeg4_test_push_start(out, 0xB6)
  for b in vop_payload {
    out.push(b)
  }
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
fn mpeg4_test_all_equal(frame : Mpeg4Frame, value : Int) -> Bool {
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
fn mpeg4_test_roundtrip_pairs(tab : Array[Int], count : Int) -> Unit raise {
  let vlc = m4_vlc_build_pairs(tab, count)
  for i in 0..<count {
    let code = tab[i * 2]
    let len = tab[i * 2 + 1]
    if len <= 0 {
      continue
    }
    let bw = Mpeg4TestBits::new()
    bw.put(code, len)
    bw.put(0, 16)
    let gb = M4Bits::new_at(Bytes::from_array(bw.finish()), 0)
    assert_eq(vlc.decode(gb), i)
  }
}

///|
fn mpeg4_test_roundtrip_codes(
  codes : Array[Int],
  lens : Array[Int],
  count : Int,
) -> Unit raise {
  let vlc = m4_vlc_build(codes, lens)
  for i in 0..<count {
    let len = lens[i]
    if len <= 0 {
      continue
    }
    let bw = Mpeg4TestBits::new()
    bw.put(codes[i], len)
    bw.put(0, 16)
    let gb = M4Bits::new_at(Bytes::from_array(bw.finish()), 0)
    assert_eq(vlc.decode(gb), i)
  }
}

///|
test "MPEG-4 VLC tables round-trip every defined symbol" {
  mpeg4_test_roundtrip_pairs(m4_dc_lum_tab, 13)
  mpeg4_test_roundtrip_pairs(m4_dc_chrom_tab, 13)
  mpeg4_test_roundtrip_pairs(m4_cbpy_tab, 16)
  mpeg4_test_roundtrip_pairs(m4_mv_tab, 33)
  mpeg4_test_roundtrip_pairs(m4_mb_type_b_tab, 4)
  mpeg4_test_roundtrip_codes(m4_intra_mcbpc_code, m4_intra_mcbpc_bits, 9)
  mpeg4_test_roundtrip_codes(m4_inter_mcbpc_code, m4_inter_mcbpc_bits, 28)
}

///|
test "MPEG-4 RL tables map codes to run, level and last flags" {
  let dec = Mpeg4Decoder::new()
  for i in 0..<102 {
    let code = m4_intra_vlc[i * 2]
    let len = m4_intra_vlc[i * 2 + 1]
    let idx = code << (dec.rl_intra.width - len)
    assert_eq(dec.rl_intra.len[idx], len)
    assert_eq(dec.rl_intra.flag[idx], 0)
    assert_eq(dec.rl_intra.level[idx], m4_intra_level[i])
    let extra = if i >= 67 {
      192
    } else {
      0
    }
    let run = m4_intra_run[i] + 1 + extra
    assert_eq(dec.rl_intra.run[idx], run)
  }
  for i in 0..<102 {
    let code = m4_inter_vlc[i * 2]
    let len = m4_inter_vlc[i * 2 + 1]
    let idx = code << (dec.rl_inter.width - len)
    assert_eq(dec.rl_inter.len[idx], len)
    assert_eq(dec.rl_inter.flag[idx], 0)
    assert_eq(dec.rl_inter.level[idx], m4_inter_level[i])
    let extra = if i >= 58 {
      192
    } else {
      0
    }
    let run = m4_inter_run[i] + 1 + extra
    assert_eq(dec.rl_inter.run[idx], run)
  }
  let ecode = m4_intra_vlc[102 * 2]
  let elen = m4_intra_vlc[102 * 2 + 1]
  let eidx = ecode << (dec.rl_intra.width - elen)
  assert_eq(dec.rl_intra.flag[eidx], 1)
}

///|
test "MPEG-4 intra AC decoder handles a normal coeff and third escape" {
  let dec = Mpeg4Decoder::new()
  let bw = Mpeg4TestBits::new()
  bw.put(0x2, 2) // intra symbol 0: run 0, level 1
  bw.put(0, 1) // positive sign
  bw.put(0x3, 7) // intra escape symbol
  bw.put(3, 2) // third escape prefix 11
  bw.put(1, 1) // last
  bw.put(0, 6) // run = 0
  bw.put(1, 1) // marker
  bw.put(1, 12) // level = +1
  bw.put(1, 1) // marker
  bw.put(0, 16) // padding
  dec.gb = M4Bits::new_at(Bytes::from_array(bw.finish()), 0)
  let blk : Array[Int32] = Array::make(64, 0)
  let ok = dec.decode_ac_coeffs(dec.rl_intra, blk, m4_zigzag, 0, 1, 0)
  assert_true(ok)
  assert_eq(blk[0], 0)
  assert_eq(blk[1], 1)
  assert_eq(blk[8], 1)
}

///|
test "MPEG-4 decodes a synthetic VOL and I-VOP to flat grey" {
  let dec = Mpeg4Decoder::new()
  let vol = mpeg4_test_vol_payload(16, 16, false, true, 16, 1)
  dec.parse_extradata(mpeg4_test_vol_extradata(vol))
  assert_eq(dec.error_count(), 0)
  let frames = dec.decode(mpeg4_test_vop_packet(mpeg4_test_i_vop_payload(1)))
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width, 16)
  assert_eq(frames[0].height, 16)
  assert_eq(frames[0].pix_fmt, "yuv420p")
  assert_eq(frames[0].pict_type, 1)
  assert_true(frames[0].keyframe)
  assert_true(mpeg4_test_all_equal(frames[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "MPEG-4 scan parses VOL and I-VOP from one packet" {
  let dec = Mpeg4Decoder::new()
  let data = mpeg4_test_stream(
    mpeg4_test_vol_payload(16, 16, false, true, 16, 1),
    mpeg4_test_i_vop_payload(1),
  )
  let frames = dec.decode(data)
  assert_eq(frames.length(), 1)
  assert_true(frames[0].keyframe)
  assert_true(mpeg4_test_all_equal(frames[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "MPEG-4 low-delay I then skipped P-VOP" {
  let dec = Mpeg4Decoder::new()
  dec.parse_extradata(
    mpeg4_test_vol_extradata(mpeg4_test_vol_payload(16, 16, false, true, 16, 1)),
  )
  let f0 = dec.decode(mpeg4_test_vop_packet(mpeg4_test_i_vop_payload(1)))
  assert_eq(f0.length(), 1)
  assert_eq(f0[0].pict_type, 1)
  let f1 = dec.decode(
    mpeg4_test_vop_packet(mpeg4_test_p_vop_payload(true, 1)),
  )
  assert_eq(f1.length(), 1)
  assert_eq(f1[0].pict_type, 2)
  assert_true(!f1[0].keyframe)
  assert_true(mpeg4_test_all_equal(f1[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "MPEG-4 reorders I/P/B with direct B and outputs delayed frame on flush" {
  let dec = Mpeg4Decoder::new()
  dec.parse_extradata(
    mpeg4_test_vol_extradata(
      mpeg4_test_vol_payload(16, 16, true, false, 16, 1),
    ),
  )
  let fi = dec.decode(mpeg4_test_vop_packet(mpeg4_test_i_vop_payload(1)))
  assert_eq(fi.length(), 0)
  let fp = dec.decode(
    mpeg4_test_vop_packet(mpeg4_test_p_vop_payload(false, 8)),
  )
  assert_eq(fp.length(), 1)
  assert_eq(fp[0].pict_type, 1)
  assert_true(fp[0].keyframe)
  assert_true(mpeg4_test_all_equal(fp[0], 128))
  let fb = dec.decode(
    mpeg4_test_vop_packet(mpeg4_test_b_direct_vop_payload(4)),
  )
  assert_eq(fb.length(), 1)
  assert_eq(fb[0].pict_type, 3)
  assert_true(!fb[0].keyframe)
  assert_true(mpeg4_test_all_equal(fb[0], 128))
  let delayed = dec.flush()
  assert_eq(delayed.length(), 1)
  assert_eq(delayed[0].pict_type, 2)
  assert_true(mpeg4_test_all_equal(delayed[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "MPEG-4 rejects a VOP without a VOL and a truncated VOL" {
  let dec = Mpeg4Decoder::new()
  let frames = dec.decode(mpeg4_test_vop_packet(mpeg4_test_i_vop_payload(1)))
  assert_eq(frames.length(), 0)
  assert_true(dec.error_count() > 0)
  let dec2 = Mpeg4Decoder::new()
  dec2.parse_extradata(Bytes::from_array([0, 0, 1, 0x20, 0xFF]))
  assert_true(dec2.error_count() > 0)
}
///|
test "MPEG-4 intra AC decoder handles first and second escapes" {
  let dec = Mpeg4Decoder::new()
  let maxl = dec.rl_intra.max_level[0]
  let bw = Mpeg4TestBits::new()
  bw.put(0x3, 7) // intra escape
  bw.put(0, 1) // first escape prefix 0
  bw.put(0x2, 2) // intra symbol 0 (run 0, level 1)
  bw.put(0, 1) // positive sign
  bw.put(0x3, 7) // escape for last coefficient
  bw.put(3, 2) // third escape prefix 11
  bw.put(1, 1) // last
  bw.put(0, 6) // run = 0
  bw.put(1, 1) // marker
  bw.put(1, 12) // level = +1
  bw.put(1, 1) // marker
  bw.put(0, 16)
  dec.gb = M4Bits::new_at(Bytes::from_array(bw.finish()), 0)
  let blk1 : Array[Int32] = Array::make(64, 0)
  let ok1 = dec.decode_ac_coeffs(dec.rl_intra, blk1, m4_zigzag, 0, 1, 0)
  assert_true(ok1)
  assert_eq(blk1[1].to_int(), 1 + maxl)
  assert_eq(blk1[8].to_int(), 1)

  let dec2 = Mpeg4Decoder::new()
  let maxr = dec2.rl_intra.max_run[1]
  let bw2 = Mpeg4TestBits::new()
  bw2.put(0x3, 7) // intra escape
  bw2.put(2, 2) // second escape prefix 10
  bw2.put(0x2, 2) // intra symbol 0 (run 0, level 1)
  bw2.put(0, 1) // positive sign
  bw2.put(0x3, 7) // escape for last coefficient
  bw2.put(3, 2) // third escape prefix 11
  bw2.put(1, 1) // last
  bw2.put(0, 6) // run = 0
  bw2.put(1, 1) // marker
  bw2.put(1, 12) // level = +1
  bw2.put(1, 1) // marker
  bw2.put(0, 16)
  dec2.gb = M4Bits::new_at(Bytes::from_array(bw2.finish()), 0)
  let blk2 : Array[Int32] = Array::make(64, 0)
  let ok2 = dec2.decode_ac_coeffs(dec2.rl_intra, blk2, m4_zigzag, 0, 1, 0)
  assert_true(ok2)
  let pos2 = maxr + 2
  assert_true(pos2 + 1 < 64)
  assert_eq(blk2[m4_zigzag[pos2]].to_int(), 1)
  assert_eq(blk2[m4_zigzag[pos2 + 1]].to_int(), 1)
}

///|
/// 16x16 10-bit 4:2:2 Studio Profile DPCM frame with flat 512 luma/chroma
/// (FFmpeg N-130592 `-f m4v` reference: 1024 bytes, MD5
/// `4ecd555d111592f69b0bded0ddec52d2`).
let mpeg4_studio_dpcm_b64 = "AAABAAAAAAEgB6HlUAQgCEVAAEAAQABAAIAAwAAAAAABtv//////////8AACAAAAAAG3CKABqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqoAGqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqoAGqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqg"

///|
test "Studio profile 10-bit 4:2:2 DPCM macroblock decodes to flat 512" {
  let data = @base64.decode(mpeg4_studio_dpcm_b64) catch {
    _ => fail("invalid studio fixture base64")
  }
  let dec = Mpeg4Decoder::new()
  let frames = dec.decode(data)
  assert_eq(dec.error_count(), 0)
  assert_eq(frames.length(), 1)
  let frame = frames[0]
  assert_eq(frame.width, 16)
  assert_eq(frame.height, 16)
  assert_eq(frame.pix_fmt, "yuv422p10le")
  assert_eq(frame.data.length(), 16 * 16 * 2 + 2 * 16 * 8 * 2)
  for i in 0..<frame.data.length() {
    let b = frame.data[i].to_int()
    assert_eq(b, if i % 2 == 0 { 0 } else { 2 })
  }
}

///|
test "GMC 1-point bilinear interpolation and AMV translation" {
  let src : Array[Int32] = []
  for r in 0..<4 {
    for c in 0..<4 {
      src.push(m4_i16(r * 16 + c))
    }
  }
  let dst = Array::make(16, m4_i16(0))
  m4_gmc1_part(dst, 0, 4, src, 0, 0, 2, 2, 4, 4, 128, 4, 4)
  assert_eq(dst[0].to_int(), 4)
  assert_eq(dst[1].to_int(), 5)
  assert_eq(dst[4].to_int(), 20)
  assert_eq(dst[5].to_int(), 21)
  // Border replication on a 4x4 plane: both sub-blocks clamp to (3, 3).
  m4_gmc1_part(dst, 0, 4, src, 3, 3, 2, 2, 4, 4, 128, 4, 4)
  assert_eq(dst[0].to_int(), 51)
  assert_eq(dst[1].to_int(), 51)
  assert_eq(dst[4].to_int(), 51)
  assert_eq(dst[5].to_int(), 51)

  let dec = Mpeg4Decoder::new()
  dec.f_code = 2
  dec.quarter_sample = true
  dec.sprite_warping_accuracy = 3
  dec.real_sprite_warping_points = 1
  dec.sprite_offset[0] = 16
  dec.sprite_offset[1] = -8
  assert_eq(dec.get_amv(0), 4)
  assert_eq(dec.get_amv(1), -2)
}
