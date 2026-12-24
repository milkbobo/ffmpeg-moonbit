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


///|
/// An FFmpeg libtheora sample (32x32, 5 fps, 3 frames) used to verify the
/// Ogg/Theora remuxer against a real logical stream.
let theora_fixture_b64 = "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"

///|
test "ogg_theora_remux rewrites Ogg/Theora packets and tags" {
  let file = @base64.decode(theora_fixture_b64) catch {
    _ => fail("invalid base64 Theora fixture")
  }
  let stream = require(@format_decode.av_ogg_theora_open(file))
  let remuxed = ogg_theora_remux(file, None)
  let back = require(@format_decode.av_ogg_theora_open(remuxed))
  assert_eq(back.width, stream.width)
  assert_eq(back.height, stream.height)
  assert_eq(back.fps_num, stream.fps_num)
  assert_eq(back.fps_den, stream.fps_den)
  assert_eq(back.packets.length(), stream.packets.length())
  assert_eq(back.packets.length(), 3)
  for i, packet in stream.packets {
    assert_eq(back.packets[i].data, packet.data)
    assert_eq(back.packets[i].pts, packet.pts)
    assert_eq(back.packets[i].keyframe, packet.keyframe)
  }
  assert_eq(back.tags.length(), stream.tags.length())
  for i, pair in stream.tags {
    assert_eq(back.tags[i].0, pair.0)
    assert_eq(back.tags[i].1, pair.1)
  }
  let tagged = ogg_theora_remux(
    file, Some([("TITLE", "Remux"), ("ARTIST", "Band")]),
  )
  let tagged_demux = require(@format_decode.av_ogg_theora_open(tagged))
  assert_eq(tagged_demux.tags.length(), 2)
  assert_eq(tagged_demux.tags[0].0, "TITLE")
  assert_eq(tagged_demux.tags[0].1, "Remux")
  assert_eq(tagged_demux.tags[1].0, "ARTIST")
  assert_eq(tagged_demux.tags[1].1, "Band")
  assert_eq(tagged_demux.packets.length(), 3)
  assert_eq(tagged_demux.packets[0].data, stream.packets[0].data)
  let cleared = ogg_theora_remux(file, Some([]))
  assert_eq(require(@format_decode.av_ogg_theora_open(cleared)).tags.length(), 0)
  try ogg_theora_remux(b"junk", None) catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Theora input to be rejected")
  }
}


///|
test "decode_ogg_theora_frames returns every frame in one pass" {
  let file = @base64.decode(theora_fixture_b64) catch {
    _ => fail("invalid base64 Theora fixture")
  }
  let (info, frames) = decode_ogg_theora_frames(file)
  guard info is {
    "format": "theora",
    "width": Number(width, ..),
    "height": Number(height, ..),
    "fps_num": Number(fps_num, ..),
    "fps_den": Number(fps_den, ..),
    "frame_count": Number(count, ..),
    ..
  } else {
    fail("unexpected Theora batch info shape")
  }
  assert_eq(width.to_int(), 32)
  assert_eq(height.to_int(), 32)
  assert_eq(fps_num.to_int(), 5)
  assert_eq(fps_den.to_int(), 1)
  assert_eq(count.to_int(), 3)
  assert_eq(frames.length(), 3)
  for i in 0..<3 {
    let (_, single) = decode_ogg_theora_frame(file, i)
    assert_eq(frames[i], single)
  }
  try decode_ogg_theora_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed Theora input to be rejected")
  }
}

