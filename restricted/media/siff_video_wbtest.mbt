///|
/// White-box tests for the Beam Software SIFF VBV1 video track wiring and
/// the restricted VB (Beam Software VB) decoder.
///
/// The synthetic SIFF fixture exercises palette updates, fill/raw/pattern/
/// skip/motion/GMC blocks; its reference frame MD5s come from FFmpeg's
/// `-vsync 0 -f rawvideo -pix_fmt rgb24` output.

///|
fn siff_vb_test_le16(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn siff_vb_test_le32(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn siff_vb_test_str(out : Array[Byte], s : String) -> Unit {
  for ch in s.to_array() {
    out.push(ch.to_int().to_byte())
  }
}

///|
fn siff_vb_test_header(frames : Int) -> Array[Byte] {
  let out : Array[Byte] = []
  siff_vb_test_str(out, "SIFF")
  siff_vb_test_le32(out, 0)
  siff_vb_test_str(out, "VBV1")
  siff_vb_test_str(out, "VBHD")
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x20')
  siff_vb_test_le16(out, 1)
  siff_vb_test_le16(out, 16)
  siff_vb_test_le16(out, 8)
  siff_vb_test_le32(out, 0)
  siff_vb_test_le16(out, frames)
  siff_vb_test_le16(out, 8)
  siff_vb_test_le16(out, 0)
  for _ in 0..<16 {
    out.push(b'\x00')
  }
  siff_vb_test_str(out, "BODY")
  siff_vb_test_le32(out, 0)
  out
}

///|
fn siff_vb_test_add_frame(
  out : Array[Byte],
  flags : Int,
  gmc : Array[Byte],
  video_payload : Array[Byte],
  pal_data : Array[Byte],
) -> Unit {
  let vsize = 4 +
    video_payload.length() +
    (if pal_data.length() > 0 {
      4 + pal_data.length()
    } else {
      0
    })
  let raw = 6 + gmc.length() + vsize
  siff_vb_test_le32(out, raw)
  siff_vb_test_le16(out, flags)
  for b in gmc {
    out.push(b)
  }
  siff_vb_test_le32(out, 4 + video_payload.length())
  for b in video_payload {
    out.push(b)
  }
  if pal_data.length() > 0 {
    siff_vb_test_le32(out, pal_data.length())
    for b in pal_data {
      out.push(b)
    }
  }
}

///|
fn siff_vb_test_fixture() -> Bytes {
  let pal : Array[Byte] = [b'\x00', b'\x04']
  for rgb in [0x102030, 0xFF0000, 0x00FF00, 0x0000FF] {
    pal.push(((rgb >> 16) & 0xFF).to_byte())
    pal.push(((rgb >> 8) & 0xFF).to_byte())
    pal.push((rgb & 0xFF).to_byte())
  }
  // Frame 0: fill, raw, pattern0, skip / fill, fill, pattern1, skip.
  let f0 : Array[Byte] = [b'\x9C', b'\x01', b'\x00']
  for i in 0..<16 {
    f0.push((i % 4).to_byte())
  }
  f0.push(b'\x00')
  f0.push(b'\x02')
  f0.push(b'\x03')
  f0.push(b'\xAC')
  f0.push(b'\x02')
  f0.push(b'\x03')
  f0.push(b'\x41')
  f0.push(b'\x01')
  // Frame 1: GMC offset (i=0, j=1) with all blocks skipped.
  let f1 : Array[Byte] = [b'\x00', b'\x00']
  // Frame 2: all blocks motion-compensated with t=0x18 (x=0, y=1).
  let f2 : Array[Byte] = [b'\x55', b'\x55']
  for _ in 0..<8 {
    f2.push(b'\x18')
  }
  // Frame 3: all blocks filled with palette index 1, then entry 1 -> yellow.
  let f3 : Array[Byte] = [b'\xAA', b'\xAA']
  for _ in 0..<8 {
    f3.push(b'\x01')
  }
  let pal2 : Array[Byte] = [b'\x01', b'\x01', b'\xFF', b'\xFF', b'\x00']
  let out = siff_vb_test_header(4)
  siff_vb_test_add_frame(out, 0x18, [], f0, pal)
  siff_vb_test_add_frame(out, 0x09, [b'\x00', b'\x00', b'\x01', b'\x00'], f1, [])
  siff_vb_test_add_frame(out, 0x08, [], f2, [])
  siff_vb_test_add_frame(out, 0x18, [], f3, pal2)
  Bytes::from_array(out)
}

///|
test "SIFF video track: VBV1 samples decode to RGB24 and match FFmpeg" {
  let (info, frames) = siff_decode_frames(siff_vb_test_fixture())
  guard info is {
    "format": "siff",
    "codec": "vb",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected SIFF video info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 8)
  assert_eq(n.to_int(), 4)
  assert_eq(frames.length(), 4)
  for frame in frames {
    assert_eq(frame.length(), 16 * 8 * 3)
  }
  assert_eq(md5_hex(frames[0]), "6a55b640de18d026896a40e13bbfc521")
  assert_eq(md5_hex(frames[1]), "63cc641bc4dcc9894a32ef8648d58a82")
  assert_eq(md5_hex(frames[2]), "027fdc5dad3cf706b997e33a21af5939")
  assert_eq(md5_hex(frames[3]), "b2eed256d651fefbd5ed48c7ca6d41d6")
}

///|
test "SIFF video track: rejects malformed and non-video streams" {
  let valid = siff_vb_test_fixture()
  let sound_only : Array[Byte] = []
  siff_vb_test_str(sound_only, "SIFF")
  siff_vb_test_le32(sound_only, 0)
  siff_vb_test_str(sound_only, "SOUN")
  siff_vb_test_str(sound_only, "SHDR")
  sound_only.push(b'\x00')
  sound_only.push(b'\x00')
  sound_only.push(b'\x00')
  sound_only.push(b'\x08')
  siff_vb_test_le32(sound_only, 0)
  siff_vb_test_le16(sound_only, 8000)
  siff_vb_test_le16(sound_only, 8)
  siff_vb_test_str(sound_only, "BODY")
  siff_vb_test_le32(sound_only, 0)
  for i in 0..<8 {
    sound_only.push(i.to_byte())
  }
  let zero_frames = siff_vb_test_header(0)
  siff_vb_test_add_frame(zero_frames, 0x08, [], [b'\x00', b'\x00'], [])
  let bad_gmc = siff_vb_test_header(1)
  siff_vb_test_add_frame(
    bad_gmc,
    0x09,
    [b'\x00', b'\x00', b'\x09', b'\x00'],
    [b'\x00', b'\x00'],
    [],
  )
  let bad_video = siff_vb_test_header(1)
  siff_vb_test_add_frame(bad_video, 0x08, [], [], [])
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("truncated-header", valid[:50].to_owned()),
    ("truncated-frame", valid[:100].to_owned()),
    ("sound-only", Bytes::from_array(sound_only)),
    ("zero-frames", Bytes::from_array(zero_frames)),
    ("gmc-out-of-range", Bytes::from_array(bad_gmc)),
    ("missing-video-data", Bytes::from_array(bad_video)),
  ]
  for c in cases {
    let (_label, input) = c
    try siff_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected SIFF video rejection")
    }
  }
}
