// Additional video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_colorconstancy.c (the greyedge filter),
// libavfilter/vf_copy.c and libavfilter/vf_null.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// greyedge (vf_colorconstancy.c): Copyright (c) 2018 Mina Sami
// copy (vf_copy.c) and null (vf_null.c): no additional copyright notice.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `greyedge` options: differentiation order, Minkowski norm and Gaussian
/// sigma.
pub(all) struct VideoGreyEdgeOptions {
  difford : Int32
  minknorm : Int32
  sigma : Double
}

///|
fn video_extra22_greyedge_conv_x(
  src : FixedArray[Byte],
  offset : Int32,
  width : Int32,
  height : Int32,
  gauss : FixedArray[Double],
  filtersize : Int32,
  center : Int32,
  dst : FixedArray[Double],
) -> Unit {
  for r in 0..<height {
    for c in 0..<width {
      let mut acc = 0.0
      for g in 0..<filtersize {
        let cc = video_pixel_clip(c + g - center, 0, width - 1)
        let v = (src[offset + r * width + cc].to_int() & 0xFF).to_double()
        acc = acc + v * gauss[g]
      }
      dst[r * width + c] = acc
    }
  }
}

///|
fn video_extra22_greyedge_conv_y(
  src : FixedArray[Double],
  width : Int32,
  height : Int32,
  gauss : FixedArray[Double],
  filtersize : Int32,
  center : Int32,
  dst : FixedArray[Double],
) -> Unit {
  for c in 0..<width {
    for r in 0..<height {
      let mut acc = 0.0
      for g in 0..<filtersize {
        let rr = video_pixel_clip(r + g - center, 0, height - 1)
        acc = acc + src[rr * width + c] * gauss[g]
      }
      dst[r * width + c] = acc
    }
  }
}

///|
fn video_extra22_greyedge_plane(
  src : FixedArray[Byte],
  offset : Int32,
  width : Int32,
  height : Int32,
  gauss0 : FixedArray[Double],
  gauss1 : FixedArray[Double],
  gauss2 : FixedArray[Double],
  filtersize : Int32,
  center : Int32,
  difford : Int32,
  minknorm : Int32,
  sigma : Double,
) -> Double {
  let n = width * height
  let d0 = FixedArray::make(n, 0.0)
  let d1 = FixedArray::make(n, 0.0)
  let d2 = FixedArray::make(n, 0.0)
  let d3 = FixedArray::make(n, 0.0)
  if difford == 0 {
    if sigma == 0.0 {
      video_extra22_greyedge_conv_x(
        src,
        offset,
        width,
        height,
        gauss0,
        filtersize,
        center,
        d1,
      )
    } else {
      video_extra22_greyedge_conv_x(
        src,
        offset,
        width,
        height,
        gauss0,
        filtersize,
        center,
        d0,
      )
      video_extra22_greyedge_conv_y(
        d0,
        width,
        height,
        gauss0,
        filtersize,
        center,
        d1,
      )
    }
  } else if difford == 1 {
    video_extra22_greyedge_conv_x(
      src,
      offset,
      width,
      height,
      gauss1,
      filtersize,
      center,
      d0,
    )
    video_extra22_greyedge_conv_y(
      d0,
      width,
      height,
      gauss0,
      filtersize,
      center,
      d1,
    )
    video_extra22_greyedge_conv_x(
      src,
      offset,
      width,
      height,
      gauss0,
      filtersize,
      center,
      d0,
    )
    video_extra22_greyedge_conv_y(
      d0,
      width,
      height,
      gauss1,
      filtersize,
      center,
      d2,
    )
    for i in 0..<n {
      let dx = d1[i]
      let dy = d2[i]
      d1[i] = av_pow(
        av_pow(dx, 2.0) + av_pow(dy, 2.0),
        0.5,
      )
    }
  } else {
    video_extra22_greyedge_conv_x(
      src,
      offset,
      width,
      height,
      gauss2,
      filtersize,
      center,
      d0,
    )
    video_extra22_greyedge_conv_y(
      d0,
      width,
      height,
      gauss0,
      filtersize,
      center,
      d1,
    )
    video_extra22_greyedge_conv_x(
      src,
      offset,
      width,
      height,
      gauss0,
      filtersize,
      center,
      d0,
    )
    video_extra22_greyedge_conv_y(
      d0,
      width,
      height,
      gauss2,
      filtersize,
      center,
      d2,
    )
    video_extra22_greyedge_conv_x(
      src,
      offset,
      width,
      height,
      gauss1,
      filtersize,
      center,
      d0,
    )
    video_extra22_greyedge_conv_y(
      d0,
      width,
      height,
      gauss1,
      filtersize,
      center,
      d3,
    )
    for i in 0..<n {
      let dx = d1[i]
      let dy = d2[i]
      let dxy = d3[i]
      d1[i] = av_pow(
        av_pow(dx, 2.0) + 4.0 * av_pow(dxy, 2.0) + av_pow(dy, 2.0),
        0.5,
      )
    }
  }
  let white = if minknorm == 0 {
    let mut best = 0.0
    for r in 0..<height {
      for c in 0..<width {
        let idx = r * width + c
        let img = src[offset + idx].to_int() & 0xFF
        if img < 255 {
          let value = d1[idx].abs()
          if value > best {
            best = value
          }
        }
      }
    }
    best
  } else {
    let mut sum = 0.0
    for r in 0..<height {
      for c in 0..<width {
        let idx = r * width + c
        let img = src[offset + idx].to_int() & 0xFF
        if img < 255 {
          sum = sum +
            av_pow((d1[idx] / 255.0).abs(), minknorm.to_double())
        }
      }
    }
    av_pow(sum, 1.0 / minknorm.to_double())
  }
  white
}