///|
test "image2_split separates concatenated PNG and JPEG image2pipe streams" {
  let png1 = encode_image(
    "png", "rgba", 2, 2, Bytes::makei(16, i => (i * 17).to_byte()),
  )
  let png2 = encode_image(
    "png", "rgba", 2, 2, Bytes::makei(16, i => ((i * 29) + 3).to_byte()),
  )
  let (info, frames) = image2_split(png1 + png2, "auto")
  guard info is {
    "format": "image2pipe",
    "codec": "png",
    "frame_count": Number(count, ..),
    ..
  } else {
    fail("unexpected image2pipe PNG info")
  }
  assert_eq(count.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0], png1)
  assert_eq(frames[1], png2)
  let jpg1 = encode_image(
    "mjpeg", "rgb24", 2, 2, Bytes::makei(12, i => (i * 11).to_byte()),
  )
  let jpg2 = encode_image(
    "mjpeg", "rgb24", 2, 2, Bytes::makei(12, i => ((i * 13) + 5).to_byte()),
  )
  let (jinfo, jframes) = image2_split(jpg1 + jpg2, "auto")
  guard jinfo is {
    "format": "image2pipe",
    "codec": "mjpeg",
    "frame_count": Number(jcount, ..),
    ..
  } else {
    fail("unexpected image2pipe JPEG info")
  }
  assert_eq(jcount.to_int(), 2)
  assert_eq(jframes.length(), 2)
  assert_eq(jframes[0], jpg1)
  assert_eq(jframes[1], jpg2)
  try image2_split(png1, "gif") catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported image2 codec to be rejected")
  }
  try image2_split(b"junk", "auto") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed image2pipe input to be rejected")
  }
}
///|
test "encode_image exposes JPEG quality and rejects out-of-range values" {
  let pixels = Bytes::makei(16 * 16 * 3, i => {
    let p = i / 3
    let x = p % 16
    let y = p / 16
    let c = i % 3
    ((x * 12 + y * 7 + c * 23) & 255).to_byte()
  })
  let low = encode_image("jpeg", "rgb24", 16, 16, pixels, quality=20)
  let mid = encode_image("jpeg", "rgb24", 16, 16, pixels)
  let high = encode_image("jpeg", "rgb24", 16, 16, pixels, quality=95)
  assert_true(low.has_prefix(b"\xFF\xD8"))
  assert_true(high.has_prefix(b"\xFF\xD8"))
  assert_eq(mid, encode_image("jpeg", "rgb24", 16, 16, pixels, quality=85))
  assert_true(low.length() < mid.length() && mid.length() < high.length())
  let (info, _) = decode(low)
  guard info is {
    "format": "jpeg",
    "width": Number(w, ..),
    "height": Number(h, ..),
    ..
  } else {
    fail("unexpected JPEG decode info")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  try {
    ignore(encode_image("jpeg", "rgb24", 16, 16, pixels, quality=0))
  } catch {
    _ => ()
  } noraise {
    _ => fail("expected JPEG quality 0 rejection")
  }
  try {
    ignore(encode_image("jpeg", "rgb24", 16, 16, pixels, quality=101))
  } catch {
    _ => ()
  } noraise {
    _ => fail("expected JPEG quality 101 rejection")
  }
}

///|
test "mjpeg_decode_frames splits concatenated JPEG frames and rejects changes" {
  let pixels1 = Bytes::makei(16 * 16 * 3, i => ((i * 37 + 11) & 255).to_byte())
  let pixels2 = Bytes::makei(16 * 16 * 3, i => ((i * 53 + 29) & 255).to_byte())
  let jpg1 = encode_image("jpeg", "rgb24", 16, 16, pixels1, quality=85)
  let jpg2 = encode_image("jpeg", "rgb24", 16, 16, pixels2, quality=60)
  let (single_info, single_frames) = mjpeg_decode_frames(jpg1)
  guard single_info is {
    "format": "mjpeg",
    "codec": "mjpeg",
    "width": Number(sw, ..),
    "height": Number(sh, ..),
    "pixel_format": String(spf),
    "frame_count": Number(sn, ..),
    ..
  } else {
    fail("unexpected single-frame MJPEG info")
  }
  assert_eq(sw.to_int(), 16)
  assert_eq(sh.to_int(), 16)
  assert_eq(sn.to_int(), 1)
  let (_, p1) = decode(jpg1)
  assert_eq(single_frames[0], p1.to_owned())
  let (info, frames) = mjpeg_decode_frames(jpg1 + jpg2)
  guard info is {
    "format": "mjpeg",
    "codec": "mjpeg",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": String(pf),
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MJPEG info")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(pf, spf)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  let (_, p2) = decode(jpg2)
  assert_eq(frames[0], p1.to_owned())
  assert_eq(frames[1], p2.to_owned())
  // Dimension change between pictures is rejected.
  let small = encode_image(
    "jpeg", "rgb24", 8, 8, Bytes::makei(8 * 8 * 3, i => (i & 255).to_byte()),
  )
  try mjpeg_decode_frames(jpg1 + small) catch {
    _ => ()
  } noraise {
    _ => fail("expected MJPEG dimension change rejection")
  }
  // Junk, empty and truncated pictures are rejected.
  try mjpeg_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk MJPEG rejection")
  }
  try mjpeg_decode_frames(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty MJPEG rejection")
  }
  try mjpeg_decode_frames(jpg1[:jpg1.length() / 2].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated MJPEG rejection")
  }
}

///|
let tiff_pages_fixture_b64 = "SUkqAAgAAAAJAAABAwABAAAACAAAAAEBAwABAAAACAAAAAIBAwABAAAACAAAAAMBAwABAAAAAQAAAAYBAwABAAAAAQAAABEBBAABAAAAegAAABUBAwABAAAAAQAAABYBBAABAAAACAAAABcBBAABAAAAQAAAALoAAAAAAwYJDA8SFRgbHiEkJyotMDM2OTw/QkVIS05RVFdaXWBjZmlsb3J1eHt+gYSHio2Qk5aZnJ+ipairrrG0t7q9CQAAAQMAAQAAAAgAAAABAQMAAQAAAAgAAAACAQMAAQAAAAgAAAADAQMAAQAAAAEAAAAGAQMAAQAAAAEAAAARAQQAAQAAACwBAAAVAQMAAQAAAAEAAAAWAQQAAQAAAAgAAAAXAQQAAQAAAEAAAAAAAAAA//z59vPw7ern5OHe29jV0s/MycbDwL26t7SxrquopaKfnJmWk5CNioeEgX57eHVyb2xpZmNgXVpXVFFOS0hFQg=="

///|
test "tiff_decode_pages decodes IFD chain pages and rejects malformed chains" {
  let tif = @base64.decode(tiff_pages_fixture_b64) catch {
    _ => fail("invalid multi-page TIFF fixture")
  }
  let (info, frames) = tiff_decode_pages(tif)
  assert_eq(
    info.stringify(),
    "{\"format\":\"tiff\",\"page_count\":2,\"pages\":[{\"width\":8,\"height\":8,\"pixel_format\":\"gray8\"},{\"width\":8,\"height\":8,\"pixel_format\":\"gray8\"}]}",
  )
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 64)
  assert_eq(frames[1].length(), 64)
  for i in 0..<64 {
    assert_eq(frames[0][i].to_int(), i * 3)
    assert_eq(frames[1][i].to_int(), 255 - i * 3)
  }
  // Single-image decode returns the first page with the same pixels.
  let (single_info, single_data) = decode(tif)
  guard single_info is { "format": "tiff", .. } else {
    fail("unexpected single-page TIFF info")
  }
  assert_eq(single_data.to_owned(), frames[0])
  // Patch page 2 to 4x4 so pages may differ in dimensions.
  let mix = tif.to_array()
  mix[196] = (4).to_byte()
  mix[197] = (0).to_byte()
  mix[208] = (4).to_byte()
  mix[209] = (0).to_byte()
  mix[280] = (4).to_byte()
  mix[281] = (0).to_byte()
  mix[282] = (0).to_byte()
  mix[283] = (0).to_byte()
  mix[292] = (16).to_byte()
  mix[293] = (0).to_byte()
  mix[294] = (0).to_byte()
  mix[295] = (0).to_byte()
  let (mix_info, mix_frames) = tiff_decode_pages(Bytes::from_array(mix))
  assert_eq(
    mix_info.stringify(),
    "{\"format\":\"tiff\",\"page_count\":2,\"pages\":[{\"width\":8,\"height\":8,\"pixel_format\":\"gray8\"},{\"width\":4,\"height\":4,\"pixel_format\":\"gray8\"}]}",
  )
  assert_eq(mix_frames.length(), 2)
  assert_eq(mix_frames[1].length(), 16)
  // A next IFD offset pointing backwards (cycle) is rejected.
  let cycle = tif.to_array()
  cycle[296] = (186).to_byte()
  cycle[297] = (0).to_byte()
  cycle[298] = (0).to_byte()
  cycle[299] = (0).to_byte()
  try tiff_decode_pages(Bytes::from_array(cycle)) catch {
    _ => ()
  } noraise {
    _ => fail("expected cyclic TIFF IFD chain rejection")
  }
  // A next IFD offset of zero ends the chain after one page.
  let one = tif.to_array()
  one[118] = (0).to_byte()
  one[119] = (0).to_byte()
  one[120] = (0).to_byte()
  one[121] = (0).to_byte()
  let (_, one_frames) = tiff_decode_pages(Bytes::from_array(one))
  assert_eq(one_frames.length(), 1)
  // An out-of-range IFD offset is rejected.
  let large = tif.to_array()
  large[118] = (0xFF).to_byte()
  large[119] = (0xFF).to_byte()
  large[120] = (0).to_byte()
  large[121] = (0).to_byte()
  try tiff_decode_pages(Bytes::from_array(large)) catch {
    _ => ()
  } noraise {
    _ => fail("expected out-of-range TIFF IFD offset rejection")
  }
  // Junk, empty and truncated inputs are rejected.
  try tiff_decode_pages(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk TIFF rejection")
  }
  try tiff_decode_pages(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty TIFF rejection")
  }
  try tiff_decode_pages(tif[:100].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated TIFF rejection")
  }
}

///|
test "encode_image encodes yuvj422p JPEG with horizontal chroma subsampling" {
  let planar = fn(w : Int, h : Int, fmt : String) -> Bytes {
    let cw = if fmt == "yuvj420p" || fmt == "yuvj422p" {
      (w + 1) / 2
    } else {
      w
    }
    let ch = if fmt == "yuvj420p" { (h + 1) / 2 } else { h }
    Bytes::makei(w * h + 2 * cw * ch, i => {
      let v = if i < w * h {
        (i * 5 + 3) / 2
      } else {
        (i * 7 + 40) / 3
      }
      (v & 255).to_byte()
    })
  }
  for c in [(16, 16), (17, 9)] {
    let (w, h) = c
    let data = planar(w, h, "yuvj422p")
    let jpg = encode_image("jpeg", "yuvj422p", w, h, data)
    assert_true(jpg.has_prefix(b"\xFF\xD8"))
    let (info, pixels) = decode(jpg)
    guard info is {
      "format": "jpeg",
      "width": Number(dw, ..),
      "height": Number(dh, ..),
      "pixel_format": String(pf),
      ..
    } else {
      fail("unexpected JPEG decode info")
    }
    assert_eq(dw.to_int(), w)
    assert_eq(dh.to_int(), h)
    assert_eq(pf, "yuvj422p")
    assert_eq(pixels.length(), data.length())
  }
  // Other planar JPEG formats keep their subsampling.
  let d420 = planar(16, 16, "yuvj420p")
  let (info420, p420) = decode(encode_image("jpeg", "yuvj420p", 16, 16, d420))
  guard info420 is { "pixel_format": String(pf420), .. } else { fail("info") }
  assert_eq(pf420, "yuvj420p")
  assert_eq(p420.length(), d420.length())
  let d444 = planar(16, 16, "yuvj444p")
  let (info444, p444) = decode(encode_image("jpeg", "yuvj444p", 16, 16, d444))
  guard info444 is { "pixel_format": String(pf444), .. } else { fail("info") }
  assert_eq(pf444, "yuvj444p")
  assert_eq(p444.length(), d444.length())
  // A 4:2:0-sized buffer is rejected for yuvj422p.
  try {
    ignore(encode_image("jpeg", "yuvj422p", 16, 16, d420))
  } catch {
    _ => ()
  } noraise {
    _ => fail("expected mismatched yuvj422p buffer rejection")
  }
}

