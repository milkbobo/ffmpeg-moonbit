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
