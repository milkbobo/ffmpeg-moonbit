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
/// `vignette` options: lens angle expression (`a` alias), circle center
/// expressions, forward/backward mode, evaluation timing, dithering and
/// aspect ratio. Expressions see `w`, `h`, `n`, `pts`, `r`, `t` and `tb`.
pub(all) struct VideoVignetteOptions {
  angle : String
  x0 : String
  y0 : String
  backward : Bool
  eval_frame : Bool
  dither : Bool
  aspect : Double
}

///|
/// `colorbalance` options: shadow, midtone and highlight adjustments for
/// red, green and blue in [-1, 1].
pub(all) struct VideoColorBalanceOptions {
  rs : Double
  gs : Double
  bs : Double
  rm : Double
  gm : Double
  bm : Double
  rh : Double
  gh : Double
  bh : Double
}

///|
/// `colorchannelmixer` options: the 4x4 channel mixing matrix, each gain
/// in [-2, 2]; the default is the identity matrix.
pub(all) struct VideoColorChannelMixerOptions {
  rr : Double
  rg : Double
  rb : Double
  ra : Double
  gr : Double
  gg : Double
  gb : Double
  ga : Double
  br : Double
  bg : Double
  bb : Double
  ba : Double
  ar : Double
  ag : Double
  ab : Double
  aa : Double
}

