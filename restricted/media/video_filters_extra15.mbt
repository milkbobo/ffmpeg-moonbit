// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_shear.c, libavfilter/vf_maskfun.c and
// libavfilter/vf_epx.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2018 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `shear` options: horizontal/vertical shear factors, background fill color
/// and nearest/bilinear interpolation.
pub(all) struct VideoShearOptions {
  shx : Double
  shy : Double
  fill_color : String
  fill_enable : Bool
  interp : Int32
}

///|
/// `maskfun` options: threshold window, plane mask, fill value and scene sum.
pub(all) struct VideoMaskFunOptions {
  low : Int32
  high : Int32
  planes : Int32
  fill : Int32
  sum_threshold : Int32
}

///|
/// `epx` options: scale factor (2 or 3).
pub(all) struct VideoEpxOptions {
  n : Int32
}

///|
fn video_extra15_shear_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if video_extra11_format_compatible(layout, info, true) {
    return true
  }
  match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      info.model is YuvModel &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha &&
      !info.alpha &&
      !info.full_range &&
      !info.is_float &&
      !info.big_endian &&
      info.depth == 10 &&
      !alpha &&
      video_extra8_sampling(chroma_w_shift, chroma_h_shift) == 440
    _ => false
  }
}

///|
fn video_extra15_maskfun_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  video_extra11_format_compatible(layout, info, false)
}