///|
test "encode_image exposes TIFF compression, dpi and software options" {
  let pixels = Bytes::makei(16 * 16 * 3, i => ((i * 13 + 7) & 255).to_byte())
  let default_tiff = encode_image("tiff", "rgb24", 16, 16, pixels)
  assert_eq(
    default_tiff,
    encode_image("tiff", "rgb24", 16, 16, pixels, compression="packbits"),
  )
  for compression in ["raw", "packbits", "lzw", "deflate"] {
    let encoded = encode_image(
      "tiff",
      "rgb24",
      16,
      16,
      pixels,
      compression=compression,
      dpi=300,
      software="MoonBitTest",
    )
    let (info, decoded) = decode(encoded)
    guard info is {
      "format": "tiff",
      "width": Number(w, ..),
      "height": Number(h, ..),
      "pixel_format": String(pf),
      ..
    } else {
      fail("unexpected TIFF decode info")
    }
    assert_eq(w.to_int(), 16)
    assert_eq(h.to_int(), 16)
    assert_eq(pf, "rgb24")
    assert_eq(decoded.to_owned(), pixels)
  }
  let raw_base = encode_image("tiff", "rgb24", 16, 16, pixels, compression="raw")
  let raw_dpi = encode_image(
    "tiff", "rgb24", 16, 16, pixels, compression="raw", dpi=300,
  )
  let raw_soft = encode_image(
    "tiff", "rgb24", 16, 16, pixels, compression="raw", software="MoonBitTest",
  )
  assert_true(raw_base != raw_dpi)
  assert_true(raw_base != raw_soft)
  try {
    ignore(encode_image("tiff", "rgb24", 16, 16, pixels, compression="bad"))
  } catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported TIFF compression rejection")
  }
}

///|
test "encode_image exposes TGA, SGI and SunRaster RLE options" {
  let pixels = Bytes::makei(16 * 8 * 3, i => {
    let pixel = i / 3
    let y = pixel / 16
    let x = pixel % 16
    let c = i % 3
    (((x / 4) * 40 + y * 10 + c * 20) & 255).to_byte()
  })
  for entry in [("tga", "bgr24"), ("sgi", "rgb24"), ("sunrast", "bgr24")] {
    let (format, pix_fmt) = entry
    let with_rle = encode_image(format, pix_fmt, 16, 8, pixels, rle=true)
    let no_rle = encode_image(format, pix_fmt, 16, 8, pixels, rle=false)
    assert_true(with_rle != no_rle)
    let (info_rle, dec_rle) = if format == "tga" {
      decode_image_as(with_rle, "tga")
    } else {
      decode(with_rle)
    }
    let (info_raw, dec_raw) = if format == "tga" {
      decode_image_as(no_rle, "tga")
    } else {
      decode(no_rle)
    }
    guard info_rle is {
      "format": String(f1),
      "pixel_format": String(pf1),
      ..
    } else {
      fail("info")
    }
    guard info_raw is { "format": String(f2), .. } else { fail("info") }
    assert_eq(f1, format)
    assert_eq(f2, format)
    if format == "sgi" {
      // SGI returns planar G, B, R planes (gbrp) in the restricted decoder.
      assert_eq(pf1, "gbrp")
      let expected = Bytes::makei(16 * 8 * 3, i => {
        let plane = i / (16 * 8)
        let pixel = i % (16 * 8)
        let at = pixel * 3
        match plane {
          0 => pixels[at + 1]
          1 => pixels[at + 2]
          _ => pixels[at]
        }
      })
      assert_eq(dec_rle.to_owned(), expected)
      assert_eq(dec_raw.to_owned(), expected)
    } else {
      assert_eq(pf1, "bgr24")
      assert_eq(dec_rle.to_owned(), pixels)
      assert_eq(dec_raw.to_owned(), pixels)
    }
    if format == "tga" {
      assert_eq(with_rle[2], (10).to_byte())
      assert_eq(no_rle[2], (2).to_byte())
    } else if format == "sgi" {
      assert_eq(with_rle[2], (1).to_byte())
      assert_eq(no_rle[2], (0).to_byte())
    } else {
      assert_eq(with_rle[23], (2).to_byte())
      assert_eq(no_rle[23], (1).to_byte())
    }
  }
}

///|
test "encode_image accepts pal8 palette for BMP, TGA, SunRaster and TIFF" {
  let indices = Bytes::makei(16, i => ((i * 17 + 3) & 255).to_byte())
  let palette = Bytes::makei(1024, i => {
    let c = i % 4
    if c == 3 {
      b'\xff'
    } else {
      (((i / 4) * (5 + c * 2) + 7 * c) & 255).to_byte()
    }
  })
  for format in ["bmp", "tga", "sunrast", "tiff"] {
    let encoded = encode_image(format, "pal8", 4, 4, indices, palette=palette)
    let (info, decoded) = if format == "tga" {
      decode_image_as(encoded, "tga")
    } else {
      decode(encoded)
    }
    guard info is {
      "format": String(found),
      "pixel_format": String(pf),
      ..
    } else {
      fail("unexpected pal8 info")
    }
    assert_eq(found, format)
    assert_eq(pf, "pal8")
    let bytes = decoded.to_owned()
    assert_eq(bytes.length(), 16 + 1024)
    assert_eq(bytes[:16].to_owned(), indices)
  }
  for format in ["bmp", "tga", "sunrast", "tiff"] {
    try {
      ignore(encode_image(format, "pal8", 4, 4, indices))
    } catch {
      _ => ()
    } noraise {
      _ => fail("expected missing palette rejection for " + format)
    }
  }
}

///|
test "video probes: AVI, MP4/MOV, FLV, RM and raw DV containers" {
  let avi = @base64.decode(avi_msrle4_b64) catch {
    _ => fail("invalid AVI fixture base64")
  }
  guard probe_media(avi) is Some(env_avi) else { fail("AVI probe none") }
  let text_avi = env_avi.stringify()
  assert_true(text_avi.contains("\"format_name\":\"avi\""))
  assert_true(text_avi.contains("\"codec_name\":\"msrle\""))
  assert_true(text_avi.contains("\"width\":8"))
  assert_true(text_avi.contains("\"height\":4"))
  assert_true(text_avi.contains("\"pix_fmt\":\"pal8\""))
  assert_true(text_avi.contains("\"r_frame_rate\":\"10/1\""))
  guard env_avi is {
    "probe": { "format": { "duration": Number(avi_dur, ..), .. }, .. },
    ..
  } else {
    fail("AVI probe missing duration")
  }
  assert_true((avi_dur - 0.2).abs() < 0.000001)

  let mov = @base64.decode(tiny_mov_qtrle_b64) catch {
    _ => fail("invalid MOV fixture base64")
  }
  guard probe_media(mov) is Some(env_mov) else { fail("MOV probe none") }
  let text_mov = env_mov.stringify()
  assert_true(text_mov.contains("\"format_name\":\"mov,mp4,m4a,3gp,3g2,mj2\""))
  assert_true(text_mov.contains("\"codec_name\":\"qtrle\""))
  assert_true(text_mov.contains("\"width\":16"))
  assert_true(text_mov.contains("\"height\":16"))
  assert_true(text_mov.contains("\"pix_fmt\":\"rgb24\""))
  assert_true(text_mov.contains("\"r_frame_rate\":\"10/1\""))

  let flv = @base64.decode(flv_screen1_fixture_b64) catch {
    _ => fail("invalid FLV fixture base64")
  }
  guard probe_media(flv) is Some(env_flv) else { fail("FLV probe none") }
  let text_flv = env_flv.stringify()
  assert_true(text_flv.contains("\"format_name\":\"flv\""))
  assert_true(text_flv.contains("\"codec_name\":\"flashsv\""))
  assert_true(text_flv.contains("\"width\":32"))
  assert_true(text_flv.contains("\"height\":32"))
  assert_true(text_flv.contains("\"pix_fmt\":\"bgr24\""))
  assert_true(text_flv.contains("\"r_frame_rate\":\"25/1\""))
  guard env_flv is {
    "probe": { "format": { "duration": Number(flv_dur, ..), .. }, .. },
    ..
  } else {
    fail("FLV probe missing duration")
  }
  assert_true(flv_dur > 0.0)

  let rm = @base64.decode(tiny_rm_rv20_b64) catch {
    _ => fail("invalid RM fixture base64")
  }
  guard probe_media(rm) is Some(env_rm) else { fail("RM probe none") }
  let text_rm = env_rm.stringify()
  assert_true(text_rm.contains("\"format_name\":\"rm\""))
  assert_true(text_rm.contains("\"codec_name\":\"rv20\""))
  assert_true(text_rm.contains("\"width\":32"))
  assert_true(text_rm.contains("\"height\":24"))
  assert_true(text_rm.contains("\"pix_fmt\":\"yuv420p\""))

  let dv_buf = dv_wire_test_frame(0).to_array()
  dv_buf[0] = b'\x1f'
  dv_buf[1] = b'\x07'
  dv_buf[2] = b'\x00'
  let dv = Bytes::from_array(dv_buf)
  guard probe_media(dv) is Some(env_dv) else { fail("DV probe none") }
  let text_dv = env_dv.stringify()
  assert_true(text_dv.contains("\"format_name\":\"dv\""))
  assert_true(text_dv.contains("\"codec_name\":\"dvvideo\""))
  assert_true(text_dv.contains("\"width\":720"))
  assert_true(text_dv.contains("\"height\":480"))
  assert_true(text_dv.contains("\"pix_fmt\":\"yuv411p\""))
  assert_true(text_dv.contains("\"r_frame_rate\":\"30000/1001\""))
  guard env_dv is {
    "probe": { "format": { "duration": Number(dv_dur, ..), .. }, .. },
    ..
  } else {
    fail("DV probe missing duration")
  }
  assert_true((dv_dur - 1001.0 / 30000.0).abs() < 0.000000001)

  // Truncated container headers must not be probed as valid streams.
  match probe_media(avi[:32].to_owned()) {
    Some(_) => fail("truncated AVI accepted")
    None => ()
  }
  match probe_media(mov[:32].to_owned()) {
    Some(_) => fail("truncated MOV accepted")
    None => ()
  }
  match probe_media(flv[:32].to_owned()) {
    Some(_) => fail("truncated FLV accepted")
    None => ()
  }
  match probe_media(rm[:32].to_owned()) {
    Some(_) => fail("truncated RM accepted")
    None => ()
  }
  match probe_media(dv[:500].to_owned()) {
    Some(_) => fail("truncated DV accepted")
    None => ()
  }
}

