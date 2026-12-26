// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_deband.c, libavfilter/vf_chromashift.c (including the
// rgbashift filter) and libavfilter/vf_monochrome.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2015 Niklas Haas
// Copyright (c) 2015 Paul B Mahol
// Copyright (c) 2018 Paul B Mahol
// Copyright (c) 2021 Paul B Mahol
//
// vf_deband.c is distributed under the MIT license:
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
// vf_chromashift.c and vf_monochrome.c are LGPL-2.1-or-later; this port keeps
// the same license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `deband` options: per-plane thresholds, range, direction, blur and
/// plane coupling.
pub(all) struct VideoDebandOptions {
  thr1 : Double
  thr2 : Double
  thr3 : Double
  thr4 : Double
  range : Int32
  direction : Double
  blur : Bool
  coupling : Bool
}

///|
/// `chromashift` options: U/V horizontal and vertical shifts and edge mode
/// (0 smear, 1 wrap).
pub(all) struct VideoChromaShiftOptions {
  cbh : Int32
  cbv : Int32
  crh : Int32
  crv : Int32
  edge : Int32
}

///|
/// `rgbashift` options: per-channel plane shifts and edge mode
/// (0 smear, 1 wrap).
pub(all) struct VideoRgbaShiftOptions {
  rh : Int32
  rv : Int32
  gh : Int32
  gv : Int32
  bh : Int32
  bv : Int32
  ah : Int32
  av : Int32
  edge : Int32
}

///|
/// `monochrome` options: chroma spot, filter size and highlight strength.
pub(all) struct VideoMonochromeOptions {
  cb : Double
  cr : Double
  size : Double
  high : Double
}

