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
///|
/// Real FFmpeg-generated 32x32 Flash Screen Video FLV fixtures (two frames v1,
/// four frames v2 with inter diff/priming); reference frames are FFmpeg's
/// `-cpuflags 0 -vsync 0` bgr24 output.
let flv_screen1_fixture_b64 = "RkxWAQEAAAAJAAAAABIAALgAAAAAAAAAAgAKb25NZXRhRGF0YQgAAAAIAAhkdXJhdGlvbgA/tHrhR64UewAFd2lkdGgAQEAAAAAAAAAABmhlaWdodABAQAAAAAAAAAANdmlkZW9kYXRhcmF0ZQBAaGoAAAAAAAAJZnJhbWVyYXRlAEA5AAAAAAAAAAx2aWRlb2NvZGVjaWQAQAgAAAAAAAAAB2VuY29kZXICAA1MYXZmNTcuMjQuMTAwAAhmaWxlc2l6ZQBAhaAAAAAAAAAACQAAAMMJAADeAAAAAAAAABMwIDAgANd42u2WjQ0BQRCFvw7ogA7ogA7ogA7ogA7ogA7ogA7ogA7o4Dl/t3Mne8Kdk0t2M8lmdvd9u8lMNg/skAs3y6xyzVzEB5RYNgM/3yiy+I/jn/CllOI93wnTfNEWQzEXW3GOtg9ohSaohxp10RVjsRT7u3yHFmiEOqgW6ZuiL6ZiLY4ntEEzNEAtAv/v/FvfPKttWuOb/omTGFsC33Zrsfzk4wM/8AO/evyq/2/miiL5Kf/wa/6LNBff538K4Wf7q5z80v3bH/xnOf7ZVswp8bzaw78AuGW8igAAAOkJAADkAAAoAAAAABMwIDAgAN142u3WLQzCMBCG4ddg8Bg8Bo/BY/AYPAaPwWPwGDwGj8Fj8Bg8Bo/BfIwA622kI7CxZcmaJkt/7mmTXpYD2+S6+8rMch+5Hm5QZNo0/L6JSPKf27/xpVjEZ98Fxvy66IqxWIq9uAbLB7RCE9RDjaboi6lYi2OweEE7tEAj1EG1wG2LoZiLrTif0AbN0AC1qPyi/UfevF7bpMYv+RMOQjYH32Zrtn708pVf+ZVfPr/s/zdzRJZ+rH74t/8Wmsr31T+Z+Mn1VUo/7/qtiPozn/rZvpiLxHNrj38D8KW8igAAAO8="

///|
let flv_screen2_fixture_b64 = "RkxWAQEAAAAJAAAAABIAALgAAAAAAAAAAgAKb25NZXRhRGF0YQgAAAAIAAhkdXJhdGlvbgA/xHrhR64UewAFd2lkdGgAQEAAAAAAAAAABmhlaWdodABAQAAAAAAAAAANdmlkZW9kYXRhcmF0ZQBAaGoAAAAAAAAJZnJhbWVyYXRlAEA5AAAAAAAAAAx2aWRlb2NvZGVjaWQAQBgAAAAAAAAAB2VuY29kZXICAA1MYXZmNTcuMjQuMTAwAAhmaWxlc2l6ZQBAhiAAAAAAAAAACQAAAMMJAAC8AAAAAAAAABYwIDAgAAC0EHjaY2BgYOACAn5+fmURIJAEAiBTWQ4IWIGAASavrIwkz8+PJi+njCYPFALLc/058Lfhn8N/hv8H3j+4/mD/g+UP+h80P2p+0fyu+UvzL7lm+6b6xv0N/0UmyK+QPyB/Q/6DvPIf8T+Cf7j/jDi9DAysrKBwxQxLLi5gMBOWZ8UrzzAqT6E8pfEDxLjlWYmRZ8ApD8uLOOQReRWrPFF5mciygHBZAgQgOZAakF0weQByTu2kAAAAxwkAAFMAACgAAAAAJjAgMCAAAEsVAwXj+vPg74J/Cf8VJF8/uPxg94PFD7ofND9uftn8vvlr82+5Zvmm+Mb5DfdFpsivkT8if0f+i/wfmT9ifwT+cP1hGWl6AWQhndAAAABeCQAAUwAAUAAAAAAmMCAwIAAASxUDBfvj8Jfh74F/Df8dJJ8/OP9g+4P5D/ibnzS/av7Q/K35T/P+pv9N9o31DftFZshvkD8h/wCYc6T/iP7h/8P5h3mk6QUAgSKeAgAAAF4JAABSAAB4AAAAACYwIDAgAABKFQMF+5PwV+Hvg38L/idIPn5w+sHmB7Mf8Dc/bX7d/LH5u1zz/Kb7TfKN8Q3zRebIb5E/I/8EmHGk/oj84fvD8YdpJGkFAGeglxgAAABd"

///|
test "FLV video track: Flash Screen Video v1/v2 decode to bgr24" {
  let v1 = @base64.decode(flv_screen1_fixture_b64) catch {
    _ => fail("invalid FLV screen v1 fixture base64")
  }
  let (info1, frames1) = flv_decode_frames(v1)
  guard info1 is {
    "format": "flv",
    "codec": "flashsv",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "bgr24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected FLV Screen Video v1 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 2)
  assert_eq(frames1.length(), 2)
  assert_eq(frames1[0].length(), 32 * 32 * 3)
  assert_eq(md5_hex(frames1[0]), "4770186253e479e8449b0e84c14a9af4")
  assert_eq(md5_hex(frames1[1]), "3a832fe572aa901487dc5b7440a5fb87")

  let v2 = @base64.decode(flv_screen2_fixture_b64) catch {
    _ => fail("invalid FLV screen v2 fixture base64")
  }
  let (info2, frames2) = flv_decode_frames(v2)
  guard info2 is {
    "format": "flv",
    "codec": "flashsv2",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "bgr24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected FLV Screen Video v2 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 4)
  assert_eq(frames2.length(), 4)
  assert_eq(md5_hex(frames2[0]), "6eef0671289cb8e3d9897276c5e1f2d1")
  assert_eq(md5_hex(frames2[1]), "8930f0ba781347ed94a06357b20549dc")
  assert_eq(md5_hex(frames2[2]), "2a20a54371e423c349b3461f69d3bba9")
  assert_eq(md5_hex(frames2[3]), "4b9b358fa6499591ce08df88fcb66acb")

  try flv_decode_frames(v2[:200].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated FLV Screen Video rejection")
  }
}
