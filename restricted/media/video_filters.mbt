///|
/// Video filter entry points for the restricted package. The filter kernels
/// live in `video_geometry.mbt`, `video_pixel.mbt`, `video_filter_parse.mbt`
/// and the expression evaluator in `video_expr_eval.mbt`, ported from
/// FFmpeg libavfilter (`vf_crop.c`, `vf_hflip.c`, `vf_vflip.c`,
/// `vf_transpose.c`, `vf_negate.c`, `vf_limiter.c`, `vf_lumakey.c`,
/// `vf_hue.c`, `vf_vignette.c`, `vf_colorbalance.c`,
/// `vf_colorchannelmixer.c`, `vf_colorkey.c`), with color name parsing in
/// `video_color.mbt`. Frames are tightly packed raw pictures; the Y4M entry
/// point reuses the restricted Y4M demuxer and muxer.

///|
/// Layout of a tightly packed picture for an FFmpeg pixel format name.
fn video_pixel_format_layout_checked(
  pixel_format : String,
) -> VideoLayout raise VideoGeometryError {
  match pixel_format {
    "pal8" => Indexed
    "gray" | "gray8" => Packed(1)
    "ya8" =>
      // Packed luma+alpha is not accepted by the pixel kernels, but
      // geometry-only chains still need its frame size.
      Packed(2)
    "gray9" | "gray9le" | "gray10" | "gray10le" | "gray12" | "gray12le" |
    "gray14" | "gray14le" | "gray16le" | "gray16be" => Packed(2)
    "rgb24" | "bgr24" => Packed(3)
    "rgba" | "bgra" | "argb" | "abgr" | "rgb0" | "bgr0" | "0rgb" | "0bgr" =>
      Packed(4)
    "rgb48" | "rgb48le" | "rgb48be" | "bgr48" | "bgr48le" | "bgr48be" =>
      Packed(6)
    "rgba64" | "rgba64le" | "rgba64be" | "bgra64" | "bgra64le" | "bgra64be" =>
      Packed(8)
    "gbrp" => PlanarRgb(sample_bytes=1, alpha=false)
    "gbrap" => PlanarRgb(sample_bytes=1, alpha=true)
    "gbrp9" | "gbrp9le" | "gbrp10" | "gbrp10le" | "gbrp12" | "gbrp12le" |
    "gbrp14" | "gbrp14le" | "gbrp16" | "gbrp16le" | "gbrp16be" =>
      PlanarRgb(sample_bytes=2, alpha=false)
    "gbrap9" | "gbrap9le" | "gbrap10" | "gbrap10le" | "gbrap12" | "gbrap12le" |
    "gbrap14" | "gbrap14le" | "gbrap16" | "gbrap16le" | "gbrap16be" =>
      PlanarRgb(sample_bytes=2, alpha=true)
    "gbrpf32le" | "gbrpf32be" => PlanarRgb(sample_bytes=4, alpha=false)
    _ => {
      let (alpha, rest) = if pixel_format.has_prefix("yuva") {
        (true, pixel_format[4:].to_owned())
      } else if pixel_format.has_prefix("yuvj") {
        (false, pixel_format[4:].to_owned())
      } else if pixel_format.has_prefix("yuv") {
        (false, pixel_format[3:].to_owned())
      } else {
        raise VideoGeometryError("Unsupported video pixel format")
      }
      guard rest.find("p") is Some(index) else {
        raise VideoGeometryError("Unsupported video pixel format")
      }
      let sampling = rest[:index].to_owned()
      let tail = rest[index + 1:].to_owned()
      let (depth, _) = video_pixel_parse_depth_tail(tail, 8)
      let (chroma_w_shift, chroma_h_shift) = match sampling {
        "420" => (1, 1)
        "422" => (1, 0)
        "444" => (0, 0)
        "411" => (2, 0)
        "410" => (2, 2)
        "440" => (0, 1)
        _ => raise VideoGeometryError("Unsupported video pixel format")
      }
      PlanarYuv(
        sample_bytes=if depth > 8 { 2 } else { 1 },
        chroma_w_shift~,
        chroma_h_shift~,
        alpha~,
      )
    }
  }
}

///|
/// The packed-frame layout for `pixel_format`, for callers that need to split
/// or size raw frames themselves.
pub fn video_pixel_format_layout(pixel_format : String) -> VideoLayout raise {
  video_pixel_format_layout_checked(pixel_format) catch {
    VideoGeometryError(message) => fail("restricted: \{message}")
  }
}

///|
fn video_chain_has_pixel_filter(filters : Array[VideoTransform]) -> Bool {
  for filter in filters {
    match filter {
      Negate(_) |
      Limiter(_) |
      LumaKey(_) |
      Hue(_) |
      Vignette(_) |
      ColorBalance(_) |
      ColorChannelMixer(_) |
      ColorKey(_) |
      DrawBox(_) |
      DrawGrid(_) |
      EdgeDetect(_) |
      Unsharp(_) |
      SwapUv |
      ColorLevels(_) |
      Chromakey(_) |
      Convolution(_) => return true
      _ => ()
    }
  }
  false
}

