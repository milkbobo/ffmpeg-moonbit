// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_swaprect.c, libavfilter/vf_shuffleplanes.c and
// libavfilter/vf_guided.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2015 Paul B. Mahol
// Copyright (c) 2021 Xuewei Meng
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `swaprect` options: rectangle geometry expressions.
pub(all) struct VideoSwapRectOptions {
  w : String
  h : String
  x1 : String
  y1 : String
  x2 : String
  y2 : String
}

///|
/// `shuffleplanes` options: output plane to input plane mapping.
pub(all) struct VideoShufflePlanesOptions {
  map0 : Int32
  map1 : Int32
  map2 : Int32
  map3 : Int32
}

///|
/// `guided` options: radius, epsilon, mode, subsampling, guidance and planes.
pub(all) struct VideoGuidedOptions {
  radius : Int32
  eps : Double
  mode : Int32
  sub : Int32
  guidance : Int32
  planes : Int32
}

///|
fn video_extra12_swaprect_validate_expr(
  source : String,
  option : String,
) -> Unit raise VideoGeometryError {
  match
    av_expr_parse(
      source,
      const_names=["w", "h", "a", "n", "t", "sar", "dar"],
    ) {
    Ok(_) => ()
    Err(message) =>
      raise VideoGeometryError(
        "Error when evaluating the \{option} expression '\{source}': \{message}",
      )
  }
}

///|
fn video_extra12_swaprect_eval(
  source : String,
  option : String,
  vars : Array[Double],
) -> Int32 raise VideoGeometryError {
  let expr = match
    av_expr_parse(
      source,
      const_names=["w", "h", "a", "n", "t", "sar", "dar"],
    ) {
    Ok(expr) => expr
    Err(message) =>
      raise VideoGeometryError(
        "Error when evaluating the \{option} expression '\{source}': \{message}",
      )
  }
  let value = expr.eval(vars)
  if !value.is_finite() {
    raise VideoGeometryError(
      "Rectangle expression result is not representable as an integer.",
    )
  }
  let truncated = if value < 0.0 {
    -((-value).floor())
  } else {
    value.floor()
  }
  if truncated < -2147483648.0 || truncated > 2147483647.0 {
    raise VideoGeometryError(
      "Rectangle expression result is not representable as an integer.",
    )
  }
  video_pixel_trunc(truncated)
}

///|
fn video_extra12_copy_rect_row(
  data : FixedArray[Byte],
  src_off : Int32,
  dst_off : Int32,
  len : Int32,
) -> Unit {
  let src_copy = FixedArray::make(len, (0 : Byte))
  let dst_copy = FixedArray::make(len, (0 : Byte))
  for i in 0..<len {
    src_copy[i] = data[src_off + i]
    dst_copy[i] = data[dst_off + i]
  }
  for i in 0..<len {
    data[src_off + i] = dst_copy[i]
  }
  for i in 0..<len {
    data[dst_off + i] = src_copy[i]
  }
}

///|
fn video_extra12_ceil_shift(value : Int32, shift : Int32) -> Int32 {
  if shift == 0 {
    value
  } else {
    ((value - 1) >> shift) + 1
  }
}

