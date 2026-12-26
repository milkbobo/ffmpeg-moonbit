// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_bilateral.c, libavfilter/vf_fillborders.c and
// libavfilter/vf_lenscorrection.c (using color conversion macros from
// libavutil/colorspace.h).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2017 Ming Yang
// Copyright (c) 2019 Paul B Mahol
// Copyright (c) 2017 Paul B Mahol
// Copyright (C) 2007 Richard Spindler (author of frei0r plugin from which this was derived)
// Copyright (C) 2014 Daniel Oberhoff
//
// vf_bilateral.c is distributed under the MIT license:
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//
// vf_fillborders.c and vf_lenscorrection.c are LGPL-2.1-or-later; this port
// keeps the same license. Distributed WITHOUT ANY WARRANTY, including the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `bilateral` options: spatial/range sigmas and plane mask.
pub(all) struct VideoBilateralOptions {
  sigma_s : Double
  sigma_r : Double
  planes : Int32
}

///|
/// `fillborders` options: borders, mode and fixed/fade color.
pub(all) struct VideoFillBordersOptions {
  left : Int32
  right : Int32
  top : Int32
  bottom : Int32
  mode : Int32
  red : Int32
  green : Int32
  blue : Int32
  alpha : Int32
}

///|
/// `lenscorrection` options: relative center, distortion coefficients,
/// interpolation flag and fill color.
pub(all) struct VideoLensCorrectionOptions {
  cx : Double
  cy : Double
  k1 : Double
  k2 : Double
  interpolation : Int32
  red : Int32
  green : Int32
  blue : Int32
  alpha : Int32
}

///|
fn video_extra11_fix(value : Double) -> Int32 {
  video_pixel_trunc(value * 1024.0 + 0.5)
}

///|
fn video_extra11_rgb_to_yuv_ccir(
  red : Int32,
  green : Int32,
  blue : Int32,
) -> FixedArray[Int32] {
  let y = (
    video_extra11_fix(0.29900 * 219.0 / 255.0) * red +
    video_extra11_fix(0.58700 * 219.0 / 255.0) * green +
    video_extra11_fix(0.11400 * 219.0 / 255.0) * blue +
    16896
  ) >> 10
  let u = ((
    -video_extra11_fix(0.16874 * 224.0 / 255.0) * red -
    video_extra11_fix(0.33126 * 224.0 / 255.0) * green +
    video_extra11_fix(0.50000 * 224.0 / 255.0) * blue +
    511
  ) >> 10) + 128
  let v = ((
    video_extra11_fix(0.50000 * 224.0 / 255.0) * red -
    video_extra11_fix(0.41869 * 224.0 / 255.0) * green -
    video_extra11_fix(0.08131 * 224.0 / 255.0) * blue +
    511
  ) >> 10) + 128
  FixedArray::from_array([y, u, v])
}

///|
fn video_extra11_rgb_to_yuv_bt709(
  red : Int32,
  green : Int32,
  blue : Int32,
) -> FixedArray[Int32] {
  let y = (
    video_extra11_fix(0.21260 * 219.0 / 255.0) * red +
    video_extra11_fix(0.71520 * 219.0 / 255.0) * green +
    video_extra11_fix(0.07220 * 219.0 / 255.0) * blue +
    16896
  ) >> 10
  let u = ((
    -video_extra11_fix(0.11457 * 224.0 / 255.0) * red -
    video_extra11_fix(0.38543 * 224.0 / 255.0) * green +
    video_extra11_fix(0.50000 * 224.0 / 255.0) * blue +
    511
  ) >> 10) + 128
  let v = ((
    video_extra11_fix(0.50000 * 224.0 / 255.0) * red -
    video_extra11_fix(0.45415 * 224.0 / 255.0) * green -
    video_extra11_fix(0.04585 * 224.0 / 255.0) * blue +
    511
  ) >> 10) + 128
  FixedArray::from_array([y, u, v])
}

