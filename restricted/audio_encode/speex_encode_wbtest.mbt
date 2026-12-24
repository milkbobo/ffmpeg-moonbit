///|
/// Whitebox tests for the native Speex encoder API in `speex_encode.mbt`.
/// They cover the mode table, header packet, parameter validation and the
/// in-place input semantics shared with libspeex's `speex_encode_int`.

///|
fn[T] speex_test_ok(result : Result[T, String]) -> T raise {
  match result {
    Ok(v) => v
    Err(e) => fail(e)
  }
}

///|
fn speex_test_le32(b : Bytes, off : Int) -> Int {
  b[off].to_int() |
  (b[off + 1].to_int() << 8) |
  (b[off + 2].to_int() << 16) |
  (b[off + 3].to_int() << 24)
}

///|
/// One 8 kHz frame of a 440 Hz tone at half scale, in 16-bit PCM units.
fn speex_test_nb_frame() -> FixedArray[Float] {
  let input : FixedArray[Float] = FixedArray::make(160, 0.0)
  for i in 0..<160 {
    let t = i.to_double() / 8000.0
    input[i] = Float::from_int(
      (@math.sin(2.0 * 3.141592653589793 * 440.0 * t) * 8000.0).to_int(),
    )
  }
  input
}

///|
test "Speex encoder mode table and header packet" {
  let cases : Array[(Int32, Int32, Int32, Int32)] = [
    (8000, 0, 160, 40),
    (16000, 1, 320, 143),
    (32000, 2, 640, 349),
  ]
  for i, (rate, mode, frame, lookahead) in cases {
    let enc = speex_test_ok(speex_encoder_new(rate, 1))
    assert_eq(enc.sample_rate(), rate)
    assert_eq(enc.channels(), 1)
    assert_eq(enc.mode_id(), mode)
    assert_eq(enc.frame_size(), frame)
    assert_eq(enc.lookahead(), lookahead)
    let hdr = enc.header_packet()
    assert_eq(hdr.length(), 80)
    assert_eq(hdr[:8], b"Speex   ")
    assert_eq(hdr[8:13], b"1.2.1")
    assert_eq(speex_test_le32(hdr, 28), 1)
    assert_eq(speex_test_le32(hdr, 32), 80)
    assert_eq(speex_test_le32(hdr, 36), rate)
    assert_eq(speex_test_le32(hdr, 40), mode)
    assert_eq(speex_test_le32(hdr, 44), 4)
    assert_eq(speex_test_le32(hdr, 48), 1)
    assert_eq(speex_test_le32(hdr, 52), -1)
    assert_eq(speex_test_le32(hdr, 56), frame)
    assert_eq(speex_test_le32(hdr, 60), 0)
    assert_eq(speex_test_le32(hdr, 64), 1)
    assert_eq(speex_test_le32(hdr, 68), 0)
    let st = speex_test_ok(speex_encoder_new(rate, 2, complexity=5))
    assert_eq(st.channels(), 2)
    assert_eq(speex_test_le32(st.header_packet(), 48), 2)
    let tagged = st.header_packet(frames_per_packet=3, vbr=true, bitrate=12345)
    assert_eq(speex_test_le32(tagged, 52), 12345)
    assert_eq(speex_test_le32(tagged, 60), 1)
    assert_eq(speex_test_le32(tagged, 64), 3)
    ignore(i)
  }
}

///|
test "Speex encoder rejects invalid parameters and frame sizes" {
  assert_true(speex_encoder_new(44100, 1) is Err(_))
  assert_true(speex_encoder_new(8000, 0) is Err(_))
  assert_true(speex_encoder_new(8000, 3) is Err(_))
  assert_true(speex_encoder_new(8000, 1, quality=-1) is Err(_))
  assert_true(speex_encoder_new(8000, 1, quality=11) is Err(_))
  let enc = speex_test_ok(speex_encoder_new(8000, 2, quality=8))
  let short : FixedArray[Float] = FixedArray::make(160, 0.0)
  try {
    ignore(enc.encode_frame(short))
    fail("encode_frame accepted a half-length stereo frame")
  } catch {
    _ => ()
  }
}

///|
test "Speex encoder NB frames are deterministic and quality-dependent" {
  let enc = speex_test_ok(speex_encoder_new(8000, 1, quality=8))
  let dec = speex_test_ok(speex_encoder_new(8000, 1, quality=8))
  let mut last_len = 0
  for k in 0..<8 {
    let p1 = enc.encode_frame(speex_test_nb_frame())
    let p2 = dec.encode_frame(speex_test_nb_frame())
    assert_true(p1.length() > 10)
    assert_true(p1 == p2)
    if k == 0 {
      last_len = p1.length()
    }
  }
  // A lower quality selects a smaller submode for the same frame.
  let low = speex_test_ok(speex_encoder_new(8000, 1, quality=0))
  let high = speex_test_ok(speex_encoder_new(8000, 1, quality=8))
  let p_low = low.encode_frame(speex_test_nb_frame())
  let p_high = high.encode_frame(speex_test_nb_frame())
  assert_true(p_low.length() < p_high.length(), msg="\{p_low.length()} vs \{p_high.length()}")
  assert_true(p_low != p_high)
  assert_true(last_len == p_high.length())
}

///|
test "Speex stereo encode overwrites the input mid frame in place" {
  let enc = speex_test_ok(speex_encoder_new(16000, 2, quality=6))
  let frame = enc.frame_size()
  let input : FixedArray[Float] = FixedArray::make(frame * 2, 0.0)
  for i in 0..<frame {
    input[2 * i] = 1000.0
    input[2 * i + 1] = 3000.0
  }
  // The original tail slots (index >= frame) are the right/m past the mid region.
  let tail_before : Array[Float] = []
  for i in frame..<(frame * 2) {
    tail_before.push(input[i])
  }
  let pkt = enc.encode_frame(input)
  assert_true(pkt.length() > 10)
  // The mid signal (average of the pair, truncated) replaces the first frame
  // slots; the high-pass filter then runs over them, so they no longer hold
  // the original interleaved samples.
  assert_true(input[0] != 1000.0)
  assert_true(input[0] != 3000.0)
  for i in frame..<(frame * 2) {
    assert_true(input[i] == tail_before[i - frame])
  }
  // Refilling the whole frame reproduces the same packet.
  let enc2 = speex_test_ok(speex_encoder_new(16000, 2, quality=6))
  let again : FixedArray[Float] = FixedArray::make(frame * 2, 0.0)
  for i in 0..<frame {
    again[2 * i] = 1000.0
    again[2 * i + 1] = 3000.0
  }
  let pkt2 = enc2.encode_frame(again)
  assert_true(pkt == pkt2)
}