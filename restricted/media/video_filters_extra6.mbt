// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_colorcorrect.c, libavfilter/vf_gradfun.c and
// libavfilter/gradfun.h.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2010 Nolan Lum <nol888@gmail.com>
// Copyright (c) 2009 Loren Merritt <lorenm@u.washington.edu>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `colorcorrect` options: red/blue shadow and highlight spots,
/// saturation and analysis mode.
pub(all) struct VideoColorCorrectOptions {
  rl : Double
  bl : Double
  rh : Double
  bh : Double
  saturation : Double
  analyze : Int32
}

///|
/// `gradfun` options: filtering strength and neighborhood radius.
pub(all) struct VideoGradFunOptions {
  strength : Double
  radius : Int32
}

///|
fn video_extra6_colorcorrect_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if !video_extra4_yuv_compatible(layout, info) {
    return false
  }
  // colorcorrect does not accept yuv410p, which the shared YUV helper
  // otherwise allows at 8-bit limited range.
  match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      !(info.depth == 8 &&
      !info.full_range &&
      !info.alpha &&
      chroma_w_shift == 2 &&
      chroma_h_shift == 2)
    _ => false
  }
}

///|
fn video_extra6_colorcorrect_chroma(
  layout : VideoLayout,
) -> (Int32, Int32) raise VideoGeometryError {
  match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (1 << chroma_w_shift, 1 << chroma_h_shift)
    _ => raise VideoGeometryError("colorcorrect does not support this layout")
  }
}

///|
fn video_extra6_colorcorrect_median(
  out : FixedArray[Byte],
  span_offset : Int32,
  span_width : Int32,
  span_height : Int32,
  step : Int32,
  bytes : Int32,
  max : Int32,
) -> Int32 {
  let histogram = FixedArray::make(max + 1, 0)
  for y in 0..<span_height {
    for x in 0..<span_width {
      let at = span_offset + (y * span_width + x) * step
      let value = video_pixel_read(out, at, bytes, false)
      histogram[value] = histogram[value] + 1
    }
  }
  let half_size = span_width * span_height / 2
  let mut median = max
  let mut count = 0
  for i in 0..=max {
    count += histogram[i]
    if count >= half_size {
      median = i
      break
    }
  }
  median
}

