///|
/// White-box tests for the Westwood VQA video track wiring and paletted
/// v1/v2 decoder. The synthetic VQA container uses a tiny 8x4 vector map
/// with a 4-entry palette and a 4-vector full codebook; the FATE samples
/// are compared against FFmpeg in the external verification script.

///|
fn vqa_test_be32(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 24) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn vqa_test_tag(out : Array[Byte], tag : String) -> Unit {
  for ch in tag.to_array() {
    out.push(ch.to_int().to_byte())
  }
}

///|
fn vqa_test_chunk(tag : String, payload : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  vqa_test_tag(out, tag)
  vqa_test_be32(out, payload.length())
  for b in payload {
    out.push(b)
  }
  if (payload.length() & 1) != 0 {
    out.push(b'\x00')
  }
  out
}

///|
fn vqa_test_build(
  version : Int,
  colors : Int,
  vector_height : Int,
  frames : Array[Array[Byte]],
) -> Bytes {
  let vqhd : Array[Byte] = Array::make(42, b'\x00')
  vqhd[0] = version.to_byte()
  vqhd[6] = b'\x08'
  vqhd[7] = b'\x00'
  vqhd[8] = b'\x04'
  vqhd[9] = b'\x00'
  vqhd[10] = b'\x04'
  vqhd[11] = vector_height.to_byte()
  vqhd[12] = b'\x0f'
  vqhd[13] = b'\x08'
  vqhd[14] = ((colors >> 8) & 0xFF).to_byte()
  vqhd[15] = (colors & 0xFF).to_byte()
  let out : Array[Byte] = []
  vqa_test_tag(out, "FORM")
  vqa_test_be32(out, 0)
  vqa_test_tag(out, "WVQA")
  vqa_test_tag(out, "VQHD")
  vqa_test_be32(out, 42)
  for b in vqhd {
    out.push(b)
  }
  for b in vqa_test_chunk("FINF", []) {
    out.push(b)
  }
  for frame in frames {
    for b in vqa_test_chunk("VQFR", frame) {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn vqa_test_codebook() -> Array[Byte] {
  // Vector 0 is all index 0, vector 1 all 1, vector 2 all 2, vector 3 all 3.
  Array::makei(32, i => (i / 8).to_byte())
}

///|
fn vqa_test_palette() -> Array[Byte] {
  let raw : Array[Int] = [
    63, 0, 0, // red
    0, 63, 0, // green
    0, 0, 63, // blue
    32, 33, 32, // (130, 134, 130) via FFmpeg's 6-bit expansion
  ]
  Array::makei(12, i => raw[i].to_byte())
}

///|
fn vqa_test_frame_payload(with_codebook : Bool, vector_indices : Array[Int]) -> Array[Byte] {
  let out : Array[Byte] = []
  if with_codebook {
    for b in vqa_test_chunk("CBF0", vqa_test_codebook()) {
      out.push(b)
    }
    for b in vqa_test_chunk("CPL0", vqa_test_palette()) {
      out.push(b)
    }
  }
  let map : Array[Byte] = [b'\x88']
  for i in 0..<4 {
    map.push(vector_indices[i].to_byte())
  }
  for _ in 0..<4 {
    map.push(b'\x00')
  }
  for b in vqa_test_chunk("VPTZ", map) {
    out.push(b)
  }
  out
}

///|
test "VQA video track: paletted v1/v2 frames decode to RGB24" {
  let f0 = vqa_test_frame_payload(true, [0, 1, 2, 3])
  let f1 = vqa_test_frame_payload(false, [0, 0, 0, 0])
  let vqa = vqa_test_build(2, 1, 2, [f0, f1])
  let (info, frames) = wsvqa_decode_frames(vqa)
  guard info is {
    "format": "vqa",
    "codec": "ws_vqa",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected VQA video info shape")
  }
  assert_eq(w.to_int(), 8)
  assert_eq(h.to_int(), 4)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 8 * 4 * 3)
  assert_eq(frames[1].length(), 8 * 4 * 3)
  let colors : Array[(Int, Int, Int)] = [
    (255, 0, 0), (0, 255, 0), (0, 0, 255), (130, 134, 130),
  ]
  // Frame 0: block 0..3 use vectors 0..3 row-major (top row 2 blocks,
  // bottom row 2 blocks); each vector is a solid 4x2 block.
  for block in 0..<colors.length() {
    let (r, g, b) = colors[block]
    let bx = (block % 2) * 4
    let by = (block / 2) * 2
    for dy in 0..<2 {
      for dx in 0..<4 {
        let off = ((by + dy) * 8 + bx + dx) * 3
        assert_eq(frames[0][off].to_int(), r)
        assert_eq(frames[0][off + 1].to_int(), g)
        assert_eq(frames[0][off + 2].to_int(), b)
      }
    }
  }
  // Frame 1: every block uses vector 0 (red).
  for i in 0..<(8 * 4) {
    assert_eq(frames[1][i * 3].to_int(), 255)
    assert_eq(frames[1][i * 3 + 1].to_int(), 0)
    assert_eq(frames[1][i * 3 + 2].to_int(), 0)
  }
}

///|
test "VQA video track: rejects malformed, hicolor and VQA3 streams" {
  let valid = vqa_test_build(
    2,
    1,
    2,
    [vqa_test_frame_payload(true, [0, 1, 2, 3])],
  )
  // Version 3 with a palette is rejected by the pal8 path.
  let v3 = vqa_test_build(
    3,
    1,
    2,
    [vqa_test_frame_payload(true, [0, 1, 2, 3])],
  )
  // colors == 0 selects 15-bit hicolor mode, not supported by this port.
  let hicolor = vqa_test_build(
    2,
    0,
    2,
    [vqa_test_frame_payload(true, [0, 1, 2, 3])],
  )
  // Invalid vector height (3 instead of 2/4).
  let bad_vec = vqa_test_build(
    2,
    1,
    3,
    [vqa_test_frame_payload(true, [0, 1, 2, 3])],
  )
  // A frame with codebook/palette chunks but no VPTZ map.
  let no_vptz_payload : Array[Byte] = []
  for b in vqa_test_chunk("CBF0", vqa_test_codebook()) {
    no_vptz_payload.push(b)
  }
  for b in vqa_test_chunk("CPL0", vqa_test_palette()) {
    no_vptz_payload.push(b)
  }
  let no_vptz = vqa_test_build(2, 1, 2, [no_vptz_payload])
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("truncated-header", valid[:40].to_owned()),
    ("truncated-frame", valid[:valid.length() - 20].to_owned()),
    ("version3-pal8", v3),
    ("hicolor", hicolor),
    ("invalid-vector-height", bad_vec),
    ("missing-vptz", no_vptz),
  ]
  for c in cases {
    let (_label, input) = c
    try wsvqa_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected VQA video rejection")
    }
  }
}
