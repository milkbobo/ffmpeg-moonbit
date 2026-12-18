///|
/// White-box tests for the raw MPEG-4 Part 2 (.m4v) video track wiring.
/// The fixture is an FFmpeg-generated 32x32 two-frame I/P stream; reference
/// frames are FFmpeg's `-cpuflags 0 -vsync 0` yuv420p output.
let mpeg4_video_fixture_b64 = "AAABsAEAAAG1iRMAAAEAAAABIADEjYgAzQEEBBRDAAABskxhdmM1Ny4yNC4xMDEAAAGzABAHAAABthBgbYRgeA/gQb5cBzB4qzWmRDrSttoeKYp803feaL0uSlvkm/YZxpECL9htpigYV/AYMgZUCkBAL8L8HoQBIEsQANFlEsfJh7uKRBLVFT++WFpZimeUZeQ4DaBmwDx6AaDAoQYD7Y9/0GUBBoBxc1NbrSoeAeTjseKvMY222OByONL0+NKGvj1KlV414QQsBUAw6B4T/nB4iATB8z/zBrBgQQDQgqkgKpIJZeXKmuFRcrbTKdLWPqf6xubtgf/kX5MQEdEsRlQQC8GCAPx9qfzYMO1YM2rBR4IOh8PQcCgHioeAea1UHQ4HmVWyxNm0DZerb6BaBc2DKBmgUIII9pfR6B8Rx2IAfDgG6PU4/ni0Py1RiX7cilRnVl1GBw5YHgP4EGEIeiQkVBBHTSsvAOLtHA/TlW/EpsfjjEwKcsmAyyf7W40lLI1jN8XM3GWUgOBZnwYdA8J/zg8RAJg+Z/5gixIAOHgNQOA1BAEfxaPBDLmkjJU1v2i2JyxOqD9plrC8ubLEpczrXw+StNMyd84CnBgQQPBCYZA2mEofJGWOTPpEzSZaxVijRAz03AVrdk1Fu3YdgQxHLxISAwIQ+H2+YYBlbAMlVAoeMNFok4AcXsD0IAfsqBBuiUzWQNapDxpOnahU298AAMM2GgA0eJRKBgUIMClVF7Q4b+ClVj3MU+/1IIacfiOPG+tbsBWjwvVMqOlvi0sbzzeb5wKEGHQPCf84PEQCYPmf+YTAYEMHgIHUENtO0l8rEbZutt40H6eN6OOFRWXRqbpbJiluZ0b7kOh3A4DCEJIHS7YPi8RgZYsU3WU/AMy8hUXbexQVzZlnXDoMEEGEgEJsDwMBtODCWqLi2LNaIze4WysZGg/itRN2scnedQdPFAeLx0DD/4MkVCGX+BvD8GHVAN82kbmj3VbYKVVEvvN30YwfVpM19totLQRZnyzla2ObB0Aw6B4T/nB4iATB8z/zBCAoh6kEIeAhiOPWxAHwlF2D0vZUf+OEhc0P1atssaz7fyxr26oa9v95zMtOBKBgQAYQxG8kVpARBH+372YHjCre36kbA5L28HF6cBmAHg8B/GgoggD+b/wkpfM9LGy5UwopZPXVkqdJ+AX4v5HKg5XhGDNgw7BSiWEMGEAIIMIyUEKM7CxWrElpm3JGqOQ+irNUcYRokHeuGgYQx8JbXgYeJwQB4yClHgMkwFG3R+XB4wXsAGp8Lo3o3BVRpLggNKS2l+xscLKmaYcAAAG2UPAzvwAAwwVP0mYFR8/SELH+3QjGA0c="

///|
fn mpeg4_video_test_find_vop(data : Bytes) -> Int {
  let mut i = 0
  while i + 4 <= data.length() {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 &&
      data[i + 3].to_int() == 0xB6 {
      return i
    }
    i += 1
  }
  -1
}

///|
test "MPEG-4 raw stream decodes I/P frames and rejects malformed inputs" {
  let data = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let (info, frames) = mpeg4_decode_frames(data)
  guard info is {
    "format": "m4v",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MPEG-4 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 32 * 32 * 3 / 2)
  assert_eq(frames[1].length(), 32 * 32 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "144c479d50885e3e993b6ae4ad25d0d3")
  assert_eq(md5_hex(frames[1]), "4e2b0aad376916742b003e6921bbcd97")

  let vop = mpeg4_video_test_find_vop(data)
  assert_true(vop > 0)
  let no_vop = data[:vop].to_owned()
  let no_vol = data[vop:].to_owned()
  let truncated = data[:data.length() - 30].to_owned()
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("no-vop", no_vop),
    ("no-vol-header", no_vol),
    ("truncated", truncated),
  ]
  for c in cases {
    let (_label, input) = c
    try mpeg4_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected MPEG-4 rejection")
    }
  }
}