///|
test "video probes: Ogg Theora, Westwood VQA and SIFF VB tracks" {
  let theora = @base64.decode(theora_fixture_b64) catch {
    _ => fail("invalid Theora fixture base64")
  }
  guard probe_media(theora) is Some(env_theora) else {
    fail("Theora probe none")
  }
  let text_theora = env_theora.stringify()
  assert_true(text_theora.contains("\"format_name\":\"ogg\""))
  assert_true(text_theora.contains("\"codec_type\":\"video\""))
  assert_true(text_theora.contains("\"codec_name\":\"theora\""))
  assert_true(text_theora.contains("\"width\":32"))
  assert_true(text_theora.contains("\"height\":32"))
  assert_true(text_theora.contains("\"pix_fmt\":\"yuv"))
  assert_true(text_theora.contains("\"r_frame_rate\":\"5/1\""))
  assert_true(text_theora.contains("\"tags\":{"))
  guard env_theora is {
    "probe": { "format": { "duration": Number(theora_dur, ..), .. }, .. },
    ..
  } else {
    fail("Theora probe missing duration")
  }
  assert_true((theora_dur - 0.6).abs() < 0.000001)

  let vqa = vqa_test_build(
    2,
    1,
    2,
    [vqa_test_frame_payload(true, [0, 1, 2, 3]), vqa_test_frame_payload(false, [0, 0, 0, 0])],
  )
  guard probe_media(vqa) is Some(env_vqa) else { fail("VQA probe none") }
  let text_vqa = env_vqa.stringify()
  assert_true(text_vqa.contains("\"format_name\":\"wsvqa\""))
  assert_true(text_vqa.contains("\"codec_name\":\"ws_vqa\""))
  assert_true(text_vqa.contains("\"width\":8"))
  assert_true(text_vqa.contains("\"height\":4"))
  assert_true(text_vqa.contains("\"pix_fmt\":\"pal8\""))
  assert_true(text_vqa.contains("\"r_frame_rate\":\"15/1\""))
  guard env_vqa is {
    "probe": { "format": { "duration": Number(vqa_dur, ..), .. }, .. },
    ..
  } else {
    fail("VQA probe missing duration")
  }
  assert_true((vqa_dur - 2.0 / 15.0).abs() < 0.000001)

  let siff = siff_vb_test_fixture()
  guard probe_media(siff) is Some(env_siff) else { fail("SIFF probe none") }
  let text_siff = env_siff.stringify()
  assert_true(text_siff.contains("\"format_name\":\"siff\""))
  assert_true(text_siff.contains("\"codec_name\":\"vb\""))
  assert_true(text_siff.contains("\"width\":16"))
  assert_true(text_siff.contains("\"height\":8"))
  assert_true(text_siff.contains("\"pix_fmt\":\"pal8\""))
  assert_true(text_siff.contains("\"r_frame_rate\":\"12/1\""))
  guard env_siff is {
    "probe": { "format": { "duration": Number(siff_dur, ..), .. }, .. },
    ..
  } else {
    fail("SIFF probe missing duration")
  }
  assert_true((siff_dur - 4.0 / 12.0).abs() < 0.000001)
}

///|
test "video probes: LXF DV and MJPEG video tracks" {
  let ntsc = dv_wire_test_frame(0)
  let lxf_dv = lxf_test_build([ntsc, ntsc], 4)
  guard probe_media(lxf_dv) is Some(env_dv) else {
    fail("LXF DV probe none")
  }
  let text_dv = env_dv.stringify()
  assert_true(text_dv.contains("\"format_name\":\"lxf\""))
  assert_true(text_dv.contains("\"codec_type\":\"video\""))
  assert_true(text_dv.contains("\"codec_name\":\"dvvideo\""))
  assert_true(text_dv.contains("\"width\":720"))
  assert_true(text_dv.contains("\"height\":480"))
  assert_true(text_dv.contains("\"pix_fmt\":\"yuv411p\""))
  assert_true(text_dv.contains("\"r_frame_rate\":\"30000/1001\""))
  guard env_dv is {
    "probe": { "format": { "duration": Number(dv_dur, ..), .. }, .. },
    ..
  } else {
    fail("LXF DV probe missing duration")
  }
  assert_true((dv_dur - 2.0 * 1001.0 / 30000.0).abs() < 0.000001)

  let jpeg = @base64.decode(lxf_test_mjpeg_b64) catch {
    _ => fail("invalid LXF MJPEG fixture base64")
  }
  let lxf_mjpeg = lxf_test_build([jpeg, jpeg], 0)
  guard probe_media(lxf_mjpeg) is Some(env_mjpeg) else {
    fail("LXF MJPEG probe none")
  }
  let text_mjpeg = env_mjpeg.stringify()
  assert_true(text_mjpeg.contains("\"format_name\":\"lxf\""))
  assert_true(text_mjpeg.contains("\"codec_name\":\"mjpeg\""))
  assert_true(text_mjpeg.contains("\"width\":64"))
  assert_true(text_mjpeg.contains("\"height\":48"))
  assert_true(text_mjpeg.contains("\"pix_fmt\":\"yuvj420p\""))
  assert_true(text_mjpeg.contains("\"r_frame_rate\":\"25/1\""))
  guard env_mjpeg is {
    "probe": { "format": { "duration": Number(mjpeg_dur, ..), .. }, .. },
    ..
  } else {
    fail("LXF MJPEG probe missing duration")
  }
  assert_true((mjpeg_dur - 0.08).abs() < 0.000001)

  match probe_media(lxf_dv[:32].to_owned()) {
    Some(_) => fail("truncated LXF accepted")
    None => ()
  }
}

