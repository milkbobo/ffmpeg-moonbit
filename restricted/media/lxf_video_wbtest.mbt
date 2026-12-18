///|
/// White-box tests for the Leitch/Harris LXF DV video track wiring.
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
