// Additional pixel-domain video filters ported from FFmpeg libavfilter
// (N-78313): vf_drawbox.c (drawbox/drawgrid), vf_edgedetect.c and
// vf_unsharp.c. Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Copyright (c) 2008 Affine Systems, Inc (Michael Sullivan, Bobby Impollonia)
// Copyright (c) 2013 Andrey Utkin <andrey.krieger.utkin gmail com>
// Copyright (c) 2012-2014 Clément Bœsch <u pkh me>
// Copyright Original copyright (c) 2002 Remi Guyomarch <rguyom@pobox.com>
// Copyright Port copyright (c) 2010 Daniel G. Taylor <dan@programmer-art.org>
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `drawbox` expression options.
pub(all) struct VideoDrawBoxOptions {
  x : String
  y : String
  width : String
  height : String
  color : String
  thickness : String
}

///|
/// `drawgrid` expression options.
pub(all) struct VideoDrawGridOptions {
  x : String
  y : String
  width : String
  height : String
  color : String
  thickness : String
}

///|
/// `edgedetect` options: high/low thresholds in [0, 1] and the old
/// `wires`/`colormix` mode.
pub(all) struct VideoEdgeDetectOptions {
  high : Double
  low : Double
  colormix : Bool
}

///|
/// `unsharp` options: odd 3..63 luma/chroma matrix sizes and amounts in
/// [-2, 5]. OpenCL is not available in the restricted build.
pub(all) struct VideoUnsharpOptions {
  luma_msize_x : Int32
  luma_msize_y : Int32
  luma_amount : Double
  chroma_msize_x : Int32
  chroma_msize_y : Int32
  chroma_amount : Double
}

///|
priv struct VideoDrawGeometry {
  x : Int32
  y : Int32
  width : Int32
  height : Int32
  thickness : Int32
}

///|
fn video_draw_fix(value : Double) -> Int32 {
  video_pixel_c_int(value * 1024.0 + 0.5)
}

///|
fn video_draw_rgb_to_y_ccir(r : Int32, g : Int32, b : Int32) -> Int32 {
  let kr = video_draw_fix(0.29900 * 219.0 / 255.0)
  let kg = video_draw_fix(0.58700 * 219.0 / 255.0)
  let kb = video_draw_fix(0.11400 * 219.0 / 255.0)
  (kr * r + kg * g + kb * b + (512 + (16 << 10))) >> 10
}

///|
fn video_draw_rgb_to_u_ccir(r : Int32, g : Int32, b : Int32) -> Int32 {
  let kr = video_draw_fix(0.16874 * 224.0 / 255.0)
  let kg = video_draw_fix(0.33126 * 224.0 / 255.0)
  let kb = video_draw_fix(0.50000 * 224.0 / 255.0)
  (((-kr * r - kg * g + kb * b + 511) >> 10) + 128)
}

///|
fn video_draw_rgb_to_v_ccir(r : Int32, g : Int32, b : Int32) -> Int32 {
  let kr = video_draw_fix(0.50000 * 224.0 / 255.0)
  let kg = video_draw_fix(0.41869 * 224.0 / 255.0)
  let kb = video_draw_fix(0.08131 * 224.0 / 255.0)
  (((kr * r - kg * g - kb * b + 511) >> 10) + 128)
}

///|
fn video_draw_parse_expr(source : String) -> AvExpr raise VideoGeometryError {
  match
    av_expr_parse(
      source,
      const_names=[
        "dar", "hsub", "vsub", "in_h", "ih", "in_w", "iw", "sar", "x", "y", "h",
        "w", "t", "max",
      ],
    ) {
    Ok(expr) => expr
    Err(message) =>
      raise VideoGeometryError(
        "Error when evaluating the expression '\{source}': \{message}",
      )
  }
}

