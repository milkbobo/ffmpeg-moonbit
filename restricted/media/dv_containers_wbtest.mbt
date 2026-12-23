///|
/// White-box tests for DV video tracks inside AVI and MOV containers.
/// The containers are built at runtime around the synthetic NTSC/PAL DV
/// frames from `dv_video_wbtest.mbt`, so no large fixture is embedded.

///|
fn dv_cont_be32(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 24) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn dv_cont_box(tag : String, body : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  dv_cont_be32(out, 8 + body.length())
  for ch in tag.to_array() {
    out.push(ch.to_int().to_byte())
  }
  for b in body {
    out.push(b)
  }
  out
}

///|
fn dv_cont_mov(
  fourcc : String,
  width : Int,
  height : Int,
  frames : Array[Bytes],
) -> Bytes {
  let mdat_body : Array[Byte] = []
  for f in frames {
    for b in f {
      mdat_body.push(b)
    }
  }
  let mdat = dv_cont_box("mdat", mdat_body)

  let entry : Array[Byte] = Array::make(86, b'\x00')
  entry[2] = b'\x00'
  entry[3] = (86).to_byte()
  for i in 0..<4 {
    entry[4 + i] = fourcc[i].to_byte()
  }
  entry[32] = ((width >> 8) & 0xFF).to_byte()
  entry[33] = (width & 0xFF).to_byte()
  entry[34] = ((height >> 8) & 0xFF).to_byte()
  entry[35] = (height & 0xFF).to_byte()
  entry[82] = b'\x00'
  entry[83] = b'\x18'
  // fourcc is written at offset 4 above; restore width at 32/34.
  let stsd_body : Array[Byte] = []
  dv_cont_be32(stsd_body, 0) // version/flags
  dv_cont_be32(stsd_body, 1) // entry count
  for b in entry {
    stsd_body.push(b)
  }
  let stsd = dv_cont_box("stsd", stsd_body)

  let stsz_body : Array[Byte] = []
  dv_cont_be32(stsz_body, 0) // version/flags
  dv_cont_be32(stsz_body, 0) // variable sample sizes
  dv_cont_be32(stsz_body, frames.length())
  for f in frames {
    dv_cont_be32(stsz_body, f.length())
  }
  let stsz = dv_cont_box("stsz", stsz_body)

  let stsc_body : Array[Byte] = []
  dv_cont_be32(stsc_body, 0)
  dv_cont_be32(stsc_body, 1)
  dv_cont_be32(stsc_body, 1)
  dv_cont_be32(stsc_body, frames.length())
  dv_cont_be32(stsc_body, 1)
  let stsc = dv_cont_box("stsc", stsc_body)

  let stco_body : Array[Byte] = []
  dv_cont_be32(stco_body, 0)
  dv_cont_be32(stco_body, 1)
  dv_cont_be32(stco_body, 8) // mdat payload starts after its 8-byte header
  let stco = dv_cont_box("stco", stco_body)

  let stbl_body : Array[Byte] = []
  for b in stsd {
    stbl_body.push(b)
  }
  for b in stsz {
    stbl_body.push(b)
  }
  for b in stsc {
    stbl_body.push(b)
  }
  for b in stco {
    stbl_body.push(b)
  }
  let stbl = dv_cont_box("stbl", stbl_body)
  let minf = dv_cont_box("minf", stbl)
  let mdia = dv_cont_box("mdia", minf)
  let trak = dv_cont_box("trak", mdia)
  let moov = dv_cont_box("moov", trak)
  let out : Array[Byte] = []
  for b in mdat {
    out.push(b)
  }
  for b in moov {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn dv_cont_all_equal(frame : Bytes, value : Int) -> Bool {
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
test "AVI/MOV containers: DV video streams decode to planar frames" {
  let ntsc = dv_wire_test_frame(0)
  let pal = dv_wire_test_frame(1)
  let ntsc_size = 720 * 480 + 2 * 180 * 480
  let pal_size = 720 * 576 + 2 * 360 * 288

  for tag in ["dvsd", "DVSD", "dv25"] {
    let avi = avi_test_make_avi(tag, 720, 480, [ntsc.to_array(), ntsc.to_array()])
    let (info, frames) = avi_decode_frames(avi)
    guard info is {
      "format": "avi",
      "codec": "dvvideo",
      "width": Number(w, ..),
      "height": Number(h, ..),
      "pixel_format": "yuv411p",
      "frame_count": Number(n, ..),
      ..
    } else {
      fail("unexpected AVI DV info shape")
    }
    assert_eq(w.to_int(), 720)
    assert_eq(h.to_int(), 480)
    assert_eq(n.to_int(), 2)
    assert_eq(frames.length(), 2)
    assert_eq(frames[0].length(), ntsc_size)
    assert_true(dv_cont_all_equal(frames[0], 128))
    assert_true(dv_cont_all_equal(frames[1], 128))
  }

  let avi_pal = avi_test_make_avi("dvsd", 720, 576, [pal.to_array()])
  let (pi, pframes) = avi_decode_frames(avi_pal)
  guard pi is {
    "format": "avi",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected AVI PAL DV info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 576)
  assert_eq(n.to_int(), 1)
  assert_eq(pframes[0].length(), pal_size)
  assert_true(dv_cont_all_equal(pframes[0], 128))

  for tag in ["dvc ", "dvcp", "dvpp", "dv25", "dv50"] {
    let mov = dv_cont_mov(tag, 720, 480, [ntsc, ntsc])
    let (info, frames) = mov_decode_frames(mov)
    guard info is {
      "format": "mov",
      "codec": "dvvideo",
      "width": Number(w, ..),
      "height": Number(h, ..),
      "pixel_format": "yuv411p",
      "frame_count": Number(n, ..),
      ..
    } else {
      fail("unexpected MOV DV info shape")
    }
    assert_eq(w.to_int(), 720)
    assert_eq(h.to_int(), 480)
    assert_eq(n.to_int(), 2)
    assert_eq(frames[0].length(), ntsc_size)
    assert_true(dv_cont_all_equal(frames[0], 128))
    assert_true(dv_cont_all_equal(frames[1], 128))
  }

  let mov_pal = dv_cont_mov("dvcp", 720, 576, [pal])
  let (mpi, mpframes) = mov_decode_frames(mov_pal)
  guard mpi is {
    "format": "mov",
    "codec": "dvvideo",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MOV PAL DV info shape")
  }
  assert_eq(w.to_int(), 720)
  assert_eq(h.to_int(), 576)
  assert_eq(n.to_int(), 1)
  assert_eq(mpframes[0].length(), pal_size)
  assert_true(dv_cont_all_equal(mpframes[0], 128))
}

///|
test "AVI/MOV containers: DV streams reject corrupt, mismatched and empty input" {
  let ntsc = dv_wire_test_frame(0)
  let zero_dv = Bytes::make(120000, b'\x00')
  let avi_corrupt = avi_test_make_avi("dvsd", 720, 480, [zero_dv.to_array()])
  let avi_mismatch = avi_test_make_avi("dvsd", 640, 480, [ntsc.to_array()])
  let mov_corrupt = dv_cont_mov("dvc ", 720, 480, [zero_dv])
  let mov_mismatch = dv_cont_mov("dvc ", 640, 480, [ntsc])
  let mov_empty = dv_cont_mov("dvc ", 720, 480, [])
  let avi_cases : Array[(String, Bytes)] = [
    ("avi-corrupt-dv", avi_corrupt),
    ("avi-dimension-mismatch", avi_mismatch),
    ("avi-junk", b"junk"),
    ("avi-empty", b""),
    (
      "avi-truncated",
      avi_test_make_avi("dvsd", 720, 480, [ntsc.to_array()])[:100].to_owned(),
    ),
  ]
  for c in avi_cases {
    let (_label, input) = c
    try avi_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected AVI DV rejection")
    }
  }
  let mov_cases : Array[(String, Bytes)] = [
    ("mov-corrupt-dv", mov_corrupt),
    ("mov-dimension-mismatch", mov_mismatch),
    ("mov-empty-samples", mov_empty),
    ("mov-junk", b"junk"),
    ("mov-empty", b""),
    ("mov-truncated", dv_cont_mov("dvc ", 720, 480, [ntsc])[:100].to_owned()),
  ]
  for c in mov_cases {
    let (_label, input) = c
    try mov_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected MOV DV rejection")
    }
  }
}
