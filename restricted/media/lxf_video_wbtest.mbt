///|
/// White-box tests for the Leitch/Harris LXF DV and MJPEG video track wiring.
///
/// The synthetic LXF container is built from the same synthetic DV25/DV50
/// NTSC/PAL frames used by `dv_video_wbtest.mbt`; the LXF demuxer and DV
/// decoder are exercised end to end without embedding a 120 KB fixture.

///|
fn lxf_test_le32(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn lxf_test_packet_header(
  out : Array[Byte],
  ver : Int,
  hsize : Int,
  ptype : Int,
  fields : Array[Int],
) -> Unit {
  let start = out.length()
  for ch in "LEITCH".to_array() {
    out.push(ch.to_int().to_byte())
  }
  out.push(b'\x00')
  out.push(b'\x00')
  lxf_test_le32(out, ver)
  lxf_test_le32(out, hsize)
  lxf_test_le32(out, ptype)
  let fields_start = start + 20 + (if ver != 0 { 20 } else { 12 })
  while out.length() < fields_start {
    out.push(b'\x00')
  }
  for f in fields {
    lxf_test_le32(out, f)
  }
  while out.length() < start + hsize {
    out.push(b'\x00')
  }
}

///|
fn lxf_test_build(frames : Array[Bytes], video_tag : Int) -> Bytes {
  let out : Array[Byte] = []
  lxf_test_packet_header(out, 0, 60, 2, [0, 120])
  let hdata : Array[Byte] = Array::make(120, b'\x00')
  let duration = frames.length()
  hdata[32] = (duration & 0xFF).to_byte()
  hdata[33] = ((duration >> 8) & 0xFF).to_byte()
  hdata[34] = ((duration >> 16) & 0xFF).to_byte()
  hdata[35] = ((duration >> 24) & 0xFF).to_byte()
  let video_params = video_tag | (25 << 14)
  hdata[40] = (video_params & 0xFF).to_byte()
  hdata[41] = ((video_params >> 8) & 0xFF).to_byte()
  hdata[42] = ((video_params >> 16) & 0xFF).to_byte()
  hdata[43] = ((video_params >> 24) & 0xFF).to_byte()
  for b in hdata {
    out.push(b)
  }
  for fr in frames {
    lxf_test_packet_header(out, 0, 60, 0, [video_tag, fr.length(), 0, 0, 0, 0])
    for b in fr {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn lxf_test_all_equal(frame : Bytes, value : Int) -> Bool {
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
test "LXF video track: DV video packets decode to planar frames" {
  let ntsc = dv_wire_test_frame(0)
  let lxf = lxf_test_build([ntsc, ntsc], 4)
  let (info, frames) = lxf_decode_frames(lxf)
  guard info is {
    "format": "lxf",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv411p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected LXF video info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 480)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  let fsize = 720 * 480 + 2 * 180 * 480
  assert_eq(frames[0].length(), fsize)
  assert_eq(frames[1].length(), fsize)
  assert_true(lxf_test_all_equal(frames[0], 128))
  assert_true(lxf_test_all_equal(frames[1], 128))
}

///|
test "LXF video track: rejects malformed, unsupported and empty video" {
  let ntsc = dv_wire_test_frame(0)
  let pal = dv_wire_test_frame(1)
  let valid = lxf_test_build([ntsc], 4)
  let unknown_tag = lxf_test_build([ntsc], 15)
  let mpeg2 = lxf_test_build([ntsc], 2)
  let no_video = lxf_test_build([], 4)
  let truncated_packet = lxf_test_build([ntsc], 4)
  let mixed = lxf_test_build([ntsc, pal], 4)
  let zero_frame = Bytes::make(120000, b'\x00')
  let zero_video = lxf_test_build([zero_frame], 4)
  let bad_mjpeg = lxf_test_build([b"notjpeg"], 0)
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("truncated-header", valid[:50].to_owned()),
    ("truncated-frame", valid[:1000].to_owned()),
    (
      "truncated-video-packet",
      truncated_packet[:truncated_packet.length() - 100].to_owned(),
    ),
    ("unknown-video-tag", unknown_tag),
    ("unsupported-mpeg2", mpeg2),
    ("no-video-packets", no_video),
    ("mixed-profiles", mixed),
    ("all-zero-dv", zero_video),
    ("bad-mjpeg", bad_mjpeg),
  ]
  for c in cases {
    let (_label, input) = c
    try lxf_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected LXF video rejection")
    }
  }
}

///|
/// Real FFmpeg-generated 64x48 baseline JPEG frame (quality 3) used as an
/// LXF MJPEG video packet; reference md5 is FFmpeg's yuvj420p output.
let lxf_test_mjpeg_b64 = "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"

///|
test "LXF video track: MJPEG packets decode to planar yuvj420p frames" {
  let jpeg = @base64.decode(lxf_test_mjpeg_b64) catch {
    _ => fail("invalid LXF MJPEG fixture base64")
  }
  let lxf = lxf_test_build([jpeg, jpeg], 0)
  let (info, frames) = lxf_decode_frames(lxf)
  guard info is {
    "format": "lxf",
    "codec": "mjpeg",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuvj420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected LXF MJPEG info shape")
  }
  assert_eq(w.to_int(), 64)
  assert_eq(h.to_int(), 48)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 64 * 48 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "e30559f7ceb81d8161327738aa051437")
  assert_eq(md5_hex(frames[1]), "e30559f7ceb81d8161327738aa051437")
}
