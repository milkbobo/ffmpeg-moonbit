///|
/// Property-based robustness tests for public container parsers in `libavformat`
/// (MP4/MOV and Matroska/WebM):
/// - Arbitrary truncated prefixes of valid files never panic or loop infinitely.
/// - Extreme lengths, counts, and offsets are cleanly rejected (`Err`) or
///   bounded without out-of-bounds traps.
/// - Seeded deterministic mutation fuzzing is repeatable and leaves parser
///   state predictable (subsequent valid parses still succeed identically).

///|
fn p2_lcg_next(state : Ref[UInt32]) -> UInt32 {
  state.val = state.val * 1664525U + 1013904223U
  state.val
}

///|
fn p2_slice(data : Bytes, n : Int32) -> Bytes {
  let arr : Array[Byte] = Array::make(n, b'\x00')
  for i in 0..<n {
    arr[i] = data[i]
  }
  Bytes::from_array(arr)
}

///|
fn p2_mutate(base : Bytes, seed : Ref[UInt32]) -> Bytes {
  let n = base.length()
  let arr : Array[Byte] = Array::makei(n, i => base[i])
  let flips = 1 + (p2_lcg_next(seed) % 6U).reinterpret_as_int()
  for _ in 0..<flips {
    let pos = (p2_lcg_next(seed) % n.reinterpret_as_uint()).reinterpret_as_int()
    let mode = (p2_lcg_next(seed) % 4U).reinterpret_as_int()
    arr[pos] = if mode == 0 {
      b'\xff'
    } else if mode == 1 {
      b'\x00'
    } else if mode == 2 {
      b'\x7f'
    } else {
      (arr[pos].to_int() ^
      ((p2_lcg_next(seed) >> 16) & 0xFFU).reinterpret_as_int()).to_byte()
    }
  }
  Bytes::from_array(arr)
}

///|
/// Build a minimal valid H.264 MP4 via the public muxer.
fn p2_sample_mp4() -> Bytes raise {
  let avcc : Bytes = b"\x01\x42\xc0\x1e\xff\xe1\x00\x04\x67\x42\xc0\x1e\x01\x00\x02\x68\xce"
  let mux = match
    @libavformat.mp4_h264_muxer_new(16, 16, avcc, timescale=90000) {
    Ok(m) => m
    Err(e) => fail("mp4 mux init: \{e}")
  }
  let pkt : Bytes = b"\x00\x00\x00\x04\x65\x88\x84\x00"
  match mux.write_packet(pkt, duration=3000, keyframe=true) {
    Ok(_) => ()
    Err(e) => fail("mp4 write_packet: \{e}")
  }
  mux.finish()
}

///|
/// Build a minimal valid H.264 Matroska via the public muxer.
fn p2_sample_mkv() -> Bytes raise {
  let avcc : Bytes = b"\x01\x42\xc0\x1e\xff\xe1\x00\x04\x67\x42\xc0\x1e\x01\x00\x02\x68\xce"
  let mux = match @libavformat.mkv_h264_muxer_new(16, 16, avcc) {
    Ok(m) => m
    Err(e) => fail("mkv mux init: \{e}")
  }
  let pkt : Bytes = b"\x00\x00\x00\x04\x65\x88\x84\x00"
  match mux.write_packet(pkt, duration=33, keyframe=true, pts_ms=0L) {
    Ok(_) => ()
    Err(e) => fail("mkv write_packet: \{e}")
  }
  mux.finish()
}