///|
fn video_pixel_greyedge(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoGreyEdgeOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid = match layout {
    PlanarRgb(sample_bytes~, alpha~) =>
      sample_bytes == 1 &&
      !alpha &&
      (info.model is RgbModel) &&
      info.depth == 8 &&
      !info.is_float &&
      !info.big_endian
    _ => false
  }
  if !valid {
    raise VideoGeometryError("greyedge does not support this pixel format")
  }
  let difford = options.difford
  let minknorm = options.minknorm
  let sigma = options.sigma
  let break_off = (3.0 * sigma + 0.5).floor()
  if break_off == 0.0 && difford != 0 {
    raise VideoGeometryError(
      "floor(3 * sigma) must be > 0 when difford > 0",
    )
  }
  let filtersize = (2 * break_off.to_int() + 1)
  let center = filtersize >> 2
  let gauss0 = FixedArray::make(filtersize, 0.0)
  let gauss1 = FixedArray::make(filtersize, 0.0)
  let gauss2 = FixedArray::make(filtersize, 0.0)
  if sigma == 0.0 {
    gauss0[0] = 1.0
  } else {
    let mut sum1 = 0.0
    let sigma2 = av_pow(sigma, 2.0)
    let norm = av_pow(2.0 * 3.14159265358979323846, 0.5) * sigma
    for i in 0..<filtersize {
      let x = (i - center).to_double()
      let value = av_exp(-av_pow(x, 2.0) / (2.0 * sigma2)) / norm
      gauss0[i] = value
      sum1 = sum1 + value
    }
    for i in 0..<filtersize {
      gauss0[i] = gauss0[i] / sum1
    }
  }
  if difford > 0 {
    let mut sum1 = 0.0
    let sigma2 = av_pow(sigma, 2.0)
    for i in 0..<filtersize {
      let x = (i - center).to_double()
      let value = -(x / sigma2) * gauss0[i]
      gauss1[i] = value
      sum1 = sum1 + value * x
    }
    for i in 0..<filtersize {
      gauss1[i] = gauss1[i] / sum1
    }
    if difford > 1 {
      let mut sum1 = 0.0
      let sigma2 = av_pow(sigma, 2.0)
      let sigma4 = av_pow(sigma, 4.0)
      for i in 0..<filtersize {
        let x = (i - center).to_double()
        let value = (av_pow(x, 2.0) / sigma4 - 1.0 / sigma2) * gauss0[i]
        gauss2[i] = value
        sum1 = sum1 + value
      }
      let mut sum2 = 0.0
      for i in 0..<filtersize {
        let x = (i - center).to_double()
        gauss2[i] = gauss2[i] - sum1 / filtersize.to_double()
        sum2 = sum2 + 0.5 * x * x * gauss2[i]
      }
      for i in 0..<filtersize {
        gauss2[i] = gauss2[i] / sum2
      }
    }
  }
  let src = frame.data.to_fixedarray()
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let white = FixedArray::make(3, 1.0)
  for p in 0..<3 {
    let span = spans[p]
    white[p] = video_extra22_greyedge_plane(
      src,
      span.offset,
      span.width,
      span.height,
      gauss0,
      gauss1,
      gauss2,
      filtersize,
      center,
      difford,
      minknorm,
      sigma,
    )
  }
  let abs_val = av_pow(
    av_pow(white[0], 2.0) + av_pow(white[1], 2.0) + av_pow(white[2], 2.0),
    0.5,
  )
  if abs_val == 0.0 {
    for p in 0..<3 {
      white[p] = 1.0
    }
  } else {
    for p in 0..<3 {
      white[p] = white[p] / abs_val
      if white[p] == 0.0 {
        white[p] = 1.0
      }
    }
  }
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  let sqrt3 = 1.73205080757
  for p in 0..<3 {
    let span = spans[p]
    let total = span.width * span.height
    for i in 0..<total {
      let v = (src[span.offset + i].to_int() & 0xFF).to_double()
      let temp = v / (white[p] * sqrt3)
      let value = video_pixel_clip_uint8_double(temp + 0.5)
      out[span.offset + i] = value.to_byte()
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
