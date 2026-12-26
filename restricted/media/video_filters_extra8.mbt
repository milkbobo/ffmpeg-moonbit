// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_pixelize.c, libavfilter/vf_exposure.c and
// libavfilter/vf_geq.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2022 Paul B Mahol
// Copyright (c) 2021 Paul B Mahol
// Copyright (C) 2006 Michael Niedermayer <michaelni@gmx.at>
// Copyright (C) 2012 Clément Bœsch <u pkh me>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `pixelize` options: block size, mode (0 average, 1 minimum, 2 maximum)
/// and plane mask.
pub(all) struct VideoPixelizeOptions {
  width : Int32
  height : Int32
  mode : Int32
  planes : Int32
}

///|
/// `exposure` options: exposure and black level correction.
pub(all) struct VideoExposureOptions {
  exposure : Double
  black : Double
}

///|
/// `geq` options: per-plane expression strings and interpolation mode
/// (0 nearest, 1 bilinear).
pub(all) struct VideoGeqOptions {
  lum : String?
  cb : String?
  cr : String?
  alpha : String?
  red : String?
  green : String?
  blue : String?
  interpolation : Int32
}

///|
fn video_extra8_plane_offset(
  span : VideoPlaneSpan,
  row : Int32,
  col : Int32,
) -> Int32 {
  span.offset + (row * span.width + col) * span.step
}

///|
fn video_extra8_read_f32(data : FixedArray[Byte], offset : Int32) -> Float {
  let b0 = data[offset].to_int() & 0xFF
  let b1 = data[offset + 1].to_int() & 0xFF
  let b2 = data[offset + 2].to_int() & 0xFF
  let b3 = data[offset + 3].to_int() & 0xFF
  let bits = (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)).reinterpret_as_uint()
  Float::reinterpret_from_uint(bits)
}

///|
fn video_extra8_write_f32(
  data : FixedArray[Byte],
  offset : Int32,
  value : Float,
) -> Unit {
  let bits = value.reinterpret_as_uint().reinterpret_as_int()
  data[offset] = (bits & 0xFF).to_byte()
  data[offset + 1] = ((bits >> 8) & 0xFF).to_byte()
  data[offset + 2] = ((bits >> 16) & 0xFF).to_byte()
  data[offset + 3] = ((bits >> 24) & 0xFF).to_byte()
}

