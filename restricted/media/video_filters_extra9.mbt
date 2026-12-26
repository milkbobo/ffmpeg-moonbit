// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_avgblur.c, libavfilter/vf_cas.c and
// libavfilter/vf_dblur.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2016 Paul B Mahol
// Copyright (c) 2020 Paul B Mahol
//
// vf_avgblur.c is distributed under the MIT license:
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
// vf_cas.c and vf_dblur.c are LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `avgblur` options: horizontal and vertical sizes and plane mask.
pub(all) struct VideoAvgBlurOptions {
  size_x : Int32
  planes : Int32
  size_y : Int32
}

///|
/// `cas` options: sharpening strength and plane mask.
pub(all) struct VideoCasOptions {
  strength : Double
  planes : Int32
}

///|
/// `dblur` options: angle, radius and plane mask.
pub(all) struct VideoDBlurOptions {
  angle : Double
  radius : Double
  planes : Int32
}

///|
fn video_extra9_sqrtf(value : Float) -> Float {
  Float::from_double(value.to_double().sqrt())
}

///|
fn video_extra9_absf(value : Float) -> Float {
  if value < 0.0F {
    -value
  } else {
    value
  }
}

///|
fn video_extra9_min3(a : Int32, b : Int32, c : Int32) -> Int32 {
  let first = if a < b {
    a
  } else {
    b
  }
  if first < c {
    first
  } else {
    c
  }
}

///|
fn video_extra9_max3(a : Int32, b : Int32, c : Int32) -> Int32 {
  let first = if a > b {
    a
  } else {
    b
  }
  if first > c {
    first
  } else {
    c
  }
}

