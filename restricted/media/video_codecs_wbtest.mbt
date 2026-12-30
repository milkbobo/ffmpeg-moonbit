///|
/// White-box tests for the H.263 / H.261 frame wiring. The bit-level decoders
/// have their own package tests; these cover the split + feed + info layer.

///|
test "video codecs: splitter finds three-byte start codes" {
  let stream = Bytes::from_array([
    b'\x00', b'\x00', b'\x80', b'\x12', b'\x34', b'\x35', b'\x36',
    b'\x00', b'\x00', b'\x01', b'\x56',
    b'\x00', b'\x00', b'\x80', b'\x78',
  ])
  let pics = video_split_pictures(
    stream, (a, b, c) => a == 0 && b == 0 && c == 0x80,
  )
  assert_eq(pics.length(), 2)
  assert_eq(pics[0].length(), 11)
  assert_eq(pics[1].length(), 4)
  // H.261 split distinguishes PSC (00 01 0X) from group headers (00 01 GX).
  let h261 = Bytes::from_array([
    b'\x00', b'\x01', b'\x00', b'\x1e', b'\x00', b'\x01', b'\x40',
    b'\x00', b'\x01', b'\x10', b'\x02',
  ])
  let pics2 = video_split_pictures(
    h261, (a, b, c) => a == 0 && b == 1 && (c & 0xF0) == 0x00,
  )
  assert_eq(pics2.length(), 1)
  assert_eq(pics2[0].length(), h261.length())
}

///|
test "video codecs: malformed or short streams raise with clear errors" {
  try h263_decode_frame(b"no start codes at all", 0) catch {
    _ => ()
  } noraise {
    _ => fail("expected h263 to reject a stream without pictures")
  }
  try h261_decode_frame(b"junk", 0) catch {
    _ => ()
  } noraise {
    _ => fail("expected h261 to reject a stream without pictures")
  }
  // Negative index is rejected before any decoding happens.
  try h263_decode_frame(b"\x00\x00\x80", -1) catch {
    _ => ()
  } noraise {
    _ => fail("expected a negative index to be rejected")
  }
  try h261_decode_frame(b"\x00\x01\x00", -3) catch {
    _ => ()
  } noraise {
    _ => fail("expected a negative index to be rejected")
  }
}

///|
test "video codecs: picture type names map like AVPictureType" {
  assert_eq(video_pict_type_name(1), "I")
  assert_eq(video_pict_type_name(2), "P")
  assert_eq(video_pict_type_name(3), "B")
  assert_eq(video_pict_type_name(0), "unknown")
}


///|
test "video codecs: batch frame decoders reject empty and malformed streams" {
  try h263_decode_frames(b"no start codes at all") catch {
    _ => ()
  } noraise {
    _ => fail("expected H.263 batch decode to reject a stream without pictures")
  }
  try h261_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected H.261 batch decode to reject a stream without pictures")
  }
}

///|
test "video codecs: H.261 skipped filtered macroblocks preserve decoded frames" {
  let fsize = 176 * 144 * 3 / 2
  let raw = Bytes::make(fsize * 3, b'\x80')
  let (_, normal) = h261_encode_frames(176, 144, 4, raw, gop=3, loop_filter=true)
  let (_, skipped) = h261_encode_frames(176, 144, 4, raw, gop=3, loop_filter=true, skip_unchanged=true)
  assert_true(skipped.length() < normal.length())
  let (_, expected) = h261_decode_frames(normal)
  let (_, actual) = h261_decode_frames(skipped)
  assert_eq(actual.length(), 3)
  for i in 0..<3 { assert_eq(actual[i], expected[i]) }
}

///|
test "video codecs: H.261 facade encodes and decodes QCIF frames" {
  let ysize = 176 * 144
  let csize = 88 * 72
  let raw = Bytes::makei(ysize + csize * 2, i => (i * 7 + i / 176).to_byte())
  let (enc_info, packet) = h261_encode_frames(176, 144, 4, raw)
  assert_true(enc_info is {
    "format": String(fmt),
    "width": Number(w, ..),
    "height": Number(h, ..),
    "frame_count": Number(n, ..),
    ..
  } && fmt == "h261" && w == 176 && h == 144 && n == 1)
  let (dec_info, frames) = h261_decode_frames(packet)
  assert_true(dec_info is { "frame_count": Number(m, ..), .. } && m == 1)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), ysize + csize * 2)
  let fsize = ysize + csize * 2
  let raw2 = Bytes::makei(fsize * 2, i => ((i * 7 + i / 176) & 255).to_byte())
  let (enc_info2, packet2) = h261_encode_frames(176, 144, 4, raw2, gop=2)
  assert_true(enc_info2 is {
    "picture_type": String(pt),
    "gop": Number(g, ..),
    "frame_count": Number(n2, ..),
    ..
  } && pt == "I/P" && g == 2 && n2 == 2)
  let (_, frames2) = h261_decode_frames(packet2)
  assert_eq(frames2.length(), 2)
  assert_eq(frames2[0].length(), fsize)
  assert_eq(frames2[1].length(), fsize)
  try {
    ignore(h261_encode_frames(176, 144, 4, Bytes::make(10, b'\x00')))
    fail("expected a partial frame to be rejected")
  } catch {
    _ => ()
  }
}
