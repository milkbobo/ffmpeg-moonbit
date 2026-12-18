// White-box tests for the Y4M and IVF container helpers. Two small reference
// files are inlined: `ref_y4m_420p` is a three-picture Y4M written by
// FFmpeg N-78313 (`ffmpeg -f lavfi -i testsrc=size=4x2:rate=30:duration=0.1
// -pix_fmt yuv420p`), and `ref_ivf_av1` is the whole of
// `.scratch/av1_444/av1_lossy_red.ivf`, a one-packet AV1 IVF written by aomenc.

///|
fn vc_field(info : Json, key : String) -> Json raise {
  match info {
    Object(fields) =>
      match fields.get(key) {
        Some(value) => value
        None => fail("no \{key} in \{info.stringify()}")
      }
    _ => fail("expected a JSON object")
  }
}

///|
fn vc_number(info : Json, key : String) -> Double raise {
  match vc_field(info, key) {
    Number(value, ..) => value
    other => fail("\{key} is \{other.stringify()}, not a number")
  }
}

///|
fn vc_string(info : Json, key : String) -> String raise {
  match vc_field(info, key) {
    String(value) => value
    other => fail("\{key} is \{other.stringify()}, not a string")
  }
}

///|
fn vc_numbers(info : Json, key : String) -> Array[Double] raise {
  match vc_field(info, key) {
    Array(values) =>
      [
        for value in values =>
          match value {
            Number(number, ..) => number
            _ => fail("expected a number in \{key}")
          }
      ]
    _ => fail("\{key} is not an array")
  }
}

///|
fn vc_near(actual : Double, expected : Double) -> Unit raise {
  let delta =
    if actual >= expected { actual - expected } else { expected - actual }
  assert_true(delta < 0.000000001)
}

///|
fn vc_le16(data : Bytes, pos : Int32) -> Int32 {
  data[pos].to_int() | (data[pos + 1].to_int() << 8)
}

///|
fn vc_le32_at(data : Bytes, pos : Int32) -> Int32 {
  vc_le16(data, pos) | (vc_le16(data, pos + 2) << 16)
}

///|
let ref_y4m_420p : Bytes = [
  89, 85, 86, 52, 77, 80, 69, 71, 50, 32, 87, 52, //
  32, 72, 50, 32, 70, 51, 48, 58, 49, 32, 73, 112, //
  32, 65, 49, 58, 49, 32, 67, 52, 50, 48, 106, 112, //
  101, 103, 32, 88, 89, 83, 67, 83, 83, 61, 52, 50, //
  48, 74, 80, 69, 71, 10, 70, 82, 65, 77, 69, 10, //
  16, 81, 145, 210, 81, 177, 170, 74, 63, 193, 165, 91, //
  70, 82, 65, 77, 69, 10, 16, 81, 145, 210, 86, 175, //
  165, 76, 62, 194, 162, 94, 70, 82, 65, 77, 69, 10, //
  16, 81, 145, 210, 90, 173, 161, 78, 61, 195, 158, 98, //
]

///|
let ref_ivf_av1 : Bytes = [
  68, 75, 73, 70, 0, 0, 32, 0, 65, 86, 48, 49, //
  64, 0, 48, 0, 1, 0, 0, 0, 1, 0, 0, 0, //
  1, 0, 0, 0, 0, 0, 0, 0, 34, 0, 0, 0, //
  0, 0, 0, 0, 0, 0, 0, 0, 18, 0, 10, 10, //
  0, 0, 0, 2, 175, 247, 155, 95, 0, 8, 50, 18, //
  16, 0, 188, 0, 0, 2, 0, 3, 206, 34, 61, 38, //
  166, 83, 117, 67, 169, 64, //
]

///|
test "y4m_decode reads the stream FFmpeg wrote" {
  let (info, frames) = y4m_decode(ref_y4m_420p)
  assert_eq(vc_string(info, "format"), "y4m")
  assert_eq(vc_string(info, "pixel_format"), "yuv420p")
  assert_eq(vc_number(info, "width"), 4.0)
  assert_eq(vc_number(info, "height"), 2.0)
  assert_eq(vc_number(info, "frame_rate_num"), 30.0)
  assert_eq(vc_number(info, "frame_rate_den"), 1.0)
  assert_eq(vc_number(info, "frame_count"), 3.0)
  vc_near(vc_number(info, "duration_seconds"), 0.1)
  assert_eq(frames.length(), 3)
  assert_eq(
    frames[0],
    b"\x10\x51\x91\xd2\x51\xb1\xaa\x4a\x3f\xc1\xa5\x5b",
  )
  assert_eq(frames[1][0:8].to_owned(), b"\x10\x51\x91\xd2\x56\xaf\xa5\x4c")
  assert_eq(y4m_frame_bytes(4, 2, "yuv420p"), 12)
}

