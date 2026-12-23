///|
/// White-box tests for the RealVideo RV10 / RV20 decoder port. All
/// bitstreams are synthetic and hand-built with the helpers below.

///|
priv struct RvTestBits {
  bits : Array[Int]
}

///|
fn RvTestBits::new() -> RvTestBits {
  { bits: [] }
}

///|
fn RvTestBits::put1(self : RvTestBits, v : Int) -> Unit {
  self.bits.push(v & 1)
}

///|
fn RvTestBits::put(self : RvTestBits, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    self.bits.push((v >> (n - 1 - i)) & 1)
  }
}

///|
fn RvTestBits::to_bytes(self : RvTestBits) -> Bytes {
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
/// Build an 8-byte RealVideo extradata for the given version tuple.
fn rv_test_extradata(major : Int, minor : Int, micro : Int) -> Bytes {
  let sub_id = (major << 28) | (minor << 20) | (micro << 12)
  let bytes = Array::make(8, b'\x00')
  bytes[4] = ((sub_id >> 24) & 0xFF).to_byte()
  bytes[5] = ((sub_id >> 16) & 0xFF).to_byte()
  bytes[6] = ((sub_id >> 8) & 0xFF).to_byte()
  bytes[7] = (sub_id & 0xFF).to_byte()
  Bytes::from_array(bytes)
}

///|
/// Wrap a slice payload in RealMedia's 9-byte single-slice table header.
fn rv_test_packet(payload : Bytes) -> Bytes {
  let out = Array::make(9 + payload.length(), b'\x00')
  out[0] = b'\x00'
  out[1] = b'\x01'
  for i in 0..<payload.length() {
    out[9 + i] = payload[i]
  }
  Bytes::from_array(out)
}

///|
fn rv_test_packet_bits(b : RvTestBits) -> Bytes {
  rv_test_packet(b.to_bytes())
}

///|
fn rv_test_uniform(f : RvFrame, value : Int) -> Bool {
  for b in f.data {
    if b.to_int() != value {
      return false
    }
  }
  true
}

///|
fn rv_test_build_i_mb_aic(b : RvTestBits) -> Unit {
  // RV20 I macroblock with AIC: intra MCBPC symbol 0, ac_pred 0,
  // CBPY symbol 0, all blocks uncoded (predicted DC only).
  b.put1(1)
  b.put1(0)
  b.put(3, 4)
}

///|
test "rv10: RV10 version 1 synthetic I frame decodes uniform 128" {
  let ext = rv_test_extradata(1, 0, 0)
  let dec = RvDecoder::new_rv10(16, 16, ext)
  assert_eq(dec.error_count(), 0)
  let b = RvTestBits::new()
  b.put1(1) // marker
  b.put1(0) // I
  b.put1(0) // no PB frame
  b.put(2, 5) // qscale
  b.put(0, 3) // skipped header bits
  // macroblock
  b.put1(1) // intra MCBPC symbol 0
  b.put(3, 4) // CBPY symbol 0
  for _ in 0..<6 {
    b.put(128, 8) // fixed 8-bit intra DC
  }
  let frames = dec.decode(rv_test_packet_bits(b))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 16)
  assert_eq(f.height, 16)
  assert_eq(f.pix_fmt, "yuv420p")
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  assert_eq(f.data.length(), 16 * 16 + 2 * 8 * 8)
  assert_true(rv_test_uniform(f, 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "rv10: RV10 version 3 I frame uses the DC differential VLC" {
  let ext = rv_test_extradata(1, 0, 1)
  let dec = RvDecoder::new_rv10(16, 16, ext)
  assert_eq(dec.error_count(), 0)
  let b = RvTestBits::new()
  b.put1(1)
  b.put1(0) // I
  b.put1(0)
  b.put(2, 5)
  b.put(128, 8) // last_dc Y
  b.put(128, 8) // last_dc U
  b.put(128, 8) // last_dc V
  b.put(0, 3)
  b.put1(1) // intra MCBPC symbol 0
  b.put(3, 4) // CBPY symbol 0
  // luma block 0 and chroma blocks use last_dc directly; luma blocks 1..3
  // read a diff of 0 = canonical RV DC code 00.
  b.put(0, 2)
  b.put(0, 2)
  b.put(0, 2)
  let frames = dec.decode(rv_test_packet_bits(b))
  assert_eq(frames.length(), 1)
  assert_true(rv_test_uniform(frames[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "rv20: AIC I frame decodes uniform 128 with loop filter enabled" {
  let ext = rv_test_extradata(2, 0, 0)
  let dec = RvDecoder::new_rv20(16, 16, ext)
  assert_eq(dec.error_count(), 0)
  let b = RvTestBits::new()
  b.put(0, 2) // I
  b.put1(0) // reserved
  b.put(2, 5) // qscale
  b.put(0, 8) // seq (minor <= 1)
  b.put(0, 6) // MBA
  b.put1(0) // no_rounding
  rv_test_build_i_mb_aic(b)
  let frames = dec.decode(rv_test_packet_bits(b))
  assert_eq(frames.length(), 1)
  assert_true(frames[0].keyframe)
  assert_true(rv_test_uniform(frames[0], 128))
  assert_eq(dec.error_count(), 0)
}

///|
test "rv20: P skip MB and delayed output when low_delay is off" {
  let ext = rv_test_extradata(2, 2, 0)
  let dec = RvDecoder::new_rv20(16, 16, ext)
  assert_eq(dec.error_count(), 0)
  // I frame, seq 10 -> 40
  let i = RvTestBits::new()
  i.put(0, 2) // I
  i.put1(0)
  i.put(2, 5)
  i.put1(0) // loop_filter bit (overridden)
  i.put(10, 13) // seq << 2 = 40
  i.put(0, 6) // MBA
  i.put1(0) // no_rounding
  rv_test_build_i_mb_aic(i)
  let f0 = dec.decode(rv_test_packet_bits(i))
  assert_eq(f0.length(), 0)
  assert_eq(dec.error_count(), 0)
  // P frame, seq 30 -> 120, one skipped macroblock
  let p = RvTestBits::new()
  p.put(2, 2) // P
  p.put1(0)
  p.put(2, 5)
  p.put1(0) // loop_filter
  p.put(30, 13) // seq << 2 = 120
  p.put(0, 6) // MBA
  p.put1(0) // no_rounding
  p.put1(1) // skip MB
  let f1 = dec.decode(rv_test_packet_bits(p))
  assert_eq(f1.length(), 1)
  assert_eq(f1[0].pict_type, 1)
  assert_true(rv_test_uniform(f1[0], 128))
  assert_eq(dec.error_count(), 0)
  let f2 = dec.flush()
  assert_eq(f2.length(), 1)
  assert_eq(f2[0].pict_type, 2)
  assert_true(rv_test_uniform(f2[0], 128))
}

///|
test "rv20: B direct frame uses direct MV scaling and reorders with flush" {
  let ext = rv_test_extradata(2, 2, 0)
  let dec = RvDecoder::new_rv20(16, 16, ext)
  // I frame (seq 10 -> 40)
  let i = RvTestBits::new()
  i.put(0, 2)
  i.put1(0)
  i.put(2, 5)
  i.put1(0)
  i.put(10, 13)
  i.put(0, 6)
  i.put1(0)
  rv_test_build_i_mb_aic(i)
  assert_eq(dec.decode(rv_test_packet_bits(i)).length(), 0)
  // P frame skip (seq 30 -> 120)
  let p = RvTestBits::new()
  p.put(2, 2)
  p.put1(0)
  p.put(2, 5)
  p.put1(0)
  p.put(30, 13)
  p.put(0, 6)
  p.put1(0)
  p.put1(1)
  let pf = dec.decode(rv_test_packet_bits(p))
  assert_eq(pf.length(), 1)
  assert_eq(pf[0].pict_type, 1)
  // B frame direct (seq 20 -> 80)
  let b = RvTestBits::new()
  b.put(3, 2) // B
  b.put1(0)
  b.put(2, 5)
  b.put1(0)
  b.put(20, 13)
  b.put(0, 6)
  b.put1(0) // no_rounding
  b.put1(1) // B mb_type VLC symbol 0 = direct, no CBP
  let bf = dec.decode(rv_test_packet_bits(b))
  assert_eq(dec.error_count(), 0)
  assert_eq(bf.length(), 1)
  assert_eq(bf[0].pict_type, 3)
  assert_true(rv_test_uniform(bf[0], 128))
  let ff = dec.flush()
  assert_eq(ff.length(), 1)
  assert_eq(ff[0].pict_type, 2)
  assert_true(rv_test_uniform(ff[0], 128))
}

///|
test "rv10/rv20: malformed extradata and headers count errors" {
  let bad = RvDecoder::new_rv10(16, 16, b"\x00\x00")
  assert_true(bad.error_count() > 0)
  let ext = rv_test_extradata(2, 0, 0)
  let dec = RvDecoder::new_rv20(16, 16, ext)
  // qscale 0 is invalid
  let b = RvTestBits::new()
  b.put(0, 2)
  b.put1(0)
  b.put(0, 5)
  b.put(0, 8)
  b.put(0, 6)
  b.put1(0)
  let frames = dec.decode(rv_test_packet_bits(b))
  assert_eq(frames.length(), 0)
  assert_true(dec.error_count() > 0)
}

///|
test "rv10: RV10 version 3 DC differential wraps modulo 256" {
  let ext = rv_test_extradata(1, 0, 1)
  let dec = RvDecoder::new_rv10(16, 16, ext)
  let b = RvTestBits::new()
  b.put1(1)
  b.put1(0)
  b.put1(0)
  b.put(2, 5)
  b.put(128, 8)
  b.put(128, 8)
  b.put(128, 8)
  b.put(0, 3)
  b.put1(1)
  b.put(3, 4)
  // luma block 0: last_dc 128; block 1: diff 255 (canonical code 0101) -> 127;
  // blocks 2 and 3: diff 0 -> 127. Chroma blocks use last_dc 128.
  b.put(5, 4)
  b.put(0, 2)
  b.put(0, 2)
  let frames = dec.decode(rv_test_packet_bits(b))
  assert_eq(frames.length(), 1)
  assert_eq(dec.error_count(), 0)
  let px = frames[0].data
  assert_eq(px[0].to_int(), 128)
  assert_eq(px[8].to_int(), 127)
  assert_eq(px[8 * 16].to_int(), 127)
  assert_eq(px[8 * 16 + 8].to_int(), 127)
  assert_eq(px[256].to_int(), 128)
  assert_eq(px[256 + 64].to_int(), 128)
}
