// Checks for the MPEG-2 coding-extension syntax options (non-linear quantiser,
// alternate intra VLC table, alternate scan) and closed-loop rate control.
//
// MoonBit port by the project contributors, 2026-12-31.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// The 18-bit `bit_rate_value` and 10-bit `vbv_buffer_size_value` of a
/// sequence header.
fn m2e_opt_seq_fields(header : Bytes) -> (Int, Int) {
  let b8 = header[8].to_int()
  let b9 = header[9].to_int()
  let b10 = header[10].to_int()
  let b11 = header[11].to_int()
  let bit_rate = (b8 << 10) | (b9 << 2) | (b10 >> 6)
  let vbv = ((b10 & 0x1F) << 5) | (b11 >> 3)
  (bit_rate, vbv)
}

///|
/// The `q_scale_type`, `intra_vlc_format` and `alternate_scan` flags of the
/// first picture coding extension, or (-1, -1, -1) when absent.
fn m2e_opt_ext_flags(es : Bytes) -> (Int, Int, Int) {
  let n = es.length()
  for i in 0..<(n - 5) {
    if es[i].to_int() == 0 &&
      es[i + 1].to_int() == 0 &&
      es[i + 2].to_int() == 1 &&
      es[i + 3].to_int() == 0xB5 &&
      (es[i + 4].to_int() >> 4) == 8 {
      let b3 = es[i + 7].to_int()
      return ((b3 >> 4) & 1, (b3 >> 3) & 1, (b3 >> 2) & 1)
    }
  }
  (-1, -1, -1)
}

