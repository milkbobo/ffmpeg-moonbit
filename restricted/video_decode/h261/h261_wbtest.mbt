///|
/// White-box tests for the H.261 decoder port (2026-12-16).
fn h261_test_push(bits : Array[Int], value : Int, n : Int) -> Unit {
  for i in 0..<n {
    bits.push((value >> (n - 1 - i)) & 1)
  }
}

///|
fn h261_test_bytes(bits : Array[Int]) -> Bytes {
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

fn h261_test_intra_frame(is_key : Bool) -> Bytes {
  let bits : Array[Int] = []
  // PSC 00000000000000010000 (20 bits) = 0x10
  h261_test_push(bits, 0x10, 20)
  h261_test_push(bits, 0, 5) // temporal reference
  h261_test_push(bits, 0, 1) // split screen
  h261_test_push(bits, 0, 1) // camera
  h261_test_push(bits, if is_key { 1 } else { 0 }, 1) // freeze release
  h261_test_push(bits, 0, 1) // QCIF
  h261_test_push(bits, 0, 1) // still image
  h261_test_push(bits, 0, 1) // reserved
  h261_test_push(bits, 0, 1) // PEI = 0
  // GOB 1 header: GBSC 0x0001, GN=1, GQUANT=1, GEI=0
  h261_test_push(bits, 0x0001, 16)
  h261_test_push(bits, 1, 4)
  h261_test_push(bits, 1, 5)
  h261_test_push(bits, 0, 1)
  // Macroblock 1 (MBA=1, MTYPE=INTRA), six blocks with DC=64 and EOB.
  // MTYPE symbol 0 (intra) has the 4-bit code 0001.
  h261_test_push(bits, 1, 1)
  h261_test_push(bits, 1, 4)
  for _i in 0..<6 {
    h261_test_push(bits, 64, 8)
    h261_test_push(bits, 0x2, 2)
  }
  h261_test_bytes(bits)
}

///|
fn h261_test_skipped_p_frame() -> Bytes {
  let bits : Array[Int] = []
  h261_test_push(bits, 0x10, 20)
  h261_test_push(bits, 0, 5)
  h261_test_push(bits, 0, 1)
  h261_test_push(bits, 0, 1)
  h261_test_push(bits, 0, 1) // P picture
  h261_test_push(bits, 0, 1) // QCIF
  h261_test_push(bits, 0, 1)
  h261_test_push(bits, 0, 1)
  h261_test_push(bits, 0, 1)
  // Empty GOB 1: the picture start code of the next GOB ends the GOB after
  // all 33 macroblocks have been skipped with zero motion.
  h261_test_push(bits, 0x0001, 16)
  h261_test_push(bits, 1, 4)
  h261_test_push(bits, 1, 5)
  h261_test_push(bits, 0, 1)
  h261_test_bytes(bits)
}

///|
test "H.261 VLC tables decode every MBA symbol and code prefix" {
  let dec = H261Decoder::new()
  for i in 0..<35 {
    let bits : Array[Int] = []
    h261_test_push(bits, h261_mba_code[i], h261_mba_bits[i])
    let gb = H261Bits::new(h261_test_bytes(bits))
    assert_eq(gb.vlc(dec.v_mba), i)
    assert_eq(gb.pos, h261_mba_bits[i])
  }
}

///|
test "H.261 decodes an intra macroblock and skips the rest of the GOB" {
  let dec = H261Decoder::new()
  let frames = dec.decode(h261_test_intra_frame(true))
  assert_eq(frames.length(), 1)
  let f = frames[0]
  assert_eq(f.width, 176)
  assert_eq(f.height, 144)
  assert_eq(f.pix_fmt, "yuv420p")
  assert_eq(f.pict_type, 1)
  assert_true(f.keyframe)
  assert_eq(f.data.length(), 176 * 144 * 3 / 2)
  // DC 64 gives a flat 64 block; the rest is the dummy reference (128).
  for y in 0..<16 {
    for x in 0..<16 {
      assert_eq(f.data[y * 176 + x].to_int(), 64)
    }
  }
  assert_eq(f.data[16 * 176].to_int(), 128)
  assert_eq(f.data[176 * 144].to_int(), 64)
  assert_eq(f.data[176 * 144 + 8].to_int(), 128)
  assert_eq(dec.error_count(), 0)
}

///|
test "H.261 P picture skips empty GOB macroblocks from the reference" {
  let dec = H261Decoder::new()
  let first = dec.decode(h261_test_intra_frame(true))
  assert_eq(first.length(), 1)
  let second = dec.decode(h261_test_skipped_p_frame())
  assert_eq(second.length(), 1)
  let f = second[0]
  assert_eq(f.pict_type, 2)
  assert_false(f.keyframe)
  // All 33 macroblocks of GOB 1 are skipped with zero motion from the
  // previous picture.
  for y in 0..<48 {
    for x in 0..<176 {
      assert_eq(f.data[y * 176 + x], first[0].data[y * 176 + x])
    }
  }
}

///|
test "H.261 rejects a damaged picture header and resets" {
  let dec = H261Decoder::new()
  let frames = dec.decode(b"\x00\x00\x00\x00\x00")
  assert_eq(frames.length(), 0)
  assert_eq(dec.error_count(), 1)
  dec.reset()
  assert_eq(dec.error_count(), 0)
  let ok = dec.decode(h261_test_intra_frame(true))
  assert_eq(ok.length(), 1)
  assert_eq(dec.flush().length(), 0)
}

///|
test "H.261 loop filter preserves a flat block and smooths edges" {
  let plane : Array[Int32] = Array::make(64, 100)
  h261_loop_filter_at(plane, 0, 8)
  for v in plane {
    assert_eq(v, 100)
  }
  let src : Array[Int32] = Array::make(64, 0)
  for y in 0..<8 {
    for x in 0..<8 {
      src[y * 8 + x] = x * 10
    }
  }
  let copy = src.copy()
  h261_loop_filter_at(copy, 0, 8)
  // Interior is horizontally low-passed; the first and last column use
  // the vertical 1-2-1 only.
  assert_eq(copy[0], (4 * 0 + 2) >> 2)
  assert_eq(copy[7], (4 * 70 + 2) >> 2)
  assert_eq(copy[1], 10)
  // A linear ramp is preserved by the 1-2-1 filters; a step is smoothed.
  let step : Array[Int32] = Array::make(64, 0)
  for y in 0..<8 {
    for x in 0..<8 {
      step[y * 8 + x] = if x < 4 { 0 } else { 100 }
    }
  }
  let smooth = step.copy()
  h261_loop_filter_at(smooth, 0, 8)
  assert_true(smooth[3] != step[3])
  assert_eq(smooth[3], 25)
}