///|
fn video_draw_eval_geometry(
  x_source : String,
  y_source : String,
  w_source : String,
  h_source : String,
  t_source : String,
  width : Int32,
  height : Int32,
  hsub : Int32,
  vsub : Int32,
) -> VideoDrawGeometry raise VideoGeometryError {
  let x_expr = video_draw_parse_expr(x_source)
  let y_expr = video_draw_parse_expr(y_source)
  let w_expr = video_draw_parse_expr(w_source)
  let h_expr = video_draw_parse_expr(h_source)
  let t_expr = video_draw_parse_expr(t_source)
  let nan = eval_nan()
  let values : Array[Double] = [
    width.to_double() / height.to_double(),
    hsub.to_double(),
    vsub.to_double(),
    height.to_double(),
    height.to_double(),
    width.to_double(),
    width.to_double(),
    1.0,
    nan,
    nan,
    nan,
    nan,
    nan,
    0.0,
  ]
  let mut s_x = 0
  let mut s_y = 0
  let mut s_w = 0
  let mut s_h = 0
  let mut s_t = 0
  for _ in 0..<6 {
    values[13] = width.to_double()
    let x_value = x_expr.eval(values)
    values[8] = x_value
    s_x = video_pixel_c_int(x_value)

    values[13] = height.to_double()
    let y_value = y_expr.eval(values)
    values[9] = y_value
    s_y = video_pixel_c_int(y_value)

    values[13] = (width - s_x).to_double()
    let w_value = w_expr.eval(values)
    values[11] = w_value
    s_w = video_pixel_c_int(w_value)

    values[13] = (height - s_y).to_double()
    let h_value = h_expr.eval(values)
    values[10] = h_value
    s_h = video_pixel_c_int(h_value)

    values[13] = 2147483647.0
    let t_value = t_expr.eval(values)
    values[12] = t_value
    s_t = video_pixel_c_int(t_value)
  }
  let out_w = if s_w > 0 { s_w } else { width }
  let out_h = if s_h > 0 { s_h } else { height }
  {
    x: s_x,
    y: s_y,
    width: out_w,
    height: out_h,
    thickness: s_t,
  }
}

///|
fn video_draw_check_format(
  info : VideoPixelInfo,
  layout : VideoLayout,
) -> (Int32, Int32) raise VideoGeometryError {
  match (info.model, layout) {
    (YuvModel, PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~)) =>
      if info.depth == 8 &&
        !info.is_float &&
        sample_bytes == 1 &&
        !alpha &&
        ((chroma_w_shift == 0 && chroma_h_shift == 0) ||
        (chroma_w_shift == 1 && chroma_h_shift == 0) ||
        (chroma_w_shift == 1 && chroma_h_shift == 1) ||
        (chroma_w_shift == 2 && chroma_h_shift == 0) ||
        (chroma_w_shift == 2 && chroma_h_shift == 2) ||
        (chroma_w_shift == 0 && chroma_h_shift == 1)) {
        (chroma_w_shift, chroma_h_shift)
      } else {
        raise VideoGeometryError("drawbox does not support this pixel format")
      }
    _ => raise VideoGeometryError("drawbox does not support this pixel format")
  }
}

///|
fn video_draw_parse_color(
  filter_name : String,
  color : String,
) -> (Int32, Int32, Int32, Int32) raise VideoGeometryError {
  let (r, g, b, a) = video_parse_color(color) catch {
    VideoGeometryError(message) =>
      raise VideoGeometryError("\{filter_name}: \{message}")
  }
  (
    video_draw_rgb_to_y_ccir(r, g, b),
    video_draw_rgb_to_u_ccir(r, g, b),
    video_draw_rgb_to_v_ccir(r, g, b),
    a,
  )
}

///|
fn video_draw_blend(old : Int32, alpha_int : Int32, color : Int32) -> Int32 {
  // The old FFmpeg build evaluates `(1 - alpha) * old + alpha * color` in
  // x87 extended precision before truncating the assignment to uint8_t.
  // Compute `old + alpha_double * (color - old)` exactly from the binary
  // expansion of `alpha_double = alpha_int / 255` and truncate once.
  if alpha_int <= 0 {
    return old
  }
  if alpha_int >= 255 {
    return color
  }
  let alpha = alpha_int.to_double() / 255.0
  let bits = alpha.reinterpret_as_uint64()
  let exponent = ((bits >> 52) & 0x7FFUL).to_int() - 1023 - 52
  let mantissa = (bits & 0xFFFFFFFFFFFFFUL) | (1UL << 52)
  let term = (color - old).to_int64() *
    mantissa.reinterpret_as_int64()
  let shift = -exponent
  let scaled = if term >= 0L {
    term >> shift
  } else {
    -(((-term) + (1L << shift) - 1L) >> shift)
  }
  old + scaled.to_int()
}