///|
/// `colorkey` options: key colour (RGB, default black), similarity in
/// [0.01, 1] and blend in [0, 1].
pub(all) struct VideoColorKeyOptions {
  red : Int32
  green : Int32
  blue : Int32
  similarity : Double
  blend : Double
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
  full_range : Bool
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
/// C's conversion from a floating value to `int` on the reference x86
/// target: truncation toward zero, with out-of-range and NaN results
/// producing INT_MIN (which subsequent clipping turns into 0).
fn video_pixel_c_int(value : Double) -> Int32 {
  if value.is_nan() || value >= 2147483648.0 || value < -2147483648.0 {
    -2147483648
  } else if value >= 0.0 {
    value.floor().to_int()
  } else {
    -((-value).floor().to_int())
  }
}

///|
/// `av_clip_uint8` applied to a double, including C's truncating cast.
/// The old implementation returns `(-a)>>31` for out-of-range values, so
/// INT_MIN (the x86 result of converting NaN, infinities or overflow to
/// int) becomes 255 rather than 0.
fn video_pixel_clip_uint8_double(value : Double) -> Int32 {
  let converted = video_pixel_c_int(value)
  if converted == -2147483648 {
    255
  } else {
    video_pixel_clip(converted, 0, 255)
  }
}

///|
/// `av_clipd` for finite values.
fn video_pixel_clip_double(
  value : Double,
  low : Double,
  high : Double,
) -> Double {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// `av_clipf`: all operands and the result pass through single precision.
fn video_pixel_clipf(value : Double, low : Double, high : Double) -> Double {
  let a = Float::from_double(value)
  let lo = Float::from_double(low)
  let hi = Float::from_double(high)
  let max = if a > lo { a } else { lo }
  let min = if max < hi { max } else { hi }
  min.to_double()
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
  is_float : Bool,
) -> VideoPixelInfo raise VideoGeometryError {
  let bytes = if is_float { 4 } else if depth <= 8 { 1 } else { 2 }
  video_pixel_require_packed(layout, bytes)
  {
    model: GrayModel,
    depth,
    component_bytes: bytes,
    big_endian,
    is_float,
    packed: true,
    red: -1,
    green: -1,
    blue: -1,
    alpha_slot: -1,
    alpha: false,
    full_range: false,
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
  slots : Int32,
  alpha_slot : Int32,
  alpha : Bool,
) -> VideoPixelInfo raise VideoGeometryError {
  let bytes = if depth <= 8 { 1 } else { 2 }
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
    full_range: false,
  }
}

///|
fn video_pixel_yuv_info(
  layout : VideoLayout,
  depth : Int32,
  big_endian : Bool,
  alpha : Bool,
  full_range : Bool,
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
    full_range,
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
    full_range: false,
  }
}

///|
fn video_pixel_info(
  layout : VideoLayout,
  format : String,
) -> VideoPixelInfo raise VideoGeometryError {
  match format {
    "gray" | "gray8" => video_pixel_gray_info(layout, 8, false, false)
    "gray16be" => video_pixel_gray_info(layout, 16, true, false)
    "gray16le" => video_pixel_gray_info(layout, 16, false, false)
    "gray9le" | "gray9" => video_pixel_gray_info(layout, 9, false, false)
    "gray10le" | "gray10" => video_pixel_gray_info(layout, 10, false, false)
    "gray12le" | "gray12" => video_pixel_gray_info(layout, 12, false, false)
    "gray14le" | "gray14" => video_pixel_gray_info(layout, 14, false, false)
    "grayf32le" => video_pixel_gray_info(layout, 32, false, true)
    "grayf32be" => video_pixel_gray_info(layout, 32, true, true)
    "rgb24" => video_pixel_packed_rgb_info(layout, 8, false, 0, 1, 2, 3, -1, false)
    "bgr24" => video_pixel_packed_rgb_info(layout, 8, false, 2, 1, 0, 3, -1, false)
    "rgba" => video_pixel_packed_rgb_info(layout, 8, false, 0, 1, 2, 4, 3, true)
    "bgra" => video_pixel_packed_rgb_info(layout, 8, false, 2, 1, 0, 4, 3, true)
    "argb" => video_pixel_packed_rgb_info(layout, 8, false, 1, 2, 3, 4, 0, true)
    "abgr" => video_pixel_packed_rgb_info(layout, 8, false, 3, 2, 1, 4, 0, true)
    "rgb0" => video_pixel_packed_rgb_info(layout, 8, false, 0, 1, 2, 4, -1, false)
    "bgr0" => video_pixel_packed_rgb_info(layout, 8, false, 2, 1, 0, 4, -1, false)
    "0rgb" => video_pixel_packed_rgb_info(layout, 8, false, 1, 2, 3, 4, -1, false)
    "0bgr" => video_pixel_packed_rgb_info(layout, 8, false, 3, 2, 1, 4, -1, false)
    "rgb48" | "rgb48le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 0, 1, 2, 3, -1, false)
    "rgb48be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 0, 1, 2, 3, -1, false)
    "bgr48" | "bgr48le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 2, 1, 0, 3, -1, false)
    "bgr48be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 2, 1, 0, 3, -1, false)
    "rgba64" | "rgba64le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 0, 1, 2, 4, 3, true)
    "rgba64be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 0, 1, 2, 4, 3, true)
    "bgra64" | "bgra64le" =>
      video_pixel_packed_rgb_info(layout, 16, false, 2, 1, 0, 4, 3, true)
    "bgra64be" =>
      video_pixel_packed_rgb_info(layout, 16, true, 2, 1, 0, 4, 3, true)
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
    "gbrapf32le" => video_pixel_planar_rgb_info(layout, 32, false, true, true)
    "gbrapf32be" => video_pixel_planar_rgb_info(layout, 32, true, true, true)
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
        video_pixel_yuv_info(
          layout,
          depth,
          big_endian,
          alpha,
          format.has_prefix("yuvj"),
        )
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
        av_expr_parse(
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
  let hue_sin = video_filter_llrint(
    av_sin(hue.to_double()) * 65536.0 * saturation.to_double(),
  )
  let hue_cos = video_filter_llrint(
    av_cos(hue.to_double()) * 65536.0 * saturation.to_double(),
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
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  match operation {
    Negate(options) => video_pixel_negate(frame, layout, info, options)
    Limiter(options) => video_pixel_limiter(frame, layout, info, options)
    LumaKey(options) => video_pixel_lumakey(frame, layout, info, options)
    Hue(options) => video_pixel_hue(frame, layout, info, options)
    Vignette(options) =>
      video_pixel_vignette(frame, layout, info, options, state, index)
    ColorBalance(options) =>
      video_pixel_colorbalance(frame, layout, info, options)
    ColorChannelMixer(options) =>
      video_pixel_colorchannelmixer(frame, layout, info, options)
    ColorKey(options) => video_pixel_colorkey(frame, layout, info, options)
    DrawBox(options) => video_pixel_drawbox(frame, layout, info, options)
    DrawGrid(options) => video_pixel_drawgrid(frame, layout, info, options)
    EdgeDetect(options) =>
      video_pixel_edgedetect(frame, layout, info, options)
    Unsharp(options) => video_pixel_unsharp(frame, layout, info, options)
   SwapUv => video_pixel_swapuv(frame, layout, info)
   ColorLevels(options) =>
     video_pixel_colorlevels(frame, layout, info, options)
   Chromakey(options) =>
     video_pixel_chromakey(frame, layout, info, options)
   Convolution(options) =>
     video_pixel_convolution(frame, layout, info, options)
    Pad(options) => video_pixel_pad(frame, layout, info, options)
    Rotate(options) =>
      video_pixel_rotate(frame, layout, info, options, state)
    Median(options) => video_pixel_median(frame, layout, info, options)
    Fade(options) =>
      video_pixel_fade(frame, layout, info, options, state, index)
    GBlur(options) => video_pixel_gblur(frame, layout, info, options)
    Lut(options) => video_pixel_lut(frame, layout, info, options)
    LutRgb(options) => video_pixel_lut(frame, layout, info, options)
    LutYuv(options) => video_pixel_lut(frame, layout, info, options)
   Curves(options) => video_pixel_curves(frame, layout, info, options)
   ColorContrast(options) =>
     video_pixel_colorcontrast(frame, layout, info, options)
   Vibrance(options) => video_pixel_vibrance(frame, layout, info, options)
   Colorize(options) => video_pixel_colorize(frame, layout, info, options)
   HueSaturation(options) =>
     video_pixel_huesaturation(frame, layout, info, options)
   ColorTemperature(options) =>
     video_pixel_colortemperature(frame, layout, info, options)
   SelectiveColor(options) =>
     video_pixel_selectivecolor(frame, layout, info, options)
  ColorCorrect(options) =>
    video_pixel_colorcorrect(frame, layout, info, options)
  GradFun(options) => video_pixel_gradfun(frame, layout, info, options)
  Deband(options) => video_pixel_deband(frame, layout, info, options)
  ChromaShift(options) =>
    video_pixel_chromashift(frame, layout, info, options)
  RgbaShift(options) => video_pixel_rgbashift(frame, layout, info, options)
  Monochrome(options) =>
    video_pixel_monochrome(frame, layout, info, options)
  Pixelize(options) => video_pixel_pixelize(frame, layout, info, options)
  Exposure(options) => video_pixel_exposure(frame, layout, info, options)
  Geq(options) => video_pixel_geq(frame, layout, info, options, state)
  AvgBlur(options) => video_pixel_avgblur(frame, layout, info, options)
  Cas(options) => video_pixel_cas(frame, layout, info, options)
  DBlur(options) => video_pixel_dblur(frame, layout, info, options)
  Scroll(options) =>
    video_pixel_scroll(frame, layout, info, options, state, index)
  RemoveGrain(options) =>
    video_pixel_removegrain(frame, layout, info, options)
  Noise(options) =>
    video_pixel_noise(frame, layout, info, options, state, index)
  Bilateral(options) =>
    video_pixel_bilateral(frame, layout, info, options)
  FillBorders(options) =>
    video_pixel_fillborders(frame, layout, info, options)
  LensCorrection(options) =>
    video_pixel_lenscorrection(frame, layout, info, options)
  SwapRect(options) =>
    video_pixel_swaprect(frame, layout, info, options, state)
  ShufflePlanes(options) =>
    video_pixel_shuffleplanes(frame, layout, info, options)
  Guided(options) => video_pixel_guided(frame, layout, info, options)
  Despill(options) => video_pixel_despill(frame, layout, info, options)
  YaepBlur(options) => video_pixel_yaepblur(frame, layout, info, options)
  HsvKey(options) => video_pixel_hsvkey(frame, layout, info, options)
  HsvHold(options) => video_pixel_hsvhold(frame, layout, info, options)
  ChromaNR(options) => video_pixel_chromanr(frame, layout, info, options)
  GrayWorld => video_pixel_grayworld(frame, layout, info)
  Il(options) => video_pixel_il(frame, layout, info, options)
  Shear(options) => video_pixel_shear(frame, layout, info, options)
  MaskFun(options) => video_pixel_maskfun(frame, layout, info, options)
  Epx(options) => video_pixel_epx(frame, layout, info, options)
  BackgroundKey(options) =>
    video_pixel_backgroundkey(frame, layout, info, options, state, index)
  LagFun(options) =>
    video_pixel_lagfun(frame, layout, info, options, state, index)
  Erosion(options) => video_pixel_neighbor(frame, layout, info, options, 0)
  Dilation(options) => video_pixel_neighbor(frame, layout, info, options, 1)
  Deflate(options) => video_pixel_neighbor(frame, layout, info, options, 2)
  Inflate(options) => video_pixel_neighbor(frame, layout, info, options, 3)
  ShufflePixels(options) =>
    video_pixel_shufflepixels(frame, layout, info, options, state, index)
  Floodfill(options) => video_pixel_floodfill(frame, layout, info, options)
  Deblock(options) => video_pixel_deblock(frame, layout, info, options)
  Tonemap(options) => video_pixel_tonemap(frame, layout, info, options)
  Normalize(options) =>
    video_pixel_normalize(frame, layout, info, options, state, index)
  Nlmeans(options) => video_pixel_nlmeans(frame, layout, info, options)
  Xbr(options) => video_pixel_xbr(frame, layout, info, options)
  Premultiply(options) =>
    video_pixel_premultiply(frame, layout, info, options, false)
  Unpremultiply(options) =>
    video_pixel_premultiply(frame, layout, info, options, true)
  PremultiplyDynamic(_) =>
    video_pixel_premultiply_dynamic(frame, layout, info)
  Prewitt(options) =>
    video_pixel_edge_operator(frame, layout, info, options, 0)
  Sobel(options) =>
    video_pixel_edge_operator(frame, layout, info, options, 1)
  Roberts(options) =>
    video_pixel_edge_operator(frame, layout, info, options, 2)
  Kirsch(options) =>
    video_pixel_edge_operator(frame, layout, info, options, 3)
  Scharr(options) =>
    video_pixel_edge_operator(frame, layout, info, options, 4)
  Hqx(options) => video_pixel_hqx(frame, layout, info, options)
  Field(options) => video_pixel_field(frame, layout, info, options)
  Tmix(options) =>
    video_pixel_tmix(frame, layout, info, options, state, index)
  GreyEdge(options) => video_pixel_greyedge(frame, layout, info, options)
  DctDnoiz(options) => video_pixel_dctdnoiz(frame, layout, info, options)
  PseudoColor(options) =>
    video_pixel_pseudocolor(frame, layout, info, options)
  FftFilt(options) =>
    video_pixel_fftfilt(frame, layout, info, options, state)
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
  let state : VideoFrameFilterState = {
    dither: Array::makei(transforms.length(), _ => 0UL),
    fade_state: Array::make(transforms.length(), 0),
    fade_factor: Array::make(transforms.length(), 0),
    fade_start_frame: Array::make(transforms.length(), -1),
    fade_start_time: Array::make(transforms.length(), -1L),
    noise_states: Array::makei(transforms.length(), _ => video_noise_runtime_new()),
    scroll_h_pos: Array::make(transforms.length(), 0.0F),
    scroll_v_pos: Array::make(transforms.length(), 0.0F),
    scroll_init: Array::make(transforms.length(), false),
    backgrounds: Array::make(transforms.length(), (None : Bytes?)),
    lag_old: Array::make(transforms.length(), ([] : Array[FixedArray[Float]])),
    shuffle_maps: Array::make(transforms.length(), (None : Option[FixedArray[Int32]])),
    normalize_states: Array::make(transforms.length(), (None : Option[VideoNormalizeRuntime])),
    tmix_states: Array::make(transforms.length(), (None : Option[VideoTmixRuntime])),
    frame_index: 0,
    frame_time: 0.0,
    fps_num: 25,
    fps_den: 1,
  }
  Ok(video_filter_checked(data, width, height, layout, pixel_format, transforms, state)) catch {
    VideoGeometryError(message) => Err(message)
  }
}

///|
fn video_filter_stateful(
  data : Bytes,
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  pixel_format : String,
  transforms : ArrayView[VideoTransform],
  state : VideoFrameFilterState,
) -> Result[TransformedVideoFrame, String] {
  Ok(video_filter_checked(data, width, height, layout, pixel_format, transforms, state)) catch {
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
  state : VideoFrameFilterState,
) -> TransformedVideoFrame raise VideoGeometryError {
  let (planes, palette_size) = video_validate_frame(data, width, height, layout)
  let info = video_pixel_info(layout, pixel_format)
  let indexed = layout is Indexed
  let mut frame = { width, height, data, }
  let mut transform_index = 0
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
      frame = video_pixel_one(
        frame,
        layout,
        info,
        transform,
        state,
        transform_index,
      )
    }
    transform_index += 1
  }
  frame
}


///|
/// Round to the nearest integer, as `llrint` in the hue filter does for its
/// 16.16 fixed-point rotation coefficients.
fn video_filter_llrint(value : Double) -> Int64 {
  if value != value ||
    value >= 9223372036854775808.0 ||
    value < -9223372036854775808.0 {
    -9223372036854775807L - 1L
  } else if value >= 4503599627370496.0 ||
    value < -4503599627370496.0 {
    value.to_int64()
  } else {
    let magic = 6755399441055744.0
    ((value + magic) - magic).to_int64()
  }
}

///|
priv struct VideoFrameFilterState {
  dither : Array[UInt64]
  fade_state : Array[Int32]
  fade_factor : Array[Int32]
  fade_start_frame : Array[Int32]
  fade_start_time : Array[Int64]
  noise_states : Array[VideoNoiseRuntime]
  scroll_h_pos : Array[Float]
  scroll_v_pos : Array[Float]
  scroll_init : Array[Bool]
  backgrounds : Array[Bytes?]
  lag_old : Array[Array[FixedArray[Float]]]
  shuffle_maps : Array[Option[FixedArray[Int32]]]
  normalize_states : Array[Option[VideoNormalizeRuntime]]
  tmix_states : Array[Option[VideoTmixRuntime]]
  mut frame_index : Int32
  mut frame_time : Double
  fps_num : Int32
  fps_den : Int32
}

///|
priv struct VideoVignetteDither {
  enabled : Bool
  mut state : UInt64
}

///|
fn VideoVignetteDither::next(self : VideoVignetteDither) -> Double {
  if !self.enabled {
    return 0.0
  }
  let dv = self.state.to_double() / 4294967296.0
  self.state = (self.state * 1664525UL + 1013904223UL) & 0xFFFFFFFFUL
  dv
}

///|
fn video_pixel_vignette_eval(
  source : String,
  option : String,
  vars : Array[Double],
) -> Double raise VideoGeometryError {
  let expr = match
    av_expr_parse(
      source,
      const_names=["w", "h", "n", "pts", "r", "t", "tb"],
    ) {
    Ok(expr) => expr
    Err(message) =>
      raise VideoGeometryError(
        "Error when evaluating the \{option} expression '\{source}': \{message}",
      )
  }
  expr.eval(vars)
}

///|
fn video_pixel_vignette(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoVignetteOptions,
  state : VideoFrameFilterState,
  transform_index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid_format = match (info.model, layout) {
    (GrayModel, Packed(1)) => info.depth == 8 && !info.is_float
    (RgbModel, Packed(3)) => info.depth == 8 && !info.is_float && !info.alpha
    (YuvModel, PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~)) =>
      info.depth == 8 &&
      !info.is_float &&
      sample_bytes == 1 &&
      !alpha &&
      ((chroma_w_shift == 0 && chroma_h_shift == 0) ||
      (chroma_w_shift == 1 && chroma_h_shift == 0) ||
      (chroma_w_shift == 1 && chroma_h_shift == 1) ||
      (chroma_w_shift == 2 && chroma_h_shift == 0) ||
      (chroma_w_shift == 2 && chroma_h_shift == 2) ||
      (chroma_w_shift == 0 && chroma_h_shift == 1))
    _ => false
  }
  if !valid_format {
    raise VideoGeometryError("vignette does not support this pixel format")
  }
  let vars : Array[Double] = [
    frame.width.to_double(),
    frame.height.to_double(),
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
  ]
  let angle = video_pixel_clipf(
    video_pixel_vignette_eval(options.angle, "angle", vars),
    0.0,
    3.14159265358979323846 / 2.0,
  )
  let x0 = video_pixel_vignette_eval(options.x0, "x0", vars)
  let y0 = video_pixel_vignette_eval(options.y0, "y0", vars)
  let xscale = Float::from_double(1.0)
  let yscale = Float::from_double(options.aspect)
  let dmax = av_hypot(
    frame.width.to_double() / 2.0,
    frame.height.to_double() / 2.0,
  )
  let fmap = FixedArray::make(frame.width * frame.height, (0.0 : Float))
  let mut index = 0
  for y in 0..<frame.height {
    for x in 0..<frame.width {
      let xx = video_pixel_c_int((x.to_double() - x0) * xscale.to_double())
      let yy = video_pixel_c_int((y.to_double() - y0) * yscale.to_double())
      let dnorm = av_hypot(xx.to_double(), yy.to_double()) / dmax
      let factor = if dnorm > 1.0 {
        0.0
      } else {
        let c = av_cos(angle * dnorm)
        let c2 = c * c
        c2 * c2
      }
      fmap[index] = if options.backward {
        Float::from_double(1.0 / factor)
      } else {
        Float::from_double(factor)
      }
      index += 1
    }
  }
  let out = video_pixel_copy(frame)
  let dither : VideoVignetteDither = {
    enabled: options.dither,
    state: state.dither[transform_index],
  }
  if info.model is RgbModel {
    let spans = video_pixel_plane_spans(
      frame.width,
      frame.height,
      video_planes(layout),
    )
    let span = spans[0]
    for y in 0..<frame.height {
      for x in 0..<frame.width {
        let f = fmap[y * frame.width + x]
        let base = span.offset + (y * span.width + x) * span.step
        for slot in 0..<3 {
          let offset = base + slot
          let src = video_pixel_read(out, offset, 1, false)
          let product = Float::from_double(src.to_double()) * f
          let value = product.to_double() + dither.next()
          video_pixel_write(
            out,
            offset,
            1,
            false,
            video_pixel_clip_uint8_double(value),
          )
        }
      }
    }
  } else {
    let planes = video_planes(layout)
    let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
    for p in 0..<spans.length() {
      let span = spans[p]
      let chroma = p == 1 || p == 2
      let hsub = if chroma { planes[p].x_shift } else { 0 }
      let vsub = if chroma { planes[p].y_shift } else { 0 }
      for y in 0..<span.height {
        for x in 0..<span.width {
          let offset = span.offset + (y * span.width + x) * span.step
          let src = video_pixel_read(out, offset, 1, false)
          let dv = dither.next()
          let f = fmap[(y << vsub) * frame.width + (x << hsub)]
          let value = if chroma {
            let product = f * Float::from_double((src - 127).to_double())
            let base = product + Float::from_double(127.0)
            base.to_double() + dv
          } else {
            let product = f * Float::from_double(src.to_double())
            product.to_double() + dv
          }
          video_pixel_write(
            out,
            offset,
            1,
            false,
            video_pixel_clip_uint8_double(value),
          )
        }
      }
    }
  }
  state.dither[transform_index] = dither.state
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_colorbalance(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorBalanceOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if info.is_float ||
    info.model != RgbModel ||
    !info.packed ||
    info.depth != 8 {
    raise VideoGeometryError("colorbalance does not support this pixel format")
  }
  match layout {
    Packed(step) if (step == 3 || step == 4) && info.red >= 0 && info.green >= 0 && info.blue >= 0 => ()
    _ =>
      raise VideoGeometryError("colorbalance does not support this pixel format")
  }
  let values : Array[Double] = [
    options.rs, options.gs, options.bs, options.rm, options.gm, options.bm,
    options.rh, options.gh, options.bh,
  ]
  for value in values {
    if !value.is_finite() || value < -1.0 || value > 1.0 {
      raise VideoGeometryError("Invalid colorbalance options")
    }
  }
  let shadows = FixedArray::make(256, (0.0 : Double))
  let midtones = FixedArray::make(256, (0.0 : Double))
  let highlights = FixedArray::make(256, (0.0 : Double))
  for i in 0..<256 {
    let value = i.to_double()
    let low = video_pixel_clip_double(
      (value - 85.0) / -64.0 + 0.5,
      0.0,
      1.0,
    ) *
      178.5
    let mid = video_pixel_clip_double(
      (value - 85.0) / 64.0 + 0.5,
      0.0,
      1.0,
    ) *
      video_pixel_clip_double(
        (value + 85.0 - 255.0) / -64.0 + 0.5,
        0.0,
        1.0,
      ) *
      178.5
    shadows[i] = low
    midtones[i] = mid
    highlights[255 - i] = low
  }
  let lut_r = FixedArray::make(256, (0 : Int32))
  let lut_g = FixedArray::make(256, (0 : Int32))
  let lut_b = FixedArray::make(256, (0 : Int32))
  for i in 0..<256 {
    let mut r = i
    r = video_pixel_clip_uint8_double(
      r.to_double() + options.rs * shadows[r],
    )
    r = video_pixel_clip_uint8_double(
      r.to_double() + options.rm * midtones[r],
    )
    r = video_pixel_clip_uint8_double(
      r.to_double() + options.rh * highlights[r],
    )
    let mut g = i
    g = video_pixel_clip_uint8_double(
      g.to_double() + options.gs * shadows[g],
    )
    g = video_pixel_clip_uint8_double(
      g.to_double() + options.gm * midtones[g],
    )
    g = video_pixel_clip_uint8_double(
      g.to_double() + options.gh * highlights[g],
    )
    let mut b = i
    b = video_pixel_clip_uint8_double(
      b.to_double() + options.bs * shadows[b],
    )
    b = video_pixel_clip_uint8_double(
      b.to_double() + options.bm * midtones[b],
    )
    b = video_pixel_clip_uint8_double(
      b.to_double() + options.bh * highlights[b],
    )
    lut_r[i] = r
    lut_g[i] = g
    lut_b[i] = b
  }
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let span = spans[0]
  for i in 0..<(span.width * span.height) {
    let base = span.offset + i * span.step
    let r_offset = base + info.red
    let g_offset = base + info.green
    let b_offset = base + info.blue
    let r_in = video_pixel_read(out, r_offset, 1, false)
    let g_in = video_pixel_read(out, g_offset, 1, false)
    let b_in = video_pixel_read(out, b_offset, 1, false)
    video_pixel_write(out, r_offset, 1, false, lut_r[r_in])
    video_pixel_write(out, g_offset, 1, false, lut_g[g_in])
    video_pixel_write(out, b_offset, 1, false, lut_b[b_in])
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_colorchannelmixer(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorChannelMixerOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if info.is_float ||
    info.model != RgbModel ||
    !info.packed ||
    (info.depth != 8 && info.depth != 16) {
    raise VideoGeometryError(
      "colorchannelmixer does not support this pixel format",
    )
  }
  match layout {
    Packed(step) if (((info.depth == 8 && (step == 3 || step == 4)) || (info.depth == 16 && (step == 6 || step == 8))) && info.red >= 0 && info.green >= 0 && info.blue >= 0) => ()
    _ =>
      raise VideoGeometryError(
        "colorchannelmixer does not support this pixel format",
      )
  }
  let gains : Array[Double] = [
    options.rr, options.rg, options.rb, options.ra, options.gr, options.gg,
    options.gb, options.ga, options.br, options.bg, options.bb, options.ba,
    options.ar, options.ag, options.ab, options.aa,
  ]
  for gain in gains {
    if !gain.is_finite() || gain < -2.0 || gain > 2.0 {
      raise VideoGeometryError("Invalid colorchannelmixer options")
    }
  }
  let size = 1 << info.depth
  let luts : Array[FixedArray[Int32]] = Array::makei(16, _ =>
    FixedArray::make(size, (0 : Int32)))
  for c in 0..<4 {
    for d in 0..<4 {
      let gain = gains[c * 4 + d]
      let lut = luts[c * 4 + d]
      for i in 0..<size {
        lut[i] = video_filter_llrint(i.to_double() * gain).to_int()
      }
    }
  }
  let max_value = if info.depth == 8 { 255 } else { 65535 }
  let has_alpha = info.alpha
  let component_bytes = info.component_bytes
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let span = spans[0]
  for i in 0..<(span.width * span.height) {
    let base = span.offset + i * span.step
    let r_offset = base + info.red * component_bytes
    let g_offset = base + info.green * component_bytes
    let b_offset = base + info.blue * component_bytes
    let a_offset = if has_alpha {
      base + info.alpha_slot * component_bytes
    } else {
      0
    }
    let rin = video_pixel_read(out, r_offset, component_bytes, info.big_endian)
    let gin = video_pixel_read(out, g_offset, component_bytes, info.big_endian)
    let bin = video_pixel_read(out, b_offset, component_bytes, info.big_endian)
    let ain = if has_alpha {
      video_pixel_read(out, a_offset, component_bytes, info.big_endian)
    } else {
      0
    }
    let rout = luts[0][rin] + luts[1][gin] + luts[2][bin] +
      (if has_alpha { luts[3][ain] } else { 0 })
    let gout = luts[4][rin] + luts[5][gin] + luts[6][bin] +
      (if has_alpha { luts[7][ain] } else { 0 })
    let bout = luts[8][rin] + luts[9][gin] + luts[10][bin] +
      (if has_alpha { luts[11][ain] } else { 0 })
    video_pixel_write(
      out,
      r_offset,
      component_bytes,
      info.big_endian,
      video_pixel_clip(rout, 0, max_value),
    )
    video_pixel_write(
      out,
      g_offset,
      component_bytes,
      info.big_endian,
      video_pixel_clip(gout, 0, max_value),
    )
    video_pixel_write(
      out,
      b_offset,
      component_bytes,
      info.big_endian,
      video_pixel_clip(bout, 0, max_value),
    )
    if has_alpha {
      let aout = luts[12][rin] + luts[13][gin] + luts[14][bin] + luts[15][ain]
      video_pixel_write(
        out,
        a_offset,
        component_bytes,
        info.big_endian,
        video_pixel_clip(aout, 0, max_value),
      )
    } else if info.depth == 8 && span.step == 4 {
      // The old filter zeroes the padding component when its output
      // frame is separate from its input (the RGB0/0RGB family).
      let padding = 6 - info.red - info.green - info.blue
      video_pixel_write(out, base + padding, 1, false, 0)
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_colorkey(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorKeyOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid_format = match layout {
    Packed(4) =>
      !info.is_float &&
      info.model == RgbModel &&
      info.packed &&
      info.depth == 8 &&
      info.alpha &&
      info.red >= 0 &&
      info.green >= 0 &&
      info.blue >= 0 &&
      info.alpha_slot >= 0
    _ => false
  }
  if !valid_format ||
    options.red < 0 ||
    options.red > 255 ||
    options.green < 0 ||
    options.green > 255 ||
    options.blue < 0 ||
    options.blue > 255 ||
    options.similarity < 0.01 ||
    options.similarity > 1.0 ||
    options.blend < 0.0 ||
    options.blend > 1.0 {
    raise VideoGeometryError(
      "colorkey does not support this pixel format or options",
    )
  }
  let similarity = Float::from_double(options.similarity).to_double()
  let blend = Float::from_double(options.blend).to_double()
  let has_blend = blend > 0.0001
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let span = spans[0]
  for i in 0..<(span.width * span.height) {
    let base = span.offset + i * span.step
    let r = video_pixel_read(out, base + info.red, 1, false)
    let g = video_pixel_read(out, base + info.green, 1, false)
    let b = video_pixel_read(out, base + info.blue, 1, false)
    let dr = r - options.red
    let dg = g - options.green
    let db = b - options.blue
    let squared = (dr * dr + dg * dg + db * db).to_double()
    let diff = (squared / (255.0 * 255.0)).sqrt()
    let alpha = if has_blend {
      let mapped = video_pixel_clip_double(
        (diff - similarity) / blend,
        0.0,
        1.0,
      )
      video_pixel_c_int(mapped * 255.0)
    } else if diff > similarity {
      255
    } else {
      0
    }
    video_pixel_write(out, base + info.alpha_slot, 1, false, alpha)
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
