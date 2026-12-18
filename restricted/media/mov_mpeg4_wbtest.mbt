///|
/// White-box tests for MOV/MP4 MPEG-4 Part 2 (`mp4v` + `esds` VOL extradata)
/// video track wiring. The fixture is an FFmpeg-generated 32x32 two-frame
/// MOV; reference frames are FFmpeg's `-cpuflags 0 -vsync 0` yuv420p output.
let mov_mpeg4_fixture_b64 = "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"

///|
fn mov_mpeg4_test_replace_tag(data : Bytes, tag : String) -> Bytes {
  let arr = data.to_array()
  let n = arr.length()
  let mut i = 0
  while i + 4 <= n {
    if arr[i].to_int() == tag[0].to_int() &&
      arr[i + 1].to_int() == tag[1].to_int() &&
      arr[i + 2].to_int() == tag[2].to_int() &&
      arr[i + 3].to_int() == tag[3].to_int() {
      arr[i] = b'z'
      arr[i + 1] = b'z'
      arr[i + 2] = b'z'
      arr[i + 3] = b'z'
      break
    }
    i += 1
  }
  Bytes::from_array(arr)
}

///|
test "MOV/MP4 container: MPEG-4 Part 2 stream with esds extradata decodes to yuv420p" {
  let data = @base64.decode(mov_mpeg4_fixture_b64) catch {
    _ => fail("invalid MOV MPEG-4 fixture base64")
  }
  let (info, frames) = mov_decode_frames(data)
  guard info is {
    "format": "mov",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MOV MPEG-4 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 32 * 32 * 3 / 2)
  assert_eq(frames[1].length(), 32 * 32 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "144c479d50885e3e993b6ae4ad25d0d3")
  assert_eq(md5_hex(frames[1]), "4e2b0aad376916742b003e6921bbcd97")

  let no_esds = mov_mpeg4_test_replace_tag(data, "esds")
  let bad_format = mov_mpeg4_test_replace_tag(data, "mp4v")
  let truncated = data[:600].to_owned()
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("truncated", truncated),
    ("missing-esds", no_esds),
    ("unsupported-format", bad_format),
  ]
  for c in cases {
    let (_label, input) = c
    try mov_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected MOV MPEG-4 rejection")
    }
  }
}
