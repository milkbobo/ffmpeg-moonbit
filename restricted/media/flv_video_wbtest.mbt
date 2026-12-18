///|
/// White-box tests for the FLV video track wiring (FLV1 / Sorenson H.263).
/// The FLV container and FLV1 intra packets are built synthetically; the
/// real FFmpeg-generated FLV samples are verified byte-for-byte against
/// FFmpeg in the external comparison scripts.

///|
fn flv_test_push(bits : Array[Int], value : Int, n : Int) -> Unit {
  for i in 0..<n {
    bits.push((value >> (n - 1 - i)) & 1)
  }
}

///|
fn flv_test_bytes(bits : Array[Int]) -> Array[Byte] {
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
  out
}

///|
fn flv_test_i_frame(dc : Int) -> Array[Byte] {
  let bits : Array[Int] = []
  flv_test_push(bits, 1, 17) // picture start code
  flv_test_push(bits, 0, 5) // FLV format 0
  flv_test_push(bits, 0, 8) // picture timestamp
  flv_test_push(bits, 4, 3) // 128x96
  flv_test_push(bits, 0, 2) // I picture
  flv_test_push(bits, 0, 1) // deblocking flag
  flv_test_push(bits, 1, 5) // quantizer
  flv_test_push(bits, 0, 1) // PEI
  for _m in 0..<(8 * 6) {
    // Intra MCBPC symbol 0: code 1, cbpc=0, no dquant.
    flv_test_push(bits, 1, 1)
    // CBPY symbol 0: code 3 (4 bits) = 0011 (all luma blocks uncoded).
    flv_test_push(bits, 3, 4)
    for _b in 0..<6 {
      flv_test_push(bits, dc, 8)
    }
  }
  flv_test_bytes(bits)
}

///|
fn flv_test_append_u24(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 16) & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
  out.push((v & 0xff).to_byte())
}

///|
fn flv_test_append_u32(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 24) & 0xff).to_byte())
  out.push(((v >> 16) & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
  out.push((v & 0xff).to_byte())
}

///|
fn flv_test_header(flags : Int) -> Array[Byte] {
  let out : Array[Byte] = [b'F', b'L', b'V', b'\x01', flags.to_byte()]
  flv_test_append_u32(out, 9)
  flv_test_append_u32(out, 0)
  out
}

///|
fn flv_test_add_tag(
  out : Array[Byte],
  tag_type : Int,
  payload : Array[Byte],
) -> Unit {
  out.push(tag_type.to_byte())
  flv_test_append_u24(out, payload.length())
  // Timestamp (3 bytes), timestamp extended (1), stream ID (3).
  for _ in 0..<7 {
    out.push(b'\x00')
  }
  for b in payload {
    out.push(b)
  }
  flv_test_append_u32(out, 11 + payload.length())
}

///|
fn flv_test_video_payload(flags_byte : Int, packet : Array[Byte]) -> Array[Byte] {
  let payload : Array[Byte] = [flags_byte.to_byte()]
  for b in packet {
    payload.push(b)
  }
  payload
}

///|
test "FLV video track: FLV1 tags decode and audio/script tags are skipped" {
  let out = flv_test_header(5)
  flv_test_add_tag(out, 18, [b'\x02', b'\x00', b'\x0a', b'o', b'n'])
  flv_test_add_tag(out, 8, [b'\xaf', b'\x00', b'\x00'])
  flv_test_add_tag(
    out,
    9,
    flv_test_video_payload(0x12, flv_test_i_frame(96)),
  )
  flv_test_add_tag(
    out,
    9,
    flv_test_video_payload(0x12, flv_test_i_frame(127)),
  )
  let (info, frames) = flv_decode_frames(Bytes::from_array(out))
  guard info is {
    "format": "flv",
    "codec": "flv1",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected FLV video info shape")
  }
  assert_eq(w.to_int(), 128)
  assert_eq(h.to_int(), 96)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 128 * 96 * 3 / 2)
  assert_eq(frames[1].length(), 128 * 96 * 3 / 2)
  let mut ok0 = true
  let mut ok1 = true
  for i in 0..<frames[0].length() {
    if frames[0][i].to_int() != 96 {
      ok0 = false
    }
    if frames[1][i].to_int() != 127 {
      ok1 = false
    }
  }
  assert_true(ok0)
  assert_true(ok1)
}

///|
test "FLV video track: rejects malformed, unsupported and empty streams" {
  let valid = flv_test_header(1)
  flv_test_add_tag(
    valid,
    9,
    flv_test_video_payload(0x12, flv_test_i_frame(96)),
  )
  let valid_bytes = Bytes::from_array(valid)
  let bad_prev : Array[Byte] = []
  for b in valid {
    bad_prev.push(b)
  }
  bad_prev[bad_prev.length() - 1] = (bad_prev[bad_prev.length() - 1].to_int() ^ 1).to_byte()
  let unsupported = flv_test_header(1)
  flv_test_add_tag(
    unsupported,
    9,
    flv_test_video_payload(0x14, [b'\x00', b'\x01', b'\x02']),
  )
  let no_video = flv_test_header(5)
  flv_test_add_tag(no_video, 18, [b'\x02', b'\x00', b'\x0a'])
  flv_test_add_tag(no_video, 8, [b'\xaf', b'\x00'])
  let command_only = flv_test_header(1)
  flv_test_add_tag(command_only, 9, [b'\x52', b'\x00'])
  let corrupt_packet = flv_test_header(1)
  flv_test_add_tag(
    corrupt_packet,
    9,
    flv_test_video_payload(0x12, [b'\x00', b'\x00', b'\x00', b'\x00']),
  )
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("bad-signature", b"FLX\x01\x01\x00\x00\x00\x09\x00\x00\x00\x00"),
    ("truncated-header", valid_bytes[:8].to_owned()),
    ("truncated-tag-header", valid_bytes[:20].to_owned()),
    ("truncated-tag", valid_bytes[:valid_bytes.length() - 10].to_owned()),
    ("bad-previous-size", Bytes::from_array(bad_prev)),
    ("unsupported-codec", Bytes::from_array(unsupported)),
    ("no-video-stream", Bytes::from_array(no_video)),
    ("video-command-only", Bytes::from_array(command_only)),
    ("corrupt-flv1-packet", Bytes::from_array(corrupt_packet)),
  ]
  for c in cases {
    let (_label, input) = c
    try flv_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected FLV rejection")
    }
  }
}