///|
test "parser property: MP4 truncation, extreme boxes, seeded mutation and recovery" {
  let valid = p2_sample_mp4()
  let baseline_tracks = match @libavformat.av_mov_open(valid) {
    Ok(m) => m.tracks.length()
    Err(e) => fail("valid mp4 baseline failed: \{e}")
  }
  assert_eq(baseline_tracks, 1)

  // 1. Every truncated prefix must terminate cleanly without panic.
  for cut in 0..<valid.length() {
    let prefix = p2_slice(valid, cut)
    let _ = @libavformat.av_mov_open(prefix)
    let _ = @libavformat.av_mov_open_with(prefix, true)
    let _ = @libavformat.mp4_faststart(prefix)
  }

  // 2. Extreme box sizes, 64-bit largesize overflow, zero-size loops, huge counts.
  let extremes : Array[Bytes] = [
    b"", b"\x00\x00\x00\x00ftypisom", b"\x00\x00\x00\x01ftyp\x7f\xff\xff\xff\xff\xff\xff\xff",
    b"\x00\x00\x00\x01moov\xff\xff\xff\xff\xff\xff\xff\xff", b"\xff\xff\xff\xffmoov\x00\x00\x00\x08trak",
    b"\x00\x00\x00\x02moov\x00\x00\x00\x02moov",
    // Crafted stsz / stco with 0x7FFFFFFF entry count inside moov/trak/mdia/minf/stbl
     b"\x00\x00\x00\x1cstsz\x00\x00\x00\x00\x00\x00\x00\x00\x7f\xff\xff\xff\x00\x00\x00\x01\x00\x00\x00\x01",
    b"\x00\x00\x00\x18stco\x00\x00\x00\x00\x7f\xff\xff\xff\x00\x00\x00\x00\x00\x00\x00\x00",
    // Deeply nested moov boxes
     b"\x00\x00\x00\x40moov\x00\x00\x00\x38moov\x00\x00\x00\x30moov\x00\x00\x00\x28moov\x00\x00\x00\x20moov\x00\x00\x00\x18moov\x00\x00\x00\x10moov\x00\x00\x00\x08moov",
  ]
  for bad in extremes {
    let _ = @libavformat.av_mov_open(bad)
    let _ = @libavformat.mp4_faststart(bad)
  }

  // 3. Seeded deterministic mutations + pure random blobs.
  let seed : Ref[UInt32] = { val: 0x4D503431U, }
  for _ in 0..<128 {
    let mut_buf = p2_mutate(valid, seed)
    let _ = @libavformat.av_mov_open(mut_buf)
    let _ = @libavformat.mp4_faststart(mut_buf)
  }
  for k in 0..<40 {
    let len = 1 + k * 5
    let rnd = Bytes::from_array(
      Array::makei(len, _ => ((p2_lcg_next(seed) >> 16) & 0xFFU).to_byte()),
    )
    let _ = @libavformat.av_mov_open(rnd)
  }

  // 4. Recovery check: valid MP4 still parses identically after malformed inputs.
  match @libavformat.av_mov_open(valid) {
    Ok(m) => assert_eq(m.tracks.length(), baseline_tracks)
    Err(e) => fail("mp4 recovery failed: \{e}")
  }
}

///|
test "parser property: Matroska truncation, extreme VINT/laces, seeded mutation and recovery" {
  let valid = p2_sample_mkv()
  let baseline_tracks = match @libavformat.av_matroska_open(valid) {
    Ok(h) => h.tracks.length()
    Err(e) => fail("valid mkv baseline failed: \{e}")
  }
  assert_eq(baseline_tracks, 1)

  // 1. Every truncated prefix must terminate cleanly without panic.
  for cut in 0..<valid.length() {
    let prefix = p2_slice(valid, cut)
    let _ = @libavformat.av_matroska_open(prefix)
    let _ = @libavformat.av_matroska_parse_cues(prefix)
  }

  // 2. Extreme EBML headers, invalid 0x00 VINT, unknown 0xFF sizes, lacing extremes.
  let extremes : Array[Bytes] = [
    b"", b"\x1a\x45\xdf\xa3", b"\x1a\x45\xdf\xa3\x00\x00\x00\x00", b"\x1a\x45\xdf\xa3\xff\xff\xff\xff\xff\xff\xff\xff",
    b"\x1a\x45\xdf\xa3\x01\x7f\xff\xff\xff\xff\xff\xff", b"\x18\x53\x80\x67\x01\xff\xff\xff\xff\xff\xff\xff\x1c\x53\xbb\x6b\xff",
  ]
  for bad in extremes {
    let _ = @libavformat.av_matroska_open(bad)
    let _ = @libavformat.av_matroska_parse_cues(bad)
  }
  // Lacing modes: Xiph (1), Fixed (2), EBML (3) with extreme frame counts and truncation.
  let lace_cases : Array[(Bytes, Int32)] = [
    (b"", 1),
    (b"", 2),
    (b"", 3),
    (b"\xff", 1),
    (b"\xff\xff\xff\xff\xff\xff\xff", 1),
    (b"\xff\x01\x02", 2),
    (b"\xff\x00\x00\x00", 3),
    (b"\x05\xff\xff\xff\xff", 3),
    (b"\x02\x01\xff\xff\xff\xff\xff\xff\xff", 3),
  ]
  for item in lace_cases {
    let (buf, mode) = item
    let _ = @libavformat.matroska_parse_laces(buf, mode)
  }

  // 3. Seeded deterministic mutations + pure random blobs.
  let seed : Ref[UInt32] = { val: 0x4D4B5631U, }
  for _ in 0..<128 {
    let mut_buf = p2_mutate(valid, seed)
    let _ = @libavformat.av_matroska_open(mut_buf)
    let _ = @libavformat.av_matroska_parse_cues(mut_buf)
  }
  for k in 0..<40 {
    let len = 1 + k * 5
    let rnd = Bytes::from_array(
      Array::makei(len, _ => ((p2_lcg_next(seed) >> 16) & 0xFFU).to_byte()),
    )
    let _ = @libavformat.av_matroska_open(rnd)
    let _ = @libavformat.matroska_parse_laces(rnd, 1 + k % 3)
  }

  // 4. Recovery check.
  match @libavformat.av_matroska_open(valid) {
    Ok(h) => assert_eq(h.tracks.length(), baseline_tracks)
    Err(e) => fail("mkv recovery failed: \{e}")
  }
}