///|
fn video_extra9_avgblur_compatible(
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
        !info.full_range && (sampling == 420 || sampling == 422 || sampling == 444)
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
fn video_extra9_avgblur_row(
  out : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  row : Int32,
  width : Int32,
  radius : Int32,
  col_sum : FixedArray[Int64],
  area : Int64,
) -> Unit {
  let mut sum : Int64 = 0
  for x in -radius..=radius {
    sum += col_sum[x + radius]
  }
  video_pixel_write(
    out,
    span.offset + (row * span.width) * span.step,
    bytes,
    false,
    (sum / area).to_int(),
  )
  for x in 1..<width {
    sum = sum - col_sum[x - radius - 1 + radius] +
      col_sum[x + radius + radius]
    video_pixel_write(
      out,
      span.offset + (row * span.width + x) * span.step,
      bytes,
      false,
      (sum / area).to_int(),
    )
  }
}

///|
fn video_pixel_avgblur(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoAvgBlurOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra9_avgblur_compatible(layout, info) {
    raise VideoGeometryError("avgblur does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let (chroma_w, chroma_h) = match layout {
    PlanarYuv(..) => (spans[1].width, spans[1].height)
    _ => (frame.width, frame.height)
  }
  let mut radius = options.size_x
  let mut radius_v = options.size_y
  if radius_v <= 0 {
    radius_v = radius
  }
  if chroma_w / 2 < radius {
    radius = chroma_w / 2
  }
  if chroma_h / 2 < radius_v {
    radius_v = chroma_h / 2
  }
  let area = (2 * radius_v + 1).to_int64() * (2 * radius + 1).to_int64()
  let bytes = info.component_bytes
  for p in 0..<spans.length() {
    if ((1 << p) & options.planes) == 0 {
      continue
    }
    let span = spans[p]
    let width = span.width
    let height = span.height
    let col_sum = FixedArray::make(width + 2 * radius, 0L)
    for x in -radius..<(width + radius) {
      let source_x = video_pixel_clip(x, 0, width - 1)
      let mut sum = video_pixel_read(
        src,
        span.offset + source_x * span.step,
        bytes,
        false,
      ).to_int64() *
        radius_v.to_int64()
      for dy in 0..=radius_v {
        let row = video_pixel_clip(dy, 0, height - 1)
        sum += video_pixel_read(
          src,
          span.offset + (row * span.width + source_x) * span.step,
          bytes,
          false,
        ).to_int64()
      }
      col_sum[x + radius] = sum
    }
    video_extra9_avgblur_row(
      out,
      span,
      bytes,
      0,
      width,
      radius,
      col_sum,
      area,
    )
    for y in 1..<height {
      let syp = radius_v.min(height - y - 1)
      let syn = y.min(radius_v + 1)
      for x in -radius..<(width + radius) {
        let source_x = video_pixel_clip(x, 0, width - 1)
        let add = video_pixel_read(
          src,
          span.offset + ((y + syp) * span.width + source_x) * span.step,
          bytes,
          false,
        ).to_int64()
        let sub = video_pixel_read(
          src,
          span.offset + ((y - syn) * span.width + source_x) * span.step,
          bytes,
          false,
        ).to_int64()
        col_sum[x + radius] += add - sub
      }
      video_extra9_avgblur_row(
        out,
        span,
        bytes,
        y,
        width,
        radius,
        col_sum,
        area,
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_cas(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoCasOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra8_pixelize_compatible(layout, info) {
    raise VideoGeometryError("cas does not support this pixel format")
  }
  let strength_input = Float::from_double(options.strength)
  let strength = -(
    Float::from_double(16.0) +
    (Float::from_double(4.01) - Float::from_double(16.0)) * strength_input
  )
  let max = if info.depth <= 8 {
    511
  } else {
    2 * (1 << info.depth) - 1
  }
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
    let w = span.width
    let h = span.height
    let w1 = w - 1
    let h1 = h - 1
    for y in 0..<h {
      let y0 = (y - 1).max(0)
      let y1 = (y + 1).min(h1)
      for x in 0..<w {
        let x0 = (x - 1).max(0)
        let x1 = (x + 1).min(w1)
        let a = video_pixel_read(
          src,
          span.offset + (y0 * span.width + x0) * span.step,
          bytes,
          false,
        )
        let b = video_pixel_read(
          src,
          span.offset + (y0 * span.width + x) * span.step,
          bytes,
          false,
        )
        let c = video_pixel_read(
          src,
          span.offset + (y0 * span.width + x1) * span.step,
          bytes,
          false,
        )
        let d = video_pixel_read(
          src,
          span.offset + (y * span.width + x0) * span.step,
          bytes,
          false,
        )
        let e = video_pixel_read(
          src,
          span.offset + (y * span.width + x) * span.step,
          bytes,
          false,
        )
        let f = video_pixel_read(
          src,
          span.offset + (y * span.width + x1) * span.step,
          bytes,
          false,
        )
        let g = video_pixel_read(
          src,
          span.offset + (y1 * span.width + x0) * span.step,
          bytes,
          false,
        )
        let hval = video_pixel_read(
          src,
          span.offset + (y1 * span.width + x) * span.step,
          bytes,
          false,
        )
        let i = video_pixel_read(
          src,
          span.offset + (y1 * span.width + x1) * span.step,
          bytes,
          false,
        )
        let mn1 = video_extra9_min3(video_extra9_min3(d, e, f), b, hval)
        let mn2 = video_extra9_min3(video_extra9_min3(mn1, a, c), g, i)
        let mn = mn1 + mn2
        let mx1 = video_extra9_max3(video_extra9_max3(d, e, f), b, hval)
        let mx2 = video_extra9_max3(video_extra9_max3(mx1, a, c), g, i)
        let mx = mx1 + mx2
        let num = mn.min(max - mx)
        let ratio = Float::from_int(num) / Float::from_int(mx)
        let amp = video_extra9_sqrtf(
          video_extra4_clipf(ratio, 0.0F, 1.0F),
        )
        let weight = amp / strength
        let result = (Float::from_int(b + d + f + hval) * weight +
          Float::from_int(e)) /
          (1.0F + 4.0F * weight)
        video_pixel_write(
          out,
          span.offset + (y * span.width + x) * span.step,
          bytes,
          false,
          video_extra4_clip_int(result, info.depth),
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra9_dblur_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.big_endian {
    return false
  }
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
      } else if info.depth == 9 || info.depth == 10 {
        !info.full_range && (sampling == 420 || sampling == 422 || sampling == 444)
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
      !info.is_float &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha &&
      allowed
    }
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
}

///|
fn video_extra9_dblur_horizontal(
  buffer : FixedArray[Float],
  width : Int32,
  height : Int32,
  b0 : Float,
  b1 : Float,
  q : Float,
  c : Float,
  r3 : Float,
) -> Unit {
  if r3 > 0.0F {
    let mut y = 1
    while y < height {
      let row0 = y * width
      let mut g = q * buffer[row0] + c * buffer[row0]
      let mut x = 0
      while x < width {
        let at = y * width + x
        let prev = (y - 1) * width + x
        buffer[at] = b0 * buffer[at] + b1 * buffer[prev] + g
        g = q * buffer[at] + c * buffer[prev]
        x += 1
      }
      y += 1
    }
    let mut y = height - 2
    while y >= 0 {
      let last = y * width + width - 1
      let mut g = q * buffer[last] + c * buffer[last]
      let mut x = width - 1
      while x >= 0 {
        let at = y * width + x
        let next = (y + 1) * width + x
        buffer[at] = b0 * buffer[at] + b1 * buffer[next] + g
        g = q * buffer[at] + c * buffer[next]
        x -= 1
      }
      y -= 1
    }
  } else {
    let mut y = 1
    while y < height {
      let last = y * width + width - 1
      let mut g = q * buffer[last] + c * buffer[last]
      let mut x = width - 1
      while x >= 0 {
        let at = y * width + x
        let prev = (y - 1) * width + x
        buffer[at] = b0 * buffer[at] + b1 * buffer[prev] + g
        g = q * buffer[at] + c * buffer[prev]
        x -= 1
      }
      y += 1
    }
    let mut y = height - 2
    while y >= 0 {
      let first = y * width
      let mut g = q * buffer[first] + c * buffer[first]
      let mut x = 0
      while x < width {
        let at = y * width + x
        let next = (y + 1) * width + x
        buffer[at] = b0 * buffer[at] + b1 * buffer[next] + g
        g = q * buffer[at] + c * buffer[next]
        x += 1
      }
      y -= 1
    }
  }
}

///|
fn video_pixel_dblur(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDBlurOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra9_dblur_compatible(layout, info) {
    raise VideoGeometryError("dblur does not support this pixel format")
  }
  let angle_deg = Float::from_double(options.angle)
  let r = Float::from_double(options.radius)
  let angle = Float::from_double(
    angle_deg.to_double() * 3.14159265358979323846 / 180.0,
  )
  let mu = av_cosf(angle)
  let nu = av_sinf(angle)
  let mr = mu * r
  let nr = nu * r
  let r1 = mr * mr
  let r2 = nr * nr
  let r3 = mu * nu * r * r
  let w1 = video_extra9_sqrtf(0.25F + r1)
  let w2 = video_extra9_sqrtf(0.25F + r2)
  let a0 = (w1 + 0.5F) * (w2 + 0.5F) - video_extra9_absf(r3)
  let a1 = 0.5F + w2 - a0
  let a2 = 0.5F + w1 - a0
  let a3 = a0 - w1 - w2
  let b0 = 1.0F / a0
  let b1 = -a2 / a0
  let q = -a1 / a0
  let c = -a3 / a0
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
    let width = span.width
    let height = span.height
    let buffer = FixedArray::make(width * height, 0.0F)
    for y in 0..<height {
      for x in 0..<width {
        let at = span.offset + (y * width + x) * span.step
        buffer[y * width + x] = if info.is_float {
          video_extra8_read_f32(src, at)
        } else {
          Float::from_int(video_pixel_read(src, at, bytes, false))
        }
      }
    }
    video_extra9_dblur_horizontal(
      buffer,
      width,
      height,
      b0,
      b1,
      q,
      c,
      r3,
    )
    for y in 0..<height {
      for x in 0..<width {
        let at = span.offset + (y * width + x) * span.step
        if info.is_float {
          video_extra8_write_f32(out, at, buffer[y * width + x])
        } else {
          let value = video_filter_llrint(
            buffer[y * width + x].to_double(),
          ).to_int()
          video_pixel_write(
            out,
            at,
            bytes,
            false,
            video_pixel_clip(value, 0, (1 << info.depth) - 1),
          )
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