///|
fn video_extra11_format_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
  allow_alpha_12 : Bool,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  if !(info.depth == 8 ||
    info.depth == 9 ||
    info.depth == 10 ||
    info.depth == 12 ||
    info.depth == 14 ||
    info.depth == 16) {
    return false
  }
  match layout {
    Packed(_) => info.model is GrayModel && !info.alpha
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      if !(info.model is YuvModel) ||
        sample_bytes != info.component_bytes ||
        alpha != info.alpha {
        return false
      }
      let sampling = video_extra8_sampling(chroma_w_shift, chroma_h_shift)
      if info.full_range {
        !info.alpha &&
          info.depth == 8 &&
          (sampling == 411 ||
          sampling == 420 ||
          sampling == 422 ||
          sampling == 440 ||
          sampling == 444)
      } else if info.alpha {
        match info.depth {
          8 | 9 | 10 | 16 =>
            sampling == 420 || sampling == 422 || sampling == 444
          12 => allow_alpha_12 && (sampling == 422 || sampling == 444)
          _ => false
        }
      } else {
        match info.depth {
          8 =>
            sampling == 410 ||
            sampling == 411 ||
            sampling == 420 ||
            sampling == 422 ||
            sampling == 440 ||
            sampling == 444
          9 | 10 | 14 | 16 =>
            sampling == 420 || sampling == 422 || sampling == 444
          12 =>
            sampling == 420 ||
            sampling == 422 ||
            sampling == 440 ||
            sampling == 444
          _ => false
        }
      }
    }
    PlanarRgb(sample_bytes~, alpha~) => {
      if !(info.model is RgbModel) ||
        sample_bytes != info.component_bytes ||
        alpha != info.alpha {
        return false
      }
      if alpha {
        info.depth == 8 ||
          info.depth == 10 ||
          info.depth == 12 ||
          info.depth == 16
      } else {
        true
      }
    }
    _ => false
  }
}

///|
fn video_extra11_fill_planes(
  layout : VideoLayout,
  info : VideoPixelInfo,
  red : Int32,
  green : Int32,
  blue : Int32,
  alpha : Int32,
) -> FixedArray[Int32] {
  let fill = FixedArray::make(4, 0)
  match layout {
    PlanarRgb(..) => {
      fill[info.red] = red
      fill[info.green] = green
      fill[info.blue] = blue
      fill[info.alpha_slot] = alpha
    }
    _ => {
      let yuv = video_extra11_rgb_to_yuv_ccir(red, green, blue)
      fill[0] = yuv[0]
      fill[1] = yuv[1]
      fill[2] = yuv[2]
      fill[3] = alpha
    }
  }
  fill
}

///|
fn video_extra11_read_at(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  x : Int32,
  y : Int32,
  bytes : Int32,
) -> Int32 {
  video_pixel_read(
    data,
    span.offset + (y * span.width + x) * span.step,
    bytes,
    false,
  )
}

///|
fn video_extra11_write_at(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  x : Int32,
  y : Int32,
  bytes : Int32,
  value : Int32,
) -> Unit {
  video_pixel_write(
    data,
    span.offset + (y * span.width + x) * span.step,
    bytes,
    false,
    value,
  )
}

///|
fn video_extra11_copy_row(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  dst_y : Int32,
  src_y : Int32,
) -> Unit {
  let row_bytes = span.width * span.step
  let dst = span.offset + dst_y * row_bytes
  let src = span.offset + src_y * row_bytes
  for i in 0..<row_bytes {
    data[dst + i] = data[src + i]
  }
}

///|
fn video_extra11_fill_smear(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  for y in t..<(h - b) {
    if l > 0 {
      let value = video_extra11_read_at(data, span, l, y, bytes)
      for x in 0..<l {
        video_extra11_write_at(data, span, x, y, bytes, value)
      }
    }
    if r > 0 {
      let value = video_extra11_read_at(data, span, w - r - 1, y, bytes)
      for x in (w - r)..<w {
        video_extra11_write_at(data, span, x, y, bytes, value)
      }
    }
  }
  for y in 0..<t {
    video_extra11_copy_row(data, span, y, t)
  }
  for y in (h - b)..<h {
    video_extra11_copy_row(data, span, y, h - b - 1)
  }
}