///|
test "Matroska MJPEG video track probes and decodes frames" {
  let pixels1 = Bytes::makei(16 * 16 * 3, i => ((i * 37 + 11) & 255).to_byte())
  let pixels2 = Bytes::makei(16 * 16 * 3, i => ((i * 53 + 29) & 255).to_byte())
  let jpg1 = encode_image("jpeg", "rgb24", 16, 16, pixels1, quality=85)
  let jpg2 = encode_image("jpeg", "rgb24", 16, 16, pixels2, quality=60)
  let packed : Array[Byte] = []
  for frame in [jpg1, jpg2] {
    let n = frame.length()
    packed.push((n & 0xff).to_byte())
    packed.push(((n >> 8) & 0xff).to_byte())
    packed.push(((n >> 16) & 0xff).to_byte())
    packed.push(((n >> 24) & 0xff).to_byte())
    for b in frame {
      packed.push(b)
    }
  }
  let mkv = images_to_mkv("mjpeg", 16, 16, Bytes::from_array(packed), 40)
  let (src_info, src_frames) = mjpeg_decode_frames(jpg1 + jpg2)
  guard src_info is { "pixel_format": String(spf), .. } else {
    fail("unexpected source MJPEG info")
  }
  guard probe_media(mkv) is Some(env) else {
    fail("Matroska MJPEG probe returned none")
  }
  let probe_text = env.stringify()
  assert_true(probe_text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(probe_text.contains("\"codec_name\":\"mjpeg\""))
  assert_true(probe_text.contains("\"width\":16"))
  assert_true(probe_text.contains("\"height\":16"))
  assert_true(probe_text.contains("\"r_frame_rate\":\"25/1\""))
  assert_true(probe_text.contains("\"pix_fmt\":\"\{spf}\""))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("unexpected Matroska MJPEG probe shape")
  }
  assert_true((dur - 0.08).abs() < 0.001)
  let (info, frames) = mkv_decode_frames(mkv)
  guard info is {
    "format": "matroska,webm",
    "codec": "mjpeg",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": String(pf),
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected Matroska MJPEG decode info")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(pf, spf)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), src_frames.length())
  for i in 0..<frames.length() {
    assert_eq(frames[i], src_frames[i])
  }
  for input in [b"", b"junk", mkv[:mkv.length() / 2].to_owned()] {
    try
      mkv_decode_frames(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected Matroska video decode rejection")
    }
  }
}

///|
test "Matroska PNG video track probes and decodes frames" {
  let pixels1 = Bytes::makei(16 * 16 * 3, i => ((i * 37 + 11) & 255).to_byte())
  let pixels2 = Bytes::makei(16 * 16 * 3, i => ((i * 53 + 29) & 255).to_byte())
  let png1 = encode_image("png", "rgb24", 16, 16, pixels1)
  let png2 = encode_image("png", "rgb24", 16, 16, pixels2)
  let packed : Array[Byte] = []
  for frame in [png1, png2] {
    let n = frame.length()
    packed.push((n & 0xff).to_byte())
    packed.push(((n >> 8) & 0xff).to_byte())
    packed.push(((n >> 16) & 0xff).to_byte())
    packed.push(((n >> 24) & 0xff).to_byte())
    for b in frame {
      packed.push(b)
    }
  }
  let mkv = images_to_mkv("png", 16, 16, Bytes::from_array(packed), 40)
  let (src_info, src_pixels) = decode(png1)
  guard src_info is { "pixel_format": String(spf), .. } else {
    fail("unexpected source PNG info")
  }
  guard probe_media(mkv) is Some(env) else {
    fail("Matroska PNG probe returned none")
  }
  let probe_text = env.stringify()
  assert_true(probe_text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(probe_text.contains("\"codec_name\":\"png\""))
  assert_true(probe_text.contains("\"width\":16"))
  assert_true(probe_text.contains("\"height\":16"))
  assert_true(probe_text.contains("\"r_frame_rate\":\"25/1\""))
  assert_true(probe_text.contains("\"pix_fmt\":\"\{spf}\""))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("unexpected Matroska PNG probe shape")
  }
  assert_true((dur - 0.08).abs() < 0.001)
  let (info, frames) = mkv_decode_frames(mkv)
  guard info is {
    "format": "matroska,webm",
    "codec": "png",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": String(pf),
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected Matroska PNG decode info")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(pf, spf)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0], src_pixels.to_owned())
  let (_, p2) = decode(png2)
  assert_eq(frames[1], p2.to_owned())
  for input in [b"", b"junk", mkv[:mkv.length() / 2].to_owned()] {
    try
      mkv_decode_frames(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected Matroska PNG decode rejection")
    }
  }
}

///|
test "ivf_to_webm wraps VP9 and VP8 packets as WebM video tracks" {
  let vp9_key = b"\x82\x49\x83\x42\x20"
  let vp9_inter = b"\x86"
  let ivf = ivf_encode("VP90", 32, 32, [(vp9_key, 0L), (vp9_inter, 1L)], 1, 10)
  let webm = ivf_to_webm(ivf)
  guard probe_media(webm) is Some(env) else {
    fail("WebM VP9 probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"vp9\""))
  assert_true(text.contains("\"width\":32"))
  assert_true(text.contains("\"height\":32"))
  assert_true(text.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(text.contains("\"r_frame_rate\":\"10/1\""))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("unexpected WebM VP9 probe shape")
  }
  assert_true((dur - 0.2).abs() < 0.001)

  let len = webm.length()
  let (id, ds, size, unknown) = mkv_read_header(webm, 0, len)
  assert_eq(id, 0x1A45DFA3U)
  assert_true(!unknown)
  let mut found_webm = false
  for i in 0..<(len - 4) {
    if webm[i:i + 4] == b"webm"[:] {
      found_webm = true
    }
  }
  assert_true(found_webm)
  let pos = ds + size.to_int()
  let (sid, sds, ssize, _) = mkv_read_header(webm, pos, len)
  assert_eq(sid, 0x18538067U)
  let seg_end = sds + ssize.to_int()
  let mut p = sds
  let mut codec_id = ""
  let mut width = 0
  let mut height = 0
  let mut default_dur = 0L
  let timestamps : Array[Int] = []
  let flags : Array[Int] = []
  let payloads : Array[Bytes] = []
  while p < seg_end {
    let (cid, cds, csize, cunknown) = mkv_read_header(webm, p, seg_end)
    assert_true(!cunknown)
    let e = cds + csize.to_int()
    if cid == 0x1654AE6BU {
      let mut tp = cds
      while tp < e {
        let (tid, tds, tsize, _) = mkv_read_header(webm, tp, e)
        let te = tds + tsize.to_int()
        if tid == 0xAEU {
          let mut ep = tds
          while ep < te {
            let (eid, eds, esize, _) = mkv_read_header(webm, ep, te)
            let ee = eds + esize.to_int()
            if eid == 0x86U {
              codec_id = mkv_read_string(webm, eds, ee)
            } else if eid == 0x23E383U {
              default_dur = mkv_read_u64(webm, eds, ee)
            } else if eid == 0xE0U {
              let mut vp = eds
              while vp < ee {
                let (vid, vds, vsize, _) = mkv_read_header(webm, vp, ee)
                let ve = vds + vsize.to_int()
                if vid == 0xB0U {
                  width = mkv_read_uint(webm, vds, ve)
                } else if vid == 0xBAU {
                  height = mkv_read_uint(webm, vds, ve)
                }
                vp = ve
              }
            }
            ep = ee
          }
        }
        tp = te
      }
    } else if cid == 0x1F43B675U {
      let mut cp = cds
      while cp < e {
        let (bid, bds, bsize, _) = mkv_read_header(webm, cp, e)
        let be = bds + bsize.to_int()
        if bid == 0xA3U {
          let rel = (webm[bds + 1].to_int() << 8) | webm[bds + 2].to_int()
          timestamps.push(rel)
          flags.push(webm[bds + 3].to_int())
          payloads.push(webm[bds + 4:be].to_owned())
        }
        cp = be
      }
    }
    p = e
  }
  assert_eq(codec_id, "V_VP9")
  assert_eq(width, 32)
  assert_eq(height, 32)
  assert_eq(default_dur, 100000000L)
  assert_eq(timestamps, [0, 100])
  assert_eq(flags, [0x80, 0x00])
  assert_eq(payloads.length(), 2)
  assert_eq(payloads[0], vp9_key)
  assert_eq(payloads[1], vp9_inter)

  let vp8 = ivf_encode(
    "VP80",
    16,
    16,
    [(b"\x10\x00\x00", 0L), (b"\x11\x00\x00", 2L)],
    1,
    25,
  )
  guard probe_media(ivf_to_webm(vp8)) is Some(v8env) else {
    fail("WebM VP8 probe returned none")
  }
  let v8text = v8env.stringify()
  assert_true(v8text.contains("\"codec_name\":\"vp8\""))
  assert_true(v8text.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(v8text.contains("\"r_frame_rate\":\"25/1\""))
  guard v8env is { "probe": { "format": { "duration": Number(v8dur, ..), .. }, .. }, .. } else {
    fail("unexpected WebM VP8 probe shape")
  }
  assert_true((v8dur - 0.12).abs() < 0.001)

  let av1 = ivf_encode("AV01", 16, 16, [(b"\x00\x01", 0L)], 1, 25)
  let cases : Array[Bytes] = [b"", b"junk", av1]
  for input in cases {
    try
      ivf_to_webm(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected IVF to WebM rejection")
    }
  }
}

///|
test "webm_to_ivf extracts VP9 and VP8 tracks back into IVF" {
  let vp9_key = b"\x82\x49\x83\x42\x20"
  let vp9_inter = b"\x86"
  let ivf = ivf_encode("VP90", 32, 32, [(vp9_key, 0L), (vp9_inter, 1L)], 1, 10)
  let webm = ivf_to_webm(ivf)
  let back = webm_to_ivf(webm)
  assert_eq(back, ivf)
  let (info, frames) = ivf_decode(back)
  let text = info.stringify()
  assert_true(text.contains("\"fourcc\":\"VP90\""))
  assert_true(text.contains("\"codec\":\"vp9\""))
  assert_true(text.contains("\"width\":32"))
  assert_true(text.contains("\"height\":32"))
  assert_true(text.contains("\"time_base_num\":1"))
  assert_true(text.contains("\"time_base_den\":10"))
  assert_true(text.contains("\"pts\":[0,1]"))
  assert_eq(frames.length(), 2)
  assert_eq(frames[0], vp9_key)
  assert_eq(frames[1], vp9_inter)

  let vp8 = ivf_encode(
    "VP80",
    16,
    16,
    [(b"\x10\x00\x00", 0L), (b"\x11\x00\x00", 2L)],
    1,
    25,
  )
  assert_eq(webm_to_ivf(ivf_to_webm(vp8)), vp8)

  for input in [b"", b"junk", ivf] {
    try
      webm_to_ivf(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected webm_to_ivf rejection")
    }
  }
}

///|
test "Matroska MJPEG track extracts to the concatenated JPEG stream" {
  let pixels1 = Bytes::makei(16 * 16 * 3, i => ((i * 37 + 11) & 255).to_byte())
  let pixels2 = Bytes::makei(16 * 16 * 3, i => ((i * 53 + 29) & 255).to_byte())
  let jpg1 = encode_image("jpeg", "rgb24", 16, 16, pixels1, quality=85)
  let jpg2 = encode_image("jpeg", "rgb24", 16, 16, pixels2, quality=60)
  let packed : Array[Byte] = []
  for frame in [jpg1, jpg2] {
    let n = frame.length()
    packed.push((n & 0xff).to_byte())
    packed.push(((n >> 8) & 0xff).to_byte())
    packed.push(((n >> 16) & 0xff).to_byte())
    packed.push(((n >> 24) & 0xff).to_byte())
    for b in frame {
      packed.push(b)
    }
  }
  let mkv = images_to_mkv("mjpeg", 16, 16, Bytes::from_array(packed), 40)
  assert_eq(mkv_to_mjpeg(mkv), jpg1 + jpg2)

  let png = encode_image("png", "rgb24", 16, 16, pixels1)
  let png_packed : Array[Byte] = []
  let n = png.length()
  png_packed.push((n & 0xff).to_byte())
  png_packed.push(((n >> 8) & 0xff).to_byte())
  png_packed.push(((n >> 16) & 0xff).to_byte())
  png_packed.push(((n >> 24) & 0xff).to_byte())
  for b in png {
    png_packed.push(b)
  }
  let png_mkv = images_to_mkv("png", 16, 16, Bytes::from_array(png_packed), 40)
  for input in [b"", b"junk", png_mkv] {
    try
      mkv_to_mjpeg(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mkv_to_mjpeg rejection")
    }
  }
}

///|
test "mjpeg_to_mkv wraps a JPEG stream as a Matroska MJPEG track" {
  let pixels1 = Bytes::makei(16 * 16 * 3, i => ((i * 37 + 11) & 255).to_byte())
  let pixels2 = Bytes::makei(16 * 16 * 3, i => ((i * 53 + 29) & 255).to_byte())
  let jpg1 = encode_image("jpeg", "rgb24", 16, 16, pixels1, quality=85)
  let jpg2 = encode_image("jpeg", "rgb24", 16, 16, pixels2, quality=60)
  let stream = jpg1 + jpg2
  let mkv = mjpeg_to_mkv(stream, 40)
  guard probe_media(mkv) is Some(env) else {
    fail("Matroska MJPEG probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"mjpeg\""))
  assert_true(text.contains("\"width\":16"))
  assert_true(text.contains("\"height\":16"))
  assert_true(text.contains("\"r_frame_rate\":\"25/1\""))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("unexpected mjpeg_to_mkv probe shape")
  }
  assert_true((dur - 0.08).abs() < 0.001)
  assert_eq(mkv_to_mjpeg(mkv), stream)
  let (_, src_frames) = mjpeg_decode_frames(stream)
  let (_, frames) = mkv_decode_frames(mkv)
  assert_eq(frames.length(), src_frames.length())
  for i in 0..<frames.length() {
    assert_eq(frames[i], src_frames[i])
  }
  for input in [b"", b"junk"] {
    try
      mjpeg_to_mkv(input, 40)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mjpeg_to_mkv rejection")
    }
  }
  try
    mjpeg_to_mkv(stream, 0)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected mjpeg_to_mkv zero duration rejection")
  }
}

