///|
/// White-box tests for the animation API. All samples are generated inline
/// through the encoders so no filesystem fixtures are needed.

///|
fn jget(value : Json, key : String) -> Json? {
  match value {
    Object(fields) => fields.get(key)
    _ => None
  }
}

///|
fn jnum(value : Json?, key : String) -> Double raise {
  match value {
    Some(Number(n, ..)) => n
    _ => fail("missing or non-numeric field \{key}")
  }
}

///|
fn jstr(value : Json?, key : String) -> String raise {
  match value {
    Some(String(s)) => s
    _ => fail("missing or non-string field \{key}")
  }
}

///|
fn jframe(info : Json, index : Int) -> Json raise {
  match jget(info, "frames") {
    Some(Array(items)) => items[index]
    _ => fail("missing frames array")
  }
}

///|
fn anim_test_frame(base : Int, alpha : Int) -> Bytes {
  Bytes::makei(64, i => {
    let channel = (i + base) % 4
    if channel == 3 {
      alpha.to_byte()
    } else {
      (30 * (i % 16) + base).to_byte()
    }
  })
}

///|
test "apng encode/decode round trip keeps pixels" {
  let f1 = anim_test_frame(0, 255)
  let f2 = anim_test_frame(10, 200)
  let encoded = encode_apng(4, 4, "rgba", [f1, f2], [(0, 100), (1, 10)], 3)
  let (info, frames) = decode_animation(encoded)
  assert_eq(jstr(jget(info, "format"), "format"), "apng")
  assert_eq(jnum(jget(info, "width"), "width"), 4.0)
  assert_eq(jnum(jget(info, "height"), "height"), 4.0)
  assert_eq(jnum(jget(info, "loop_count"), "loop_count"), 3.0)
  assert_eq(jnum(jget(info, "frame_count"), "frame_count"), 2.0)
  assert_eq(jstr(jget(info, "pixel_format"), "pixel_format"), "rgba")
  assert_eq(frames.length(), 2)
  assert_eq(frames[0], f1)
  assert_eq(frames[1], f2)
  let first = jframe(info, 0)
  assert_eq(jnum(jget(first, "delay_num"), "delay_num"), 0.0)
  assert_eq(jnum(jget(first, "delay_den"), "delay_den"), 100.0)
  assert_eq(jnum(jget(first, "delay_ms"), "delay_ms"), 0.0)
  assert_eq(jnum(jget(first, "pts_ms"), "pts_ms"), 0.0)
  assert_eq(jnum(jget(first, "dispose_op"), "dispose_op"), 0.0)
  assert_eq(jnum(jget(first, "blend_op"), "blend_op"), 0.0)
  assert_eq(jnum(jget(first, "x_offset"), "x_offset"), 0.0)
  let second = jframe(info, 1)
  assert_eq(jnum(jget(second, "delay_num"), "delay_num"), 1.0)
  assert_eq(jnum(jget(second, "delay_den"), "delay_den"), 10.0)
  assert_eq(jnum(jget(second, "delay_ms"), "delay_ms"), 100.0)
  assert_eq(jnum(jget(second, "pts_ms"), "pts_ms"), 0.0)
}

///|
test "gif encode/decode round trip keeps frame count and delays" {
  let f1 = anim_test_frame(0, 255)
  let f2 = anim_test_frame(20, 255)
  let encoded = encode_gif(4, 4, [f1, f2], [10, 20], 0)
  let (info, frames) = decode_animation(encoded)
  assert_eq(jstr(jget(info, "format"), "format"), "gif")
  assert_eq(jstr(jget(info, "pixel_format"), "pixel_format"), "bgra")
  assert_eq(jnum(jget(info, "frame_count"), "frame_count"), 2.0)
  assert_eq(jnum(jget(info, "loop_count"), "loop_count"), 0.0)
  assert_eq(jnum(jget(info, "total_duration_seconds"), "duration"), 0.3)
  assert_eq(frames.length(), 2)
  for frame in frames {
    assert_eq(frame.length(), 64)
  }
  let first = jframe(info, 0)
  assert_eq(jnum(jget(first, "delay_num"), "delay_num"), 10.0)
  assert_eq(jnum(jget(first, "delay_den"), "delay_den"), 100.0)
  assert_eq(jnum(jget(first, "delay_ms"), "delay_ms"), 100.0)
  assert_eq(jnum(jget(first, "pts_ms"), "pts_ms"), 0.0)
  let second = jframe(info, 1)
  assert_eq(jnum(jget(second, "delay_num"), "delay_num"), 20.0)
  assert_eq(jnum(jget(second, "delay_ms"), "delay_ms"), 200.0)
  assert_eq(jnum(jget(second, "pts_ms"), "pts_ms"), 100.0)
  // The encoded stream must be a well-formed GIF89a with a trailer.
  assert_true(encoded.has_prefix(b"GIF89a"))
  assert_eq(encoded[encoded.length() - 1], b'\x3b')
}