///|
fn m2e_opt_encode_ipb(
  enc : Mpeg2Encoder,
  frames : Array[(Bytes, Bytes, Bytes)],
) -> Bytes raise {
  let out : Array[Byte] = []
  for b in enc.sequence_header() {
    out.push(b)
  }
  let (y0, u0, v0) = frames[0]
  for b in enc.encode_frame(y0, u0, v0) {
    out.push(b)
  }
  let (y2, u2, v2) = frames[2]
  enc.set_temporal_reference(2)
  for b in enc.encode_p_frame(y2, u2, v2) {
    out.push(b)
  }
  let (y1, u1, v1) = frames[1]
  for b in enc.encode_b_frame(y1, u1, v1, temporal_reference=1) {
    out.push(b)
  }
  for b in mpeg2_sequence_end() {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "mpeg2 coding extension writes the requested syntax flags" {
  let enc = Mpeg2Encoder::new(48, 32)
  enc.set_quantiser_scale_code(6)
  enc.set_non_linear_quant(true)
  enc.set_intra_vlc_format(true)
  enc.set_alternate_scan(true)
  let frames = m1e_planes(48, 32, 3)
  let es = m2e_opt_encode_ipb(enc, frames)
  assert_eq(m2e_opt_ext_flags(es), (1, 1, 1))
  let (frames_out, errors) = m2e_decode_all(es)
  assert_eq(errors, 0)
  assert_eq(frames_out.length(), 3)
  // The MPEG-2 defaults keep all three flags clear.
  let plain = Mpeg2Encoder::new(48, 32)
  assert_eq(m2e_opt_ext_flags(m2e_opt_encode_ipb(plain, frames)), (0, 0, 0))
}

///|
test "mpeg2 non-linear quantiser changes reconstruction and decodes cleanly" {
  let frames = m1e_planes(48, 32, 1)
  let (y, u, v) = frames[0]
  let linear = Mpeg2Encoder::new(48, 32)
  linear.set_quantiser_scale_code(10)
  let s_linear : Array[Byte] = []
  for b in linear.sequence_header() { s_linear.push(b) }
  for b in linear.encode_frame(y, u, v) { s_linear.push(b) }
  let nonlinear = Mpeg2Encoder::new(48, 32)
  nonlinear.set_quantiser_scale_code(10)
  nonlinear.set_non_linear_quant(true)
  let s_nonlinear : Array[Byte] = []
  for b in nonlinear.sequence_header() { s_nonlinear.push(b) }
  for b in nonlinear.encode_frame(y, u, v) { s_nonlinear.push(b) }
  let (f_linear, e1) = m2e_decode_all(Bytes::from_array(s_linear))
  let (f_nonlinear, e2) = m2e_decode_all(Bytes::from_array(s_nonlinear))
  assert_eq(e1, 0)
  assert_eq(e2, 0)
  assert_eq(f_linear.length(), 1)
  assert_eq(f_nonlinear.length(), 1)
  assert_true(m2e_md5(f_linear[0].data) != m2e_md5(f_nonlinear[0].data))
}

///|
test "mpeg2 alternate intra VLC and alternate scan decode I P B pictures" {
  let frames = m1e_planes(48, 32, 3)
  let plain = Mpeg2Encoder::new(48, 32)
  plain.set_quantiser_scale_code(5)
  plain.set_motion_search(true)
  let base = m2e_opt_encode_ipb(plain, frames)
  for option in [1, 2, 3] {
    let enc = Mpeg2Encoder::new(48, 32)
    enc.set_quantiser_scale_code(5)
    enc.set_motion_search(true)
    if option == 1 || option == 3 {
      enc.set_alternate_scan(true)
    }
    if option == 2 || option == 3 {
      enc.set_intra_vlc_format(true)
    }
    let es = m2e_opt_encode_ipb(enc, frames)
    assert_eq(m2e_opt_ext_flags(es), (0, if option == 2 || option == 3 { 1 } else { 0 }, if option == 1 || option == 3 { 1 } else { 0 }))
    let (out, errors) = m2e_decode_all(es)
    assert_eq(errors, 0)
    assert_eq(out.length(), 3)
    let (base_out, base_errors) = m2e_decode_all(base)
    assert_eq(base_errors, 0)
    // Each option changes the coded bitstream while decoding to 3 frames.
    let differs = m2e_md5(es) != m2e_md5(base)
    assert_true(differs)
    assert_eq(out.length(), base_out.length())
  }
}

///|
test "mpeg2 rate control writes target bit rate and VBV size" {
  let enc = Mpeg2Encoder::new(48, 32)
  enc.set_quantiser_scale_code(4)
  enc.set_frame_rate_code(3)
  enc.set_bit_rate(48000)
  enc.set_vbv_buffer_size(65536)
  let header = enc.sequence_header()
  let (bit_rate_value, vbv_value) = m2e_opt_seq_fields(header)
  assert_eq(bit_rate_value, 120) // 48000 / 400
  assert_eq(vbv_value, 4) // 65536 / 16384
  let out : Array[Byte] = []
  for b in header {
    out.push(b)
  }
  let frames = m1e_planes(48, 32, 12)
  for i, (y, u, v) in frames {
    let picture = if i % 4 == 0 {
      enc.encode_frame(y, u, v)
    } else {
      enc.encode_p_frame(y, u, v)
    }
    for b in picture {
      out.push(b)
    }
    let full = enc.virtual_buffer_fullness()
    assert_true(full >= 0 && full <= 65536)
  }
  for b in mpeg2_sequence_end() {
    out.push(b)
  }
  let es = Bytes::from_array(out)
  let (decoded, errors) = m2e_decode_all(es)
  assert_eq(errors, 0)
  assert_eq(decoded.length(), 12)
}

///|
/// The 4-bit `level` of the sequence extension (second byte of the 8-bit
/// profile_and_level_indication).
fn m2e_opt_seq_level(header : Bytes) -> Int {
  let n = header.length()
  for i in 0..<(n - 6) {
    if header[i].to_int() == 0 &&
      header[i + 1].to_int() == 0 &&
      header[i + 2].to_int() == 1 &&
      header[i + 3].to_int() == 0xB5 &&
      (header[i + 4].to_int() >> 4) == 1 {
      return (header[i + 5].to_int() >> 4) & 0xF
    }
  }
  -1
}

///|
test "mpeg2 encoder covers High Level frame sizes and signals levels" {
  // 1920x1152 = 8640 macroblocks (High Level maximum) is now accepted.
  let high = Mpeg2Encoder::new(1920, 1152)
  assert_eq(m2e_opt_seq_level(high.sequence_header()), 4)
  // 1280x720 lies in the High-1440 level range.
  let mid = Mpeg2Encoder::new(1280, 720)
  assert_eq(m2e_opt_seq_level(mid.sequence_header()), 6)
  // 4:2:2 above 720x608 is 4:2:2 Profile @ High Level.
  let mid422 = Mpeg2Encoder::new(1280, 720)
  mid422.set_chroma_422(true)
  assert_eq(m2e_opt_seq_level(mid422.sequence_header()), 2)
  // Main Profile @ Main Level.
  assert_eq(m2e_opt_seq_level((Mpeg2Encoder::new(720, 576)).sequence_header()), 8)
  // 4:2:2 up to 720x608 is 4:2:2 Profile @ Main Level.
  let main422 = Mpeg2Encoder::new(720, 576)
  main422.set_chroma_422(true)
  assert_eq(m2e_opt_seq_level(main422.sequence_header()), 5)
  // Above the High Level macroblock budget or the 175-slice limit fails.
  let too_many : () -> Unit raise = fn() raise { ignore(Mpeg2Encoder::new(4095, 2800)) }
  assert_true(m1e_fails(too_many))
  let too_tall : () -> Unit raise = fn() raise { ignore(Mpeg2Encoder::new(16, 2801)) }
  assert_true(m1e_fails(too_tall))
  // MPEG-1 keeps its 8192-macroblock budget and 2800-line height limit.
  let m1_tall : () -> Unit raise = fn() raise { ignore(Mpeg1Encoder::new(16, 2801)) }
  assert_true(m1e_fails(m1_tall))
}

///|
test "mpeg2 defaults keep VBR sequence header and reject invalid rate options" {
  let enc = Mpeg2Encoder::new(48, 32)
  assert_eq(m2e_opt_seq_fields(enc.sequence_header()), (0x3FFFF, 1023))
  assert_eq(enc.virtual_buffer_fullness(), 0)
  let bad_rate : () -> Unit raise = fn() { let _ = (Mpeg2Encoder::new(48, 32)).set_bit_rate(-1) }
  assert_true(m1e_fails(bad_rate))
  let bad_vbv : () -> Unit raise = fn() { let _ = (Mpeg2Encoder::new(48, 32)).set_vbv_buffer_size(100) }
  assert_true(m1e_fails(bad_vbv))
  let disabled = Mpeg2Encoder::new(48, 32)
  disabled.set_bit_rate(0)
  disabled.set_vbv_buffer_size(0)
  assert_eq(m2e_opt_seq_fields(disabled.sequence_header()), (0x3FFFF, 1023))
}

///|
/// `escx`, `profile` and `level` from the sequence extension header.
fn m2e_opt_profile_fields(es : Bytes) -> (Int, Int, Int) {
  let n = es.length()
  for i in 0..<(n - 5) {
    if es[i].to_int() == 0 &&
      es[i + 1].to_int() == 0 &&
      es[i + 2].to_int() == 1 &&
      es[i + 3].to_int() == 0xB5 &&
      (es[i + 4].to_int() >> 4) == 1 {
      let a = es[i + 4].to_int()
      let b = es[i + 5].to_int()
      return ((a >> 3) & 1, a & 7, (b >> 4) & 15)
    }
  }
  (-1, -1, -1)
}

///|
test "mpeg2 profile and level selection writes the sequence extension" {
  let frames = m1e_planes(48, 32, 3)
  // Default 4:2:0 -> Main Profile @ Main Level, no escape bit.
  let main = Mpeg2Encoder::new(48, 32)
  let es_main = m2e_opt_encode_ipb(main, frames)
  assert_eq(m2e_opt_profile_fields(es_main), (0, 4, 8))
  let (dec_main, err_main) = m2e_decode_all(es_main)
  assert_eq(err_main, 0)
  assert_eq(dec_main.length(), 3)

  // Explicit level overrides the automatic one.
  let lv = Mpeg2Encoder::new(48, 32)
  lv.set_profile(4)
  lv.set_level(6)
  let es_lv = m2e_opt_encode_ipb(lv, frames)
  assert_eq(m2e_opt_profile_fields(es_lv), (0, 4, 6))
  let (_, err_lv) = m2e_decode_all(es_lv)
  assert_eq(err_lv, 0)

  // Simple Profile: I/P only, progressive 4:2:0.
  let sp = Mpeg2Encoder::new(48, 32)
  sp.set_profile(5)
  let out_sp : Array[Byte] = []
  for b in sp.sequence_header() { out_sp.push(b) }
  let (sy0, su0, sv0) = frames[0]
  for b in sp.encode_frame(sy0, su0, sv0) { out_sp.push(b) }
  let (sy2, su2, sv2) = frames[2]
  sp.set_temporal_reference(2)
  for b in sp.encode_p_frame(sy2, su2, sv2) { out_sp.push(b) }
  for b in mpeg2_sequence_end() { out_sp.push(b) }
  let es_sp = Bytes::from_array(out_sp)
  assert_eq(m2e_opt_profile_fields(es_sp), (0, 5, 8))
  let (dec_sp, err_sp) = m2e_decode_all(es_sp)
  assert_eq(err_sp, 0)
  assert_eq(dec_sp.length(), 2)
  let sp2 = Mpeg2Encoder::new(48, 32)
  sp2.set_profile(5)
  let (y, u, v) = frames[0]
  let _ = sp2.encode_frame(y, u, v)
  let b_fail : () -> Unit raise = fn() raise {
    let (y1, u1, v1) = frames[1]
    let _ = sp2.encode_b_frame(y1, u1, v1, temporal_reference=1)
  }
  assert_true(m1e_fails(b_fail))
  let sp3 = Mpeg2Encoder::new(48, 32)
  sp3.set_profile(5)
  sp3.set_interlaced(true)
  let il_fail : () -> Unit raise = fn() raise {
    let _ = sp3.encode_frame(y, u, v)
  }
  assert_true(m1e_fails(il_fail))

  // 4:2:2 Profile is the automatic choice for 4:2:2 input, escx = 1.
  let p422 = Mpeg2Encoder::new(48, 32)
  p422.set_chroma_422(true)
  assert_eq(m2e_opt_profile_fields(p422.sequence_header()), (1, 0, 5))

  // High Profile with 4:4:4 input.
  let high = Mpeg2Encoder::new(48, 32)
  high.set_chroma_444(true)
  assert_eq(m2e_opt_profile_fields(high.sequence_header()), (0, 1, 4))

  // Incompatible combinations fail when encoding a picture.
  let bad_main = Mpeg2Encoder::new(48, 32)
  bad_main.set_chroma_422(true)
  bad_main.set_profile(4)
  let main_fail : () -> Unit raise = fn() raise {
    let _ = bad_main.encode_frame(y, u, v)
  }
  assert_true(m1e_fails(main_fail))
  let bad_422 = Mpeg2Encoder::new(48, 32)
  bad_422.set_chroma_444(true)
  bad_422.set_profile(0)
  let f422_fail : () -> Unit raise = fn() raise {
    let _ = bad_422.encode_frame(y, u, v)
  }
  assert_true(m1e_fails(f422_fail))
  let bad_p = Mpeg2Encoder::new(48, 32)
  let pf : () -> Unit raise = fn() raise { bad_p.set_profile(2) }
  assert_true(m1e_fails(pf))
  let lf : () -> Unit raise = fn() raise { bad_p.set_level(0) }
  assert_true(m1e_fails(lf))
  let lf2 : () -> Unit raise = fn() raise { bad_p.set_level(16) }
  assert_true(m1e_fails(lf2))
}