///|
fn video_extra11_fill_mirror(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  for y in t..<(h - b) {
    for x in 0..<l {
      let value = video_extra11_read_at(data, span, 2 * l - 1 - x, y, bytes)
      video_extra11_write_at(data, span, x, y, bytes, value)
    }
    for x in 0..<r {
      let value = video_extra11_read_at(
        data,
        span,
        w - r - 1 - x,
        y,
        bytes,
      )
      video_extra11_write_at(data, span, w - r + x, y, bytes, value)
    }
  }
  for y in 0..<t {
    video_extra11_copy_row(data, span, y, 2 * t - 1 - y)
  }
  for y in 0..<b {
    video_extra11_copy_row(data, span, h - b + y, h - b - 1 - y)
  }
}

///|
fn video_extra11_fill_fixed(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  fill : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  for y in t..<(h - b) {
    for x in 0..<l {
      video_extra11_write_at(data, span, x, y, bytes, fill)
    }
    for x in (w - r)..<w {
      video_extra11_write_at(data, span, x, y, bytes, fill)
    }
  }
  for y in 0..<t {
    for x in 0..<w {
      video_extra11_write_at(data, span, x, y, bytes, fill)
    }
  }
  for y in (h - b)..<h {
    for x in 0..<w {
      video_extra11_write_at(data, span, x, y, bytes, fill)
    }
  }
}

///|
fn video_extra11_fill_reflect(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  for y in t..<(h - b) {
    for x in 0..<l {
      let value = video_extra11_read_at(data, span, 2 * l - x, y, bytes)
      video_extra11_write_at(data, span, x, y, bytes, value)
    }
    for x in 0..<r {
      let value = video_extra11_read_at(
        data,
        span,
        w - r - 2 - x,
        y,
        bytes,
      )
      video_extra11_write_at(data, span, w - r + x, y, bytes, value)
    }
  }
  for y in 0..<t {
    video_extra11_copy_row(data, span, y, 2 * t - y)
  }
  for y in 0..<b {
    video_extra11_copy_row(data, span, h - b + y, h - b - 2 - y)
  }
}

///|
fn video_extra11_fill_wrap(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  for y in t..<(h - b) {
    for x in 0..<l {
      let value = video_extra11_read_at(
        data,
        span,
        w - r - l + x,
        y,
        bytes,
      )
      video_extra11_write_at(data, span, x, y, bytes, value)
    }
    for x in 0..<r {
      let value = video_extra11_read_at(data, span, l + x, y, bytes)
      video_extra11_write_at(data, span, w - r + x, y, bytes, value)
    }
  }
  for y in 0..<t {
    video_extra11_copy_row(data, span, y, h - b - t + y)
  }
  for y in 0..<b {
    video_extra11_copy_row(data, span, h - b + y, t + y)
  }
}

///|
fn video_extra11_lerp(
  fill : Int32,
  src : Int32,
  pos : Int32,
  size : Int32,
  depth : Int32,
) -> Int32 {
  if depth <= 8 {
    let value = (
      (fill * 256 * pos / size) +
      (src * 256 * (size - pos) / size)
    ) >> 8
    video_pixel_clip(value, 0, 255)
  } else {
    let scale : Int64 = 1L << depth
    let a = fill.to_int64() * scale * pos.to_int64() / size.to_int64()
    let b = src.to_int64() *
      scale *
      (size - pos).to_int64() /
      size.to_int64()
    let value = (a + b) >> depth
    video_pixel_clip(value.to_int(), 0, (1 << depth) - 1)
  }
}