///|
fn video_pixel_drawbox(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDrawBoxOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let (hsub, vsub) = video_draw_check_format(info, layout) catch {
    VideoGeometryError(_) =>
      raise VideoGeometryError("drawbox does not support this pixel format")
  }
  let geom = video_draw_eval_geometry(
    options.x,
    options.y,
    options.width,
    options.height,
    options.thickness,
    frame.width,
    frame.height,
    hsub,
    vsub,
  )
  let invert = options.color == "invert"
  let mut y_color = 0
  let mut u_color = 0
  let mut v_color = 0
  let mut a_color = 0
  if !invert {
    let (y, u, v, a) = video_draw_parse_color("drawbox", options.color)
    y_color = y
    u_color = u
    v_color = v
    a_color = a
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let luma = spans[0]
  let luma_plane = spans[1]
  let chroma_v = spans[2]
  let out = video_pixel_copy(frame)
  let y_start = if geom.y > 0 { geom.y } else { 0 }
  let y_end_raw = geom.y + geom.height
  let y_end = if y_end_raw < frame.height { y_end_raw } else { frame.height }
  let x_start = if geom.x > 0 { geom.x } else { 0 }
  let x_end_raw = geom.x + geom.width
  let x_end = if x_end_raw < frame.width { x_end_raw } else { frame.width }
  if y_start < y_end && x_start < x_end {
    let alpha = a_color
    for y in y_start..<y_end {
      let luma_row = luma.offset + y * luma.width
      let chroma_y = y >> vsub
      let u_row = luma_plane.offset + chroma_y * luma_plane.width
      let v_row = chroma_v.offset + chroma_y * chroma_v.width
      for x in x_start..<x_end {
        let border = (y - geom.y < geom.thickness) ||
          (geom.y + geom.height - 1 - y < geom.thickness) ||
          (x - geom.x < geom.thickness) ||
          (geom.x + geom.width - 1 - x < geom.thickness)
        if border {
          let luma_off = luma_row + x
          if invert {
            let old = video_pixel_read(out, luma_off, 1, false)
            video_pixel_write(out, luma_off, 1, false, 255 - old)
          } else {
            let old_y = video_pixel_read(out, luma_off, 1, false)
            video_pixel_write(
              out,
              luma_off,
              1,
              false,
              video_draw_blend(old_y, alpha, y_color),
            )
            let chroma_x = x >> hsub
            let u_off = u_row + chroma_x
            let v_off = v_row + chroma_x
            let old_u = video_pixel_read(out, u_off, 1, false)
            video_pixel_write(
              out,
              u_off,
              1,
              false,
              video_draw_blend(old_u, alpha, u_color),
            )
            let old_v = video_pixel_read(out, v_off, 1, false)
            video_pixel_write(
              out,
              v_off,
              1,
              false,
              video_draw_blend(old_v, alpha, v_color),
            )
          }
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_drawgrid(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDrawGridOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let (hsub, vsub) = video_draw_check_format(info, layout) catch {
    VideoGeometryError(_) =>
      raise VideoGeometryError("drawgrid does not support this pixel format")
  }
  let geom = video_draw_eval_geometry(
    options.x,
    options.y,
    options.width,
    options.height,
    options.thickness,
    frame.width,
    frame.height,
    hsub,
    vsub,
  )
  let invert = options.color == "invert"
  let mut y_color = 0
  let mut u_color = 0
  let mut v_color = 0
  let mut a_color = 0
  if !invert {
    let (y, u, v, a) = video_draw_parse_color("drawgrid", options.color)
    y_color = y
    u_color = u
    v_color = v
    a_color = a
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let luma = spans[0]
  let luma_plane = spans[1]
  let chroma_v = spans[2]
  let out = video_pixel_copy(frame)
  let alpha = a_color
  for y in 0..<frame.height {
    let luma_row = luma.offset + y * luma.width
    let chroma_y = y >> vsub
    let u_row = luma_plane.offset + chroma_y * luma_plane.width
    let v_row = chroma_v.offset + chroma_y * chroma_v.width
    let mut y_modulo = (y - geom.y) % geom.height
    if y_modulo < 0 {
      y_modulo += geom.height
    }
    for x in 0..<frame.width {
      let mut x_modulo = (x - geom.x) % geom.width
      if x_modulo < 0 {
        x_modulo += geom.width
      }
      if x_modulo < geom.thickness || y_modulo < geom.thickness {
        let luma_off = luma_row + x
        if invert {
          let old = video_pixel_read(out, luma_off, 1, false)
          video_pixel_write(out, luma_off, 1, false, 255 - old)
        } else {
          let old_y = video_pixel_read(out, luma_off, 1, false)
          video_pixel_write(
            out,
            luma_off,
            1,
            false,
            video_draw_blend(old_y, alpha, y_color),
          )
          let chroma_x = x >> hsub
          let u_off = u_row + chroma_x
          let v_off = v_row + chroma_x
          let old_u = video_pixel_read(out, u_off, 1, false)
          video_pixel_write(
            out,
            u_off,
            1,
            false,
            video_draw_blend(old_u, alpha, u_color),
          )
          let old_v = video_pixel_read(out, v_off, 1, false)
          video_pixel_write(
            out,
            v_off,
            1,
            false,
            video_draw_blend(old_v, alpha, v_color),
          )
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_edge_abs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn video_edge_direction(gx : Int32, gy : Int32) -> Int32 {
  if gx != 0 {
    let mut gx2 = gx
    let mut gy2 = gy
    if gx2 < 0 {
      gx2 = -gx2
      gy2 = -gy2
    }
    let gy_shifted = gy2 << 16
    let tanpi8gx = 27146 * gx2
    let tan3pi8gx = 158218 * gx2
    if gy_shifted > -tan3pi8gx && gy_shifted < -tanpi8gx {
      return 0
    }
    if gy_shifted > -tanpi8gx && gy_shifted < tanpi8gx {
      return 2
    }
    if gy_shifted > tanpi8gx && gy_shifted < tan3pi8gx {
      return 1
    }
  }
  3
}

///|
fn video_edge_source_pixel(
  src : Bytes,
  offset : Int32,
  width : Int32,
  x : Int32,
  y : Int32,
) -> Int32 {
  src[offset + y * width + x].to_int() & 0xFF
}

///|
fn video_edge_tmp_pixel(
  tmp : FixedArray[Byte],
  width : Int32,
  x : Int32,
  y : Int32,
) -> Int32 {
  tmp[y * width + x].to_int() & 0xFF
}

///|
fn video_edge_gaussian(
  src : Bytes,
  src_offset : Int32,
  tmp : FixedArray[Byte],
  w : Int32,
  h : Int32,
) -> Unit {
  if w < 4 || h < 4 {
    for y in 0..<h {
      for x in 0..<w {
        tmp[y * w + x] = src[src_offset + y * w + x]
      }
    }
    return
  }
  for y in 0..<2 {
    for x in 0..<w {
      tmp[y * w + x] = src[src_offset + y * w + x]
    }
  }
  for y in 2..<(h - 2) {
    for x in 0..<2 {
      tmp[y * w + x] = src[src_offset + y * w + x]
    }
    for x in 2..<(w - 2) {
      let sum = (video_edge_source_pixel(src, src_offset, w, x - 2, y - 2) +
        video_edge_source_pixel(src, src_offset, w, x - 2, y + 2)) *
        2 +
        (video_edge_source_pixel(src, src_offset, w, x - 1, y - 2) +
        video_edge_source_pixel(src, src_offset, w, x - 1, y + 2)) *
        4 +
        (video_edge_source_pixel(src, src_offset, w, x, y - 2) +
        video_edge_source_pixel(src, src_offset, w, x, y + 2)) *
        5 +
        (video_edge_source_pixel(src, src_offset, w, x + 1, y - 2) +
        video_edge_source_pixel(src, src_offset, w, x + 1, y + 2)) *
        4 +
        (video_edge_source_pixel(src, src_offset, w, x + 2, y - 2) +
        video_edge_source_pixel(src, src_offset, w, x + 2, y + 2)) *
        2 +
        (video_edge_source_pixel(src, src_offset, w, x - 2, y - 1) +
        video_edge_source_pixel(src, src_offset, w, x - 2, y + 1)) *
        4 +
        (video_edge_source_pixel(src, src_offset, w, x - 1, y - 1) +
        video_edge_source_pixel(src, src_offset, w, x - 1, y + 1)) *
        9 +
        (video_edge_source_pixel(src, src_offset, w, x, y - 1) +
        video_edge_source_pixel(src, src_offset, w, x, y + 1)) *
        12 +
        (video_edge_source_pixel(src, src_offset, w, x + 1, y - 1) +
        video_edge_source_pixel(src, src_offset, w, x + 1, y + 1)) *
        9 +
        (video_edge_source_pixel(src, src_offset, w, x + 2, y - 1) +
        video_edge_source_pixel(src, src_offset, w, x + 2, y + 1)) *
        4 +
        video_edge_source_pixel(src, src_offset, w, x - 2, y) * 5 +
        video_edge_source_pixel(src, src_offset, w, x - 1, y) * 12 +
        video_edge_source_pixel(src, src_offset, w, x, y) * 15 +
        video_edge_source_pixel(src, src_offset, w, x + 1, y) * 12 +
        video_edge_source_pixel(src, src_offset, w, x + 2, y) * 5
      tmp[y * w + x] = (sum / 159).to_byte()
    }
    for x in (w - 2)..<w {
      tmp[y * w + x] = src[src_offset + y * w + x]
    }
  }
  for y in (h - 2)..<h {
    for x in 0..<w {
      tmp[y * w + x] = src[src_offset + y * w + x]
    }
  }
}

///|
fn video_edge_process_plane(
  src : Bytes,
  src_offset : Int32,
  dst : FixedArray[Byte],
  dst_offset : Int32,
  w : Int32,
  h : Int32,
  low_u8 : Int32,
  high_u8 : Int32,
  colormix : Bool,
) -> Unit {
  let tmp = FixedArray::make(w * h, (0 : Byte))
  video_edge_gaussian(src, src_offset, tmp, w, h)
  let gradients = FixedArray::make(w * h, (0 : Int32))
  let directions = FixedArray::make(w * h, (0 : Int32))
  for y in 1..<(h - 1) {
    for x in 1..<(w - 1) {
      let gx = -video_edge_tmp_pixel(tmp, w, x - 1, y - 1) +
        video_edge_tmp_pixel(tmp, w, x + 1, y - 1) -
        2 * video_edge_tmp_pixel(tmp, w, x - 1, y) +
        2 * video_edge_tmp_pixel(tmp, w, x + 1, y) -
        video_edge_tmp_pixel(tmp, w, x - 1, y + 1) +
        video_edge_tmp_pixel(tmp, w, x + 1, y + 1)
      let gy = -video_edge_tmp_pixel(tmp, w, x - 1, y - 1) +
        video_edge_tmp_pixel(tmp, w, x - 1, y + 1) -
        2 * video_edge_tmp_pixel(tmp, w, x, y - 1) +
        2 * video_edge_tmp_pixel(tmp, w, x, y + 1) -
        video_edge_tmp_pixel(tmp, w, x + 1, y - 1) +
        video_edge_tmp_pixel(tmp, w, x + 1, y + 1)
      gradients[y * w + x] = video_edge_abs(gx) + video_edge_abs(gy)
      directions[y * w + x] = video_edge_direction(gx, gy)
    }
  }
  for i in 0..<(w * h) {
    tmp[i] = (0 : Byte)
  }
  for y in 1..<(h - 1) {
    for x in 1..<(w - 1) {
      let value = gradients[y * w + x]
      let direction = directions[y * w + x]
      let keep = if direction == 0 {
        value > gradients[(y + 1) * w + x - 1] &&
        value > gradients[(y - 1) * w + x + 1]
      } else if direction == 1 {
        value > gradients[(y - 1) * w + x - 1] &&
        value > gradients[(y + 1) * w + x + 1]
      } else if direction == 2 {
        value > gradients[y * w + x - 1] &&
        value > gradients[y * w + x + 1]
      } else if direction == 3 {
        value > gradients[(y - 1) * w + x] &&
        value > gradients[(y + 1) * w + x]
      } else {
        false
      }
      if keep {
        tmp[y * w + x] = video_pixel_clip(value, 0, 255).to_byte()
      }
    }
  }
  for y in 0..<h {
    for x in 0..<w {
      let value = video_edge_tmp_pixel(tmp, w, x, y)
      let mut out_value = 0
      if value > high_u8 {
        out_value = value
      } else if (x == 0 ||
        x == w - 1 ||
        y == 0 ||
        y == h - 1) &&
        value > low_u8 {
        let has_high = (y > 0 &&
          x > 0 &&
          video_edge_tmp_pixel(tmp, w, x - 1, y - 1) > high_u8) ||
          (y > 0 && video_edge_tmp_pixel(tmp, w, x, y - 1) > high_u8) ||
          (y > 0 &&
          x < w - 1 &&
          video_edge_tmp_pixel(tmp, w, x + 1, y - 1) > high_u8) ||
          (x > 0 && video_edge_tmp_pixel(tmp, w, x - 1, y) > high_u8) ||
          (x < w - 1 && video_edge_tmp_pixel(tmp, w, x + 1, y) > high_u8) ||
          (y < h - 1 &&
          x > 0 &&
          video_edge_tmp_pixel(tmp, w, x - 1, y + 1) > high_u8) ||
          (y < h - 1 && video_edge_tmp_pixel(tmp, w, x, y + 1) > high_u8) ||
          (y < h - 1 &&
          x < w - 1 &&
          video_edge_tmp_pixel(tmp, w, x + 1, y + 1) > high_u8)
        if has_high {
          out_value = value
        }
      }
      let final_value = if colormix {
        (out_value +
          video_edge_source_pixel(src, src_offset, w, x, y)) >>
          1
      } else {
        out_value
      }
      video_pixel_write(dst, dst_offset + y * w + x, 1, false, final_value)
    }
  }
}

///|
fn video_pixel_edgedetect(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoEdgeDetectOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !options.high.is_finite() ||
    !options.low.is_finite() ||
    options.high < 0.0 ||
    options.high > 1.0 ||
    options.low < 0.0 ||
    options.low > 1.0 {
    raise VideoGeometryError("Invalid edgedetect options")
  }
  let valid = if options.colormix {
    match (info.model, layout) {
      (GrayModel, Packed(1)) => info.depth == 8 && !info.is_float
      (RgbModel, PlanarRgb(sample_bytes~, alpha~)) =>
        info.depth == 8 &&
        !info.is_float &&
        sample_bytes == 1 &&
        !alpha
      _ => false
    }
  } else {
    match (info.model, layout) {
      (GrayModel, Packed(1)) => info.depth == 8 && !info.is_float
      _ => false
    }
  }
  if !valid {
    raise VideoGeometryError("edgedetect does not support this pixel format")
  }
  let low_u8 = video_pixel_clip(
    video_pixel_c_int(options.low * 255.0 + 0.5),
    0,
    255,
  )
  let high_u8 = video_pixel_clip(
    video_pixel_c_int(options.high * 255.0 + 0.5),
    0,
    255,
  )
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let out = video_pixel_copy(frame)
  for p in 0..<spans.length() {
    let span = spans[p]
    if span.width != frame.width ||
      span.height != frame.height ||
      span.step != 1 {
      raise VideoGeometryError("edgedetect needs full-size 8-bit planes")
    }
    video_edge_process_plane(
      frame.data,
      span.offset,
      out,
      span.offset,
      frame.width,
      frame.height,
      low_u8,
      high_u8,
      options.colormix,
    )
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_unsharp_amount(value : Double) -> Int32 {
  video_pixel_c_int(
    Float::from_double(value).to_double() * 65536.0,
  )
}

///|
fn video_unsharp_plane(
  src : Bytes,
  out : FixedArray[Byte],
  span : VideoPlaneSpan,
  msize_x : Int32,
  msize_y : Int32,
  amount : Int32,
) -> Unit {
  if amount == 0 {
    return
  }
  let width = span.width
  let height = span.height
  let steps_x = msize_x / 2
  let steps_y = msize_y / 2
  let scalebits = (steps_x + steps_y) * 2
  let halfscale = 1 << (scalebits - 1)
  let halfscale_u = halfscale.reinterpret_as_uint()
  let sc : Array[FixedArray[UInt32]] = Array::makei(
    2 * steps_y,
    _ => FixedArray::make(width + 2 * steps_x, (0 : UInt32)),
  )
  for step in 0..<(height + 2 * steps_y) {
    let y = step - steps_y
    let src2_y = if y < 0 {
      0
    } else if y < height {
      y
    } else {
      height - 1
    }
    let src2_offset = span.offset + src2_y * width
    let sr = FixedArray::make(2 * steps_x, (0 : UInt32))
    for xstep in 0..<(width + 2 * steps_x) {
      let x = xstep - steps_x
      let source_x = if x <= 0 {
        0
      } else if x >= width {
        width - 1
      } else {
        x
      }
      let mut tmp1 = (src[src2_offset + source_x].to_int() & 0xFF).reinterpret_as_uint()
      let mut z = 0
      while z < steps_x * 2 {
        let tmp2 = sr[z] + tmp1
        sr[z] = tmp1
        tmp1 = sr[z + 1] + tmp2
        sr[z + 1] = tmp2
        z += 2
      }
      let col = x + steps_x
      z = 0
      while z < steps_y * 2 {
        let tmp2 = sc[z][col] + tmp1
        sc[z][col] = tmp1
        tmp1 = sc[z + 1][col] + tmp2
        sc[z + 1][col] = tmp2
        z += 2
      }
      if x >= steps_x && y >= steps_y {
        let r = y - steps_y
        let c = x - steps_x
        let src_pixel = src[span.offset + r * width + c].to_int() & 0xFF
        let avg = ((tmp1 + halfscale_u) >> scalebits).reinterpret_as_int()
        let res = src_pixel +
          (((src_pixel - avg) * amount) >> 16)
        video_pixel_write(
          out,
          span.offset + r * width + c,
          1,
          false,
          video_pixel_clip(res, 0, 255),
        )
      }
    }
  }
}

///|
fn video_pixel_unsharp(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoUnsharpOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let _ = video_draw_check_format(info, layout) catch {
    VideoGeometryError(_) =>
      raise VideoGeometryError("unsharp does not support this pixel format")
  }
  if options.luma_msize_x < 3 ||
    options.luma_msize_x > 63 ||
    options.luma_msize_y < 3 ||
    options.luma_msize_y > 63 ||
    options.chroma_msize_x < 3 ||
    options.chroma_msize_x > 63 ||
    options.chroma_msize_y < 3 ||
    options.chroma_msize_y > 63 ||
    (options.luma_msize_x & 1) == 0 ||
    (options.luma_msize_y & 1) == 0 ||
    (options.chroma_msize_x & 1) == 0 ||
    (options.chroma_msize_y & 1) == 0 ||
    !options.luma_amount.is_finite() ||
    options.luma_amount < -2.0 ||
    options.luma_amount > 5.0 ||
    !options.chroma_amount.is_finite() ||
    options.chroma_amount < -2.0 ||
    options.chroma_amount > 5.0 {
    raise VideoGeometryError("Invalid unsharp options")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let out = video_pixel_copy(frame)
  let luma_amount = video_unsharp_amount(options.luma_amount)
  let chroma_amount = video_unsharp_amount(options.chroma_amount)
  for p in 0..<3 {
    let is_luma = p == 0
    let msize_x = if is_luma {
      options.luma_msize_x
    } else {
      options.chroma_msize_x
    }
    let msize_y = if is_luma {
      options.luma_msize_y
    } else {
      options.chroma_msize_y
    }
    let amount = if is_luma { luma_amount } else { chroma_amount }
    video_unsharp_plane(
      frame.data,
      out,
      spans[p],
      msize_x,
      msize_y,
      amount,
    )
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