///|
fn video_pixel_shear(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoShearOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra15_shear_compatible(layout, info) {
    raise VideoGeometryError("shear does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  if options.fill_enable {
    let (cr, cg, cb, ca) = video_parse_color(options.fill_color) catch {
      VideoGeometryError(message) =>
        raise VideoGeometryError("shear: \{message}")
    }
    let fill_info = match info.model {
      GrayModel => { ..info, full_range: true }
      _ => info
    }
    video_extra_fill_rect(
      out,
      frame.width,
      frame.height,
      layout,
      fill_info,
      0,
      0,
      frame.width,
      frame.height,
      cr,
      cg,
      cb,
      ca,
    )
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let depth = info.depth
  let bytes = info.component_bytes
  let max_value = (1 << depth) - 1
  let shx = Float::from_double(options.shx)
  let shy = Float::from_double(options.shy)
  let nearest = options.interp == 0
  for p in 0..<spans.length() {
    let span = spans[p]
    let width = span.width
    let height = span.height
    let hsub = if p == 1 || p == 2 {
      1 << planes[p].x_shift
    } else {
      1
    }
    let vsub = if p == 1 || p == 2 {
      1 << planes[p].y_shift
    } else {
      1
    }
    let hsub_f = Float::from_int(hsub)
    let vsub_f = Float::from_int(vsub)
    let width_f = Float::from_int(width)
    let height_f = Float::from_int(height)
    if nearest {
      let wx = video_pixel_trunc(
        (vsub_f * shx * height_f * 0.5F / hsub_f).to_double(),
      )
      let wy = video_pixel_trunc(
        (hsub_f * shy * width_f * 0.5F / vsub_f).to_double(),
      )
      let wx_f = Float::from_int(wx)
      let wy_f = Float::from_int(wy)
      for y in 0..<height {
        for x in 0..<width {
          let sx_f = Float::from_int(x) + vsub_f * shx * Float::from_int(y) /
            hsub_f -
            wx_f
          let sy_f = Float::from_int(y) + hsub_f * shy * Float::from_int(x) /
            vsub_f -
            wy_f
          let sx = video_pixel_trunc(sx_f.to_double())
          let sy = video_pixel_trunc(sy_f.to_double())
          if sx >= 0 && sx < width - 1 && sy >= 0 && sy < height - 1 {
            let src_at = span.offset + (sy * width + sx) * span.step
            let dst_at = span.offset + (y * width + x) * span.step
            let value = video_pixel_read(src, src_at, bytes, false)
            video_pixel_write(out, dst_at, bytes, false, value)
          }
        }
      }
    } else {
      let wx = vsub_f * shx * height_f * 0.5F / hsub_f
      let wy = hsub_f * shy * width_f * 0.5F / vsub_f
      for y in 0..<height {
        for x in 0..<width {
          let sx = Float::from_int(x) + vsub_f * shx * Float::from_int(y) /
            hsub_f -
            wx
          let sy = Float::from_int(y) + hsub_f * shy * Float::from_int(x) /
            vsub_f -
            wy
          if sx >= 0.0F &&
            sx < Float::from_int(width - 1) &&
            sy >= 0.0F &&
            sy < Float::from_int(height - 1) {
            let ax = video_pixel_trunc(sx.to_double())
            let ay = video_pixel_trunc(sy.to_double())
            let du = sx - Float::from_int(ax)
            let dv = sy - Float::from_int(ay)
            let bx = if ax + 1 < width { ax + 1 } else { width - 1 }
            let by = if ay + 1 < height { ay + 1 } else { height - 1 }
            let s00 = video_pixel_read(
              src,
              span.offset + (ay * width + ax) * span.step,
              bytes,
              false,
            )
            let s01 = video_pixel_read(
              src,
              span.offset + (ay * width + bx) * span.step,
              bytes,
              false,
            )
            let s10 = video_pixel_read(
              src,
              span.offset + (by * width + ax) * span.step,
              bytes,
              false,
            )
            let s11 = video_pixel_read(
              src,
              span.offset + (by * width + bx) * span.step,
              bytes,
              false,
            )
            let mut sum = 0.0F
            sum += (1.0F - du) * (1.0F - dv) * Float::from_int(s00)
            sum += du * (1.0F - dv) * Float::from_int(s01)
            sum += (1.0F - du) * dv * Float::from_int(s10)
            sum += du * dv * Float::from_int(s11)
            let rounded = video_filter_llrint(sum.to_double()).to_int()
            let clipped = video_pixel_clip(rounded, 0, max_value)
            let dst_at = span.offset + (y * width + x) * span.step
            video_pixel_write(out, dst_at, bytes, false, clipped)
          }
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_maskfun(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoMaskFunOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra15_maskfun_compatible(layout, info) {
    raise VideoGeometryError("maskfun does not support this pixel format")
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let depth = info.depth
  let bytes = info.component_bytes
  let max_value = (1 << depth) - 1
  let fill = if options.fill > max_value { max_value } else { options.fill }
  let mut total : Int64 = 0L
  let mut max_sum : Int64 = 0L
  for p in 0..<spans.length() {
    if (options.planes & (1 << p)) != 0 {
      let count = spans[p].width.to_int64() * spans[p].height.to_int64()
      max_sum += options.sum_threshold.to_int64() * count
    }
  }
  let mut triggered = false
  for p in 0..<spans.length() {
    if triggered {
      break
    }
    if (options.planes & (1 << p)) == 0 {
      continue
    }
    let span = spans[p]
    for y in 0..<span.height {
      if triggered {
        break
      }
      for x in 0..<span.width {
        let at = span.offset + (y * span.width + x) * span.step
        let value = video_pixel_read(frame.data.to_fixedarray(), at, bytes, false)
        total += value.to_int64()
      }
      if total >= max_sum {
        triggered = true
      }
    }
  }
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  if triggered {
    for p in 0..<spans.length() {
      let span = spans[p]
      for y in 0..<span.height {
        for x in 0..<span.width {
          let at = span.offset + (y * span.width + x) * span.step
          video_pixel_write(out, at, bytes, false, fill)
        }
      }
    }
  } else {
    for i in 0..<frame.data.length() {
      out[i] = frame.data[i]
    }
    for p in 0..<spans.length() {
      if (options.planes & (1 << p)) == 0 {
        continue
      }
      let span = spans[p]
      for y in 0..<span.height {
        for x in 0..<span.width {
          let at = span.offset + (y * span.width + x) * span.step
          let value = video_pixel_read(out, at, bytes, false)
          let result = if value <= options.low {
            0
          } else if value > options.high {
            max_value
          } else {
            value
          }
          video_pixel_write(out, at, bytes, false, result)
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra15_read_pixel32(
  data : FixedArray[Byte],
  at : Int32,
) -> Int32 {
  let b0 = data[at].to_int() & 0xFF
  let b1 = data[at + 1].to_int() & 0xFF
  let b2 = data[at + 2].to_int() & 0xFF
  let b3 = data[at + 3].to_int() & 0xFF
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn video_extra15_write_pixel32(
  data : FixedArray[Byte],
  at : Int32,
  value : Int32,
) -> Unit {
  data[at] = (value & 0xFF).to_byte()
  data[at + 1] = ((value >> 8) & 0xFF).to_byte()
  data[at + 2] = ((value >> 16) & 0xFF).to_byte()
  data[at + 3] = ((value >> 24) & 0xFF).to_byte()
}

///|
fn video_pixel_epx(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoEpxOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid = match layout {
    Packed(step) =>
      step == 4 &&
      (info.model is RgbModel) &&
      info.alpha &&
      info.depth == 8 &&
      !info.is_float &&
      !info.big_endian
    _ => false
  }
  if !valid {
    raise VideoGeometryError("epx does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let width = frame.width
  let height = frame.height
  let n = options.n
  let out_w = width * n
  let out_h = height * n
  let out = FixedArray::make(out_w * out_h * 4, (0 : Byte))
  for y in 0..<height {
    let up = if y > 0 { y - 1 } else { 0 }
    let down = if y + 1 < height { y + 1 } else { height - 1 }
    for x in 0..<width {
      let left = if x > 0 { x - 1 } else { 0 }
      let right = if x + 1 < width { x + 1 } else { width - 1 }
      let e = video_extra15_read_pixel32(src, (y * width + x) * 4)
      let b = video_extra15_read_pixel32(src, (up * width + x) * 4)
      let d = video_extra15_read_pixel32(src, (y * width + left) * 4)
      let f = video_extra15_read_pixel32(src, (y * width + right) * 4)
      let h = video_extra15_read_pixel32(src, (down * width + x) * 4)
      if n == 2 {
        let mut e0 = e
        let mut e1 = e
        let mut e2 = e
        let mut e3 = e
        if b != h && d != f {
          e0 = if d == b { d } else { e }
          e1 = if b == f { f } else { e }
          e2 = if d == h { d } else { e }
          e3 = if h == f { f } else { e }
        }
        let base0 = (2 * y * out_w + 2 * x) * 4
        let base1 = ((2 * y + 1) * out_w + 2 * x) * 4
        video_extra15_write_pixel32(out, base0, e0)
        video_extra15_write_pixel32(out, base0 + 4, e1)
        video_extra15_write_pixel32(out, base1, e2)
        video_extra15_write_pixel32(out, base1 + 4, e3)
      } else {
        let a = video_extra15_read_pixel32(
          src,
          (up * width + left) * 4,
        )
        let c = video_extra15_read_pixel32(
          src,
          (up * width + right) * 4,
        )
        let g = video_extra15_read_pixel32(
          src,
          (down * width + left) * 4,
        )
        let i = video_extra15_read_pixel32(
          src,
          (down * width + right) * 4,
        )
        let mut e0 = e
        let mut e1 = e
        let mut e2 = e
        let mut e3 = e
        let mut e5 = e
        let mut e6 = e
        let mut e7 = e
        let mut e8 = e
        if b != h && d != f {
          e0 = if d == b { d } else { e }
          e1 = if (d == b && e != c) || (b == f && e != a) {
            b
          } else {
            e
          }
          e2 = if b == f { f } else { e }
          e3 = if (d == b && e != g) || (d == h && e != a) {
            d
          } else {
            e
          }
          e5 = if (b == f && e != i) || (h == f && e != c) {
            f
          } else {
            e
          }
          e6 = if d == h { d } else { e }
          e7 = if (d == h && e != i) || (h == f && e != g) {
            h
          } else {
            e
          }
          e8 = if h == f { f } else { e }
        }
        let row0 = (3 * y * out_w + 3 * x) * 4
        let row1 = ((3 * y + 1) * out_w + 3 * x) * 4
        let row2 = ((3 * y + 2) * out_w + 3 * x) * 4
        video_extra15_write_pixel32(out, row0, e0)
        video_extra15_write_pixel32(out, row0 + 4, e1)
        video_extra15_write_pixel32(out, row0 + 8, e2)
        video_extra15_write_pixel32(out, row1, e3)
        video_extra15_write_pixel32(out, row1 + 4, e)
        video_extra15_write_pixel32(out, row1 + 8, e5)
        video_extra15_write_pixel32(out, row2, e6)
        video_extra15_write_pixel32(out, row2 + 4, e7)
        video_extra15_write_pixel32(out, row2 + 8, e8)
      }
    }
  }
  { width: out_w, height: out_h, data: Bytes::from_array(out[:]) }
}
