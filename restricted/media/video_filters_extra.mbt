// Geometry and pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_pad.c, libavfilter/vf_rotate.c, libavfilter/drawutils.c
// and libavfilter/colorspace.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2008 vmrsss
// Copyright (c) 2009 Stefano Sabatini
// Copyright (c) 2013 Stefano Sabatini
// Copyright (c) 2008 Vitor Sessak
// Copyright (c) 2016 Ronald S. Bultje <rsbultje@gmail.com>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `pad` options: output size, input placement and border color.
pub(all) struct VideoPadOptions {
  width : String
  height : String
  x : String
  y : String
  color : String
  eval_frame : Bool
}

///|
/// `rotate` options: angle expression, output size expressions (including
/// FFmpeg's `rotw`/`roth` helpers), fill color and bilinear interpolation.
pub(all) struct VideoRotateOptions {
  angle : String
  out_w : String
  out_h : String
  fill_color : String
  fill_enable : Bool
  bilinear : Bool
}

///|
/// `ff_fill_rgb2yuv_table` with the default SMPTE 170M luma coefficients
/// (`AVR(0.299)`, `AVR(0.587)`, `AVR(0.114)`), followed by the range and
/// bit-depth scaling of `ff_draw_color`.
fn video_extra_rgb_to_yuv(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
  full_range : Bool,
) -> (Double, Double, Double, Double) {
  let cr = 29900.0 / 100000.0
  let cg = 58700.0 / 100000.0
  let cb = 11400.0 / 100000.0
  let bscale = 0.5 / (cb - 1.0)
  let rscale = 0.5 / (cr - 1.0)
  let mut y = cr * r + cg * g + cb * b
  let mut u = bscale * cr * r + bscale * cg * g + 0.5 * b
  let mut v = 0.5 * r + rscale * cg * g + rscale * cb * b
  if full_range {
    u = u + 0.5
    v = v + 0.5
  } else {
    y = y * (219.0 / 255.0) + 16.0 / 255.0
    u = u * (224.0 / 255.0) + 128.0 / 255.0
    v = v * (224.0 / 255.0) + 128.0 / 255.0
  }
  (y, u, v, a)
}

///|
fn video_extra_scale_component(value : Double, depth : Int32) -> Int32 {
  let max_value = ((1 << depth) - 1).to_double()
  (value * max_value + 0.5).to_int()
}

///|
fn video_extra_ceil_shift(value : Int32, shift : Int32) -> Int32 {
  if shift <= 0 {
    value
  } else {
    (value + (1 << shift) - 1) >> shift
  }
}

///|
fn video_extra_round_down(value : Int32, shift : Int32) -> Int32 {
  if shift <= 0 {
    value
  } else {
    (value >> shift) << shift
  }
}