///|
fn video_extra7_sampling(width_shift : Int32, height_shift : Int32) -> Int32 {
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
fn video_extra7_deband_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
  coupling : Bool,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    Packed(_) =>
      info.model is GrayModel &&
      !coupling &&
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
      let sampling = video_extra7_sampling(chroma_w_shift, chroma_h_shift)
      let allowed = if info.depth == 8 {
        if info.full_range {
          !info.alpha &&
          (sampling == 444 ||
          sampling == 422 ||
          sampling == 420 ||
          sampling == 411 ||
          sampling == 440)
        } else if info.alpha {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          sampling == 444 ||
          sampling == 422 ||
          sampling == 420 ||
          sampling == 411 ||
          sampling == 410 ||
          sampling == 440
        }
      } else if info.depth == 9 {
        !info.full_range && (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 10 {
        !info.full_range &&
        info.alpha &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 12 || info.depth == 14 {
        !info.full_range &&
        !info.alpha &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 16 {
        !info.full_range && (sampling == 420 || sampling == 422 || sampling == 444)
      } else {
        false
      }
      info.model is YuvModel &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha &&
      allowed &&
      (!coupling || sampling == 444)
    }
    PlanarRgb(sample_bytes~, alpha~) => {
      let depth_ok = if alpha {
        info.depth == 8 || info.depth == 16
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
fn video_extra7_deband_frand(x : Int32, y : Int32) -> Float {
  let r = av_sinf(
    Float::from_int(x) * Float::from_double(12.9898) +
    Float::from_int(y) * Float::from_double(78.233),
  ) *
    Float::from_double(43758.545)
  r - Float::from_double(r.to_double().floor())
}

///|
fn video_extra7_abs_int(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn video_extra7_fabsf(value : Float) -> Float {
  if value < 0.0F {
    -value
  } else {
    value
  }
}

///|
fn video_extra7_wrap_index(value : Int32, length : Int32) -> Int32 {
  let r = value % length
  if r < 0 {
    r + length
  } else {
    r
  }
}

///|
fn video_extra7_sample_offset(
  span : VideoPlaneSpan,
  row : Int32,
  col : Int32,
) -> Int32 {
  span.offset + (row * span.width + col) * span.step
}

///|
fn video_pixel_deband(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDebandOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra7_deband_compatible(layout, info, options.coupling) {
    raise VideoGeometryError("deband does not support this pixel format")
  }
  let max = (1 << info.depth) - 1
  let maxf = Float::from_int(max)
  let thresholds = FixedArray::make(4, 0)
  let raw_thr = FixedArray::from_array([
    options.thr1,
    options.thr2,
    options.thr3,
    options.thr4,
  ])
  for p in 0..<4 {
    let value = maxf * Float::from_double(raw_thr[p])
    thresholds[p] = video_pixel_trunc(value.to_double())
  }
  let x_pos = FixedArray::make(frame.width * frame.height, 0)
  let y_pos = FixedArray::make(frame.width * frame.height, 0)
  let direction = Float::from_double(options.direction)
  let range = options.range
  for y in 0..<frame.height {
    for x in 0..<frame.width {
      let r = video_extra7_deband_frand(x, y)
      let dir = if direction < 0.0F {
        -direction
      } else {
        r * direction
      }
      let dist = if range < 0 {
        -range
      } else {
        video_pixel_trunc((r * Float::from_int(range)).to_double())
      }
      let at = y * frame.width + x
      x_pos[at] = video_pixel_trunc(
        (av_cosf(dir) * Float::from_int(dist)).to_double(),
      )
      y_pos[at] = video_pixel_trunc(
        (av_sinf(dir) * Float::from_int(dist)).to_double(),
      )
    }
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  let blur = options.blur
  if options.coupling {
    let srcs = FixedArray::make(4, 0)
    let avgs = FixedArray::make(4, 0)
    for y in 0..<frame.height {
      for x in 0..<frame.width {
        let at = y * frame.width + x
        let xp = x_pos[at]
        let yp = y_pos[at]
        let mut all_match = true
        for p in 0..<spans.length() {
          let span = spans[p]
          let w = span.width - 1
          let h = span.height - 1
          let x0 = video_pixel_clip(x + xp, 0, w)
          let x1 = video_pixel_clip(x - xp, 0, w)
          let y0 = video_pixel_clip(y + yp, 0, h)
          let y1 = video_pixel_clip(y - yp, 0, h)
          let ref0 = video_pixel_read(
            src,
            span.offset + (y0 * span.width + x0) * span.step,
            bytes,
            false,
          )
          let ref1 = video_pixel_read(
            src,
            span.offset + (y1 * span.width + x0) * span.step,
            bytes,
            false,
          )
          let ref2 = video_pixel_read(
            src,
            span.offset + (y1 * span.width + x1) * span.step,
            bytes,
            false,
          )
          let ref3 = video_pixel_read(
            src,
            span.offset + (y0 * span.width + x1) * span.step,
            bytes,
            false,
          )
          let src0 = video_pixel_read(
            src,
            span.offset + (y * span.width + x) * span.step,
            bytes,
            false,
          )
          let avg = (ref0 + ref1 + ref2 + ref3) / 4
          let thr = thresholds[p]
          let matched = if blur {
            video_extra7_abs_int(src0 - avg) < thr
          } else {
            video_extra7_abs_int(src0 - ref0) < thr &&
            video_extra7_abs_int(src0 - ref1) < thr &&
            video_extra7_abs_int(src0 - ref2) < thr &&
            video_extra7_abs_int(src0 - ref3) < thr
          }
          srcs[p] = src0
          avgs[p] = avg
          if !matched {
            all_match = false
          }
        }
        for p in 0..<spans.length() {
          let span = spans[p]
          let value = if all_match {
            avgs[p]
          } else {
            srcs[p]
          }
          video_pixel_write(
            out,
            span.offset + (y * span.width + x) * span.step,
            bytes,
            false,
            value,
          )
        }
      }
    }
  } else {
    for p in 0..<spans.length() {
      let span = spans[p]
      let thr = thresholds[p]
      let w = span.width - 1
      let h = span.height - 1
      for y in 0..<span.height {
        for x in 0..<span.width {
          let at = y * frame.width + x
          let xp = x_pos[at]
          let yp = y_pos[at]
          let x0 = video_pixel_clip(x + xp, 0, w)
          let x1 = video_pixel_clip(x - xp, 0, w)
          let y0 = video_pixel_clip(y + yp, 0, h)
          let y1 = video_pixel_clip(y - yp, 0, h)
          let ref0 = video_pixel_read(
            src,
            span.offset + (y0 * span.width + x0) * span.step,
            bytes,
            false,
          )
          let ref1 = video_pixel_read(
            src,
            span.offset + (y1 * span.width + x0) * span.step,
            bytes,
            false,
          )
          let ref2 = video_pixel_read(
            src,
            span.offset + (y1 * span.width + x1) * span.step,
            bytes,
            false,
          )
          let ref3 = video_pixel_read(
            src,
            span.offset + (y0 * span.width + x1) * span.step,
            bytes,
            false,
          )
          let src0 = video_pixel_read(
            src,
            span.offset + (y * span.width + x) * span.step,
            bytes,
            false,
          )
          let avg = (ref0 + ref1 + ref2 + ref3) / 4
          let matched = if blur {
            video_extra7_abs_int(src0 - avg) < thr
          } else {
            video_extra7_abs_int(src0 - ref0) < thr &&
            video_extra7_abs_int(src0 - ref1) < thr &&
            video_extra7_abs_int(src0 - ref2) < thr &&
            video_extra7_abs_int(src0 - ref3) < thr
          }
          video_pixel_write(
            out,
            span.offset + (y * span.width + x) * span.step,
            bytes,
            false,
            if matched {
              avg
            } else {
              src0
            },
          )
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra7_chromashift_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    PlanarYuv(
      sample_bytes~,
      chroma_w_shift~,
      chroma_h_shift~,
      alpha~,
    ) => {
      let sampling = video_extra7_sampling(chroma_w_shift, chroma_h_shift)
      let allowed = if info.depth == 8 {
        if info.full_range {
          !info.alpha &&
          (sampling == 444 ||
          sampling == 440 ||
          sampling == 422 ||
          sampling == 420 ||
          sampling == 411)
        } else if info.alpha {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          sampling == 444 ||
          sampling == 440 ||
          sampling == 422 ||
          sampling == 420 ||
          sampling == 411 ||
          sampling == 410
        }
      } else if info.depth == 9 {
        !info.full_range &&
        !info.alpha &&
        (sampling == 420 || sampling == 422 || sampling == 444)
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
        sampling == 440) &&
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
    _ => false
  }
}

///|
fn video_pixel_chromashift(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoChromaShiftOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra7_chromashift_compatible(layout, info) {
    raise VideoGeometryError("chromashift does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let uspan = spans[1]
  let vspan = spans[2]
  let bytes = info.component_bytes
  let w = uspan.width
  let h = uspan.height
  let wrap = options.edge != 0
  for y in 0..<h {
    for x in 0..<w {
      let ux = if wrap {
        video_extra7_wrap_index(x - options.cbh, w)
      } else {
        video_pixel_clip(x - options.cbh, 0, w - 1)
      }
      let uy = if wrap {
        video_extra7_wrap_index(y - options.cbv, h)
      } else {
        video_pixel_clip(y - options.cbv, 0, h - 1)
      }
      let vx = if wrap {
        video_extra7_wrap_index(x - options.crh, w)
      } else {
        video_pixel_clip(x - options.crh, 0, w - 1)
      }
      let vy = if wrap {
        video_extra7_wrap_index(y - options.crv, h)
      } else {
        video_pixel_clip(y - options.crv, 0, h - 1)
      }
      let u = video_pixel_read(
        src,
        uspan.offset + (uy * uspan.width + ux) * uspan.step,
        bytes,
        false,
      )
      let v = video_pixel_read(
        src,
        vspan.offset + (vy * vspan.width + vx) * vspan.step,
        bytes,
        false,
      )
      video_pixel_write(
        out,
        uspan.offset + (y * uspan.width + x) * uspan.step,
        bytes,
        false,
        u,
      )
      video_pixel_write(
        out,
        vspan.offset + (y * vspan.width + x) * vspan.step,
        bytes,
        false,
        v,
      )
    }
  }
  if spans.length() >= 4 {
    let alpha = spans[3]
    let end = alpha.offset + alpha.width * alpha.height * alpha.step
    for i in alpha.offset..<end {
      out[i] = (0 : Byte)
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra7_rgbashift_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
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
fn video_extra7_shift_plane(
  src : FixedArray[Byte],
  out : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  horizontal : Int32,
  vertical : Int32,
  edge : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  let wrap = edge != 0
  for y in 0..<h {
    for x in 0..<w {
      let sx = if wrap {
        video_extra7_wrap_index(x - horizontal, w)
      } else {
        video_pixel_clip(x - horizontal, 0, w - 1)
      }
      let sy = if wrap {
        video_extra7_wrap_index(y - vertical, h)
      } else {
        video_pixel_clip(y - vertical, 0, h - 1)
      }
      let value = video_pixel_read(
        src,
        span.offset + (sy * span.width + sx) * span.step,
        bytes,
        false,
      )
      video_pixel_write(
        out,
        span.offset + (y * span.width + x) * span.step,
        bytes,
        false,
        value,
      )
    }
  }
}

///|
fn video_extra7_shift_alpha_plane(
  src : FixedArray[Byte],
  out : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  horizontal : Int32,
  vertical : Int32,
  edge : Int32,
) -> Unit {
  let w = span.width
  let h = span.height
  let wrap = edge != 0
  for y in 0..<h {
    for x in 0..<w {
      let sx = if wrap {
        video_extra7_wrap_index(x - horizontal, w)
      } else {
        video_pixel_clip(x - horizontal, 0, w - 1)
      }
      let sy = if wrap {
        // Matches FFmpeg rgbawrap_slice(): the alpha row index uses x.
        video_extra7_wrap_index(x - vertical, h)
      } else {
        video_pixel_clip(y - vertical, 0, h - 1)
      }
      let value = video_pixel_read(
        src,
        span.offset + (sy * span.width + sx) * span.step,
        bytes,
        false,
      )
      video_pixel_write(
        out,
        span.offset + (y * span.width + x) * span.step,
        bytes,
        false,
        value,
      )
    }
  }
}

///|
fn video_pixel_rgbashift(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoRgbaShiftOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra7_rgbashift_compatible(layout, info) {
    raise VideoGeometryError("rgbashift does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  let edge = options.edge
  video_extra7_shift_plane(
    src,
    out,
    spans[info.red],
    bytes,
    options.rh,
    options.rv,
    edge,
  )
  video_extra7_shift_plane(
    src,
    out,
    spans[info.green],
    bytes,
    options.gh,
    options.gv,
    edge,
  )
  video_extra7_shift_plane(
    src,
    out,
    spans[info.blue],
    bytes,
    options.bh,
    options.bv,
    edge,
  )
  if spans.length() >= 4 {
    video_extra7_shift_alpha_plane(
      src,
      out,
      spans[3],
      bytes,
      options.ah,
      options.av,
      edge,
    )
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra7_monochrome_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    PlanarYuv(
      sample_bytes~,
      chroma_w_shift~,
      chroma_h_shift~,
      alpha~,
    ) => {
      let sampling = video_extra7_sampling(chroma_w_shift, chroma_h_shift)
      let allowed = if info.depth == 8 {
        if info.full_range {
          !info.alpha &&
          (sampling == 444 ||
          sampling == 440 ||
          sampling == 422 ||
          sampling == 420 ||
          sampling == 411)
        } else if info.alpha {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          sampling == 444 ||
          sampling == 440 ||
          sampling == 422 ||
          sampling == 420 ||
          sampling == 411 ||
          sampling == 410
        }
      } else if info.depth == 9 {
        !info.full_range &&
        (sampling == 420 ||
        sampling == 422 ||
        sampling == 444) &&
        (!info.alpha || sampling == 444)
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
        sampling == 440) &&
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
    _ => false
  }
}

///|
fn video_extra7_monochrome_envelope(x : Float) -> Float {
  let beta = Float::from_double(0.6)
  if x < beta {
    let tmp = video_extra7_fabsf(x / beta - 1.0F)
    1.0F - tmp * tmp
  } else {
    let tmp = (1.0F - x) / (1.0F - beta)
    tmp * tmp * (3.0F - 2.0F * tmp)
  }
}

///|
fn video_extra7_monochrome_filter(
  b : Float,
  r : Float,
  u : Float,
  v : Float,
  size : Float,
) -> Float {
  let du = b - u
  let dv = r - v
  let value = video_extra4_clipf((du * du + dv * dv) * size, 0.0F, 1.0F)
  av_expf(-value)
}

///|
fn video_pixel_monochrome(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoMonochromeOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra7_monochrome_compatible(layout, info) {
    raise VideoGeometryError("monochrome does not support this pixel format")
  }
  let (subw, subh) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (chroma_w_shift, chroma_h_shift)
    _ => raise VideoGeometryError("monochrome requires planar YUV")
  }
  let depth = info.depth
  let max = (1 << depth) - 1
  let maxf = Float::from_int(max)
  let imax = 1.0F / maxf
  let high = Float::from_double(options.high)
  let ihigh = 1.0F - high
  let size = 1.0F / Float::from_double(options.size)
  let b = Float::from_double(options.cb) * 0.5F
  let r = Float::from_double(options.cr) * 0.5F
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let yspan = spans[0]
  let uspan = spans[1]
  let vspan = spans[2]
  let bytes = info.component_bytes
  for y in 0..<frame.height {
    let cy = y >> subh
    for x in 0..<frame.width {
      let cx = x >> subw
      let yv = Float::from_int(
        video_pixel_read(
          src,
          yspan.offset + (y * yspan.width + x) * yspan.step,
          bytes,
          false,
        ),
      ) *
        imax
      let uv = Float::from_int(
        video_pixel_read(
          src,
          uspan.offset + (cy * uspan.width + cx) * uspan.step,
          bytes,
          false,
        ),
      ) *
        imax -
        0.5F
      let vv = Float::from_int(
        video_pixel_read(
          src,
          vspan.offset + (cy * vspan.width + cx) * vspan.step,
          bytes,
          false,
        ),
      ) *
        imax -
        0.5F
      let ny0 = video_extra7_monochrome_filter(b, r, uv, vv, size)
      let tt = video_extra7_monochrome_envelope(yv)
      let t = tt + (1.0F - tt) * ihigh
      let ny = (1.0F - t) * yv + t * ny0 * yv
      let value = video_pixel_clip(
        video_filter_llrint((ny * maxf).to_double()).to_int(),
        0,
        max,
      )
      video_pixel_write(
        out,
        yspan.offset + (y * yspan.width + x) * yspan.step,
        bytes,
        false,
        value,
      )
    }
  }
  let half = 1 << (depth - 1)
  for p in 1..<3 {
    let span = spans[p]
    for y in 0..<span.height {
      for x in 0..<span.width {
        video_pixel_write(
          out,
          span.offset + (y * span.width + x) * span.step,
          bytes,
          false,
          half,
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
