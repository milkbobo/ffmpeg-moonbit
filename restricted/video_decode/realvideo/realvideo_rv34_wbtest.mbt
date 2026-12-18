///|
/// White-box tests for the RealVideo RV30 / RV40 decoder port. All
/// bitstreams are synthetic and hand-built with the helpers below.

///|
priv struct Rv34TestBits {
  bits : Array[Int]
}

///|
fn Rv34TestBits::new() -> Rv34TestBits {
  { bits: [] }
}

///|
fn Rv34TestBits::put1(self : Rv34TestBits, v : Int) -> Unit {
  self.bits.push(v & 1)
}

///|
fn Rv34TestBits::put(self : Rv34TestBits, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    self.bits.push((v >> (n - 1 - i)) & 1)
  }
}

///|
fn Rv34TestBits::to_bytes(self : Rv34TestBits) -> Bytes {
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
fn rv34_test_packet(payload : Bytes) -> Bytes {
  let out = Array::make(9 + payload.length(), b'\x00')
  for i in 0..<payload.length() {
    out[9 + i] = payload[i]
  }
  Bytes::from_array(out)
}

///|
/// Canonical codeword lookup for the RV34 length tables (mirrors
/// `rv34_gen_vlc_ext` code assignment).
fn rv34_test_codeword_lens(
  lens : Array[Int],
  base : Int,
  size : Int,
  kind : Int,
  target : Int,
) -> (Int, Int) raise {
  let counts = Array::make(17, 0)
  for i in 0..<size {
    let l = lens[base + i]
    if l > 0 && l < 17 {
      counts[l] += 1
    }
  }
  let next = Array::make(17, 0)
  let mut code = 0
  for l in 1..<17 {
    next[l] = code
    code = (code + counts[l]) << 1
  }
  for i in 0..<size {
    let l = lens[base + i]
    if l <= 0 {
      continue
    }
    let cw = next[l]
    next[l] = cw + 1
    let s = match kind {
      1 => rv34_cbp_code[i]
      2 => rv34_modulo_three[i]
      3 => (rv34_modulo_three[i >> 4] << 4) | (i & 15)
      4 => (rv34_modulo_three[i >> 3] << 3) | (i & 7)
      _ => i
    }
    if s == target {
      return (cw, l)
    }
  }
  fail("rv34_test_codeword_lens: symbol not found")
}

///|
/// Sequential fractional codeword lookup for RV40 pair tables.
fn rv40_test_codeword_pairs(
  tab : Array[Int],
  base : Int,
  size : Int,
  target : Int,
) -> (Int, Int) raise {
  let mut code = 0
  for i in 0..<size {
    let l = tab[base + i * 2 + 1]
    if l <= 0 {
      continue
    }
    let cw = rv_ushr(code, 32 - l)
    if tab[base + i * 2] == target {
      return (cw, l)
    }
    code = code + (1 << (32 - l))
  }
  fail("rv40_test_codeword_pairs: symbol not found")
}

///|
fn rv40_test_codeword_mode2(k : Int, sym : Int) -> (Int, Int) raise {
  let mut code = 0
  for i in 0..<81 {
    let l = rv40_aic_mode2_bits[k * 81 + i]
    if l <= 0 {
      continue
    }
    let cw = rv_ushr(code, 32 - l)
    if rv40_aic_mode2_syms[k * 81 + i] == sym {
      return (cw, l)
    }
    code = code + (1 << (32 - l))
  }
  fail("rv40_test_codeword_mode2: symbol not found")
}

///|
fn rv34_test_emit_rv40_16x16_header(
  b : Rv34TestBits,
  si_type : Int,
  quant : Int,
  pts : Int,
) -> Unit {
  b.put1(0)
  b.put(si_type, 2)
  b.put(quant, 5)
  b.put(0, 2)
  b.put(0, 2)
  b.put1(0)
  b.put(pts, 13)
  if si_type == 0 {
    b.put(7, 3)
    b.put(4, 8)
    b.put(7, 3)
    b.put1(1)
    b.put(4, 8)
  } else {
    b.put1(0)
    b.put(7, 3)
    b.put(4, 8)
    b.put(7, 3)
    b.put1(1)
    b.put(4, 8)
  }
  b.put(0, 6)
}

///|
fn rv34_test_emit_rv30_16x16_header(
  b : Rv34TestBits,
  si_type : Int,
  quant : Int,
  pts : Int,
) -> Unit {
  b.put(0, 3)
  b.put(si_type, 2)
  b.put1(0)
  b.put(quant, 5)
  b.put1(0)
  b.put(pts, 13)
  b.put1(0)
  b.put(0, 6)
  b.put1(0)
}

///|
/// Build the 16x16 RV40 (or RV30) I16x16 macroblock payload. `has_dc`
/// selects a coded DC coefficient of level 4*... (see the test assertions).
fn rv34_test_emit_i16_mb(
  b : Rv34TestBits,
  rv30 : Bool,
  quant : Int,
  has_dc : Bool,
) -> Unit raise {
  let set_idx = rv34_quant_to_vlc_set[quant]
  b.put1(1)
  b.put(0, 2)
  // cbppattern symbol 0 (pattern 0, code 0) for table 1 (is16)
  let (cw, len) = rv34_test_codeword_lens(
    rv34_intra_cbppat, (set_idx * 2 + 1) * 1296, 1296, 3, 0,
  )
  b.put(cw, len)
  // block16 first_pattern[3]
  let target = if has_dc { 1536 } else { 0 }
  let (cw2, len2) = rv34_test_codeword_lens(
    rv34_intra_firstpat, (set_idx * 4 + 3) * 864, 864, 4, target,
  )
  b.put(cw2, len2)
  if has_dc {
    // coefficient table symbol 1, then positive sign
    let (cw3, len3) = rv34_test_codeword_lens(
      rv34_intra_coeff, set_idx * 32, 32, 0, 1,
    )
    b.put(cw3, len3)
    b.put1(0)
  }
  let _ = rv30
}

///|
fn rv34_test_frame_data(frame : RvFrame) -> Array[Int] {
  let out : Array[Int] = []
  for i in 0..<frame.data.length() {
    out.push(frame.data[i].to_int())
  }
  out
}

///|
test "rv34 vlc tables and interleaved golomb" {
  // aic_top: symbol 0x0 len 1 code 1; symbol 0xF len 3 code 001;
  // symbol 0x3 len 5 code 00000.
  let b = Rv34TestBits::new()
  b.put1(1)
  let gb = RvBits::new(b.to_bytes())
  assert_eq(rv40_aic_top_vlc.decode(gb), 0)
  assert_eq(gb.pos, 1)
  let b2 = Rv34TestBits::new()
  b2.put(1, 3)
  let gb2 = RvBits::new(b2.to_bytes())
  assert_eq(rv40_aic_top_vlc.decode(gb2), 0xF)
  assert_eq(gb2.pos, 3)
  let b3 = Rv34TestBits::new()
  b3.put(0, 5)
  let gb3 = RvBits::new(b3.to_bytes())
  assert_eq(rv40_aic_top_vlc.decode(gb3), 0x3)
  assert_eq(gb3.pos, 5)
  // ptype row 0: symbol 0 (intra) has length 1 code 1.
  let b4 = Rv34TestBits::new()
  b4.put1(1)
  let gb4 = RvBits::new(b4.to_bytes())
  assert_eq(rv40_ptype_vlcs[0].decode(gb4), 0)
  // RV34 canonical per-length assignment on a synthetic table.
  let lens = [2, 2, 2, 2]
  let v = rv34_vlc_lens(lens, 0, 4, 0)
  let b5 = Rv34TestBits::new()
  b5.put(2, 2)
  let gb5 = RvBits::new(b5.to_bytes())
  assert_eq(v.decode(gb5), 2)
  // Interleaved ue/se: '1' -> 0, '001' -> 1.
  let b6 = Rv34TestBits::new()
  b6.put1(1)
  let gb6 = RvBits::new(b6.to_bytes())
  assert_eq(rv_interleaved_ue(gb6), 0)
  assert_eq(gb6.pos, 1)
  let b7 = Rv34TestBits::new()
  b7.put(1, 3)
  let gb7 = RvBits::new(b7.to_bytes())
  assert_eq(rv_interleaved_ue(gb7), 1)
  assert_eq(gb7.pos, 3)
  let b8 = Rv34TestBits::new()
  b8.put1(1)
  let gb8 = RvBits::new(b8.to_bytes())
  assert_eq(rv_interleaved_se(gb8), 0)
  // RV40 AIC mode 2 table lookup round-trips a known symbol.
  let (cw2, len2) = rv40_test_codeword_mode2(0, 0x06)
  let b9 = Rv34TestBits::new()
  b9.put(cw2, len2)
  let gb9 = RvBits::new(b9.to_bytes())
  assert_eq(rv40_aic_mode2_vlcs[0].decode(gb9), 0x06)
}

///|
test "rv34 transforms and prediction" {
  // DC-only inverse transform matches the DC add path.
  let blk = Array::make(16, 0)
  blk[0] = 19
  rv34_inv_transform_dc_noround(blk)
  for i in 0..<16 {
    assert_eq(blk[i], 4)
  }
  let buf = Array::make(64, 100)
  rv34_idct_dc_add(buf, 10, 8, 19)
  assert_eq(buf[10], 103)
  let buf2 = Array::make(64, 100)
  let blk2 = Array::make(16, 0)
  blk2[0] = 19
  rv34_idct_add(buf2, 10, 8, blk2)
  assert_eq(buf2[10], 103)
  for i in 0..<16 {
    assert_eq(blk2[i], 0)
  }
  // 4x4 vertical prediction copies the top row.
  let plane = Array::make(256, 0)
  let stride = 16
  let dst = 4 * stride + 4
  for i in 0..<4 {
    plane[dst - stride + i] = 10 + i
  }
  let tr = [0, 0, 0, 0]
  rv34_pred_4x4(plane, dst, stride, 0, tr)
  for y in 0..<4 {
    for x in 0..<4 {
      assert_eq(plane[dst + y * stride + x], 10 + x)
    }
  }
  // 16x16 DC prediction averages the 32 edge samples.
  let plane16 = Array::make(48 * 48, 0)
  let st = 48
  let d16 = 20 * st + 20
  for i in 0..<16 {
    plane16[d16 - 1 + i * st] = 10
    plane16[d16 + i - st] = 20
  }
  rv34_pred16x16(plane16, d16, st, 0)
  for i in 0..<16 {
    assert_eq(plane16[d16 + i * st + i], 15)
  }
  // RV40 8x8 DC averages all 16 edge samples into one value.
  for i in 0..<8 {
    plane16[d16 - 1 + i * st] = 30
    plane16[d16 + i - st] = 30
  }
  rv34_pred8x8(plane16, d16, st, 0)
  assert_eq(plane16[d16], 30)
  assert_eq(plane16[d16 + 7 * st + 7], 30)
}

///|
test "rv40 i16x16 frame with dc residual" {
  let b = Rv34TestBits::new()
  rv34_test_emit_rv40_16x16_header(b, 0, 2, 0)
  rv34_test_emit_i16_mb(b, false, 2, true)
  let pkt = rv34_test_packet(b.to_bytes())
  let dec = Rv34Decoder::new_rv40(0, 0, b"")
  let frames = dec.decode(pkt)
  assert_eq(frames.length(), 0)
  assert_eq(dec.error_count(), 0)
  let out = dec.flush()
  assert_eq(out.length(), 1)
  let f = out[0]
  assert_eq(f.width, 16)
  assert_eq(f.height, 16)
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  let data = rv34_test_frame_data(f)
  for i in 0..<256 {
    assert_eq(data[i], 129)
  }
  for i in 256..<384 {
    assert_eq(data[i], 128)
  }
}

///|
test "rv40 i16x16 frame with zero residual" {
  let b = Rv34TestBits::new()
  rv34_test_emit_rv40_16x16_header(b, 0, 2, 0)
  rv34_test_emit_i16_mb(b, false, 2, false)
  let pkt = rv34_test_packet(b.to_bytes())
  let dec = Rv34Decoder::new_rv40(0, 0, b"")
  assert_eq(dec.decode(pkt).length(), 0)
  let out = dec.flush()
  assert_eq(out.length(), 1)
  let data = rv34_test_frame_data(out[0])
  for i in 0..<384 {
    assert_eq(data[i], 128)
  }
}

///|
test "rv40 p skip and p16x16 copy previous picture" {
  // 32x16 I frame (two macroblocks): MB0 carries a DC residual (129),
  // MB1 predicts from the left (129) with no residual.
  let bi = Rv34TestBits::new()
  bi.put1(0)
  bi.put(0, 2)
  bi.put(2, 5)
  bi.put(0, 2)
  bi.put(0, 2)
  bi.put1(0)
  bi.put(0, 13)
  bi.put(7, 3)
  bi.put(8, 8) // width 32
  bi.put(7, 3)
  bi.put1(1)
  bi.put(4, 8) // height 16
  bi.put(0, 6)
  rv34_test_emit_i16_mb(bi, false, 2, true)
  rv34_test_emit_i16_mb(bi, false, 2, false)
  let pkt_i = rv34_test_packet(bi.to_bytes())
  let bp = Rv34TestBits::new()
  bp.put1(0)
  bp.put(2, 2)
  bp.put(2, 5)
  bp.put(0, 2)
  bp.put(0, 2)
  bp.put1(0)
  bp.put(40, 13)
  bp.put1(0)
  bp.put(7, 3)
  bp.put(8, 8)
  bp.put(7, 3)
  bp.put1(1)
  bp.put(4, 8)
  bp.put(0, 6)
  // MB0: interleaved ue = 1 gives a skip run of two, so MB0 is skipped.
  bp.put(1, 3)
  // MB1: P_16x16 type code, zero motion vector difference, cbp = 0.
  let (cw, len) = rv40_test_codeword_pairs(rv40_ptype_tabs, 2 * 16, 8, 2)
  bp.put(cw, len)
  let (cw_cbp, len_cbp) = rv34_test_codeword_lens(
    rv34_inter_cbppat, 0, 1296, 3, 0,
  )
  bp.put1(1) // se 0
  bp.put1(1) // se 0
  bp.put(cw_cbp, len_cbp)
  let pkt_p = rv34_test_packet(bp.to_bytes())
  let dec = Rv34Decoder::new_rv40(0, 0, b"")
  assert_eq(dec.decode(pkt_i).length(), 0)
  let first = dec.decode(pkt_p)
  assert_eq(dec.error_count(), 0)
  assert_eq(first.length(), 1)
  assert_eq(first[0].pict_type, 1)
  let out = dec.flush()
  assert_eq(out.length(), 1)
  assert_eq(out[0].width, 32)
  assert_eq(out[0].pict_type, 2)
  assert_true(!out[0].keyframe)
  let data = rv34_test_frame_data(out[0])
  for i in 0..<512 {
    assert_eq(data[i], 129)
  }
  for i in 512..<768 {
    assert_eq(data[i], 128)
  }
}

///|
test "rv40 b forward frame" {
  // I frame 16x16 with DC residual (129 luma).
  let bi = Rv34TestBits::new()
  rv34_test_emit_rv40_16x16_header(bi, 0, 2, 0)
  rv34_test_emit_i16_mb(bi, false, 2, true)
  let pkt_i = rv34_test_packet(bi.to_bytes())
  // P frame 16x16: P_16x16 with zero MV and cbp 0.
  let bp = Rv34TestBits::new()
  rv34_test_emit_rv40_16x16_header(bp, 2, 2, 0)
  bp.put1(1) // interleaved ue = 0 -> skip run of one
  let (cw_p, len_p) = rv40_test_codeword_pairs(rv40_ptype_tabs, 0, 8, 2)
  bp.put(cw_p, len_p)
  bp.put1(1)
  bp.put1(1)
  let (cw_cbp, len_cbp) = rv34_test_codeword_lens(
    rv34_inter_cbppat, 0, 1296, 3, 0,
  )
  bp.put(cw_cbp, len_cbp)
  let pkt_p = rv34_test_packet(bp.to_bytes())
  // B frame 16x16: btype B_FORWARD with zero MV and cbp 0.
  let bb = Rv34TestBits::new()
  rv34_test_emit_rv40_16x16_header(bb, 3, 2, 0)
  bb.put1(1) // interleaved ue = 0 -> skip run of one
  let (cw_b, len_b) = rv40_test_codeword_pairs(rv40_btype_tabs, 0, 7, 4)
  bb.put(cw_b, len_b)
  bb.put1(1)
  bb.put1(1)
  bb.put(cw_cbp, len_cbp)
  let pkt_b = rv34_test_packet(bb.to_bytes())
  let dec = Rv34Decoder::new_rv40(0, 0, b"")
  assert_eq(dec.decode(pkt_i).length(), 0)
  let from_p = dec.decode(pkt_p)
  assert_eq(from_p.length(), 1)
  assert_eq(from_p[0].pict_type, 1)
  let from_b = dec.decode(pkt_b)
  assert_eq(dec.error_count(), 0)
  assert_eq(from_b.length(), 1)
  assert_eq(from_b[0].pict_type, 3)
  assert_true(!from_b[0].keyframe)
  let data = rv34_test_frame_data(from_b[0])
  for i in 0..<256 {
    assert_eq(data[i], 129)
  }
  for i in 256..<384 {
    assert_eq(data[i], 128)
  }
}

///|
test "rv30 i frame and p skip" {
  let extra = Array::make(8, b'\x00')
  let extradata = Bytes::from_array(extra)
  let bi = Rv34TestBits::new()
  rv34_test_emit_rv30_16x16_header(bi, 0, 2, 0)
  rv34_test_emit_i16_mb(bi, true, 2, true)
  let pkt_i = rv34_test_packet(bi.to_bytes())
  let bp = Rv34TestBits::new()
  rv34_test_emit_rv30_16x16_header(bp, 2, 2, 40)
  bp.put1(1) // interleaved ue = 0 -> RV30 P skip
  let pkt_p = rv34_test_packet(bp.to_bytes())
  let dec = Rv34Decoder::new_rv30(16, 16, extradata)
  assert_eq(dec.error_count(), 0)
  assert_eq(dec.decode(pkt_i).length(), 0)
  let first = dec.decode(pkt_p)
  assert_eq(dec.error_count(), 0)
  assert_eq(first.length(), 1)
  assert_eq(first[0].pict_type, 1)
  let out = dec.flush()
  assert_eq(out.length(), 1)
  assert_eq(out[0].pict_type, 2)
  let data = rv34_test_frame_data(out[0])
  for i in 0..<256 {
    assert_eq(data[i], 129)
  }
  for i in 256..<384 {
    assert_eq(data[i], 128)
  }
}

///|
test "rv30 chroma and loop filter sanity" {
  // RV30 weak loop filter on a flat area leaves it unchanged.
  let buf = Array::make(64, 90)
  rv30_weak_lf(buf, 4 * 8 + 4, 1, 8, 2)
  for i in 0..<64 {
    assert_eq(buf[i], 90)
  }
  // Constant blocks pass through chroma MC unchanged.
  let src = Array::make(32 * 32, 77)
  let dst = Array::make(32 * 32, 0)
  rv_h264_chroma_mc(true, true, dst, 10 * 32 + 10, src, 10 * 32 + 10, 32, 8, 3, 5)
  assert_eq(dst[10 * 32 + 10], 77)
  let dst2 = Array::make(32 * 32, 0)
  rv40_chroma_mc(true, true, dst2, 10 * 32 + 10, src, 10 * 32 + 10, 32, 8, 3, 5)
  assert_eq(dst2[10 * 32 + 10], 77)
}