///|
fn video_extra11_fill_fade(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  fill : Int32,
  depth : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  let start_left = l
  let start_right = w - r
  let start_top = t
  let start_bottom = h - b
  for y in 0..<start_top {
    for x in 0..<w {
      let src = video_extra11_read_at(data, span, x, y, bytes)
      video_extra11_write_at(
        data,
        span,
        x,
        y,
        bytes,
        video_extra11_lerp(fill, src, start_top - y, start_top, depth),
      )
    }
  }
  for y in start_bottom..<h {
    for x in 0..<w {
      let src = video_extra11_read_at(data, span, x, y, bytes)
      video_extra11_write_at(
        data,
        span,
        x,
        y,
        bytes,
        video_extra11_lerp(fill, src, y - start_bottom, b, depth),
      )
    }
  }
  for y in 0..<h {
    for x in 0..<start_left {
      let src = video_extra11_read_at(data, span, x, y, bytes)
      video_extra11_write_at(
        data,
        span,
        x,
        y,
        bytes,
        video_extra11_lerp(fill, src, start_left - x, start_left, depth),
      )
    }
    for x in 0..<r {
      let idx = start_right + x
      let src = video_extra11_read_at(data, span, idx, y, bytes)
      video_extra11_write_at(
        data,
        span,
        idx,
        y,
        bytes,
        video_extra11_lerp(fill, src, x, r, depth),
      )
    }
  }
}

///|
fn video_extra11_margins_tail_copy(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  dst_y : Int32,
  src_y : Int32,
) -> Unit {
  let row_bytes = span.width * span.step
  let tail_offset = (span.width - 8) * span.step
  let dst = span.offset + dst_y * row_bytes + tail_offset
  let src = span.offset + src_y * row_bytes + tail_offset
  let count = 8 * span.step
  let temp = FixedArray::make(count, (0 : Byte))
  for i in 0..<count {
    let at = src + i
    if at >= 0 && at < data.length() {
      temp[i] = data[at]
    }
  }
  for i in 0..<count {
    let at = dst + i
    if at >= 0 && at < data.length() {
      data[at] = temp[i]
    }
  }
}

///|
fn video_extra11_fill_margins(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  l : Int32,
  r : Int32,
  t : Int32,
  b : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  for y in t..<(h - b) {
    if l > 0 {
      let value = video_extra11_read_at(data, span, l, y, bytes)
      for x in 0..<l {
        video_extra11_write_at(data, span, x, y, bytes, value)
      }
    }
    if r > 0 {
      let value = video_extra11_read_at(data, span, w - r - 1, y, bytes)
      for x in (w - r)..<w {
        video_extra11_write_at(data, span, x, y, bytes, value)
      }
    }
  }
  for step in 0..<t {
    let y = t - 1 - step
    let first = video_extra11_read_at(data, span, 0, y + 1, bytes)
    video_extra11_write_at(data, span, 0, y, bytes, first)
    video_extra11_margins_tail_copy(data, span, y, y + 1)
    let limit = w - 8
    let mut x = 1
    while x < limit {
      let prev = video_extra11_read_at(data, span, x - 1, y + 1, bytes)
      let cur = video_extra11_read_at(data, span, x, y + 1, bytes)
      let next = video_extra11_read_at(data, span, x + 1, y + 1, bytes)
      video_extra11_write_at(
        data,
        span,
        x,
        y,
        bytes,
        (3 * prev + 2 * cur + 3 * next + 4) >> 3,
      )
      x += 1
    }
  }
  for y in (h - b)..<h {
    let first = video_extra11_read_at(data, span, 0, y - 1, bytes)
    video_extra11_write_at(data, span, 0, y, bytes, first)
    video_extra11_margins_tail_copy(data, span, y, y - 1)
    let limit = w - 8
    let mut x = 1
    while x < limit {
      let prev = video_extra11_read_at(data, span, x - 1, y - 1, bytes)
      let cur = video_extra11_read_at(data, span, x, y - 1, bytes)
      let next = video_extra11_read_at(data, span, x + 1, y - 1, bytes)
      video_extra11_write_at(
        data,
        span,
        x,
        y,
        bytes,
        (3 * prev + 2 * cur + 3 * next + 4) >> 3,
      )
      x += 1
    }
  }
}