///|
test "gif quantization is deterministic with a reserved transparent index" {
  // A fully opaque white canvas must not touch the reserved index 255; the
  // transparent frame keeps its opaque pixels after the round trip.
  let white = Bytes::make(64, b'\xff')
  let transparent = Bytes::makei(64, i => if i % 4 == 3 {
    b'\x00'
  } else {
    b'\x11'
  })
  let encoded = encode_gif(4, 4, [white, transparent], [5, 5], 1)
  let (info, frames) = decode_animation(encoded)
  assert_eq(jnum(jget(info, "loop_count"), "loop_count"), 1.0)
  assert_eq(frames.length(), 2)
  // Both frames show the same opaque colour in the top-left pixel: the
  // transparent second frame composites over the kept white canvas, which
  // is how FFmpeg's GIF decoder renders transparency.
  assert_eq(frames[0][0], frames[1][0])
  assert_eq(frames[1][3], b'\xff')
}

///|
test "static png decodes as a single frame" {
  let pixels = anim_test_frame(5, 255)
  let png = require(@encoder.av_png_encode(4, 4, pixels, format="rgba"))
  let (info, frames) = decode_animation(png)
  assert_eq(jstr(jget(info, "format"), "format"), "png")
  assert_eq(jnum(jget(info, "frame_count"), "frame_count"), 1.0)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0], pixels)
}

///|
test "unsupported animation input fails" {
  try decode_animation(b"not an animation") catch {
    _ => ()
  } noraise {
    _ => fail("expected decode_animation to fail")
  }
}

///|
test "encode_apng and encode_gif validate input" {
  let frame = anim_test_frame(0, 255)
  try encode_apng(4, 4, "rgba", [frame], [], 0) catch {
    _ => ()
  } noraise {
    _ => fail("expected apng delay mismatch to fail")
  }
  try encode_gif(4, 4, [frame], [1, 2], 0) catch {
    _ => ()
  } noraise {
    _ => fail("expected gif delay mismatch to fail")
  }
  try encode_gif(4, 4, [Bytes::make(8, b'\x00')], [1], 0) catch {
    _ => ()
  } noraise {
    _ => fail("expected wrong gif frame size to fail")
  }
}

