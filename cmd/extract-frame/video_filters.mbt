///|
fn extract_transpose_direction(
  value : String,
) -> @avfilter.TransposeDirection raise {
  match value {
    "0" | "cclock_flip" => CounterclockwiseFlip
    "1" | "clock" => Clockwise
    "2" | "cclock" => Counterclockwise
    "3" | "clock_flip" => ClockwiseFlip
    _ => fail("transpose expects clock, cclock, clock_flip or cclock_flip")
  }
}

///|
fn extract_crop(value : String) -> @avfilter.VideoTransform raise {
  let parts = value.split(":").map(part => part.to_owned()).collect()
  match parts {
    [w, h, x, y] =>
      Crop(
        width=@string.parse_int(w),
        height=@string.parse_int(h),
        x=@string.parse_int(x),
        y=@string.parse_int(y),
      )
    _ => fail("crop expects W:H:X:Y")
  }
}

///|
fn extract_parse_filters(
  value : String,
) -> Array[@avfilter.VideoTransform] raise {
  let result = []
  for part in value.split(",") {
    let fields = part
      .to_owned()
      .split("=")
      .map(field => field.to_owned())
      .collect()
    let op : @avfilter.VideoTransform = match fields {
      ["hflip"] => HorizontalFlip
      ["vflip"] => VerticalFlip
      ["transpose", dir] => Transpose(extract_transpose_direction(dir))
      ["crop", values] => extract_crop(values)
      _ => fail("unsupported video filter: \{part}")
    }
    result.push(op)
  }
  result
}

///|
fn extract_video_layout(frame : @avf.VideoFrame) -> @avfilter.VideoLayout? {
  let format = frame.image_pixel_format()
  match format {
    Some("pal8") => Some(Indexed)
    Some("gray" | "gray8") => Some(Packed(1))
    Some(
      "ya8"
      | "gray9le"
      | "gray10le"
      | "gray12le"
      | "gray14le"
      | "gray16le"
      | "gray16be"
      | "rgb444le"
      | "rgb555le"
      | "rgb565le",
    ) => Some(Packed(2))
    Some("rgb24" | "bgr24") => Some(Packed(3))
    Some(
      "rgba"
      | "bgra"
      | "argb"
      | "abgr"
      | "rgb0"
      | "bgr0"
      | "0rgb"
      | "0bgr"
      | "ya16be"
      | "ya16le",
    ) => Some(Packed(4))
    Some("rgb48be" | "rgb48le") => Some(Packed(6))
    Some("rgba64be" | "rgba64le" | "bgra64be" | "bgra64le") => Some(Packed(8))
    Some("gbrp") => Some(PlanarRgb(sample_bytes=1, alpha=false))
    Some("gbrap") => Some(PlanarRgb(sample_bytes=1, alpha=true))
    Some("gbrp10le" | "gbrp12le" | "gbrp16be" | "gbrp16le") =>
      Some(PlanarRgb(sample_bytes=2, alpha=false))
    Some("gbrap10le" | "gbrap12le" | "gbrap16be" | "gbrap16le") =>
      Some(PlanarRgb(sample_bytes=2, alpha=true))
    Some("gbrpf32le" | "gbrpf32be") =>
      Some(PlanarRgb(sample_bytes=4, alpha=false))
    _ => {
      // A raw NV12 or packed 4:2:2 frame can also report chroma shifts.
      if format is Some(name) && !name.has_prefix("yuv") {
        return None
      }
      guard frame.chroma_shifts() is Some((h, v)) else { return None }
      Some(
        PlanarYuv(
          sample_bytes=if frame.bit_depth() > 8 { 2 } else { 1 },
          chroma_w_shift=h,
          chroma_h_shift=v,
          alpha=format is Some("yuva444p"),
        ),
      )
    }
  }
}