///|
fn video_pixel_fillborders(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoFillBordersOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra11_format_compatible(layout, info, true) {
    raise VideoGeometryError("fillborders does not support this pixel format")
  }
  let width = frame.width
  let height = frame.height
  let left = options.left
  let right = options.right
  let top = options.top
  let bottom = options.bottom
  let w64 = width.to_int64()
  let h64 = height.to_int64()
  let l64 = left.to_int64()
  let r64 = right.to_int64()
  let t64 = top.to_int64()
  let b64 = bottom.to_int64()
  if w64 < l64 + r64 ||
    w64 <= l64 ||
    w64 <= r64 ||
    h64 < t64 + b64 ||
    h64 <= t64 ||
    h64 <= b64 ||
    w64 < l64 * 2L ||
    w64 < r64 * 2L ||
    h64 < t64 * 2L ||
    h64 < b64 * 2L {
    raise VideoGeometryError("Borders are bigger than input frame size.")
  }
  if options.mode == 3 &&
    (w64 <= l64 * 2L ||
    w64 <= r64 * 2L ||
    h64 <= t64 * 2L ||
    h64 <= b64 * 2L) {
    raise VideoGeometryError(
      "Borders must be smaller than half the input frame size in reflect mode.",
    )
  }
  let depth = info.depth
  let bytes = info.component_bytes
  let fill8 = video_extra11_fill_planes(
    layout,
    info,
    options.red,
    options.green,
    options.blue,
    options.alpha,
  )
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
    let span = spans[p]
    let l = if p == 1 || p == 2 { left >> cw } else { left }
    let r = if p == 1 || p == 2 { right >> cw } else { right }
    let t = if p == 1 || p == 2 { top >> ch } else { top }
    let b = if p == 1 || p == 2 { bottom >> ch } else { bottom }
    let fill_value = if depth <= 8 {
      fill8[p]
    } else {
      fill8[p] << (depth - 8)
    }
    match options.mode {
      0 => video_extra11_fill_smear(out, span, bytes, l, r, t, b)
      1 => video_extra11_fill_mirror(out, span, bytes, l, r, t, b)
      2 =>
        video_extra11_fill_fixed(
          out,
          span,
          bytes,
          fill_value,
          l,
          r,
          t,
          b,
        )
      3 => video_extra11_fill_reflect(out, span, bytes, l, r, t, b)
      4 => video_extra11_fill_wrap(out, span, bytes, l, r, t, b)
      5 =>
        video_extra11_fill_fade(
          out,
          span,
          bytes,
          fill_value,
          depth,
          l,
          r,
          t,
          b,
        )
      6 => video_extra11_fill_margins(out, span, bytes, l, r, t, b)
      _ => raise VideoGeometryError("invalid fillborders mode")
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra11_sqrtf(value : Float) -> Float {
  Float::from_double(value.to_double().sqrt())
}

///|
fn video_pixel_bilateral(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoBilateralOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra11_format_compatible(layout, info, false) {
    raise VideoGeometryError("bilateral does not support this pixel format")
  }
  let sigma_s = Float::from_double(options.sigma_s)
  let sigma_r = Float::from_double(options.sigma_r)
  let max_value = (1 << info.depth) - 1
  let inv_sigma_range = 1.0F / (sigma_r * Float::from_int(max_value))
  let alpha = av_expf(-video_extra11_sqrtf(2.0F) / sigma_s)
  let table_size = 1 << info.depth
  let range_table = FixedArray::make(table_size, 0.0F)
  for i in 0..<table_size {
    range_table[i] = alpha *
      av_expf(-Float::from_int(i) * inv_sigma_range)
  }
  let inv_alpha = 1.0F - alpha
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
    let w = span.width
    let h = span.height
    let count = w * h
    let pix = FixedArray::make(count, 0)
    for y in 0..<h {
      for x in 0..<w {
        let idx = y * w + x
        pix[idx] = video_pixel_read(
          src,
          span.offset + idx * span.step,
          bytes,
          false,
        )
      }
    }
    let img_temp = FixedArray::make(count, 0.0F)
    let map_factor_a = FixedArray::make(count, 0.0F)
    let img_out_f = FixedArray::make(count, 0.0F)
    let map_factor_b = FixedArray::make(count, 0.0F)
    for y in 0..<h {
      let row = y * w
      let mut ypr = Float::from_int(pix[row])
      img_temp[row] = ypr
      let mut tpr = pix[row]
      let mut fp = 1.0F
      map_factor_a[row] = fp
      for x in 1..<w {
        let idx = row + x
        let tcr = pix[idx]
        let dr = (tcr - tpr).abs()
        let alpha_ = range_table[dr]
        let ycr = inv_alpha * Float::from_int(pix[idx]) + alpha_ * ypr
        img_temp[idx] = ycr
        tpr = tcr
        ypr = ycr
        let fc = inv_alpha + alpha_ * fp
        map_factor_a[idx] = fc
        fp = fc
      }
      let last = row + w - 1
      img_temp[last] = img_temp[last] + Float::from_int(pix[last])
      tpr = pix[last]
      ypr = Float::from_int(pix[last])
      map_factor_a[last] = map_factor_a[last] + 1.0F
      fp = 1.0F
      for step in 0..<(w - 1) {
        let x = w - 2 - step
        let idx = row + x
        let tcr = pix[idx]
        let dr = (tcr - tpr).abs()
        let alpha_ = range_table[dr]
        let ycr = inv_alpha * Float::from_int(pix[idx]) + alpha_ * ypr
        img_temp[idx] = img_temp[idx] + ycr
        tpr = tcr
        ypr = ycr
        let fc = inv_alpha + alpha_ * fp
        map_factor_a[idx] = map_factor_a[idx] + fc
        fp = fc
      }
    }
    for x in 0..<w {
      img_out_f[x] = img_temp[x]
      map_factor_b[x] = map_factor_a[x]
    }
    for y in 1..<h {
      let row = y * w
      let prev = row - w
      for x in 0..<w {
        let idx = row + x
        let dr = (pix[idx] - pix[prev + x]).abs()
        let alpha_ = range_table[dr]
        img_out_f[idx] = inv_alpha * img_temp[idx] +
          alpha_ * img_out_f[prev + x]
        map_factor_b[idx] = inv_alpha * map_factor_a[idx] +
          alpha_ * map_factor_b[prev + x]
      }
    }
    let h1 = h - 1
    let hrow = h1 * w
    let mut ypy = FixedArray::make(w, 0.0F)
    let mut ycy = FixedArray::make(w, 0.0F)
    let mut ypf = FixedArray::make(w, 0.0F)
    let mut ycf = FixedArray::make(w, 0.0F)
    for x in 0..<w {
      ypf[x] = map_factor_a[hrow + x]
      ypy[x] = img_temp[hrow + x]
    }
    for x in 0..<w {
      let idx = hrow + x
      map_factor_b[idx] = map_factor_b[idx] + ypf[x]
      img_out_f[idx] = (img_out_f[idx] + ypy[x]) / map_factor_b[idx]
    }
    for step in 0..<h1 {
      let y = h1 - 1 - step
      let row = y * w
      let below = row + w
      for x in 0..<w {
        let idx = row + x
        let dr = (pix[idx] - pix[below + x]).abs()
        let alpha_ = range_table[dr]
        let fcc = inv_alpha * map_factor_a[idx] + alpha_ * ypf[x]
        ycf[x] = fcc
        map_factor_b[idx] = map_factor_b[idx] + fcc
        let ycc = inv_alpha * img_temp[idx] + alpha_ * ypy[x]
        ycy[x] = ycc
        img_out_f[idx] = (img_out_f[idx] + ycc) / map_factor_b[idx]
      }
      let tmp_y = ypy
      ypy = ycy
      ycy = tmp_y
      let tmp_f = ypf
      ypf = ycf
      ycf = tmp_f
    }
    for y in 0..<h {
      for x in 0..<w {
        let idx = y * w + x
        let value = video_filter_llrint(
          img_out_f[idx].to_double(),
        ).to_int()
        video_pixel_write(
          out,
          span.offset + idx * span.step,
          bytes,
          false,
          value,
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_lenscorrection(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoLensCorrectionOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra11_format_compatible(layout, info, true) {
    raise VideoGeometryError(
      "lenscorrection does not support this pixel format",
    )
  }
  let bytes = info.component_bytes
  let depth = info.depth
  let factor = 1 << (depth - 8)
  let max_value = (1 << depth) - 1
  let fill_color = FixedArray::make(4, 0)
  match layout {
    PlanarRgb(..) => {
      fill_color[info.red] = options.red * factor
      fill_color[info.green] = options.green * factor
      fill_color[info.blue] = options.blue * factor
      fill_color[info.alpha_slot] = options.alpha * factor
    }
    _ => {
      let yuv = video_extra11_rgb_to_yuv_bt709(
        options.red,
        options.green,
        options.blue,
      )
      fill_color[0] = yuv[0] * factor
      fill_color[1] = yuv[1] * factor
      fill_color[2] = yuv[2] * factor
      fill_color[3] = options.alpha * factor
    }
  }
  let k1 = video_pixel_trunc(options.k1 * 16777216.0)
  let k2 = video_pixel_trunc(options.k2 * 16777216.0)
  let bilinear = options.interpolation != 0
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    let span = spans[p]
    let w = span.width
    let h = span.height
    let xcenter = video_pixel_trunc(options.cx * w.to_double())
    let ycenter = video_pixel_trunc(options.cy * h.to_double())
    let denom = (w * w + h * h).to_int64()
    let r2inv = 4611686018427387904L / denom
    for j in 0..<h {
      let off_y = j - ycenter
      let off_y2 = off_y * off_y
      for i in 0..<w {
        let off_x = i - xcenter
        let sq = off_x * off_x + off_y2
        let r2 = (sq.to_int64() * r2inv + 2147483648L) >> 32
        let r4 = (r2 * r2 + 134217728L) >> 28
        let radius_raw = (
          r2 * k1.to_int64() +
          r4 * k2.to_int64() +
          134217728L +
          4503599627370496L
        ) >> 28
        let radius_mult = radius_raw.to_int().to_int64()
        let x = xcenter +
          ((radius_mult * off_x.to_int64() + 8388608L) >> 24).to_int()
        let y = ycenter +
          ((radius_mult * off_y.to_int64() + 8388608L) >> 24).to_int()
        if x >= 0 && x < w && y >= 0 && y < h {
          let value = if bilinear {
            let nx = if x + 1 < w { x + 1 } else { w - 1 }
            let ny = if y + 1 < h { y + 1 } else { h - 1 }
            let du_i = if off_x >= 0 {
              (radius_mult * off_x.to_int64() + 8388608L) & 16777215L
            } else {
              16777215L -
                ((radius_mult * (-off_x).to_int64() + 8388608L) & 16777215L)
            }
            let dv_i = if off_y >= 0 {
              (radius_mult * off_y.to_int64() + 8388608L) & 16777215L
            } else {
              16777215L -
                ((radius_mult * (-off_y).to_int64() + 8388608L) & 16777215L)
            }
            let max_u : UInt64 = 16777215UL
            let du = du_i.reinterpret_as_uint64()
            let dv = dv_i.reinterpret_as_uint64()
            let p0 = video_pixel_read(
              src,
              span.offset + (y * w + x) * span.step,
              bytes,
              false,
            ).to_uint64()
            let p1 = video_pixel_read(
              src,
              span.offset + (y * w + nx) * span.step,
              bytes,
              false,
            ).to_uint64()
            let p2 = video_pixel_read(
              src,
              span.offset + (ny * w + x) * span.step,
              bytes,
              false,
            ).to_uint64()
            let p3 = video_pixel_read(
              src,
              span.offset + (ny * w + nx) * span.step,
              bytes,
              false,
            ).to_uint64()
            let sum = (max_u - du) * (max_u - dv) * p0 +
              du * (max_u - dv) * p1 +
              (max_u - du) * dv * p2 +
              du * dv * p3
            let clipped = ((sum + 140737488355328UL) >> 48).to_int()
            video_pixel_clip(clipped, 0, max_value)
          } else {
            video_pixel_read(
              src,
              span.offset + (y * w + x) * span.step,
              bytes,
              false,
            )
          }
          video_pixel_write(
            out,
            span.offset + (j * w + i) * span.step,
            bytes,
            false,
            value,
          )
        } else {
          video_pixel_write(
            out,
            span.offset + (j * w + i) * span.step,
            bytes,
            false,
            fill_color[p],
          )
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