///|
fn video_pixel_colorcorrect(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorCorrectOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra6_colorcorrect_compatible(layout, info) {
    raise VideoGeometryError(
      "colorcorrect does not support this pixel format",
    )
  }
  let depth = info.depth
  let max = (1 << depth) - 1
  let maxf = Float::from_int(max)
  let imax = 1.0F / maxf
  let saturation = Float::from_double(options.saturation)
  let mut rl = Float::from_double(options.rl)
  let mut bl = Float::from_double(options.bl)
  let mut rh = Float::from_double(options.rh)
  let mut bh = Float::from_double(options.bh)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let uspan = spans[1]
  let vspan = spans[2]
  if options.analyze != 0 {
    let bytes = info.component_bytes
    let mut u_lo = 0.0F
    let mut v_lo = 0.0F
    let mut u_hi = 0.0F
    let mut v_hi = 0.0F
    if options.analyze == 1 {
      let mut sum_u : Int64 = 0
      let mut sum_v : Int64 = 0
      for y in 0..<uspan.height {
        for x in 0..<uspan.width {
          let uoff = uspan.offset + (y * uspan.width + x) * uspan.step
          let voff = vspan.offset + (y * vspan.width + x) * vspan.step
          sum_u += video_pixel_read(out, uoff, bytes, false).to_int64()
          sum_v += video_pixel_read(out, voff, bytes, false).to_int64()
        }
      }
      let count = Float::from_int(uspan.width * uspan.height)
      u_lo = imax * Float::from_double(sum_u.to_double()) / count - 0.5F
      v_lo = imax * Float::from_double(sum_v.to_double()) / count - 0.5F
      u_hi = u_lo
      v_hi = v_lo
    } else if options.analyze == 2 {
      let mut min_u = max
      let mut min_v = max
      let mut max_u = 0
      let mut max_v = 0
      for y in 0..<uspan.height {
        for x in 0..<uspan.width {
          let uoff = uspan.offset + (y * uspan.width + x) * uspan.step
          let voff = vspan.offset + (y * vspan.width + x) * vspan.step
          let u = video_pixel_read(out, uoff, bytes, false)
          let v = video_pixel_read(out, voff, bytes, false)
          if u < min_u {
            min_u = u
          }
          if v < min_v {
            min_v = v
          }
          if u > max_u {
            max_u = u
          }
          if v > max_v {
            max_v = v
          }
        }
      }
      u_lo = imax * Float::from_int(min_u) - 0.5F
      v_lo = imax * Float::from_int(min_v) - 0.5F
      u_hi = imax * Float::from_int(max_u) - 0.5F
      v_hi = imax * Float::from_int(max_v) - 0.5F
    } else {
      let bytes = info.component_bytes
      let umedian = video_extra6_colorcorrect_median(
        out,
        uspan.offset,
        uspan.width,
        uspan.height,
        uspan.step,
        bytes,
        max,
      )
      let vmedian = video_extra6_colorcorrect_median(
        out,
        vspan.offset,
        vspan.width,
        vspan.height,
        vspan.step,
        bytes,
        max,
      )
      u_lo = imax * Float::from_int(umedian) - 0.5F
      v_lo = imax * Float::from_int(vmedian) - 0.5F
      u_hi = u_lo
      v_hi = v_lo
    }
    bl = -u_lo
    bh = -u_hi
    rl = -v_lo
    rh = -v_hi
  }
  let bd = bh - bl
  let rd = rh - rl
  let (chroma_w, chroma_h) = video_extra6_colorcorrect_chroma(layout)
  let yspan = spans[0]
  let bytes = info.component_bytes
  for y in 0..<uspan.height {
    for x in 0..<uspan.width {
      let yoff = yspan.offset +
        ((y * chroma_h) * yspan.width + x * chroma_w) * yspan.step
      let uoff = uspan.offset + (y * uspan.width + x) * uspan.step
      let voff = vspan.offset + (y * vspan.width + x) * vspan.step
      let yv = Float::from_int(video_pixel_read(out, yoff, bytes, false)) *
        imax
      let uv = Float::from_int(video_pixel_read(out, uoff, bytes, false)) *
        imax -
        0.5F
      let vv = Float::from_int(video_pixel_read(out, voff, bytes, false)) *
        imax -
        0.5F
      let nu = saturation * (uv + yv * bd + bl)
      let nv = saturation * (vv + yv * rd + rl)
      video_pixel_write(
        out,
        uoff,
        bytes,
        false,
        video_extra4_clip_int((nu + 0.5F) * maxf, depth),
      )
      video_pixel_write(
        out,
        voff,
        bytes,
        false,
        video_extra4_clip_int((nv + 0.5F) * maxf, depth),
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra6_gradfun_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian || info.depth != 8 ||
    info.component_bytes != 1 {
    return false
  }
  match layout {
    Packed(1) => info.model is GrayModel && !info.alpha
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      sample_bytes == 1 &&
      !alpha &&
      !info.alpha &&
      !info.full_range
    PlanarYuv(
      sample_bytes~,
      chroma_w_shift~,
      chroma_h_shift~,
      alpha~,
    ) => {
      let sampling_ok = (chroma_w_shift == 1 && chroma_h_shift == 1) ||
        (chroma_w_shift == 1 && chroma_h_shift == 0) ||
        (chroma_w_shift == 0 && chroma_h_shift == 0) ||
        (chroma_w_shift == 2 && chroma_h_shift == 0) ||
        (chroma_w_shift == 2 && chroma_h_shift == 2) ||
        (chroma_w_shift == 0 && chroma_h_shift == 1)
      info.model is YuvModel &&
      sample_bytes == 1 &&
      alpha == info.alpha &&
      !info.alpha &&
      !info.full_range &&
      sampling_ok
    }
    _ => false
  }
}

///|
fn video_extra6_gradfun_chroma_shifts(
  layout : VideoLayout,
) -> (Int32, Int32) {
  match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (chroma_w_shift, chroma_h_shift)
    _ => (0, 0)
  }
}

///|
let video_extra6_gradfun_dither : Array[Int32] = [
  0x00, 0x60, 0x18, 0x78, 0x06, 0x66, 0x1E, 0x7E, 0x40, 0x20, 0x58, 0x38,
  0x46, 0x26, 0x5E, 0x3E, 0x10, 0x70, 0x08, 0x68, 0x16, 0x76, 0x0E, 0x6E,
  0x50, 0x30, 0x48, 0x28, 0x56, 0x36, 0x4E, 0x2E, 0x04, 0x64, 0x1C, 0x7C,
  0x02, 0x62, 0x1A, 0x7A, 0x44, 0x24, 0x5C, 0x3C, 0x42, 0x22, 0x5A, 0x3A,
  0x14, 0x74, 0x0C, 0x6C, 0x12, 0x72, 0x0A, 0x6A, 0x54, 0x34, 0x4C, 0x2C,
  0x52, 0x32, 0x4A, 0x2A,
]

///|
fn video_extra6_gradfun_iabs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn video_extra6_gradfun_blur_line(
  dc : FixedArray[Int32],
  dc_base : Int32,
  buf : FixedArray[Int32],
  buf0_offset : Int32,
  buf1_offset : Int32,
  src : Bytes,
  src_row : Int32,
  src_stride : Int32,
  width : Int32,
) -> Unit {
  for x in 0..<width {
    let at = src_row + x * 2
    let v = buf[buf1_offset + x] +
      (src[at].to_int() & 0xFF) +
      (src[at + 1].to_int() & 0xFF) +
      (src[at + src_stride].to_int() & 0xFF) +
      (src[at + 1 + src_stride].to_int() & 0xFF)
    let old = buf[buf0_offset + x]
    buf[buf0_offset + x] = v
    dc[dc_base + x] = v - old
  }
}

///|
fn video_extra6_gradfun_filter_line(
  dst : FixedArray[Byte],
  dst_row : Int32,
  src : Bytes,
  src_row : Int32,
  dc : FixedArray[Int32],
  dc_base : Int32,
  half_r : Int32,
  width : Int32,
  thresh : Int32,
  dither_row : Int32,
) -> Unit {
  for x in 0..<width {
    let pix = (src[src_row + x].to_int() & 0xFF) << 7
    let delta = dc[dc_base - half_r + x / 2] - pix
    let m0 = (video_extra6_gradfun_iabs(delta) * thresh) >> 16
    let m1 = if 127 - m0 > 0 {
      127 - m0
    } else {
      0
    }
    let m = (m1 * m1 * delta) >> 14
    let dither = video_extra6_gradfun_dither[
      dither_row * 8 + (x & 7)
    ]
    let value = (pix + m + dither) >> 7
    dst[dst_row + x] = video_pixel_clip(value, 0, 255).to_byte()
  }
}

///|
fn video_extra6_gradfun_filter_plane(
  src : Bytes,
  dst : FixedArray[Byte],
  src_offset : Int32,
  dst_offset : Int32,
  width : Int32,
  height : Int32,
  r : Int32,
  thresh : Int32,
) -> Unit {
  let stride = width
  let bstride = ((width + 15) / 16 * 16) / 2
  let dc_factor = (1 << 21) / (r * r)
  let dc_base = 16
  let dc = FixedArray::make(bstride + 16 + 32, 0)
  let buf = FixedArray::make((r + 1) * bstride, 0)
  let half_width = width / 2
  for y in 0..<r {
    video_extra6_gradfun_blur_line(
      dc,
      dc_base,
      buf,
      (y + 1) * bstride,
      y * bstride,
      src,
      src_offset + 2 * y * stride,
      stride,
      half_width,
    )
  }
  let half_r = r / 2
  let mut y = r
  while true {
    if y + 1 < height - r {
      let mod = ((y + r) / 2) % r
      let buf0 = (mod + 1) * bstride
      let prev = if mod != 0 {
        mod - 1
      } else {
        r - 1
      }
      let buf1 = (prev + 1) * bstride
      video_extra6_gradfun_blur_line(
        dc,
        dc_base,
        buf,
        buf0,
        buf1,
        src,
        src_offset + (y + r) * stride,
        stride,
        half_width,
      )
      let mut v = 0
      for x in 0..<r {
        v += dc[dc_base + x]
      }
      for x in r..<half_width {
        v += dc[dc_base + x] - dc[dc_base + x - r]
        let scaled = (v.to_int64() * dc_factor.to_int64()) >> 16
        dc[dc_base + x - r] = scaled.to_int()
      }
      let end = (width + r + 1) / 2
      for x in half_width..<end {
        let scaled = (v.to_int64() * dc_factor.to_int64()) >> 16
        dc[dc_base + x - r] = scaled.to_int()
      }
      for x in -half_r..<0 {
        dc[dc_base + x] = dc[dc_base]
      }
    }
    if y == r {
      for row in 0..<r {
        video_extra6_gradfun_filter_line(
          dst,
          dst_offset + row * stride,
          src,
          src_offset + row * stride,
          dc,
          dc_base,
          half_r,
          width,
          thresh,
          row & 7,
        )
      }
    }
    video_extra6_gradfun_filter_line(
      dst,
      dst_offset + y * stride,
      src,
      src_offset + y * stride,
      dc,
      dc_base,
      half_r,
      width,
      thresh,
      y & 7,
    )
    y += 1
    if y >= height {
      break
    }
    video_extra6_gradfun_filter_line(
      dst,
      dst_offset + y * stride,
      src,
      src_offset + y * stride,
      dc,
      dc_base,
      half_r,
      width,
      thresh,
      y & 7,
    )
    y += 1
    if y >= height {
      break
    }
  }
}

///|
fn video_pixel_gradfun(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoGradFunOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra6_gradfun_compatible(layout, info) {
    raise VideoGeometryError("gradfun does not support this pixel format")
  }
  let strength = Float::from_double(options.strength)
  let thresh = video_pixel_trunc(
    (Float::from_int(32768) / strength).to_double(),
  )
  let radius = ((options.radius + 1) & -2).max(4).min(32)
  let (hsub, vsub) = video_extra6_gradfun_chroma_shifts(layout)
  let chroma_r = ((((radius >> hsub) + (radius >> vsub)) / 2) + 1 & -2)
    .max(4)
    .min(32)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    let span = spans[p]
    let r = if p == 0 {
      radius
    } else {
      chroma_r
    }
    if span.width.min(span.height) > 2 * r {
      video_extra6_gradfun_filter_plane(
        frame.data,
        out,
        span.offset,
        span.offset,
        span.width,
        span.height,
        r,
        thresh,
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