///|
fn video_pixel_swaprect(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoSwapRectOptions,
  state : VideoFrameFilterState,
) -> TransformedVideoFrame raise VideoGeometryError {
  if layout is Indexed {
    raise VideoGeometryError("swaprect does not support this pixel format")
  }
  let bytes = match layout {
    Packed(step) => step
    PlanarYuv(sample_bytes~, ..) => sample_bytes
    PlanarRgb(sample_bytes~, ..) => sample_bytes
    _ => info.component_bytes
  }
  let width = frame.width
  let height = frame.height
  let vars : Array[Double] = Array::make(7, 0.0)
  vars[0] = width.to_double()
  vars[1] = height.to_double()
  let a = (Float::from_int(width) / Float::from_int(height)).to_double()
  vars[2] = a
  vars[3] = state.frame_index.to_double()
  vars[4] = state.frame_time
  vars[5] = 1.0
  vars[6] = a * 1.0
  let mut w = video_extra12_swaprect_eval(options.w, "w", vars)
  let mut h = video_extra12_swaprect_eval(options.h, "h", vars)
  let mut x1 = video_extra12_swaprect_eval(options.x1, "x1", vars)
  let mut y1 = video_extra12_swaprect_eval(options.y1, "y1", vars)
  let mut x2 = video_extra12_swaprect_eval(options.x2, "x2", vars)
  let mut y2 = video_extra12_swaprect_eval(options.y2, "y2", vars)
  if w <= 0 || h <= 0 {
    raise VideoGeometryError("Rectangle dimensions must be positive.")
  }
  x1 = video_pixel_clip(x1, 0, width - 1)
  y1 = video_pixel_clip(y1, 0, height - 1)
  x2 = video_pixel_clip(x2, 0, width - 1)
  y2 = video_pixel_clip(y2, 0, height - 1)
  let orig_w = w
  let orig_h = h
  w = video_pixel_clip(w, 0, width - x1) 
  w = w.min(width - x2)
  h = video_pixel_clip(h, 0, height - y1)
  h = h.min(height - y2)
  let (cw, ch) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) => (
      chroma_w_shift,
      chroma_h_shift,
    )
    _ => (0, 0)
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let out = video_pixel_copy(frame)
  for p in 0..<spans.length() {
    let chroma = p == 1 || p == 2
    let aw = if chroma { video_extra12_ceil_shift(orig_w, cw) } else { orig_w }
    let ah = if chroma { video_extra12_ceil_shift(orig_h, ch) } else { orig_h }
    let pw = if chroma { video_extra12_ceil_shift(w, cw) } else { w }
    let ph = if chroma { video_extra12_ceil_shift(h, ch) } else { h }
    if ph == ah && pw == aw {
      let px1 = if chroma { x1 >> cw } else { x1 }
      let py1 = if chroma { y1 >> ch } else { y1 }
      let px2 = if chroma { x2 >> cw } else { x2 }
      let py2 = if chroma { y2 >> ch } else { y2 }
      let span = spans[p]
      let row_bytes = span.width * span.step
      let len = pw * span.step
      for dy in 0..<ph {
        let src_row = span.offset +
          (py1 + dy) * row_bytes +
          px1 * span.step
        let dst_row = span.offset +
          (py2 + dy) * row_bytes +
          px2 * span.step
        video_extra12_copy_rect_row(out, src_row, dst_row, len)
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra12_shuffle_map(
  options : VideoShufflePlanesOptions,
  index : Int32,
) -> Int32 {
  match index {
    0 => options.map0
    1 => options.map1
    2 => options.map2
    _ => options.map3
  }
}

///|
fn video_pixel_shuffleplanes(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoShufflePlanesOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if layout is Indexed {
    raise VideoGeometryError("shuffleplanes does not support this pixel format")
  }
  let (cw, ch) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) => (
      chroma_w_shift,
      chroma_h_shift,
    )
    _ => (0, 0)
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let planes_count = spans.length()
  for i in 0..<4 {
    let mapped = video_extra12_shuffle_map(options, i)
    if mapped < 0 || mapped >= planes_count {
      raise VideoGeometryError(
        "shuffleplanes does not support this pixel format",
      )
    }
    if (cw != 0 || ch != 0) &&
      ((i == 1 || i == 2) != (mapped == 1 || mapped == 2)) {
      raise VideoGeometryError(
        "shuffleplanes does not support this pixel format",
      )
    }
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  for p in 0..<planes_count {
    let mapped = video_extra12_shuffle_map(options, p)
    let dst_span = spans[p]
    let src_span = spans[mapped]
    let dst_size = dst_span.width * dst_span.height * dst_span.step
    let src_size = src_span.width * src_span.height * src_span.step
    if src_size != dst_size {
      raise VideoGeometryError(
        "shuffleplanes source and destination planes have different sizes",
      )
    }
    for i in 0..<dst_size {
      out[dst_span.offset + i] = src[src_span.offset + i]
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra12_box_blur(
  src : FixedArray[Float],
  dst : FixedArray[Float],
  w : Int32,
  h : Int32,
  radius : Int32,
) -> Unit {
  let box = 2 * radius + 1
  let num_pix = Float::from_int(box * box)
  for i in 0..<h {
    for j in 0..<w {
      let mut temp = 0.0F
      for ri in 0..<box {
        let row = i + ri - radius
        let x = if row < 0 {
          0
        } else if row >= h {
          h - 1
        } else {
          row
        }
        for ci in 0..<box {
          let col = j + ci - radius
          let y = if col < 0 {
            0
          } else if col >= w {
            w - 1
          } else {
            col
          }
          temp = temp + src[x * w + y]
        }
      }
      dst[i * w + j] = temp / num_pix
    }
  }
}

///|
fn video_pixel_guided(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoGuidedOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if options.guidance != 0 {
    raise VideoGeometryError(
      "guided guidance=on requires a second input and is not supported",
    )
  }
  if !video_extra11_format_compatible(layout, info, false) {
    raise VideoGeometryError("guided does not support this pixel format")
  }
  let mut radius = options.radius
  let mut sub = options.sub
  if options.mode == 0 {
    sub = 1
  } else if radius >= sub {
    radius = radius / sub
  } else {
    radius = 1
  }
  let eps = Float::from_double(options.eps)
  let depth = info.depth
  let maxval = Float::from_int((1 << depth) - 1)
  let bytes = info.component_bytes
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    if ((1 << p) & options.planes) == 0 {
      continue
    }
    let span = spans[p]
    let width = span.width
    let height = span.height
    let w = if width % sub == 0 { width / sub } else { width / sub + 1 }
    let h = if height % sub == 0 { height / sub } else { height / sub + 1 }
    let count = w * h
    let i_buf = FixedArray::make(count, 0.0F)
    let ii_buf = FixedArray::make(count, 0.0F)
    let p_buf = FixedArray::make(count, 0.0F)
    let ip_buf = FixedArray::make(count, 0.0F)
    let mean_i = FixedArray::make(count, 0.0F)
    let mean_ii = FixedArray::make(count, 0.0F)
    let mean_p = FixedArray::make(count, 0.0F)
    let mean_ip = FixedArray::make(count, 0.0F)
    let a_buf = FixedArray::make(count, 0.0F)
    let b_buf = FixedArray::make(count, 0.0F)
    let mean_a = FixedArray::make(count, 0.0F)
    let mean_b = FixedArray::make(count, 0.0F)
    for i in 0..<h {
      for j in 0..<w {
        let idx = i * w + j
        let sample = span.offset +
          ((i * sub) * width + j * sub) * span.step
        let value = Float::from_int(
          video_pixel_read(src, sample, bytes, false),
        ) / maxval
        i_buf[idx] = value
        ii_buf[idx] = value * value
        p_buf[idx] = value
        ip_buf[idx] = value * value
      }
    }
    video_extra12_box_blur(i_buf, mean_i, w, h, radius)
    video_extra12_box_blur(ii_buf, mean_ii, w, h, radius)
    video_extra12_box_blur(p_buf, mean_p, w, h, radius)
    video_extra12_box_blur(ip_buf, mean_ip, w, h, radius)
    for idx in 0..<count {
      let var_i = mean_ii[idx] - mean_i[idx] * mean_i[idx]
      let cov_ip = mean_ip[idx] - mean_i[idx] * mean_p[idx]
      let a = cov_ip / (var_i + eps)
      a_buf[idx] = a
      b_buf[idx] = mean_p[idx] - a * mean_i[idx]
    }
    video_extra12_box_blur(a_buf, mean_a, w, h, radius)
    video_extra12_box_blur(b_buf, mean_b, w, h, radius)
    for i in 0..<height {
      for j in 0..<width {
        let x = (i / sub) * w + (j / sub)
        let at = span.offset + (i * width + j) * span.step
        let value = Float::from_int(
          video_pixel_read(src, at, bytes, false),
        )
        let result = mean_a[x] * value + mean_b[x] * maxval
        video_pixel_write(
          out,
          at,
          bytes,
          false,
          video_pixel_trunc(result.to_double()),
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