///|
test "png_to_mkv and mkv_to_png round-trip concatenated PNG streams" {
  let pixels1 = Bytes::makei(16 * 16 * 3, i => ((i * 37 + 11) & 255).to_byte())
  let pixels2 = Bytes::makei(16 * 16 * 3, i => ((i * 53 + 29) & 255).to_byte())
  let png1 = encode_image("png", "rgb24", 16, 16, pixels1)
  let png2 = encode_image("png", "rgb24", 16, 16, pixels2)
  let stream = png1 + png2
  let mkv = png_to_mkv(stream, 40)
  let (src_info, src_pixels) = decode(png1)
  guard src_info is { "pixel_format": String(spf), .. } else {
    fail("unexpected source PNG info")
  }
  guard probe_media(mkv) is Some(env) else {
    fail("png_to_mkv probe returned none")
  }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(text.contains("\"codec_name\":\"png\""))
  assert_true(text.contains("\"width\":16"))
  assert_true(text.contains("\"height\":16"))
  assert_true(text.contains("\"pix_fmt\":\"\{spf}\""))
  assert_true(text.contains("\"r_frame_rate\":\"25/1\""))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("unexpected png_to_mkv probe shape")
  }
  assert_true((dur - 0.08).abs() < 0.001)
  assert_eq(mkv_to_png(mkv), stream)
  let (_, frames) = mkv_decode_frames(mkv)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0], src_pixels.to_owned())
  let (_, p2_pixels) = decode(png2)
  assert_eq(frames[1], p2_pixels.to_owned())

  let jpg = encode_image("jpeg", "rgb24", 16, 16, pixels1, quality=80)
  let jpg_mkv = mjpeg_to_mkv(jpg, 40)
  for input in [b"", b"junk", jpg_mkv] {
    try
      mkv_to_png(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mkv_to_png rejection")
    }
  }
  for input in [b"", b"junk"] {
    try
      png_to_mkv(input, 40)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected png_to_mkv rejection")
    }
  }
  try
    png_to_mkv(stream, 0)
  catch {
    _ => ()
  } noraise {
    _ => fail("expected png_to_mkv zero duration rejection")
  }
}