///|
test "y4m_encode writes every color space the muxer names" {
  let cases : Array[(String, Int32, Int32, Int32)] = [
    ("gray", 3, 3, 9),
    ("gray16le", 3, 3, 18),
    ("yuv411p", 8, 3, 36),
    ("yuv420p", 4, 2, 12),
    ("yuv422p", 4, 2, 16),
    ("yuv444p", 4, 2, 24),
    ("yuva444p", 4, 2, 32),
    ("yuv420p10le", 4, 2, 24),
    ("yuv444p16le", 2, 2, 24),
  ]
  for (pixel_format, width, height, frame_bytes) in cases {
    assert_eq(y4m_frame_bytes(width, height, pixel_format), frame_bytes)
    let frames : Array[Bytes] = [
      Bytes::makei(frame_bytes, i => (i * 7 + 1).to_byte()),
      Bytes::makei(frame_bytes, i => (i * 11 + 3).to_byte()),
    ]
    let data = y4m_encode(width, height, pixel_format, frames, 30000, 1001)
    let (info, back) = y4m_decode(data)
    assert_eq(vc_string(info, "pixel_format"), pixel_format)
    assert_eq(vc_number(info, "width"), width.to_double())
    assert_eq(vc_number(info, "height"), height.to_double())
    assert_eq(vc_number(info, "frame_rate_num"), 30000.0)
    assert_eq(vc_number(info, "frame_rate_den"), 1001.0)
    assert_eq(vc_number(info, "frame_count"), 2.0)
    vc_near(vc_number(info, "duration_seconds"), 2.0 * 1001.0 / 30000.0)
    assert_eq(back, frames)
    // The header holds the picture size, the reduced rate and the aspect.
    assert_true(
      data.has_prefix(
        @utf8.encode("YUV4MPEG2 W\{width} H\{height} F30000:1001 Ip A0:0"),
      ),
    )
  }
}

///|
test "y4m_encode_concat splits a raw picture stream" {
  let f0 = Bytes::makei(12, i => (i + 1).to_byte())
  let f1 = Bytes::makei(12, i => (i + 40).to_byte())
  let concat = y4m_encode_concat(f0 + f1, "yuv420p", 4, 2, 25, 1)
  assert_eq(concat, y4m_encode(4, 2, "yuv420p", [f0, f1], 25, 1))
  let (info, frames) = y4m_decode(concat)
  assert_eq(frames, [f0, f1])
  assert_eq(vc_number(info, "frame_count"), 2.0)
  vc_near(vc_number(info, "duration_seconds"), 0.08)
}

///|
test "y4m_decode stops at a partial picture like yuv4_read_packet" {
  let f0 = Bytes::makei(24, i => i.to_byte())
  let f1 = Bytes::makei(24, i => (24 + i).to_byte())
  let stream = y4m_encode(4, 2, "yuv444p", [f0, f1], 25, 1)
  // A trailing partial picture is dropped, as FFmpeg drops it.
  let cut = stream[0 : stream.length() - 4].to_owned()
  let (partial, frames) = y4m_decode(cut)
  assert_eq(frames, [f0])
  assert_eq(vc_number(partial, "frame_count"), 1.0)
  // Anything that is not a `FRAME` header ends the stream.
  let (trailing, kept) = y4m_decode(stream + b"junk")
  assert_eq(kept, [f0, f1])
  assert_eq(vc_number(trailing, "frame_count"), 2.0)
}

///|
test "ivf_decode reads the file aomenc wrote" {
  let (info, packets) = ivf_decode(ref_ivf_av1)
  assert_eq(vc_string(info, "format"), "ivf")
  assert_eq(vc_string(info, "fourcc"), "AV01")
  assert_eq(vc_string(info, "codec"), "av1")
  assert_eq(vc_number(info, "width"), 64.0)
  assert_eq(vc_number(info, "height"), 48.0)
  assert_eq(vc_number(info, "time_base_num"), 1.0)
  assert_eq(vc_number(info, "time_base_den"), 1.0)
  assert_eq(vc_number(info, "frame_count"), 1.0)
  assert_eq(vc_number(info, "header_frame_count"), 1.0)
  vc_near(vc_number(info, "duration_seconds"), 1.0)
  assert_eq(vc_numbers(info, "pts"), [0.0])
  assert_eq(packets.length(), 1)
  // The packet is the coded data, not a decoded picture.
  assert_eq(packets[0], ref_ivf_av1[44:78].to_owned())
  assert_eq(packets[0][0], b'\x12')
  assert_eq(packets[0][33], b'\x40')
}