///|
fn video_extra8_clipd(value : Double, low : Double, high : Double) -> Double {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
fn video_extra8_sampling(width_shift : Int32, height_shift : Int32) -> Int32 {
  if width_shift == 1 && height_shift == 1 {
    420
  } else if width_shift == 1 && height_shift == 0 {
    422
  } else if width_shift == 0 && height_shift == 0 {
    444
  } else if width_shift == 2 && height_shift == 0 {
    411
  } else if width_shift == 2 && height_shift == 2 {
    410
  } else if width_shift == 0 && height_shift == 1 {
    440
  } else {
    0
  }
}

///|
fn video_extra8_pixelize_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    Packed(_) =>
      info.model is GrayModel &&
      !info.alpha &&
      (info.depth == 8 ||
      info.depth == 9 ||
      info.depth == 10 ||
      info.depth == 12 ||
      info.depth == 14 ||
      info.depth == 16)
    PlanarYuv(
      sample_bytes~,
      chroma_w_shift~,
      chroma_h_shift~,
      alpha~,
    ) => {
      let sampling = video_extra8_sampling(chroma_w_shift, chroma_h_shift)
      let allowed = if info.depth == 8 {
        if info.full_range {
          !info.alpha &&
          (sampling == 420 ||
          sampling == 422 ||
          sampling == 440 ||
          sampling == 444 ||
          sampling == 411)
        } else if info.alpha {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          sampling == 410 ||
          sampling == 411 ||
          sampling == 420 ||
          sampling == 422 ||
          sampling == 440 ||
          sampling == 444
        }
      } else if info.depth == 9 {
        !info.full_range && (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 10 {
        !info.full_range &&
        (sampling == 420 ||
        sampling == 422 ||
        sampling == 444 ||
        (!info.alpha && sampling == 440))
      } else if info.depth == 12 {
        !info.full_range &&
        (sampling == 420 ||
        sampling == 422 ||
        sampling == 444 ||
        (!info.alpha && sampling == 440)) &&
        (!info.alpha || sampling == 422 || sampling == 444)
      } else if info.depth == 14 {
        !info.full_range &&
        !info.alpha &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 16 {
        !info.full_range &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else {
        false
      }
      info.model is YuvModel &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha &&
      allowed
    }
    PlanarRgb(sample_bytes~, alpha~) => {
      let depth_ok = if alpha {
        info.depth == 8 ||
        info.depth == 10 ||
        info.depth == 12 ||
        info.depth == 16
      } else {
        info.depth == 8 ||
        info.depth == 9 ||
        info.depth == 10 ||
        info.depth == 12 ||
        info.depth == 14 ||
        info.depth == 16
      }
      info.model is RgbModel &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha &&
      depth_ok
    }
    _ => false
  }
}

///|
fn video_pixel_pixelize(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoPixelizeOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra8_pixelize_compatible(layout, info) {
    raise VideoGeometryError("pixelize does not support this pixel format")
  }
  let (hsub, vsub) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (chroma_w_shift, chroma_h_shift)
    _ => (0, 0)
  }
  let chroma_w = options.width >> hsub
  let width_chroma = if chroma_w > 1 { chroma_w } else { 1 }
  let width_full = width_chroma << hsub
  let chroma_h = options.height >> vsub
  let height_chroma = if chroma_h > 1 { chroma_h } else { 1 }
  let height_full = height_chroma << vsub
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  for p in 0..<spans.length() {
    if ((1 << p) & options.planes) == 0 {
      continue
    }
    let span = spans[p]
    let block_w = if p == 1 || p == 2 {
      width_chroma
    } else {
      width_full
    }
    let block_h = if p == 1 || p == 2 {
      height_chroma
    } else {
      height_full
    }
    let blocks_x = (span.width + block_w - 1) / block_w
    let blocks_y = (span.height + block_h - 1) / block_h
    for by in 0..<blocks_y {
      let y0 = by * block_h
      let bh = (span.height - y0).min(block_h)
      for bx in 0..<blocks_x {
        let x0 = bx * block_w
        let bw = (span.width - x0).min(block_w)
        let first = video_pixel_read(
          src,
          video_extra8_plane_offset(span, y0, x0),
          bytes,
          false,
        )
        let fill = if options.mode == 0 {
          let mut sum : Int64 = 0
          for y in y0..<(y0 + bh) {
            for x in x0..<(x0 + bw) {
              sum += video_pixel_read(
                src,
                video_extra8_plane_offset(span, y, x),
                bytes,
                false,
              ).to_int64()
            }
          }
          (sum / (bw * bh).to_int64()).to_int()
        } else if options.mode == 1 {
          let mut result = first
          for y in y0..<(y0 + bh) {
            for x in x0..<(x0 + bw) {
              let value = video_pixel_read(
                src,
                video_extra8_plane_offset(span, y, x),
                bytes,
                false,
              )
              if value < result {
                result = value
              }
            }
          }
          result
        } else {
          let mut result = first
          for y in y0..<(y0 + bh) {
            for x in x0..<(x0 + bw) {
              let value = video_pixel_read(
                src,
                video_extra8_plane_offset(span, y, x),
                bytes,
                false,
              )
              if value > result {
                result = value
              }
            }
          }
          result
        }
        for y in y0..<(y0 + bh) {
          for x in x0..<(x0 + bw) {
            video_pixel_write(
              out,
              video_extra8_plane_offset(span, y, x),
              bytes,
              false,
              fill,
            )
          }
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra8_exposure_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  match layout {
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      info.is_float &&
      !info.big_endian &&
      info.depth == 32 &&
      sample_bytes == 4 &&
      alpha == info.alpha
    _ => false
  }
}

///|
fn video_pixel_exposure(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoExposureOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra8_exposure_compatible(layout, info) {
    raise VideoGeometryError("exposure does not support this pixel format")
  }
  let exposure = Float::from_double(options.exposure)
  let black = Float::from_double(options.black)
  let mut diff = av_exp2f(-exposure) - black
  if diff < 0.0F {
    diff = -diff
  }
  if !(diff > 0.0F) {
    diff = 1.0F / 1024.0F
  }
  let scale = 1.0F / diff
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<3 {
    let span = spans[p]
    let count = span.width * span.height
    for i in 0..<count {
      let at = span.offset + i * span.step
      let value = video_extra8_read_f32(src, at)
      video_extra8_write_f32(out, at, (value - black) * scale)
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
let video_extra8_geq_var_names : Array[String] = [
  "X", "Y", "W", "H", "N", "SW", "SH", "T",
]

///|
let video_extra8_geq_func2_yuv : Array[String] = [
  "lum", "cb", "cr", "alpha", "p", "lumsum", "cbsum", "crsum", "alphasum", "psum",
]

///|
let video_extra8_geq_func2_rgb : Array[String] = [
  "g", "b", "r", "alpha", "p", "gsum", "bsum", "rsum", "alphasum", "psum",
]

///|
fn video_extra8_geq_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
  is_rgb : Bool,
) -> Bool {
  if info.big_endian {
    return false
  }
  if is_rgb {
    match layout {
      PlanarRgb(sample_bytes~, alpha~) => {
        let depth_ok = if info.is_float {
          info.depth == 32
        } else if alpha {
          info.depth == 8 ||
          info.depth == 10 ||
          info.depth == 12 ||
          info.depth == 16
        } else {
          info.depth == 8 ||
          info.depth == 9 ||
          info.depth == 10 ||
          info.depth == 12 ||
          info.depth == 14 ||
          info.depth == 16
        }
        info.model is RgbModel &&
        sample_bytes == info.component_bytes &&
        alpha == info.alpha &&
        depth_ok
      }
      _ => false
    }
  } else {
    match layout {
      Packed(_) =>
        info.model is GrayModel &&
        !info.alpha &&
        ((info.is_float && info.depth == 32) ||
        (!info.is_float &&
        (info.depth == 8 ||
        info.depth == 9 ||
        info.depth == 10 ||
        info.depth == 12 ||
        info.depth == 14 ||
        info.depth == 16)))
      PlanarYuv(
        sample_bytes~,
        chroma_w_shift~,
        chroma_h_shift~,
        alpha~,
      ) => {
        let sampling = video_extra8_sampling(chroma_w_shift, chroma_h_shift)
        let allowed = if info.depth == 8 {
          if info.alpha {
            sampling == 420 || sampling == 422 || sampling == 444
          } else {
            sampling == 444 ||
            sampling == 422 ||
            sampling == 420 ||
            sampling == 411 ||
            sampling == 410 ||
            sampling == 440
          }
        } else if info.depth == 9 || info.depth == 10 {
          (sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          (!info.alpha && sampling == 440))
        } else if info.depth == 12 || info.depth == 14 {
          !info.alpha &&
          (sampling == 420 || sampling == 422 || sampling == 444)
        } else if info.depth == 16 {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          false
        }
        info.model is YuvModel &&
        !info.is_float &&
        !info.full_range &&
        sample_bytes == info.component_bytes &&
        alpha == info.alpha &&
        allowed
      }
      _ => false
    }
  }
}

///|
fn video_extra8_geq_parse_expr(
  text : String,
  is_rgb : Bool,
) -> AvExpr raise VideoGeometryError {
  let funcs = if is_rgb {
    video_extra8_geq_func2_rgb
  } else {
    video_extra8_geq_func2_yuv
  }
  match
    av_expr_parse(
      text,
      const_names=video_extra8_geq_var_names,
      func2_names=funcs,
    ) {
    Ok(expr) => expr
    Err(message) => raise VideoGeometryError("geq: \{message}")
  }
}

///|
fn video_extra8_geq_uses_sum(text : String) -> Bool {
  text.contains("sum")
}

///|
fn video_extra8_geq_read_at(
  src : FixedArray[Byte],
  span : VideoPlaneSpan,
  info : VideoPixelInfo,
  row : Int32,
  col : Int32,
) -> Double {
  let offset = video_extra8_plane_offset(span, row, col)
  if info.is_float {
    video_extra8_read_f32(src, offset).to_double()
  } else {
    video_pixel_read(src, offset, info.component_bytes, false).to_double()
  }
}

///|
fn video_extra8_geq_getpix(
  src : FixedArray[Byte],
  spans : Array[VideoPlaneSpan],
  info : VideoPixelInfo,
  interpolation : Int32,
  plane : Int32,
  x : Double,
  y : Double,
) -> Double {
  if plane < 0 || plane >= spans.length() {
    return 0.0
  }
  let span = spans[plane]
  let w = span.width
  let h = span.height
  if interpolation == 1 {
    let cx = video_extra8_clipd(x, 0.0, (w - 1).to_double())
    let cy = video_extra8_clipd(y, 0.0, (h - 1).to_double())
    let xi = video_pixel_trunc(cx)
    let yi = video_pixel_trunc(cy)
    let fx = cx - xi.to_double()
    let fy = cy - yi.to_double()
    let xn = (xi + 1).min(w - 1)
    let yn = (yi + 1).min(h - 1)
    let v00 = video_extra8_geq_read_at(src, span, info, yi, xi)
    let v10 = video_extra8_geq_read_at(src, span, info, yi, xn)
    let v01 = video_extra8_geq_read_at(src, span, info, yn, xi)
    let v11 = video_extra8_geq_read_at(src, span, info, yn, xn)
    (1.0 - fy) * ((1.0 - fx) * v00 + fx * v10) +
    fy * ((1.0 - fx) * v01 + fx * v11)
  } else {
    let xi = video_pixel_trunc(
      video_extra8_clipd(x, 0.0, (w - 1).to_double()),
    )
    let yi = video_pixel_trunc(
      video_extra8_clipd(y, 0.0, (h - 1).to_double()),
    )
    video_extra8_geq_read_at(src, span, info, yi, xi)
  }
}

///|
fn video_extra8_geq_integrate_internal(
  sums : Array[FixedArray[Double]],
  plane : Int32,
  w : Int32,
  h : Int32,
  x : Int32,
  y : Int32,
) -> Double {
  if x > w - 1 {
    let boundary = video_extra8_geq_integrate_internal(
      sums,
      plane,
      w,
      h,
      w - 1,
      y,
    )
    return 2.0 * boundary -
      video_extra8_geq_integrate_internal(
        sums,
        plane,
        w,
        h,
        2 * (w - 1) - x,
        y,
      )
  } else if y > h - 1 {
    let boundary = video_extra8_geq_integrate_internal(
      sums,
      plane,
      w,
      h,
      x,
      h - 1,
    )
    return 2.0 * boundary -
      video_extra8_geq_integrate_internal(
        sums,
        plane,
        w,
        h,
        x,
        2 * (h - 1) - y,
      )
  } else if x < 0 {
    if x == -1 {
      return 0.0
    }
    return -video_extra8_geq_integrate_internal(
      sums,
      plane,
      w,
      h,
      -x - 2,
      y,
    )
  } else if y < 0 {
    if y == -1 {
      return 0.0
    }
    return -video_extra8_geq_integrate_internal(
      sums,
      plane,
      w,
      h,
      x,
      -y - 2,
    )
  } else {
    sums[plane][x + y * w]
  }
}

///|
fn video_extra8_geq_getpix_integrate(
  sums : Array[FixedArray[Double]],
  spans : Array[VideoPlaneSpan],
  plane : Int32,
  x : Double,
  y : Double,
) -> Double {
  if plane < 0 || plane >= spans.length() || sums[plane].length() == 0 {
    return 0.0
  }
  let w = spans[plane].width
  let h = spans[plane].height
  let xi = video_filter_llrint(
    video_extra8_clipd(x, -w.to_double(), 2.0 * w.to_double()),
  ).to_int()
  let yi = video_filter_llrint(
    video_extra8_clipd(y, -h.to_double(), 2.0 * h.to_double()),
  ).to_int()
  video_extra8_geq_integrate_internal(sums, plane, w, h, xi, yi)
}

///|
fn video_pixel_geq(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoGeqOptions,
  state : VideoFrameFilterState,
) -> TransformedVideoFrame raise VideoGeometryError {
  let is_rgb = options.lum is None
  if !video_extra8_geq_compatible(layout, info, is_rgb) {
    raise VideoGeometryError("geq does not support this pixel format")
  }
  let mut cb = options.cb
  let mut cr = options.cr
  if cb is None {
    if cr is None {
      cb = options.lum
      cr = options.lum
    } else {
      cb = cr
    }
  } else if cr is None {
    cr = cb
  }
  let alpha = match options.alpha {
    Some(value) => value
    None =>
      if info.depth == 32 {
        "1.000000"
      } else {
        "\{(1 << info.depth) - 1}"
      }
  }
  let green = match options.green {
    Some(value) => value
    None => "g(X,Y)"
  }
  let blue = match options.blue {
    Some(value) => value
    None => "b(X,Y)"
  }
  let red = match options.red {
    Some(value) => value
    None => "r(X,Y)"
  }
  let lum = match options.lum {
    Some(value) => value
    None => "0"
  }
  let cb_text = match cb {
    Some(value) => value
    None => "0"
  }
  let cr_text = match cr {
    Some(value) => value
    None => "0"
  }
  let plane_exprs : Array[String] = if is_rgb {
    [green, blue, red, alpha]
  } else {
    [lum, cb_text, cr_text, alpha]
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let exprs : Array[AvExpr] = []
  let mut needs_sums = false
  for p in 0..<spans.length() {
    let text = plane_exprs[p]
    if video_extra8_geq_uses_sum(text) {
      needs_sums = true
    }
    exprs.push(video_extra8_geq_parse_expr(text, is_rgb))
  }
  let sums = Array::makei(4, _ => FixedArray::make(0, 0.0))
  if needs_sums {
    for p in 0..<spans.length() {
      let span = spans[p]
      let w = span.width
      let h = span.height
      let table = FixedArray::make(w * h, 0.0)
      for y in 0..<h {
        let mut linesum = 0.0
        for x in 0..<w {
          linesum += video_extra8_geq_read_at(src, span, info, y, x)
          table[x + y * w] = linesum
        }
        if y > 0 {
          for x in 0..<w {
            table[x + y * w] += table[x + (y - 1) * w]
          }
        }
      }
      sums[p] = table
    }
  }
  let bytes = info.component_bytes
  for p in 0..<spans.length() {
    let span = spans[p]
    let w = span.width
    let h = span.height
    let expr = exprs[p]
    let current_plane = p
    let values = Array::make(8, 0.0)
    values[2] = w.to_double()
    values[3] = h.to_double()
    values[4] = state.frame_index.to_double()
    values[5] = w.to_double() / frame.width.to_double()
    values[6] = h.to_double() / frame.height.to_double()
    values[7] = state.frame_time
    let func2 : (Int32, Double, Double) -> Double = fn(index, x, y) {
      if index <= 3 {
        video_extra8_geq_getpix(
          src,
          spans,
          info,
          options.interpolation,
          index,
          x,
          y,
        )
      } else if index == 4 {
        video_extra8_geq_getpix(
          src,
          spans,
          info,
          options.interpolation,
          current_plane,
          x,
          y,
        )
      } else if index <= 8 {
        video_extra8_geq_getpix_integrate(sums, spans, index - 5, x, y)
      } else {
        video_extra8_geq_getpix_integrate(
          sums,
          spans,
          current_plane,
          x,
          y,
        )
      }
    }
    for y in 0..<h {
      values[1] = y.to_double()
      for x in 0..<w {
        values[0] = x.to_double()
        let result = expr.eval(values, func2=func2)
        let at = video_extra8_plane_offset(span, y, x)
        if info.is_float {
          video_extra8_write_f32(out, at, Float::from_double(result))
        } else {
          video_pixel_write(
            out,
            at,
            bytes,
            false,
            video_pixel_trunc(result),
          )
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