///|
/// Fill a rectangle of every plane with an RGBA color converted the same way
/// as `ff_draw_color` + `ff_fill_rectangle`.
fn video_extra_fill_rect(
  out : FixedArray[Byte],
  frame_width : Int32,
  frame_height : Int32,
  layout : VideoLayout,
  info : VideoPixelInfo,
  rx : Int32,
  ry : Int32,
  rw : Int32,
  rh : Int32,
  red : Int32,
  green : Int32,
  blue : Int32,
  alpha : Int32,
) -> Unit raise VideoGeometryError {
  if rw <= 0 || rh <= 0 {
    return
  }
  let r = red.to_double() / 255.0
  let g = green.to_double() / 255.0
  let b = blue.to_double() / 255.0
  let a = alpha.to_double() / 255.0
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame_width, frame_height, planes)
  let component_bytes = info.component_bytes
  match layout {
    Packed(_) => {
      if spans.length() == 0 {
        return
      }
      let span = spans[0]
      let slots = span.step / component_bytes
      let values = Array::make(slots, 0)
      if info.model is GrayModel {
        let (y, _, _, _) = video_extra_rgb_to_yuv(r, g, b, a, info.full_range)
        if slots > 0 {
          values[0] = video_extra_scale_component(y, info.depth)
        }
      } else if info.model is RgbModel {
        let rv = video_extra_scale_component(r, info.depth)
        let gv = video_extra_scale_component(g, info.depth)
        let bv = video_extra_scale_component(b, info.depth)
        let av = video_extra_scale_component(a, info.depth)
        for slot in 0..<slots {
          values[slot] = if slot == info.red {
            rv
          } else if slot == info.green {
            gv
          } else if slot == info.blue {
            bv
          } else if slot == info.alpha_slot {
            av
          } else {
            0
          }
        }
      }
      let x0 = rx.max(0)
      let y0 = ry.max(0)
      let x1 = (rx + rw).min(span.width)
      let y1 = (ry + rh).min(span.height)
      for y in y0..<y1 {
        for x in x0..<x1 {
          let base = span.offset + (y * span.width + x) * span.step
          for slot in 0..<slots {
            video_pixel_write(
              out,
              base + slot * component_bytes,
              component_bytes,
              info.big_endian,
              values[slot],
            )
          }
        }
      }
    }
    _ => {
      let components = Array::make(spans.length(), 0)
      if info.model is YuvModel {
        let (y, u, v, alf) = video_extra_rgb_to_yuv(r, g, b, a, info.full_range)
        if spans.length() > 0 {
          components[0] = video_extra_scale_component(y, info.depth)
        }
        if spans.length() > 1 {
          components[1] = video_extra_scale_component(u, info.depth)
        }
        if spans.length() > 2 {
          components[2] = video_extra_scale_component(v, info.depth)
        }
        if spans.length() > 3 {
          components[3] = video_extra_scale_component(alf, info.depth)
        }
      } else if info.model is RgbModel {
        let rv = video_extra_scale_component(r, info.depth)
        let gv = video_extra_scale_component(g, info.depth)
        let bv = video_extra_scale_component(b, info.depth)
        let av = video_extra_scale_component(a, info.depth)
        for p in 0..<spans.length() {
          components[p] = if p == info.red {
            rv
          } else if p == info.green {
            gv
          } else if p == info.blue {
            bv
          } else if p == info.alpha_slot {
            av
          } else {
            0
          }
        }
      } else if info.model is GrayModel {
        let (y, _, _, _) = video_extra_rgb_to_yuv(r, g, b, a, info.full_range)
        if spans.length() > 0 {
          components[0] = video_extra_scale_component(y, info.depth)
        }
      }
      for p in 0..<spans.length() {
        let plane = planes[p]
        let span = spans[p]
        let px = rx >> plane.x_shift
        let py = ry >> plane.y_shift
        let pw = video_extra_ceil_shift(rw, plane.x_shift)
        let ph = video_extra_ceil_shift(rh, plane.y_shift)
        let x0 = px.max(0)
        let y0 = py.max(0)
        let x1 = (px + pw).min(span.width)
        let y1 = (py + ph).min(span.height)
        for y in y0..<y1 {
          for x in x0..<x1 {
            let at = span.offset + (y * span.width + x) * span.step
            video_pixel_write(
              out,
              at,
              component_bytes,
              info.big_endian,
              components[p],
            )
          }
        }
      }
    }
  }
}

///|
fn video_extra_parse_expr(
  filter_name : String,
  option : String,
  source : String,
  names : Array[String],
) -> AvExpr raise VideoGeometryError {
  match av_expr_parse(source, const_names=names) {
    Ok(expr) => expr
    Err(message) =>
      raise VideoGeometryError(
        "\{filter_name}: Error when evaluating the \{option} expression '\{source}': \{message}",
      )
  }
}

///|
fn video_extra_eval_finite(
  filter_name : String,
  option : String,
  expr : AvExpr,
  values : Array[Double],
) -> Double raise VideoGeometryError {
  let result = expr.eval(values)
  if !result.is_finite() {
    raise VideoGeometryError(
      "\{filter_name}: expression '\{option}' evaluated to an invalid value",
    )
  }
  result
}