///|
test "ivf_encode writes the header and the frame headers" {
  let packets : Array[(Bytes, Int64)] = [(b"\x0a\x0b", 0L), (b"\x0c", 2L)]
  let ivf = ivf_encode("AV01", 64, 48, packets, 1, 30)
  assert_eq(ivf[0:4].to_owned(), b"DKIF")
  assert_eq(vc_le16(ivf, 4), 0) // version
  assert_eq(vc_le16(ivf, 6), 32) // header size
  assert_eq(ivf[8:12].to_owned(), b"AV01")
  assert_eq(vc_le16(ivf, 12), 64)
  assert_eq(vc_le16(ivf, 14), 48)
  assert_eq(vc_le32_at(ivf, 16), 30) // time_base_den
  assert_eq(vc_le32_at(ivf, 20), 1) // time_base_num
  assert_eq(vc_le32_at(ivf, 24), 2) // frame count
  assert_eq(vc_le32_at(ivf, 28), 0) // reserved
  assert_eq(vc_le32_at(ivf, 32), 2) // first packet size
  assert_eq(vc_le32_at(ivf, 36), 0) // first packet pts
  assert_eq(vc_le32_at(ivf, 46), 1) // second packet size
  assert_eq(vc_le32_at(ivf, 50), 2) // second packet pts
  assert_eq(ivf.length(), 32 + 12 + 2 + 12 + 1)
  let (info, back) = ivf_decode(ivf)
  assert_eq(back, [b"\x0a\x0b", b"\x0c"])
  assert_eq(vc_string(info, "fourcc"), "AV01")
  assert_eq(vc_string(info, "codec"), "av1")
  assert_eq(vc_number(info, "frame_count"), 2.0)
  assert_eq(vc_numbers(info, "pts"), [0.0, 2.0])
  vc_near(vc_number(info, "duration_seconds"), 2.0 / 30.0)
}

///|
test "ivf_encode names the codec by fourcc or codec name, any case" {
  let cases : Array[(String, String, String)] = [
    ("vp8", "VP80", "vp8"),
    ("VP8", "VP80", "vp8"),
    ("VP80", "VP80", "vp8"),
    ("vp90", "VP90", "vp9"),
    ("VP9", "VP90", "vp9"),
    ("av1", "AV01", "av1"),
    ("AV01", "AV01", "av1"),
    ("Av1", "AV01", "av1"),
  ]
  for (name, fourcc, codec) in cases {
    let ivf = ivf_encode(name, 16, 16, [(b"\x00\x01", 0L)], 1, 25)
    assert_eq(ivf[8:12].to_owned(), @utf8.encode(fourcc))
    let (info, _) = ivf_decode(ivf)
    assert_eq(vc_string(info, "fourcc"), fourcc)
    assert_eq(vc_string(info, "codec"), codec)
  }
  assert_eq(ivf_codec("VP80"), "vp8")
  assert_eq(ivf_codec("av1"), "av1")
  assert_eq(ivf_codec("vp9"), "vp9")
}

///|
test "ivf_encode_packed matches ivf_encode over the same packets" {
  let packed =
    b"\x02\x00\x00\x00\x0a\x0b\x01\x00\x00\x00\x0c\x03\x00\x00\x00\x0d\x0e\x0f"
  let ivf = ivf_encode_packed("av1", 16, 16, 1, 25, "0,2,1", packed)
  let expected = ivf_encode(
    "av1",
    16,
    16,
    [(b"\x0a\x0b", 0L), (b"\x0c", 2L), (b"\x0d\x0e\x0f", 1L)],
    1,
    25,
  )
  assert_eq(ivf, expected)
  let (info, packets) = ivf_decode(ivf)
  assert_eq(packets, [b"\x0a\x0b", b"\x0c", b"\x0d\x0e\x0f"])
  // Timestamps are kept in the given order, so a reordered stream survives.
  assert_eq(vc_numbers(info, "pts"), [0.0, 2.0, 1.0])
  assert_eq(vc_number(info, "time_base_den"), 25.0)
  assert_eq(vc_number(info, "header_frame_count"), 3.0)
}