///|
let complex_apng_b64 = "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAACGFjVEwAAAAFAAAAAEGtT2AAAAAaZmNUTAAAAAAAAAAIAAAACAAAAAAAAAAAAAEACgEA61WLIwAAAI9JREFUeJwVzDENAFEIRMGrEUH9akQgAhFoIIjA7l5+P5nPjHFDYSgNlaE2Zg2doc8cuaNwlI7KmXa0js4fCOSBIlAGU4E60Aa6eCCRJ4pkMlEl6kSb6JL5rJAXE4WyUBXqQlvM1Rua8UbRKBtVo25mG10/sMgXxaJcVMv0ol10+8AhPxSH8pg61If20B36AXWNa83AyVCwAAAAGmZjVEwAAAABAAAABAAAAAQAAAACAAAAAgACAAoCAQFjaRkAAAAgZmRBVAAAAAJ4nGM4oWHUcMLNqOFEilHDiSajBgbSBQDWyRzx1hPUJAAAABpmY1RMAAAAAwAAAAMAAAADAAAABQAAAAUAAwAKAAHeAF6eAAAAIGZkQVQAAAAEeJxj4HrG9R+GGbieyf2HYQauZ0b/YRgAWKASdtAFpjYAAAAaZmNUTAAAAAUAAAACAAAAAgAAAAAAAAAAAAQACgIAia16tQAAABhmZEFUAAAABnicY/j1i+H/rxMM/xlgDABpJgtp+JOBkgAAABpmY1RMAAAABwAAAAIAAAACAAAABgAAAAYABQAKAAGXDy2BAAAAGGZkQVQAAAAIeJxjYGD478DA8L+BAcYAACwwBX0pz983AAAAAElFTkSuQmCC"
///|
let complex_gif_b64 = "R0lGODlhCAAIAPIEAAAAAP8AAAD/AAAA////////AAD//4CAgCH/C05FVFNDQVBFMi4wAwEDAAAh+QQECgAAACwAAAAACAAIAAADQQgYKDhIWGh4GCg4SFhoeAgoOEhYaHgIGDhIWGh4CBgoSFhoeAgYKDhYaHgIGCg4SGh4CBgoOEhYeAgYKDhIWGgJACH5BAkUAAAALAIAAQAEAAQAAAMRCDhoGFgIOGgoWAg4eChYCAkAIfkEDR4AAgAsBQAFAAMAAwAAAwoYKDhIWGh4CBgJACH5BAkoAAEALAAAAAACAAIAgigoKMgAyADIyMjIAGQAAABkAAAAZNzc3AMFKDhIWAkAIfkEBDIAAAAsAAAAAAgACABAA0EIKEhoCChIaEhoCChIaAgoKEhoCChIaAhoCChIaAgoSBg4WHgYOFh4OFh4GDhYeBhYeBg4WHgYOHgYOFh4GDhYCQAh+QQBPAAAACwDAAIABAAGAAADGRgoOEg4SFhoWGh4CHgIGCgYKDhIOEhYaAkAOw=="
///|
test "complex APNG and GIF samples match FFmpeg compositing" {
  let apng = @base64.decode(complex_apng_b64) catch {
    _ => fail("invalid complex APNG fixture")
  }
  let (ainfo, aframes) = decode_animation(apng)
  assert_eq(jstr(jget(ainfo, "format"), "format"), "apng")
  assert_eq(jnum(jget(ainfo, "frame_count"), "frame_count"), 5.0)
  assert_eq(jnum(jget(ainfo, "loop_count"), "loop_count"), 0.0)
  assert_eq(jnum(jget(ainfo, "total_duration_seconds"), "duration"), 1.5)
  assert_eq(aframes.length(), 5)
  let ajoined : Array[Byte] = []
  for f in aframes {
    ajoined.append(f.to_array())
  }
  assert_eq(
    md5_hex(Bytes::from_array(ajoined)),
    "f62e758021c0daa85a681e52049c4212",
  )
  let a0 = jframe(ainfo, 0)
  assert_eq(jnum(jget(a0, "dispose_op"), "dispose_op"), 1.0)
  assert_eq(jnum(jget(a0, "delay_ms"), "delay_ms"), 100.0)
  let a1 = jframe(ainfo, 1)
  assert_eq(jnum(jget(a1, "width"), "width"), 4.0)
  assert_eq(jnum(jget(a1, "x_offset"), "x_offset"), 2.0)
  assert_eq(jnum(jget(a1, "y_offset"), "y_offset"), 2.0)
  assert_eq(jnum(jget(a1, "dispose_op"), "dispose_op"), 2.0)
  assert_eq(jnum(jget(a1, "blend_op"), "blend_op"), 1.0)
  assert_eq(jnum(jget(a1, "pts_ms"), "pts_ms"), 100.0)
  let a4 = jframe(ainfo, 4)
  assert_eq(jnum(jget(a4, "x_offset"), "x_offset"), 6.0)
  assert_eq(jnum(jget(a4, "delay_ms"), "delay_ms"), 500.0)
  assert_eq(jnum(jget(a4, "pts_ms"), "pts_ms"), 1000.0)
  let gif = @base64.decode(complex_gif_b64) catch {
    _ => fail("invalid complex GIF fixture")
  }
  let (ginfo, gframes) = decode_animation(gif)
  assert_eq(jstr(jget(ginfo, "format"), "format"), "gif")
  assert_eq(jstr(jget(ginfo, "pixel_format"), "pixel_format"), "bgra")
  assert_eq(jnum(jget(ginfo, "frame_count"), "frame_count"), 6.0)
  assert_eq(jnum(jget(ginfo, "loop_count"), "loop_count"), 3.0)
  assert_eq(jnum(jget(ginfo, "total_duration_seconds"), "duration"), 2.1)
  assert_eq(gframes.length(), 6)
  let gjoined : Array[Byte] = []
  for f in gframes {
    gjoined.append(f.to_array())
  }
  assert_eq(
    md5_hex(Bytes::from_array(gjoined)),
    "740b4ba0003a4f600835674998dadac7",
  )
  let expected_delays = [100.0, 200.0, 300.0, 400.0, 500.0, 600.0]
  let expected_pts = [0.0, 100.0, 300.0, 600.0, 1000.0, 1500.0]
  let expected_disp = [0.0, 1.0, 0.0, 1.0, 0.0, 0.0]
  for i in 0..<6 {
    let meta = jframe(ginfo, i)
    assert_eq(jnum(jget(meta, "delay_ms"), "delay_ms"), expected_delays[i])
    assert_eq(jnum(jget(meta, "pts_ms"), "pts_ms"), expected_pts[i])
    assert_eq(jnum(jget(meta, "dispose_op"), "dispose_op"), expected_disp[i])
  }
  // APNG delay_den 0 means 100, giving a fractional millisecond delay.
  let frame = anim_test_frame(0, 255)
  let timed = encode_apng(4, 4, "rgba", [frame], [(5, 0)], 0)
  let (tinfo, _) = decode_animation(timed)
  let t0 = jframe(tinfo, 0)
  assert_eq(jnum(jget(t0, "delay_den"), "delay_den"), 100.0)
  assert_eq(jnum(jget(t0, "delay_ms"), "delay_ms"), 50.0)
  assert_eq(jnum(jget(tinfo, "total_duration_seconds"), "duration"), 0.05)
}