///|
fn vc_be_uint(data : Bytes, start : Int, end : Int) -> Int64 {
  let mut v = 0L
  for i in start..<end {
    v = (v << 8) | data[i].to_int64()
  }
  v
}

///|
test "Matroska video writer emits SeekHead and Cues for keyframes" {
  let events : Array[@format_encode.MkvVideoEvent] = []
  for i in 0..<64 {
    events.push({
      pts_ms: i.to_int64() * 40L,
      data: b"x",
      keyframe: i % 16 == 0,
    })
  }
  let doc = @format_encode.mkv_video_document(
    "V_MJPEG",
    b"",
    16,
    16,
    events,
    default_duration_ns=40000000UL,
  )
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < doc.length() {
    let (id, ds, size, unknown) = mkv_read_header(doc, pos, doc.length())
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { doc.length() } else { ds + size.to_int() }
      break
    }
    guard !unknown else { fail("unknown-size element before Segment") }
    pos = ds + size.to_int()
  }
  assert_true(seg_start >= 0)
  let seek_entries : Array[(Int64, Int64)] = []
  let cluster_positions : Array[Int64] = []
  let cue_points : Array[(Int64, Int64)] = []
  let mut info_pos = -1L
  let mut tracks_pos = -1L
  let mut cues_pos = -1L
  let mut p = seg_start
  while p < seg_end {
    let (id, ds, size, unknown) = mkv_read_header(doc, p, seg_end)
    guard !unknown else { fail("unknown-size segment child") }
    let e = ds + size.to_int()
    let rel = (p - seg_start).to_int64()
    if id == 0x1549A966U {
      info_pos = rel
    } else if id == 0x1654AE6BU {
      tracks_pos = rel
    } else if id == 0x1C53BB6BU {
      cues_pos = rel
      let mut q = ds
      while q < e {
        let (cid, cds, csize, cunk) = mkv_read_header(doc, q, e)
        guard !cunk else { fail("unknown-size cue") }
        let ce = cds + csize.to_int()
        if cid == 0xBBU {
          let mut r = cds
          let mut time = 0L
          let mut cpos = 0L
          while r < ce {
            let (fid, fds, fsize, funk) = mkv_read_header(doc, r, ce)
            guard !funk else { fail("unknown-size cuepoint") }
            let fe = fds + fsize.to_int()
            if fid == 0xB3U {
              time = vc_be_uint(doc, fds, fe)
            } else if fid == 0xB7U {
              let mut t = fds
              while t < fe {
                let (gid, gds, gsize, gunk) = mkv_read_header(doc, t, fe)
                guard !gunk else { fail("unknown-size cue track") }
                let ge = gds + gsize.to_int()
                if gid == 0xF1U {
                  cpos = vc_be_uint(doc, gds, ge)
                }
                t = ge
              }
            }
            r = fe
          }
          cue_points.push((time, cpos))
        }
        q = ce
      }
    } else if id == 0x114D9B74U {
      let mut q = ds
      while q < e {
        let (cid, cds, csize, cunk) = mkv_read_header(doc, q, e)
        guard !cunk else { fail("unknown-size seek entry") }
        let ce = cds + csize.to_int()
        if cid == 0x4DBBU {
          let mut r = cds
          let mut sid = -1L
          let mut spos = -1L
          while r < ce {
            let (fid, fds, fsize, funk) = mkv_read_header(doc, r, ce)
            guard !funk else { fail("unknown-size seek field") }
            let fe = fds + fsize.to_int()
            if fid == 0x53ABU {
              sid = vc_be_uint(doc, fds, fe)
            } else if fid == 0x53ACU {
              spos = vc_be_uint(doc, fds, fe)
            }
            r = fe
          }
          seek_entries.push((sid, spos))
        }
        q = ce
      }
    } else if id == 0x1F43B675U {
      cluster_positions.push(rel)
    }
    p = e
  }
  assert_eq(cluster_positions.length(), 2)
  assert_eq(cue_points.length(), 4)
  assert_eq(cue_points[0], (0L, cluster_positions[0]))
  assert_eq(cue_points[1], (640L, cluster_positions[0]))
  assert_eq(cue_points[2], (1280L, cluster_positions[1]))
  assert_eq(cue_points[3], (1920L, cluster_positions[1]))
  assert_eq(seek_entries, [
    (0x1549A966L, info_pos),
    (0x1654AE6BL, tracks_pos),
    (0x1C53BB6BL, cues_pos),
  ])
}
///|
test "remux routes cover existing container conversions" {
  let routes : Array[String] = [
    "mjpeg-to-lxf", "dv-to-lxf", "mpeg-to-mkv", "mpeg4-to-mkv", "mkv-to-m4v",
    "mkv-to-mjpeg", "mkv-to-png", "flac-to-ogg-flac", "flac-to-mov",
    "flac-to-mkv", "ogg-flac-to-flac", "ogg-flac-to-mkv", "ogg-flac-to-mov",
    "mkv-flac-to-flac", "mkv-flac-to-ogg-flac", "mkv-flac-to-mov",
    "mov-flac-to-flac", "mov-flac-to-mkv", "mov-flac-to-ogg-flac",
    "mkv-vorbis-to-ogg", "mkv-wavpack-to-wavpack", "mkv-tta-to-tta",
    "mkv-mpeg-audio-to-raw", "mkv-speex-to-ogg", "mkv-alac-to-caf",
    "mkv-alac-to-m4a", "mp4-alac-to-caf", "mp4-alac-to-m4a",
    "mp4-alac-to-mkv", "caf-alac-to-m4a", "caf-alac-to-mkv",
    "mov-ima4-to-caf", "mov-ima4-to-aiff", "caf-ima4-to-mov",
    "caf-ima4-to-aiff", "aiff-ima4-to-caf", "aiff-ima4-to-mov",
    "mov-pcm-to-caf", "mov-pcm-to-aiff", "mov-pcm-to-mkv",
    "mov-mp3-to-raw", "mov-gsm-to-raw", "mkv-pcm-to-caf", "mkv-pcm-to-mov",
    "mkv-pcm-to-aiff", "caf-pcm-to-mov", "caf-pcm-to-aiff", "caf-pcm-to-mkv",
    "aiff-pcm-to-caf", "aiff-pcm-to-mov", "aiff-pcm-to-mkv", "wav-to-lxf",
  ]
  for route in routes {
    let mut unsupported = false
    try {
      ignore(remux(b"junk", route))
    } catch {
      message =>
        if message.to_string().contains("unsupported remux route") {
          unsupported = true
        }
    }
    assert_false(unsupported, msg=route)
  }
  let mut rejected = false
  try {
    ignore(remux(b"junk", "not-a-route"))
  } catch {
    message =>
      if message.to_string().contains("unsupported remux route") {
        rejected = true
      }
  }
  assert_true(rejected)
}

///|
test "dump_packets supports Ogg and MXF containers" {
  let file = @base64.decode(theora_fixture_b64) catch {
    _ => fail("invalid Theora fixture")
  }
  let info = dump_packets(file, "ogg")
  match info {
    { "format": "ogg", "codec": "theora", "packets": Array(packets), .. } =>
      assert_true(packets.length() > 0)
    _ => fail("unexpected Ogg packet dump")
  }
  for format in ["ogg", "mxf", "mxf:0", "mxf:abc"] {
    let mut unsupported = false
    try {
      ignore(dump_packets(b"junk", format))
    } catch {
      message =>
        if message.to_string().contains("unsupported packet dump format") {
          unsupported = true
        }
    }
    assert_false(unsupported, msg=format)
  }
  let mut rejected = false
  try {
    ignore(dump_packets(b"junk", "not-a-format"))
  } catch {
    message =>
      if message.to_string().contains("unsupported packet dump format") {
        rejected = true
      }
  }
  assert_true(rejected)
}
///|
fn vc_mkv_test_bytes(values : Array[Int]) -> Array[Byte] {
  let out : Array[Byte] = []
  for value in values {
    out.push(value.to_byte())
  }
  out
}