///|
fn video_filter_frame_parsed(
  data : Bytes,
  width : Int32,
  height : Int32,
  pixel_format : String,
  filters : Array[VideoTransform],
) -> TransformedVideoFrame raise {
  let layout = video_pixel_format_layout(pixel_format)
  if video_chain_has_pixel_filter(filters) {
    match video_filter(data, width, height, layout, pixel_format, filters) {
      Ok(frame) => frame
      Err(message) => fail("restricted: \{message}")
    }
  } else {
    match video_transform(data, width, height, layout, filters) {
      Ok(frame) => frame
      Err(message) => fail("restricted: \{message}")
    }
  }
}

///|
/// Apply a comma-separated video filter chain to one packed raw frame.
/// `pixel_format` is an FFmpeg pixel format name supported by the restricted
/// kernels (`yuv420p`, `yuv444p10le`, `gray16le`, `rgb24`, `gbrp`, `pal8`
/// for geometry-only chains, and similar). Returns metadata and the filtered
/// frame bytes; crop and transpose may change the output dimensions while
/// the pixel format is preserved.
pub fn filter_video_frame(
  data : Bytes,
  width : Int32,
  height : Int32,
  pixel_format : String,
  filters : String,
) -> (Json, Bytes) raise {
  guard width > 0 && height > 0 else {
    fail("restricted: video frame dimensions must be positive")
  }
  let operations = extract_parse_filters(filters) catch {
    error => fail("restricted: \{error}")
  }
  let frame = video_filter_frame_parsed(
    data, width, height, pixel_format, operations,
  )
  let info : Json = {
    "width": frame.width,
    "height": frame.height,
    "pixel_format": pixel_format,
    "filters": filters,
    "bytes": frame.data.length(),
  }
  (info, frame.data)
}

///|
fn video_filter_json_int(info : Json, key : String) -> Int32 raise {
  match info {
    Object(fields) =>
      match fields.get(key) {
        Some(Number(value, ..)) => value.to_int()
        _ => fail("restricted: Y4M metadata is missing \{key}")
      }
    _ => fail("restricted: Y4M metadata is not an object")
  }
}

///|
fn video_filter_json_string(info : Json, key : String) -> String raise {
  match info {
    Object(fields) =>
      match fields.get(key) {
        Some(String(value)) => value
        _ => fail("restricted: Y4M metadata is missing \{key}")
      }
    _ => fail("restricted: Y4M metadata is not an object")
  }
}

///|
/// Apply a video filter chain to every picture of a Y4M stream and write a
/// Y4M stream with the transformed dimensions and original frame rate. The
/// output pixel format is unchanged; crop and transpose dimensions are
/// validated against the Y4M layout.
pub fn filter_y4m(data : Bytes, filters : String) -> (Json, Bytes) raise {
  let (input_info, frames) = y4m_decode(data)
  guard !frames.is_empty() else { fail("restricted: Y4M contains no frames") }
  let width = video_filter_json_int(input_info, "width")
  let height = video_filter_json_int(input_info, "height")
  let pixel_format = video_filter_json_string(input_info, "pixel_format")
  let fps_num = video_filter_json_int(input_info, "frame_rate_num")
  let fps_den = video_filter_json_int(input_info, "frame_rate_den")
  let operations = extract_parse_filters(filters) catch {
    error => fail("restricted: \{error}")
  }
  let layout = video_pixel_format_layout(pixel_format)
  let has_pixel = video_chain_has_pixel_filter(operations)
  let state : VideoFrameFilterState = {
    dither: Array::makei(operations.length(), _ => 0UL),
  }
  let out_frames : Array[Bytes] = []
  let mut out_width = 0
  let mut out_height = 0
  for index, input_frame in frames {
    let frame = if has_pixel {
      match video_filter_stateful(input_frame, width, height, layout, pixel_format, operations, state) {
        Ok(value) => value
        Err(message) => fail("restricted: \{message}")
      }
    } else {
      match video_transform(input_frame, width, height, layout, operations) {
        Ok(value) => value
        Err(message) => fail("restricted: \{message}")
      }
    }
    if index == 0 {
      out_width = frame.width
      out_height = frame.height
    } else if frame.width != out_width || frame.height != out_height {
      fail("restricted: video filter changes frame dimensions mid-stream")
    }
    out_frames.push(frame.data)
  }
  let out_data = y4m_encode(
    out_width, out_height, pixel_format, out_frames, fps_num, fps_den,
  )
  let info : Json = {
    "format": "y4m",
    "width": out_width,
    "height": out_height,
    "pixel_format": pixel_format,
    "frame_rate_num": fps_num,
    "frame_rate_den": fps_den,
    "frame_count": out_frames.length(),
    "filters": filters,
    "bytes": out_data.length(),
  }
  (info, out_data)
}
