///|
fn vf_test_int(info : Json, key : String) -> Int32 raise {
  guard info is Object(fields) else { fail("expected info object") }
  match fields.get(key) {
    Some(Number(value, ..)) => value.to_int()
    _ => fail("missing \{key} in \{info.stringify()}")
  }
}

///|
test "video pixel format layouts match frame sizes" {
  let yuv = video_pixel_format_layout("yuv420p") catch { _ => fail("layout") }
  match yuv {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      assert_eq(sample_bytes, 1)
      assert_eq(chroma_w_shift, 1)
      assert_eq(chroma_h_shift, 1)
      assert_false(alpha)
    }
    _ => fail("expected planar YUV layout")
  }
  let yuv10 = video_pixel_format_layout("yuv422p10le") catch {
    _ => fail("layout")
  }
  match yuv10 {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, ..) => {
      assert_eq(sample_bytes, 2)
      assert_eq(chroma_w_shift, 1)
      assert_eq(chroma_h_shift, 0)
    }
    _ => fail("expected planar YUV layout")
  }
  assert_true(
    video_pixel_format_layout("rgb24") is Packed(3),
  )
  assert_true(
    video_pixel_format_layout("gbrp10le") is PlanarRgb(sample_bytes=2, alpha=false),
  )
  assert_true(video_pixel_format_layout("pal8") is Indexed)
  let mut rejected = false
  ignore(video_pixel_format_layout("nv12")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
}

///|
test "filter_video_frame applies geometry and pixel chains" {
  let frame : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x64\x96\xc8\x32"
  let (info, flipped) = filter_video_frame(frame, 4, 2, "yuv420p", "hflip") catch {
    error => fail(error.to_string())
  }
  assert_eq(vf_test_int(info, "width"), 4)
  assert_eq(vf_test_int(info, "height"), 2)
  assert_eq(flipped, b"\x04\x03\x02\x01\x08\x07\x06\x05\x96\x64\x32\xc8")
  let (cropped_info, cropped) = filter_video_frame(
    frame, 4, 2, "yuv420p", "crop=2:2:0:0",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(vf_test_int(cropped_info, "width"), 2)
  assert_eq(vf_test_int(cropped_info, "height"), 2)
  assert_eq(cropped.length(), 6)
  let (_, negated) = filter_video_frame(
    frame, 4, 2, "yuv420p", "negate,limiter=min=20:max=200",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(negated.length(), 12)
  let rgb : Bytes = b"\x01\x02\x03\x04\x05\x06"
  let (_, swapped) = filter_video_frame(rgb, 2, 1, "rgb24", "hflip") catch {
    error => fail(error.to_string())
  }
  assert_eq(swapped, b"\x04\x05\x06\x01\x02\x03")
  let mut rejected = false
  ignore(filter_video_frame(frame, 4, 2, "yuv420p", "bogus")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
  let mut hue_rejected = false
  ignore(filter_video_frame(frame, 4, 2, "yuv420p", "hue=h=bad(")) catch {
    _ => hue_rejected = true
  }
  assert_true(hue_rejected)
  let (_, hued) = filter_video_frame(
    frame, 4, 2, "yuv420p", "hue=h=90:s=1:b=0",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(hued.length(), 12)
}

///|
test "filter_y4m transforms every picture and preserves frame rate" {
  let frame0 : Bytes = b"\x10\x20\x30\x40\x50\x60\x70\x80\x90\xa0\xb0\xc0"
  let frame1 : Bytes = b"\x11\x21\x31\x41\x51\x61\x71\x81\x91\xa1\xb1\xc1"
  let y4m = y4m_encode(4, 2, "yuv420p", [frame0, frame1], 30, 1) catch {
    error => fail(error.to_string())
  }
  let (info, filtered) = filter_y4m(y4m, "hflip") catch {
    error => fail(error.to_string())
  }
  assert_eq(vf_test_int(info, "width"), 4)
  assert_eq(vf_test_int(info, "height"), 2)
  assert_eq(vf_test_int(info, "frame_count"), 2)
  assert_eq(vf_test_int(info, "frame_rate_num"), 30)
  let (back_info, frames) = y4m_decode(filtered) catch {
    error => fail(error.to_string())
  }
  assert_eq(frames.length(), 2)
  assert_eq(frames[0], b"\x40\x30\x20\x10\x80\x70\x60\x50\xa0\x90\xc0\xb0")
  assert_eq(frames[1], b"\x41\x31\x21\x11\x81\x71\x61\x51\xa1\x91\xc1\xb1")
  assert_eq(vf_test_int(back_info, "frame_rate_num"), 30)
  assert_eq(vf_test_int(back_info, "frame_rate_den"), 1)
  let (crop_info, cropped) = filter_y4m(y4m, "crop=2:2:0:0,negate") catch {
    error => fail(error.to_string())
  }
  assert_eq(vf_test_int(crop_info, "width"), 2)
  assert_eq(vf_test_int(crop_info, "height"), 2)
  let (_, cropped_frames) = y4m_decode(cropped) catch {
    error => fail(error.to_string())
  }
  assert_eq(cropped_frames.length(), 2)
  assert_eq(cropped_frames[0].length(), 6)
  let mut rejected = false
  ignore(filter_y4m(y4m, "crop=9:9:0:0")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
}