///|
fn vc_mkv_test_id_bytes(id : Int) -> Array[Byte] {
  let out : Array[Byte] = []
  if id > 0xFFFFFF {
    out.push((id >> 24).to_byte())
  }
  if id > 0xFFFF {
    out.push(((id >> 16) & 0xFF).to_byte())
  }
  if id > 0xFF {
    out.push(((id >> 8) & 0xFF).to_byte())
  }
  out.push((id & 0xFF).to_byte())
  out
}

///|
fn vc_mkv_test_elem(id : Int, body : Array[Byte]) -> Array[Byte] {
  let out = vc_mkv_test_id_bytes(id)
  let size = body.length()
  if size < 127 {
    out.push((0x80 | size).to_byte())
  } else {
    out.push((0x40 | ((size >> 8) & 0x3F)).to_byte())
    out.push((size & 0xFF).to_byte())
  }
  out.append(body)
  out
}

///|
fn vc_mkv_test_uint(id : Int, value : Int) -> Array[Byte] {
  let bytes : Array[Byte] = []
  if value == 0 {
    bytes.push((0).to_byte())
  } else {
    let tmp : Array[Int] = []
    let mut v = value
    while v > 0 {
      tmp.push(v & 0xFF)
      v = v >> 8
    }
    for i = tmp.length() - 1; i >= 0; i = i - 1 {
      bytes.push(tmp[i].to_byte())
    }
  }
  vc_mkv_test_elem(id, bytes)
}

///|
fn vc_mkv_test_string(id : Int, text : String) -> Array[Byte] {
  let bytes : Array[Byte] = []
  for c in text {
    bytes.push(c.to_int().to_byte())
  }
  vc_mkv_test_elem(id, bytes)
}

///|
fn vc_mkv_test_concat(parts : Array[Array[Byte]]) -> Array[Byte] {
  let out : Array[Byte] = []
  for part in parts {
    out.append(part)
  }
  out
}

///|
fn vc_mkv_test_block(
  track : Int,
  rel : Int,
  flags : Int,
  payload : Array[Byte],
) -> Array[Byte] {
  let out : Array[Byte] = []
  out.push((0x80 | track).to_byte())
  let rel_u = if rel < 0 { rel + 0x10000 } else { rel }
  out.push(((rel_u >> 8) & 0xFF).to_byte())
  out.push((rel_u & 0xFF).to_byte())
  out.push(flags.to_byte())
  out.append(payload)
  out
}

///|
fn vc_mkv_test_file(time_scale : Int, with_info : Bool) -> Bytes {
  let info = vc_mkv_test_elem(
    0x1549A966,
    vc_mkv_test_uint(0x2AD7B1, time_scale),
  )
  let track1 = vc_mkv_test_elem(
    0xAE,
    vc_mkv_test_concat([
      vc_mkv_test_uint(0xD7, 1),
      vc_mkv_test_uint(0x83, 1),
      vc_mkv_test_string(0x86, "V_MPEG4/ISO/ASP"),
    ]),
  )
  let track2 = vc_mkv_test_elem(
    0xAE,
    vc_mkv_test_concat([
      vc_mkv_test_uint(0xD7, 2),
      vc_mkv_test_uint(0x83, 2),
      vc_mkv_test_string(0x86, "A_PCM/INT/LIT"),
      vc_mkv_test_uint(0x23E383, 20_000_000),
    ]),
  )
  let tracks = vc_mkv_test_elem(
    0x1654AE6B,
    vc_mkv_test_concat([track1, track2]),
  )
  let simple1 = vc_mkv_test_elem(
    0xA3,
    vc_mkv_test_block(1, 0, 0x80, vc_mkv_test_bytes([1, 2, 3])),
  )
  let block_group = vc_mkv_test_elem(
    0xA0,
    vc_mkv_test_concat([
      vc_mkv_test_elem(
        0xA1,
        vc_mkv_test_block(1, 80, 0x00, vc_mkv_test_bytes([4, 5])),
      ),
      vc_mkv_test_uint(0x9B, 40),
    ]),
  )
  let laced_audio = vc_mkv_test_bytes([1, 0xAA, 0xBB, 0xCC, 0xDD])
  let laced1 = vc_mkv_test_elem(
    0xA3,
    vc_mkv_test_block(2, 40, 0x84, laced_audio),
  )
  let laced_video = vc_mkv_test_bytes([1, 7, 8, 9, 10])
  let laced2 = vc_mkv_test_elem(
    0xA3,
    vc_mkv_test_block(1, 120, 0x84, laced_video),
  )
  let cluster = vc_mkv_test_elem(
    0x1F43B675,
    vc_mkv_test_concat([
      vc_mkv_test_uint(0xE7, 1000),
      simple1,
      block_group,
      laced1,
      laced2,
    ]),
  )
  let parts = if with_info { [info, tracks, cluster] } else { [tracks, cluster] }
  Bytes::from_array(vc_mkv_test_elem(0x18538067, vc_mkv_test_concat(parts)))
}

///|
test "dump_packets reports Matroska tracks, timestamps and lacing" {
  let file = vc_mkv_test_file(1_000_000, true)
  let expected =
    #|{"format":"mkv","track_number":1,"codec_type":"video","codec":"V_MPEG4/ISO/ASP","time_base_num":1,"time_base_den":1000,"packets":[{"index":0,"pts":"1000","size":3},{"index":1,"pts":"1080","size":2},{"index":2,"pts":"1120","size":2},{"index":3,"pts":null,"size":2}],"tracks":[{"track_number":1,"codec_type":"video","codec":"V_MPEG4/ISO/ASP","time_base_num":1,"time_base_den":1000,"packets":[{"index":0,"pts":"1000","size":3},{"index":1,"pts":"1080","size":2},{"index":2,"pts":"1120","size":2},{"index":3,"pts":null,"size":2}]},{"track_number":2,"codec_type":"audio","codec":"A_PCM/INT/LIT","time_base_num":1,"time_base_den":1000,"packets":[{"index":0,"pts":"1040","size":2},{"index":1,"pts":"1060","size":2}]}]}
  assert_eq(dump_packets(file, "mkv").stringify(), expected)
  assert_eq(
    dump_packets(file, "mkv:2").stringify(),
    "{\"format\":\"mkv\",\"track_number\":2,\"codec_type\":\"audio\",\"codec\":\"A_PCM/INT/LIT\",\"time_base_num\":1,\"time_base_den\":1000,\"packets\":[{\"index\":0,\"pts\":\"1040\",\"size\":2},{\"index\":1,\"pts\":\"1060\",\"size\":2}]}",
  )
  let scaled = vc_mkv_test_file(500_000, true)
  guard dump_packets(scaled, "mkv:2")
    is { "time_base_num": Number(num, ..), "time_base_den": Number(den, ..), .. } else {
    fail("unexpected scaled Matroska dump")
  }
  assert_eq(num.to_int(), 1)
  assert_eq(den.to_int(), 2000)
  let defaults = vc_mkv_test_file(1_000_000, false)
  guard dump_packets(defaults, "mkv:1")
    is { "time_base_num": Number(dnum, ..), "time_base_den": Number(dden, ..), .. } else {
    fail("unexpected default Matroska dump")
  }
  assert_eq(dnum.to_int(), 1)
  assert_eq(dden.to_int(), 1000)
  try dump_packets(file, "mkv:9") catch {
    _ => ()
  } noraise {
    _ => fail("expected missing Matroska track rejection")
  }
  try dump_packets(file, "mkv:x") catch {
    _ => ()
  } noraise {
    _ => fail("expected non-numeric Matroska track rejection")
  }
  try dump_packets(b"junk", "mkv") catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid Matroska dump rejection")
  }
}
