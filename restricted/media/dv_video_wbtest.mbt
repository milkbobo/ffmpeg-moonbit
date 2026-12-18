///|
/// White-box tests for the raw DV (.dv) video track wiring. The frames are
/// synthetic DV25/DV50-style frames with DC-only blocks and EOB markers; the
/// real-sample reference comparison against FFmpeg (`-cpuflags 0`) lives in
/// the verification scripts, because a single raw DV frame is 120000/144000
/// bytes.
fn dv_wire_test_frame(index : Int) -> Bytes {
  let (dsf, pal, frame_size, difseg_size, bpm) = if index == 0 {
    (0, false, 120000, 10, 6)
  } else {
    (1, true, 144000, 12, 6)
  }
  let block_sizes : Array[Int] = [112, 112, 112, 112, 80, 80]
  let buf : Array[Byte] = Array::make(frame_size, b'\x00')
  buf[3] = (dsf << 7).to_byte()
  let mut vaux = 0 // video_stype 0
  if pal {
    vaux = vaux | 0x20
  }
  buf[80 * 5 + 48 + 3] = vaux.to_byte()
  let mut p = 0
  for c in 0..<1 {
    let _ = c
    for s in 0..<difseg_size {
      let _ = s
      p += 6
      for j in 0..<27 {
        if j % 3 == 0 {
          p += 1
        }
        for mb in 0..<5 {
          let mb_byte = (p + mb) * 80
          let mut slot = mb_byte + 4
          for b in 0..<bpm {
            // DC=0 (9 bits), dct_mode=0, class1=0 => 12 zero bits, then EOB
            // code 0110 => byte 0 is zero, low nibble of byte 1 is 6.
            buf[slot + 1] = b'\x06'
            slot += block_sizes[b] / 8
          }
        }
        p += 5
      }
    }
  }
  Bytes::from_array(buf)
}

///|
fn dv_wire_all_equal(frame : Bytes, value : Int) -> Bool {
  if frame.length() == 0 {
    return false
  }
  for i in 0..<frame.length() {
    if frame[i].to_int() != value {
      return false
    }
  }
  true
}

///|
test "DV video track: raw NTSC/PAL frames decode to flat 128" {
  let ntsc = dv_wire_test_frame(0)
  let pal = dv_wire_test_frame(1)
  // Build two consecutive NTSC frames.
  let ntsc_concat : Array[Byte] = []
  for i in 0..<ntsc.length() {
    ntsc_concat.push(ntsc[i])
  }
  for i in 0..<ntsc.length() {
    ntsc_concat.push(ntsc[i])
  }
  let (info, frames) = dv_decode_frames(Bytes::from_array(ntsc_concat))
  guard info is {
    "format": "dv",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv411p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected DV NTSC info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 480)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 720 * 480 + 2 * 180 * 480)
  assert_true(dv_wire_all_equal(frames[0], 128))
  assert_true(dv_wire_all_equal(frames[1], 128))
  let (pinfo, pframes) = dv_decode_frames(pal)
  guard pinfo is {
    "format": "dv",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected DV PAL info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 576)
  assert_eq(n.to_int(), 1)
  assert_eq(pframes.length(), 1)
  assert_eq(pframes[0].length(), 720 * 576 + 2 * 360 * 288)
  assert_true(dv_wire_all_equal(pframes[0], 128))
}

///|
test "DV video track: rejects malformed, truncated, unsupported and mixed streams" {
  let ntsc = dv_wire_test_frame(0)
  let pal = dv_wire_test_frame(1)
  let unsupported : Array[Byte] = Array::make(480, b'\x00')
  unsupported[3] = b'\x00'
  unsupported[80 * 5 + 48 + 3] = b'\x1f'
  // Valid NTSC header with an all-zero (no EOB) body.
  let zero_body : Array[Byte] = Array::make(120000, b'\x00')
  for i in 0..<80 {
    zero_body[i] = ntsc[i]
  }
  // NTSC header followed by PAL frame bytes: the stream changes dimensions.
  let mixed : Array[Byte] = []
  for i in 0..<ntsc.length() {
    mixed.push(ntsc[i])
  }
  for i in 0..<pal.length() {
    mixed.push(pal[i])
  }
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("truncated-header", ntsc[:200].to_owned()),
    ("truncated-frame", ntsc[:100000].to_owned()),
    ("unsupported-profile", Bytes::from_array(unsupported)),
    ("malformed-body", Bytes::from_array(zero_body)),
    ("mixed-profiles", Bytes::from_array(mixed)),
  ]
  for c in cases {
    let (label, input) = c
    let _ = label
    try dv_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected DV rejection")
    }
  }
}

///|
test "DV video track: rejects corrupt AC stream and missing EOB" {
  let ntsc = dv_wire_test_frame(0)
  // Corrupt the first block's EOB nibble (byte at the first video chunk).
  let bad : Array[Byte] = ntsc.to_array()
  // First chunk starts at DIF offset 6+1=7 (after 6 header + audio block).
  bad[(7 * 80) + 4 + 1] = b'\x00'
  try dv_decode_frames(Bytes::from_array(bad)) catch {
    _ => ()
  } noraise {
    _ => fail("expected corrupt DV AC rejection")
  }
}