///|
test "y4m helpers report bad input" {
  try y4m_frame_bytes(4, 2, "nope") catch {
    err => assert_true(err.to_string().contains("unknown pixel format"))
  } noraise {
    _ => fail("expected an unknown pixel format")
  }
  try y4m_frame_bytes(4, 2, "rgb24") catch {
    err => assert_true(err.to_string().contains("packed"))
  } noraise {
    _ => fail("expected a packed pixel format to be rejected")
  }
  try y4m_frame_bytes(0, 2, "yuv420p") catch {
    err => assert_true(err.to_string().contains("invalid Y4M dimensions"))
  } noraise {
    _ => fail("expected a zero width to be rejected")
  }
  try y4m_decode(b"NOPE W4 H2 C420\n") catch {
    err => assert_true(err.to_string().contains("magic number for yuv4mpeg"))
  } noraise {
    _ => fail("expected a bad magic number")
  }
  // A header without its line break is rejected before the magic is read.
  try y4m_decode(b"YUV4MPEG2 W4 H2 C420") catch {
    err => assert_true(err.to_string().contains("Header too large"))
  } noraise {
    _ => fail("expected an unterminated header")
  }
  try y4m_encode(4, 2, "yuv420p", [b"\x00\x01"], 25, 1) catch {
    err => assert_true(err.to_string().contains("expected 12 for yuv420p"))
  } noraise {
    _ => fail("expected a frame of the wrong size")
  }
  // `gray14le` has a picture layout but no color space token in Y4M.
  try y4m_encode(4, 2, "gray14le", [Bytes::makei(16, _ => b'\x00')], 25, 1) catch {
    err =>
      assert_true(err.to_string().contains("cannot hold gray14le"))
  } noraise {
    _ => fail("expected an unwritable pixel format")
  }
  try y4m_encode(4, 2, "yuv420p", [], 0, 1) catch {
    err => assert_true(err.to_string().contains("positive ratio"))
  } noraise {
    _ => fail("expected a zero frame rate to be rejected")
  }
  try y4m_encode_concat(b"\x00\x00", "yuv420p", 4, 2, 25, 1) catch {
    err => assert_true(err.to_string().contains("whole number"))
  } noraise {
    _ => fail("expected a partial raw stream to be rejected")
  }
}

///|
test "ivf helpers report bad input" {
  try ivf_decode(b"DKI") catch {
    err => assert_true(err.to_string().contains("not an IVF file"))
  } noraise {
    _ => fail("expected a short header to be rejected")
  }
  try ivf_decode(ref_ivf_av1[0:60].to_owned()) catch {
    err => assert_true(err.to_string().contains("truncated IVF frame"))
  } noraise {
    _ => fail("expected a truncated packet to raise")
  }
  try ivf_encode("vp8", 64, 64, [], 1, 30) catch {
    err => assert_true(err.to_string().contains("at least one packet"))
  } noraise {
    _ => fail("expected an empty packet list to be rejected")
  }
  try ivf_encode("h264", 64, 64, [(b"\x01", 0L)], 1, 30) catch {
    err => assert_true(err.to_string().contains("VP8, VP9 or AV1"))
  } noraise {
    _ => fail("expected an unsupported fourcc to be rejected")
  }
  try ivf_encode("av1", 0, 64, [(b"\x01", 0L)], 1, 30) catch {
    err => assert_true(err.to_string().contains("invalid IVF parameters"))
  } noraise {
    _ => fail("expected a zero width to be rejected")
  }
  try ivf_encode("av1", 64, 64, [(b"", 0L)], 1, 30) catch {
    err => assert_true(err.to_string().contains("empty IVF frame"))
  } noraise {
    _ => fail("expected an empty packet to be rejected")
  }
  try ivf_encode_packed(
    "vp8", 16, 16, 1, 30, "", b"\x02\x00\x00\x00\x0a\x0b",
  ) catch {
    err => assert_true(err.to_string().contains("empty IVF timestamp"))
  } noraise {
    _ => fail("expected an empty timestamp list to raise")
  }
  try ivf_encode_packed(
    "vp8", 16, 16, 1, 30, "0,1", b"\x02\x00\x00\x00\x0a\x0b",
  ) catch {
    err => assert_true(err.to_string().contains("2 timestamps for 1"))
  } noraise {
    _ => fail("expected a timestamp count mismatch to raise")
  }
  try ivf_encode_packed("vp8", 16, 16, 1, 30, "0", b"\x05\x00\x00\x00\x0a") catch {
    err => assert_true(err.to_string().contains("truncated length-prefixed"))
  } noraise {
    _ => fail("expected a truncated packet to raise")
  }
  try ivf_encode_packed(
    "vp8", 16, 16, 1, 30, "0", b"\x01\x00\x00\x00\x0a\x0b",
  ) catch {
    err => assert_true(err.to_string().contains("trailing bytes"))
  } noraise {
    _ => fail("expected trailing bytes to raise")
  }
}
