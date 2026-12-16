// Pixel-domain video filters ported from FFmpeg libavfilter:
// libavfilter/vf_negate.c, libavfilter/vf_limiter.c, libavfilter/vf_lumakey.c
// and libavfilter/vf_hue.c.
// Copyright (c) 2003 Michael Niedermayer
// Copyright (c) 2012 Jeremy Tran
// Copyright (c) 2017 Paul B Mahol
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `negate` options: component flags (`r`=1, `g`=2, `b`=4, `a`=8, `y`=0x10,
/// `u`=0x20, `v`=0x40; default 0x77 excludes alpha).
pub(all) struct VideoNegateOptions {
  components : Int32
  negate_alpha : Bool
}

///|
/// `limiter` options: per-component clamp range and plane bitmask.
pub(all) struct VideoLimiterOptions {
  min : Int32
  max : Int32
  planes : Int32
}

///|
/// `lumakey` options: normalized threshold, tolerance and softness.
pub(all) struct VideoLumaKeyOptions {
  threshold : Double
  tolerance : Double
  softness : Double
}

///|
/// `hue` options stored as expressions (`h` degrees or `H` radians,
/// saturation and brightness); evaluated once for the single frame.
pub(all) struct VideoHueOptions {
  hue_deg : String?
  hue_rad : String?
  saturation : String?
  brightness : String?
}

///|
#derive(Eq)
priv enum VideoColorModel {
  GrayModel
  YuvModel
  RgbModel
}

///|
priv struct VideoPixelInfo {
  model : VideoColorModel
  depth : Int32
  component_bytes : Int32
  big_endian : Bool
  is_float : Bool
  packed : Bool
  red : Int32
  green : Int32
  blue : Int32
  alpha_slot : Int32
  alpha : Bool
}

///|
priv struct VideoPlaneSpan {
  offset : Int32
  width : Int32
  height : Int32
  step : Int32
}

///|
fn video_pixel_clip(value : Int32, low : Int32, high : Int32) -> Int32 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// C's conversion from a floating value to `int`: truncation toward zero.
fn video_pixel_trunc(value : Double) -> Int32 {
  if value.is_nan() {
    return 0
  }
  if value >= 0.0 {
    value.floor().to_int()
  } else {
    -((-value).floor().to_int())
  }
}

///|
fn video_pixel_require_packed(
  layout : VideoLayout,
  expected_step : Int32,
) -> Unit raise VideoGeometryError {
  match layout {
    Packed(step) if step == expected_step => ()
    _ =>
      raise VideoGeometryError("Pixel format does not match frame layout")
  }
}

///|
fn video_pixel_require_yuv(
  layout : VideoLayout,
) -> (Int32, Bool) raise VideoGeometryError {
  match layout {
    PlanarYuv(sample_bytes~, alpha~, ..) => (sample_bytes, alpha)
    _ =>
      raise VideoGeometryError("Pixel format does not match frame layout")
  }
}

///|
fn video_pixel_require_rgb_planar(
  layout : VideoLayout,
) -> (Int32, Bool) raise VideoGeometryError {
  match layout {
    PlanarRgb(sample_bytes~, alpha~) => (sample_bytes, alpha)
    _ =>
      raise VideoGeometryError("Pixel format does not match frame layout")
  }
}

///|
fn video_pixel_parse_depth_tail(
  tail : String,
  default_depth : Int32,
) -> (Int32, Bool) raise VideoGeometryError {
  if tail == "" {
    return (default_depth, false)
  }
  let (digits, big_endian) = if tail.has_suffix("le") {
    (tail[:tail.length() - 2].to_owned(), false)
  } else if tail.has_suffix("be") {
    (tail[:tail.length() - 2].to_owned(), true)
  } else {
    (tail, false)
  }
  let depth = @string.parse_int(digits) catch {
    _ => raise VideoGeometryError("Unsupported video pixel format")
  }
  if depth < 8 || depth > 16 {
    raise VideoGeometryError("Unsupported video pixel format")
  }
  (depth, big_endian)
}

///|
fn video_pixel_gray_info(
  layout : VideoLayout,
  depth : Int32,
  big_endian : Bool,
) -> VideoPixelInfo raise VideoGeometryError {
  let bytes = if depth <= 8 { 1 } else { 2 }
  video_pixel_require_packed(layout, bytes)
  {
    model: GrayModel,
    depth,
    component_bytes: bytes,
    big_endian,
    is_float: false,
    packed: true,
    red: -1,
    green: -1,
    blue: -1,
    alpha_slot: -1,
    alpha: false,
  }
}

///|
fn video_pixel_packed_rgb_info(
  layout : VideoLayout,
  depth : Int32,
  big_endian : Bool,
  red : Int32,
  green : Int32,
  blue : Int32,
  alpha_slot : Int32,
  alpha : Bool,
) -> VideoPixelInfo raise VideoGeometryError {
  let bytes = if depth <= 8 { 1 } else { 2 }
  let slots = if alpha { 4 } else { 3 }
  video_pixel_require_packed(layout, slots * bytes)
  {
    model: RgbModel,
    depth,
    component_bytes: bytes,
    big_endian,
    is_float: false,
    packed: true,
    red,
    green,
    blue,
    alpha_slot,
    alpha,
  }
}

///|
fn video_pixel_yuv_info(
  layout : VideoLayout,
  depth : Int32,
  big_endian : Bool,
  alpha : Bool,
) -> VideoPixelInfo raise VideoGeometryError {
  let bytes = if depth <= 8 { 1 } else { 2 }
  let (layout_bytes, layout_alpha) = video_pixel_require_yuv(layout)
  if layout_bytes != bytes || layout_alpha != alpha {
    raise VideoGeometryError("Pixel format does not match frame layout")
  }
  {
    model: YuvModel,
    depth,
    component_bytes: bytes,
    big_endian,
    is_float: false,
    packed: false,
    red: -1,
    green: -1,
    blue: -1,
    alpha_slot: -1,
    alpha,
  }
}

///|
fn video_pixel_planar_rgb_info(
  layout : VideoLayout,
  depth : Int32,
  big_endian : Bool,
  alpha : Bool,
  is_float : Bool,
) -> VideoPixelInfo raise VideoGeometryError {
  let bytes = if is_float {
    4
  } else if depth <= 8 {
    1
  } else {
    2
  }
  let (layout_bytes, layout_alpha) = video_pixel_require_rgb_planar(layout)
  if layout_bytes != bytes || layout_alpha != alpha {
    raise VideoGeometryError("Pixel format does not match frame layout")
  }
  {
    model: RgbModel,
    depth,
    component_bytes: bytes,
    big_endian,
    is_float,
    packed: false,
    red: 2,
    green: 0,
    blue: 1,
    alpha_slot: 3,
    alpha,
  }
}

///|
fn video_pixel_info(
  layout : VideoLayout,
  format : String,
) -> VideoPixelInfo raise VideoGeometryError {
  match format {
    "gray" | "gray8" => video_pixel_gray_info(layout, 8, false)
    "gray16be" => video_pixel_gray_info(layout, 16, true)
    "gray16le" => video_pixel_gray_info(layout, 16, false)
    "gray9le" | "gray9" => video_pixel_gray_info(layout, 9, false)
    "gray10le" | "gray10" => video_pixel_gray_info(layout, 10, false)
    "gray12le" | "gray12" => video_pixel_gray_info(layout, 12, false)
    "gray14le" | "gray14" => video_pixel_gray_info(layout, 14, false)
    "rgb24" => video_pixel_packed_rgb_info(layout, 8, false, 0, 1, 2, -1, false)
    "bgr24" => video_pixel_packed_rgb_info(layout, 8, false, 2, 1, 0, -1, false)
    "rgba" => video_pixel_packed_rgb_info(layout, 8, false, 0, 1, 2, 3, true)
    "bgra" => video_pixel_packed_rgb_info(layout, 8, false, 2, 1, 0, 3, true)
    "argb" => video_pixel_packed_rgb_info(layout, 8, false, 1, 2, 3, 0, true)
    "abgr" => video_pixel_packed_rgb_info(layout, 8, false, 3, 2, 1, 0, true)
    "rgb0" => video_pixel_packed_rgb_info(layout, 8, false, 0, 1, 2, -1, false)
    "bgr0" => video_pixel_packed_rgb_info(layout, 8, false, 2, 1, 0, -1, false)
    "0rgb" => video_pixel_packed_rgb_info(layout, 8, false, 1, 2, 3, -1, false)
    "0bgr" => video_pixel_packed_rgb_info(layout, 8, false, 3, 2, 1, -1, false)
    "rgb48" | "rgb48le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 0, 1, 2, -1, false)
    "rgb48be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 0, 1, 2, -1, false)
    "bgr48" | "bgr48le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 2, 1, 0, -1, false)
    "bgr48be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 2, 1, 0, -1, false)
    "rgba64" | "rgba64le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 0, 1, 2, 3, true)
    "rgba64be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 0, 1, 2, 3, true)
    "bgra64" | "bgra64le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 2, 1, 0, 3, true)
    "bgra64be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 2, 1, 0, 3, true)
    "gbrp" => video_pixel_planar_rgb_info(layout, 8, false, false, false)
    "gbrap" => video_pixel_planar_rgb_info(layout, 8, false, true, false)
    "gbrp9le" | "gbrp9" =>
      video_pixel_planar_rgb_info(layout, 9, false, false, false)
    "gbrp10le" | "gbrp10" =>
      video_pixel_planar_rgb_info(layout, 10, false, false, false)
    "gbrap10le" | "gbrap10" =>
      video_pixel_planar_rgb_info(layout, 10, false, true, false)
    "gbrp12le" | "gbrp12" =>
      video_pixel_planar_rgb_info(layout, 12, false, false, false)
    "gbrap12le" | "gbrap12" =>
      video_pixel_planar_rgb_info(layout, 12, false, true, false)
    "gbrp14le" | "gbrp14" =>
      video_pixel_planar_rgb_info(layout, 14, false, false, false)
    "gbrp16le" | "gbrp16" =>
      video_pixel_planar_rgb_info(layout, 16, false, false, false)
    "gbrp16be" => video_pixel_planar_rgb_info(layout, 16, true, false, false)
    "gbrap16le" | "gbrap16" =>
      video_pixel_planar_rgb_info(layout, 16, false, true, false)
    "gbrap16be" => video_pixel_planar_rgb_info(layout, 16, true, true, false)
    "gbrpf32le" => video_pixel_planar_rgb_info(layout, 32, false, false, true)
    "gbrpf32be" => video_pixel_planar_rgb_info(layout, 32, true, false, true)
    _ =>
      if format.has_prefix("yuva") || format.has_prefix("yuvj") ||
        format.has_prefix("yuv") {
        let (alpha, rest) = if format.has_prefix("yuva") {
          (true, format[4:].to_owned())
        } else if format.has_prefix("yuvj") {
          (false, format[4:].to_owned())
        } else {
          (false, format[3:].to_owned())
        }
        let p = match rest.find("p") {
          Some(index) => index
          None => raise VideoGeometryError("Unsupported video pixel format")
        }
        let tail = rest[p + 1:].to_owned()
        let (depth, big_endian) = video_pixel_parse_depth_tail(tail, 8)
        video_pixel_yuv_info(layout, depth, big_endian, alpha)
      } else {
        raise VideoGeometryError("Unsupported video pixel format")
      }
  }
}

///|
fn video_pixel_plane_spans(
  width : Int32,
  height : Int32,
  planes : Array[GeometryPlane],
) -> Array[VideoPlaneSpan] {
  let spans : Array[VideoPlaneSpan] = []
  let mut offset = 0
  for plane in planes {
    let plane_width = video_plane_extent(width, plane.x_shift)
    let plane_height = video_plane_extent(height, plane.y_shift)
    spans.push({
      offset,
      width: plane_width,
      height: plane_height,
      step: plane.step,
    })
    offset += plane_width * plane_height * plane.step
  }
  spans
}

///|
fn video_pixel_copy(frame : TransformedVideoFrame) -> FixedArray[Byte] {
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  for i in 0..<frame.data.length() {
    out[i] = frame.data[i]
  }
  out
}

///|
fn video_pixel_read(
  data : FixedArray[Byte],
  offset : Int32,
  bytes : Int32,
  big_endian : Bool,
) -> Int32 {
  if bytes == 1 {
    data[offset].to_int()
  } else {
    let first = data[offset].to_int()
    let second = data[offset + 1].to_int()
    if big_endian {
      (first << 8) | second
    } else {
      first | (second << 8)
    }
  }
}

///|
fn video_pixel_write(
  data : FixedArray[Byte],
  offset : Int32,
  bytes : Int32,
  big_endian : Bool,
  value : Int32,
) -> Unit {
  if bytes == 1 {
    data[offset] = (value & 0xFF).to_byte()
  } else if big_endian {
    data[offset] = ((value >> 8) & 0xFF).to_byte()
    data[offset + 1] = (value & 0xFF).to_byte()
  } else {
    data[offset] = (value & 0xFF).to_byte()
    data[offset + 1] = ((value >> 8) & 0xFF).to_byte()
  }
}

///|
fn video_pixel_has_unavailable(requested : Int32, available : Int32) -> Bool {
  requested < 0 || requested > 0xFF || (requested & (0xFF ^ available)) != 0
}

///|
fn video_pixel_negate_plane(
  out : FixedArray[Byte],
  span : VideoPlaneSpan,
  info : VideoPixelInfo,
  max_value : Int32,
) -> Unit {
  let count = span.width * span.height
  for i in 0..<count {
    let offset = span.offset + i * span.step
    let value = video_pixel_read(out, offset, info.component_bytes, info.big_endian)
    video_pixel_write(
      out,
      offset,
      info.component_bytes,
      info.big_endian,
      max_value - value,
    )
  }
}

///|
fn video_pixel_negate(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoNegateOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if info.is_float {
    raise VideoGeometryError("negate does not support this pixel format")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let out = video_pixel_copy(frame)
  let max_value = (1 << info.depth) - 1
  let default_request = options.components == 0x77
  match info.model {
    GrayModel => {
      if !default_request &&
        video_pixel_has_unavailable(options.components, 0x10) {
        raise VideoGeometryError("Requested components not available")
      }
      let plane_mask = if default_request {
        if options.negate_alpha {
          0x0F
        } else {
          0x07
        }
      } else if (options.components & 0x10) != 0 {
        1
      } else {
        0
      }
      if (plane_mask & 1) != 0 {
        video_pixel_negate_plane(out, spans[0], info, max_value)
      }
    }
    YuvModel => {
      let nb_planes = spans.length()
      let plane_mask = if default_request {
        if options.negate_alpha {
          0x0F
        } else {
          0x07
        }
      } else {
        let mut available = 0x10 | 0x20 | 0x40
        if info.alpha {
          available = available | 0x08
        }
        if video_pixel_has_unavailable(options.components, available) {
          raise VideoGeometryError("Requested components not available")
        }
        let mut mask = 0
        if (options.components & 0x10) != 0 {
          mask = mask | 1
        }
        if (options.components & 0x20) != 0 {
          mask = mask | 2
        }
        if (options.components & 0x40) != 0 {
          mask = mask | 4
        }
        if (options.components & 0x08) != 0 {
          mask = mask | 8
        }
        mask
      }
      for p in 0..<nb_planes {
        if (plane_mask & (1 << p)) != 0 {
          video_pixel_negate_plane(out, spans[p], info, max_value)
        }
      }
    }
    RgbModel => {
      match layout {
        PlanarRgb(..) => {
          let nb_planes = spans.length()
          let plane_mask = if default_request {
            if options.negate_alpha {
              0x0F
            } else {
              0x07
            }
          } else {
            let mut available = 0x01 | 0x02 | 0x04
            if info.alpha {
              available = available | 0x08
            }
            if video_pixel_has_unavailable(options.components, available) {
              raise VideoGeometryError("Requested components not available")
            }
            let mut mask = 0
            if (options.components & 0x01) != 0 {
              mask = mask | 4
            }
            if (options.components & 0x02) != 0 {
              mask = mask | 1
            }
            if (options.components & 0x04) != 0 {
              mask = mask | 2
            }
            if (options.components & 0x08) != 0 {
              mask = mask | 8
            }
            mask
          }
          for p in 0..<nb_planes {
            if (plane_mask & (1 << p)) != 0 {
              video_pixel_negate_plane(out, spans[p], info, max_value)
            }
          }
        }
        Packed(step) => {
          if !default_request {
            let mut available = 0x01 | 0x02 | 0x04
            if info.alpha {
              available = available | 0x08
            }
            if video_pixel_has_unavailable(options.components, available) {
              raise VideoGeometryError("Requested components not available")
            }
          }
          let mut components : Int32 = 0
          if (options.components & 0x01) != 0 && info.red >= 0 {
            components = components | (1 << info.red)
          }
          if (options.components & 0x02) != 0 && info.green >= 0 {
            components = components | (1 << info.green)
          }
          if (options.components & 0x04) != 0 && info.blue >= 0 {
            components = components | (1 << info.blue)
          }
          if (options.components & 0x08) != 0 && info.alpha_slot >= 0 {
            components = components | (1 << info.alpha_slot)
          }
          let span = spans[0]
          for y in 0..<span.height {
            for x in 0..<span.width {
              let base = span.offset + (y * span.width + x) * step
              for slot in 0..<(step / info.component_bytes) {
                if (components & (1 << slot)) != 0 {
                  let offset = base + slot * info.component_bytes
                  let value = video_pixel_read(
                    out,
                    offset,
                    info.component_bytes,
                    info.big_endian,
                  )
                  video_pixel_write(
                    out,
                    offset,
                    info.component_bytes,
                    info.big_endian,
                    max_value - value,
                  )
                }
              }
            }
          }
        }
        _ => raise VideoGeometryError("negate does not support this pixel format")
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_limiter(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoLimiterOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if info.is_float {
    raise VideoGeometryError("limiter does not support this pixel format")
  }
  if options.min < 0 ||
    options.max > 65535 ||
    options.planes < 0 ||
    options.planes > 15 ||
    options.min > options.max {
    raise VideoGeometryError("Invalid limiter options")
  }
  match (info.model, layout) {
    (GrayModel, Packed(_)) | (YuvModel, PlanarYuv(..)) |
    (RgbModel, PlanarRgb(..)) => ()
    _ => raise VideoGeometryError("limiter does not support this pixel format")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let out = video_pixel_copy(frame)
  let max_depth = (1 << info.depth) - 1
  let max_value = if options.max < max_depth {
    options.max
  } else {
    max_depth
  }
  let min_value = if options.min < max_depth {
    options.min
  } else {
    max_depth
  }
  for p in 0..<spans.length() {
    if (options.planes & (1 << p)) != 0 {
      let span = spans[p]
      let count = span.width * span.height
      for i in 0..<count {
        let offset = span.offset + i * span.step
        let value = video_pixel_read(out, offset, span.step, info.big_endian)
        let clamped = video_pixel_clip(value, min_value, max_value)
        video_pixel_write(out, offset, span.step, info.big_endian, clamped)
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_lumakey(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoLumaKeyOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if info.model != YuvModel ||
    info.is_float ||
    !info.alpha ||
    info.depth < 8 ||
    info.depth > 16 {
    raise VideoGeometryError("lumakey does not support this pixel format")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  if spans.length() != 4 ||
    spans[0].width != frame.width ||
    spans[0].height != frame.height ||
    spans[3].width != frame.width ||
    spans[3].height != frame.height {
    raise VideoGeometryError("lumakey needs a planar YUVA frame")
  }
  let max_value = (1 << info.depth) - 1
  let scale = if info.depth == 8 { 255.0 } else { max_value.to_double() }
  let white = video_pixel_clip(
    video_pixel_trunc((options.threshold + options.tolerance) * scale),
    0,
    max_value,
  )
  let black = video_pixel_clip(
    video_pixel_trunc((options.threshold - options.tolerance) * scale),
    0,
    max_value,
  )
  let soft = video_pixel_trunc(options.softness * scale)
  let out = video_pixel_copy(frame)
  let luma = spans[0]
  let alpha = spans[3]
  for y in 0..<luma.height {
    for x in 0..<luma.width {
      let index = y * luma.width + x
      let luma_offset = luma.offset + index * luma.step
      let alpha_offset = alpha.offset + index * alpha.step
      let value = video_pixel_read(out, luma_offset, luma.step, info.big_endian)
      if value >= black && value <= white {
        video_pixel_write(out, alpha_offset, alpha.step, info.big_endian, 0)
      } else if value > black - soft && value < white + soft {
        let result = if value < black {
          let numerator = (value - black + soft).to_int64() *
            max_value.to_int64()
          max_value - (numerator / soft.to_int64()).to_int()
        } else {
          let numerator = (value - white).to_int64() * max_value.to_int64()
          (numerator / soft.to_int64()).to_int()
        }
        video_pixel_write(out, alpha_offset, alpha.step, info.big_endian, result)
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_hue_eval(
  expression : String?,
  option : String,
  default_value : Double,
) -> Double raise VideoGeometryError {
  match expression {
    None => default_value
    Some(source) => {
      let expr = match
        @libavutil.av_expr_parse(
          source,
          const_names=["n", "pts", "r", "t", "tb"],
        ) {
        Ok(e) => e
        Err(message) =>
          raise VideoGeometryError(
            "Error when evaluating the \{option} expression '\{source}': \{message}",
          )
      }
      expr.eval([0.0, 0.0, 0.0, 0.0, 0.0])
    }
  }
}

///|
fn video_pixel_hue(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoHueOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if options.hue_deg is Some(_) && options.hue_rad is Some(_) {
    raise VideoGeometryError(
      "H and h options are incompatible and cannot be specified at the same time",
    )
  }
  if info.model != YuvModel ||
    info.is_float ||
    (info.depth != 8 && info.depth != 10) ||
    info.packed {
    raise VideoGeometryError("hue does not support this pixel format")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  if spans.length() < 3 {
    raise VideoGeometryError("hue needs a planar YUV frame")
  }
  let pi = 3.14159265358979323846
  let mut hue_deg : Float = 0.0
  let mut hue : Float = 0.0
  match options.hue_deg {
    Some(_) => {
      hue_deg = Float::from_double(video_pixel_hue_eval(options.hue_deg, "h", 0.0))
      hue = Float::from_double(hue_deg.to_double() * pi / 180.0)
    }
    None =>
      match options.hue_rad {
        Some(_) => {
          hue = Float::from_double(video_pixel_hue_eval(options.hue_rad, "H", 0.0))
          hue_deg = Float::from_double(hue.to_double() * 180.0 / pi)
        }
        None => ()
      }
  }
  let _ = hue_deg
  let mut saturation = Float::from_double(
    video_pixel_hue_eval(options.saturation, "s", 1.0),
  )
  if saturation.to_double() < -10.0 || saturation.to_double() > 10.0 {
    saturation = Float::from_double(
      if saturation.to_double() < 0.0 {
        -10.0
      } else {
        10.0
      },
    )
  }
  let mut brightness = Float::from_double(
    video_pixel_hue_eval(options.brightness, "b", 0.0),
  )
  if brightness.to_double() < -10.0 || brightness.to_double() > 10.0 {
    brightness = Float::from_double(
      if brightness.to_double() < 0.0 {
        -10.0
      } else {
        10.0
      },
    )
  }
  let hue_sin = astats_llrint(
    @libavutil.av_sin(hue.to_double()) * 65536.0 * saturation.to_double(),
  )
  let hue_cos = astats_llrint(
    @libavutil.av_cos(hue.to_double()) * 65536.0 * saturation.to_double(),
  )
  let out = video_pixel_copy(frame)
  let luma = spans[0]
  let luma_count = luma.width * luma.height
  if brightness.to_double() != 0.0 {
    let scale = if info.depth == 8 { 25.5 } else { 102.4 }
    let maximum = if info.depth == 8 { 255 } else { 1023 }
    for i in 0..<luma_count {
      let offset = luma.offset + i * luma.step
      let value = video_pixel_read(out, offset, luma.step, info.big_endian)
      let mapped = video_pixel_clip(
        video_pixel_trunc(value.to_double() + brightness.to_double() * scale),
        0,
        maximum,
      )
      video_pixel_write(out, offset, luma.step, info.big_endian, mapped)
    }
  }
  let u_plane = spans[1]
  let v_plane = spans[2]
  let chroma_count = u_plane.width * u_plane.height
  if info.depth == 8 {
    let base = 32768L + (128L << 16)
    for i in 0..<chroma_count {
      let u_offset = u_plane.offset + i * u_plane.step
      let v_offset = v_plane.offset + i * v_plane.step
      let u = video_pixel_read(out, u_offset, 1, false).to_int64() - 128L
      let v = video_pixel_read(out, v_offset, 1, false).to_int64() - 128L
      let new_u = (hue_cos * u - hue_sin * v + base) >> 16
      let new_v = (hue_sin * u + hue_cos * v + base) >> 16
      video_pixel_write(
        out,
        u_offset,
        1,
        false,
        video_pixel_clip(new_u.to_int(), 0, 255),
      )
      video_pixel_write(
        out,
        v_offset,
        1,
        false,
        video_pixel_clip(new_v.to_int(), 0, 255),
      )
    }
  } else {
    let base = 32768L + (512L << 16)
    for i in 0..<chroma_count {
      let u_offset = u_plane.offset + i * u_plane.step
      let v_offset = v_plane.offset + i * v_plane.step
      let raw_u = video_pixel_read(out, u_offset, u_plane.step, info.big_endian)
      let raw_v = video_pixel_read(out, v_offset, v_plane.step, info.big_endian)
      let u = video_pixel_clip(raw_u, 0, 1023).to_int64() - 512L
      let v = video_pixel_clip(raw_v, 0, 1023).to_int64() - 512L
      let new_u = (hue_cos * u - hue_sin * v + base) >> 16
      let new_v = (hue_sin * u + hue_cos * v + base) >> 16
      video_pixel_write(
        out,
        u_offset,
        u_plane.step,
        info.big_endian,
        video_pixel_clip(new_u.to_int(), 0, 1023),
      )
      video_pixel_write(
        out,
        v_offset,
        v_plane.step,
        info.big_endian,
        video_pixel_clip(new_v.to_int(), 0, 1023),
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_one(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  operation : VideoTransform,
) -> TransformedVideoFrame raise VideoGeometryError {
  match operation {
    Negate(options) => video_pixel_negate(frame, layout, info, options)
    Limiter(options) => video_pixel_limiter(frame, layout, info, options)
    LumaKey(options) => video_pixel_lumakey(frame, layout, info, options)
    Hue(options) => video_pixel_hue(frame, layout, info, options)
    _ => raise VideoGeometryError("Unsupported video transform")
  }
}

///|
/// Apply a chain of geometry and pixel video filters. `pixel_format` names
/// the FFmpeg pixel format the frame bytes use (for example `yuv420p`,
/// `rgb24` or `gbrp10le`).
pub fn video_filter(
  data : Bytes,
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  pixel_format : String,
  transforms : ArrayView[VideoTransform],
) -> Result[TransformedVideoFrame, String] {
  Ok(video_filter_checked(data, width, height, layout, pixel_format, transforms)) catch {
    VideoGeometryError(message) => Err(message)
  }
}

///|
fn video_filter_checked(
  data : Bytes,
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  pixel_format : String,
  transforms : ArrayView[VideoTransform],
) -> TransformedVideoFrame raise VideoGeometryError {
  let (planes, palette_size) = video_validate_frame(data, width, height, layout)
  let info = video_pixel_info(layout, pixel_format)
  let indexed = layout is Indexed
  let mut frame = { width, height, data, }
  for transform in transforms {
    if video_transform_is_geometry(transform) {
      if transform is Transpose(_) &&
        (indexed || planes.any(plane => plane.x_shift != plane.y_shift)) {
        raise VideoGeometryError(
          "Transpose requires a non-indexed frame with symmetric chroma sampling",
        )
      }
      frame = video_transform_one(frame, planes, palette_size, transform)
    } else {
      frame = video_pixel_one(frame, layout, info, transform)
    }
  }
  frame
}