///|
fn video_extra_frame_size(
  width : Int32,
  height : Int32,
  planes : Array[GeometryPlane],
  palette_size : Int32,
) -> Int32 raise VideoGeometryError {
  let mut size = palette_size.to_int64()
  for plane in planes {
    size += video_plane_size(width, height, plane)
  }
  if size > 0x7fffffffL {
    raise VideoGeometryError("video frame is too large")
  }
  size.to_int()
}

///|
fn video_pixel_pad(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoPadOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if layout is Indexed || info.is_float {
    raise VideoGeometryError("pad does not support this pixel format")
  }
  let planes = video_planes(layout)
  let mut hsub_max = 0
  let mut vsub_max = 0
  for plane in planes {
    if plane.x_shift > hsub_max {
      hsub_max = plane.x_shift
    }
    if plane.y_shift > vsub_max {
      vsub_max = plane.y_shift
    }
  }
  let names : Array[String] = [
    "in_w", "iw", "in_h", "ih", "out_w", "ow", "out_h", "oh", "x", "y", "a", "sar",
    "dar", "hsub", "vsub",
  ]
  let width_expr = video_extra_parse_expr("pad", "width", options.width, names)
  let height_expr = video_extra_parse_expr("pad", "height", options.height, names)
  let x_expr = video_extra_parse_expr("pad", "x", options.x, names)
  let y_expr = video_extra_parse_expr("pad", "y", options.y, names)
  let in_w = frame.width
  let in_h = frame.height
  let nan = eval_nan()
  let values : Array[Double] = Array::make(15, 0.0)
  values[0] = in_w.to_double()
  values[1] = in_w.to_double()
  values[2] = in_h.to_double()
  values[3] = in_h.to_double()
  values[4] = nan
  values[5] = nan
  values[6] = nan
  values[7] = nan
  values[8] = nan
  values[9] = nan
  values[10] = in_w.to_double() / in_h.to_double()
  values[11] = 1.0
  values[12] = in_w.to_double() / in_h.to_double()
  values[13] = (1 << hsub_max).to_double()
  values[14] = (1 << vsub_max).to_double()
  let w_value = video_extra_eval_finite("pad", "width", width_expr, values)
  values[4] = w_value
  values[5] = w_value
  let mut h_value = video_extra_eval_finite("pad", "height", height_expr, values)
  if h_value == 0.0 {
    h_value = in_h.to_double()
  }
  values[6] = h_value
  values[7] = h_value
  let mut w_value2 = video_extra_eval_finite("pad", "width", width_expr, values)
  if w_value2 == 0.0 {
    w_value2 = in_w.to_double()
  }
  values[4] = w_value2
  values[5] = w_value2
  let x_value = video_extra_eval_finite("pad", "x", x_expr, values)
  values[8] = x_value
  let y_value = video_extra_eval_finite("pad", "y", y_expr, values)
  values[9] = y_value
  let x_value2 = video_extra_eval_finite("pad", "x", x_expr, values)
  values[8] = x_value2
  let mut out_w = w_value2.to_int()
  let mut out_h = h_value.to_int()
  let mut out_x = x_value2.to_int()
  let mut out_y = y_value.to_int()
  if out_x < 0 ||
    out_x.to_int64() + in_w.to_int64() > out_w.to_int64() {
    out_x = (out_w - in_w) / 2
  }
  if out_y < 0 ||
    out_y.to_int64() + in_h.to_int64() > out_h.to_int64() {
    out_y = (out_h - in_h) / 2
  }
  if out_w < in_w || out_h < in_h {
    raise VideoGeometryError(
      "Padded dimensions cannot be smaller than input dimensions",
    )
  }
  let in_w_aligned = video_extra_round_down(in_w, hsub_max)
  let in_h_aligned = video_extra_round_down(in_h, vsub_max)
  out_w = video_extra_round_down(out_w, hsub_max)
  out_h = video_extra_round_down(out_h, vsub_max)
  out_x = video_extra_round_down(out_x, hsub_max)
  out_y = video_extra_round_down(out_y, vsub_max)
  if out_x < 0 ||
    out_y < 0 ||
    out_w <= 0 ||
    out_h <= 0 ||
    out_x.to_int64() + in_w.to_int64() > out_w.to_int64() ||
    out_y.to_int64() + in_h.to_int64() > out_h.to_int64() {
    raise VideoGeometryError(
      "Input area \{out_x}:\{out_y}:\{out_x + in_w}:\{out_y + in_h} not within the padded area 0:0:\{out_w}:\{out_h} or zero-sized",
    )
  }
  let (cr, cg, cb, ca) = video_parse_color(options.color) catch {
    VideoGeometryError(message) =>
      raise VideoGeometryError("pad: \{message}")
  }
  let out_size = video_extra_frame_size(out_w, out_h, planes, 0)
  let out = FixedArray::make(out_size, (0 : Byte))
  // top, bottom, left borders (FFmpeg fills these before copying the input)
  video_extra_fill_rect(
    out,
    out_w,
    out_h,
    layout,
    info,
    0,
    0,
    out_w,
    out_y,
    cr,
    cg,
    cb,
    ca,
  )
  if out_h > out_y + in_h_aligned {
    video_extra_fill_rect(
      out,
      out_w,
      out_h,
      layout,
      info,
      0,
      out_y + in_h_aligned,
      out_w,
      out_h - out_y - in_h_aligned,
      cr,
      cg,
      cb,
      ca,
    )
  }
  video_extra_fill_rect(
    out,
    out_w,
    out_h,
    layout,
    info,
    0,
    out_y,
    out_x,
    in_h,
    cr,
    cg,
    cb,
    ca,
  )
  let in_spans = video_pixel_plane_spans(in_w, in_h, planes)
  let out_spans = video_pixel_plane_spans(out_w, out_h, planes)
  for p in 0..<planes.length() {
    let plane = planes[p]
    let step = plane.step
    let src_span = in_spans[p]
    let dst_span = out_spans[p]
    let copy_w = video_extra_ceil_shift(in_w, plane.x_shift)
    let copy_h = video_extra_ceil_shift(in_h, plane.y_shift)
    let dest_x = out_x >> plane.x_shift
    let dest_y = out_y >> plane.y_shift
    for row in 0..<copy_h {
      let dy = dest_y + row
      if dy >= dst_span.height {
        break
      }
      for col in 0..<copy_w {
        let dx = dest_x + col
        if dx >= dst_span.width {
          break
        }
        let src_at = src_span.offset + (row * src_span.width + col) * step
        let dst_at = dst_span.offset + (dy * dst_span.width + dx) * step
        for byte in 0..<step {
          out[dst_at + byte] = frame.data[src_at + byte]
        }
      }
    }
  }
  // right border
  video_extra_fill_rect(
    out,
    out_w,
    out_h,
    layout,
    info,
    out_x + in_w_aligned,
    out_y,
    out_w - out_x - in_w_aligned,
    in_h,
    cr,
    cg,
    cb,
    ca,
  )
  { width: out_w, height: out_h, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra_int_sin(input : Int64) -> Int64 {
  let int_pi = 3294199L
  let fixp2 = 1048576L
  let mut a = input
  if a < 0L {
    a = int_pi - a
  }
  a = a % (2L * int_pi)
  if a >= int_pi * 3L / 2L {
    a = a - 2L * int_pi
  }
  if a >= int_pi / 2L {
    a = int_pi - a
  }
  let a2 = a * a / fixp2
  let mut res = 0L
  let mut i = 2L
  while i < 11L {
    res = res + a
    a = -(a * a2) / (fixp2 * i * (i + 1L))
    i = i + 2L
  }
  (res + 8L) >> 4
}

///|
fn video_extra_rotate_angle_names() -> Array[String] {
  [
    "in_w", "iw", "in_h", "ih", "out_w", "ow", "out_h", "oh", "hsub", "vsub",
    "n", "t",
  ]
}

///|
fn video_extra_rotate_eval_angle(
  source : String,
  values : Array[Double],
) -> Double raise VideoGeometryError {
  let expr = video_extra_parse_expr(
    "rotate",
    "angle",
    source,
    video_extra_rotate_angle_names(),
  )
  let result = expr.eval(values)
  if !result.is_finite() {
    raise VideoGeometryError(
      "rotate: angle expression '\{source}' evaluated to an invalid value",
    )
  }
  result
}

///|
fn video_extra_rotate_eval_size(
  source : String,
  is_width : Bool,
  values : Array[Double],
  in_w : Double,
  in_h : Double,
) -> Double raise VideoGeometryError {
  let prefix = if is_width { "rotw(" } else { "roth(" }
  if source.has_prefix(prefix) && source.has_suffix(")") {
    let inner = source[
      prefix.length() : source.length() - 1
    ].to_owned()
    let angle = video_extra_rotate_eval_angle(inner, values)
    let sinx = Float::from_double(av_sin(angle)).to_double()
    let cosx = Float::from_double(av_cos(angle)).to_double()
    if is_width {
      (0.0).max(in_h * sinx) +
      (0.0).max(-in_w * cosx) +
      (0.0).max(in_w * cosx) +
      (0.0).max(-in_h * sinx)
    } else {
      (0.0).max(-in_h * cosx) +
      (0.0).max(-in_w * sinx) +
      (0.0).max(in_h * cosx) +
      (0.0).max(in_w * sinx)
    }
  } else {
    let expr = video_extra_parse_expr(
      "rotate",
      if is_width { "out_w" } else { "out_h" },
      source,
      video_extra_rotate_angle_names(),
    )
    let result = expr.eval(values)
    if !result.is_finite() || result <= 0.0 {
      raise VideoGeometryError(
        "rotate: invalid expression '\{source}' or non-positive or indefinite value",
      )
    }
    result
  }
}

///|
fn video_extra_rotate_calc_size(
  source : String,
  is_width : Bool,
  values : Array[Double],
  in_w : Double,
  in_h : Double,
) -> (Double, Int32) raise VideoGeometryError {
  let result = video_extra_rotate_eval_size(
    source,
    is_width,
    values,
    in_w,
    in_h,
  )
  if !result.is_finite() || result <= 0.0 {
    raise VideoGeometryError(
      "rotate: invalid expression '\{source}' or non-positive or indefinite value",
    )
  }
  (result, (result + 0.5).to_int())
}

///|
fn video_extra_copy_elem(
  dst : FixedArray[Byte],
  dst_at : Int32,
  src : Bytes,
  src_at : Int32,
  step : Int32,
) -> Unit {
  for i in 0..<step {
    dst[dst_at + i] = src[src_at + i]
  }
}

///|
fn video_pixel_rotate(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoRotateOptions,
  state : VideoFrameFilterState,
) -> TransformedVideoFrame raise VideoGeometryError {
  if layout is Indexed || info.is_float || info.big_endian {
    raise VideoGeometryError("rotate does not support this pixel format")
  }
  let is_packed = match layout {
    Packed(step) => info.depth <= 8 && (step == 1 || step == 3 || step == 4)
    _ => false
  }
  let is_planar = match layout {
    PlanarYuv(sample_bytes~, ..) | PlanarRgb(sample_bytes~, ..) =>
      !info.is_float &&
      !info.big_endian &&
      info.depth <= 16 &&
      sample_bytes == info.component_bytes
    _ => false
  }
  if !is_packed && !is_planar {
    raise VideoGeometryError("rotate does not support this pixel format")
  }
  let planes = video_planes(layout)
  let mut hsub_max = 0
  let mut vsub_max = 0
  for plane in planes {
    if plane.x_shift > hsub_max {
      hsub_max = plane.x_shift
    }
    if plane.y_shift > vsub_max {
      vsub_max = plane.y_shift
    }
  }
  let names = video_extra_rotate_angle_names()
  let nan = eval_nan()
  let values : Array[Double] = Array::make(12, 0.0)
  values[0] = frame.width.to_double()
  values[1] = frame.width.to_double()
  values[2] = frame.height.to_double()
  values[3] = frame.height.to_double()
  values[4] = nan
  values[5] = nan
  values[6] = nan
  values[7] = nan
  values[8] = (1 << hsub_max).to_double()
  values[9] = (1 << vsub_max).to_double()
  values[10] = state.frame_index.to_double()
  values[11] = state.frame_time
  let in_wd = frame.width.to_double()
  let in_hd = frame.height.to_double()
  let (w_result, _) = video_extra_rotate_calc_size(
    options.out_w,
    true,
    values,
    in_wd,
    in_hd,
  )
  values[4] = w_result
  values[5] = w_result
  let (h_result, out_h) = video_extra_rotate_calc_size(
    options.out_h,
    false,
    values,
    in_wd,
    in_hd,
  )
  values[6] = h_result
  values[7] = h_result
  let (w_result2, out_w2) = video_extra_rotate_calc_size(
    options.out_w,
    true,
    values,
    in_wd,
    in_hd,
  )
  values[4] = w_result2
  values[5] = w_result2
  let angle_expr = video_extra_parse_expr(
    "rotate",
    "angle",
    options.angle,
    names,
  )
  let angle = angle_expr.eval(values)
  if !angle.is_finite() {
    raise VideoGeometryError(
      "rotate: angle expression '\{options.angle}' evaluated to an invalid value",
    )
  }
  let out_w = out_w2
  let fixp = 65536
  let angle_int = (angle * (fixp * 16).to_double()).to_int64()
  let s = video_extra_int_sin(angle_int).to_int()
  let c = video_extra_int_sin(angle_int + 3294199L / 2L).to_int()
  let out_size = video_extra_frame_size(out_w, out_h, planes, 0)
  let out = FixedArray::make(out_size, (0 : Byte))
  if options.fill_enable {
    let (cr, cg, cb, ca) = video_parse_color(options.fill_color) catch {
      VideoGeometryError(message) =>
        raise VideoGeometryError("rotate: \{message}")
    }
    video_extra_fill_rect(
      out,
      out_w,
      out_h,
      layout,
      info,
      0,
      0,
      out_w,
      out_h,
      cr,
      cg,
      cb,
      ca,
    )
  }
  let in_spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let out_spans = video_pixel_plane_spans(out_w, out_h, planes)
  let pi = 3.14159265358979323846
  let eps = 1.1920929e-7
  let angle_zero = (angle - 0.0).abs() < eps
  let angle_half_pi = (angle - pi / 2.0).abs() < eps
  let angle_pi = (angle - pi).abs() < eps
  let angle_three_half_pi = (angle - 3.0 * pi / 2.0).abs() < eps
  for p in 0..<planes.length() {
    let plane = planes[p]
    let step = plane.step
    let in_span = in_spans[p]
    let out_span = out_spans[p]
    let inw = in_span.width
    let inh = in_span.height
    let outw = out_span.width
    let outh = out_span.height
    let in_stride = inw * step
    let out_stride = outw * step
    if angle_zero && outw == inw && outh == inh {
      for j in 0..<outh {
        let src_at = in_span.offset + j * in_stride
        let dst_at = out_span.offset + j * out_stride
        for i in 0..<outw {
          video_extra_copy_elem(
            out,
            dst_at + i * step,
            frame.data,
            src_at + i * step,
            step,
          )
        }
      }
    } else if angle_half_pi && outw == inh && outh == inw {
      for j in 0..<outh {
        let dst_at = out_span.offset + j * out_stride
        for i in 0..<outw {
          let src_row = outw - i - 1
          let src_at = in_span.offset + src_row * in_stride + j * step
          video_extra_copy_elem(out, dst_at + i * step, frame.data, src_at, step)
        }
      }
    } else if angle_pi && outw == inw && outh == inh {
      for j in 0..<outh {
        let dst_at = out_span.offset + j * out_stride
        let src_row = outh - j - 1
        for i in 0..<outw {
          let src_col = outw - i - 1
          let src_at = in_span.offset +
            src_row * in_stride +
            src_col * step
          video_extra_copy_elem(out, dst_at + i * step, frame.data, src_at, step)
        }
      }
    } else if angle_three_half_pi && outw == inh && outh == inw {
      for j in 0..<outh {
        let dst_at = out_span.offset + j * out_stride
        let src_col = outh - j - 1
        for i in 0..<outw {
          let src_at = in_span.offset + i * in_stride + src_col * step
          video_extra_copy_elem(out, dst_at + i * step, frame.data, src_at, step)
        }
      }
    } else {
      let xi = (-(outw - 1) * c) / 2
      let yi = ((outw - 1) * s) / 2
      let mut xprime = (-(outh - 1) * s) / 2
      let mut yprime = (-(outh - 1) * c) / 2
      let center_x = (fixp * (inw - 1)) / 2
      let center_y = (fixp * (inh - 1)) / 2
      for j in 0..<outh {
        let mut x = xprime + xi + center_x
        let mut y = yprime + yi + center_y
        let dst_row = out_span.offset + j * out_stride
        for i in 0..<outw {
          let x1 = x >> 16
          let y1 = y >> 16
          if x1 >= -1 && x1 <= inw && y1 >= -1 && y1 <= inh {
            let dst_at = dst_row + i * step
            if options.bilinear {
              let int_x = x1.min(inw - 1).max(0)
              let int_y = y1.min(inh - 1).max(0)
              let frac_x = x & 0xFFFF
              let frac_y = y & 0xFFFF
              let int_x1 = (int_x + 1).min(inw - 1)
              let int_y1 = (int_y + 1).min(inh - 1)
              let base_x0 = int_x * step
              let base_x1 = int_x1 * step
              let row0 = in_span.offset + int_y * in_stride
              let row1 = in_span.offset + int_y1 * in_stride
              if info.depth <= 8 {
                for comp in 0..<step {
                  let s00 = frame.data[row0 + base_x0 + comp].to_int()
                  let s01 = frame.data[row0 + base_x1 + comp].to_int()
                  let s10 = frame.data[row1 + base_x0 + comp].to_int()
                  let s11 = frame.data[row1 + base_x1 + comp].to_int()
                  let s0 = (65536 - frac_x) * s00 + frac_x * s01
                  let s1 = (65536 - frac_x) * s10 + frac_x * s11
                  let value = ((65536 - frac_y).to_int64() * s0.to_int64() +
                    frac_y.to_int64() * s1.to_int64()) >>
                    32
                  out[dst_at + comp] = (value.to_int() & 0xFF).to_byte()
                }
              } else {
                let mut comp = 0
                while comp < step {
                  let o00 = row0 + base_x0 + comp
                  let o01 = row0 + base_x1 + comp
                  let o10 = row1 + base_x0 + comp
                  let o11 = row1 + base_x1 + comp
                  let s00 = frame.data[o00].to_int() |
                    (frame.data[o00 + 1].to_int() << 8)
                  let s01 = frame.data[o01].to_int() |
                    (frame.data[o01 + 1].to_int() << 8)
                  let s10 = frame.data[o10].to_int() |
                    (frame.data[o10 + 1].to_int() << 8)
                  let s11 = frame.data[o11].to_int() |
                    (frame.data[o11 + 1].to_int() << 8)
                  let s0 = (65536 - frac_x).to_int64() * s00.to_int64() +
                    frac_x.to_int64() * s01.to_int64()
                  let s1 = (65536 - frac_x).to_int64() * s10.to_int64() +
                    frac_x.to_int64() * s11.to_int64()
                  let value = ((65536 - frac_y).to_int64() * s0 +
                    frac_y.to_int64() * s1) >>
                    32
                  out[dst_at + comp] = (value.to_int() & 0xFF).to_byte()
                  out[dst_at + comp + 1] = ((value.to_int() >> 8) & 0xFF).to_byte()
                  comp += 2
                }
              }
            } else {
              let x2 = x1.min(inw - 1).max(0)
              let y2 = y1.min(inh - 1).max(0)
              let src_at = in_span.offset + y2 * in_stride + x2 * step
              video_extra_copy_elem(out, dst_at, frame.data, src_at, step)
            }
          }
          x += c
          y -= s
        }
        xprime += s
        yprime += c
      }
    }
  }
  { width: out_w, height: out_h, data: Bytes::from_array(out[:]) }
}
