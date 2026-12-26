// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_convolution.c and libavfilter/convolution.h
// (the prewitt, sobel, roberts, kirsch and scharr operator filters).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2012-2013 Oka Motofumi (chikuzen.mo at gmail dot com)
// Copyright (c) 2015 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `prewitt`, `sobel`, `roberts`, `kirsch` and `scharr` common options:
/// plane mask, result scale and delta bias.
pub(all) struct VideoEdgeOperatorOptions {
  planes : Int32
  scale : Double
  delta : Double
}

///|
fn video_extra20_operator_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      if info.model != YuvModel ||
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
        if sampling != 420 && sampling != 422 && sampling != 444 {
          false
        } else {
          match info.depth {
            8 | 9 | 10 | 16 => true
            12 => sampling == 422 || sampling == 444
            _ => false
          }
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
      if info.model != RgbModel ||
        sample_bytes != info.component_bytes ||
        alpha != info.alpha {
        return false
      }
      if alpha {
        match info.depth {
          8 | 10 | 12 | 16 => true
          _ => false
        }
      } else {
        match info.depth {
          8 | 9 | 10 | 12 | 14 | 16 => true
          _ => false
        }
      }
    }
    Packed(step) =>
      info.model is GrayModel &&
      !info.alpha &&
      ((info.depth == 8 && step == 1) ||
      ((info.depth == 9 ||
      info.depth == 10 ||
      info.depth == 12 ||
      info.depth == 14 ||
      info.depth == 16) &&
      step == 2))
    _ => false
  }
}

///|
fn video_extra20_mirror(x : Int32, w : Int32) -> Int32 {
  if w == 0 {
    return 0
  }
  let mut v = x
  while v < 0 || v > w {
    v = -v
    if v < 0 {
      v += 2 * w
    }
  }
  v
}

///|
fn video_extra20_sqrtf(v : Float) -> Float {
  let d = v.to_double()
  if d <= 0.0 {
    0.0F
  } else {
    Float::from_double(d.sqrt())
  }
}

///|
fn video_extra20_clip_result(value : Float, max_value : Int32) -> Int32 {
  let i = video_pixel_trunc(value.to_double())
  if i < 0 {
    0
  } else if i > max_value {
    max_value
  } else {
    i
  }
}

///|
fn video_extra20_read_pixel(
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
fn video_pixel_edge_operator(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoEdgeOperatorOptions,
  kind : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra20_operator_compatible(layout, info) {
    raise VideoGeometryError(
      "edge operator does not support this pixel format",
    )
  }
  if options.planes < 0 || options.planes > 15 {
    raise VideoGeometryError("edge operator: planes must be 0 to 15")
  }
  let scale = Float::from_double(options.scale)
  let delta = Float::from_double(options.delta)
  let max_value = (1 << info.depth) - 1
  let bytes = info.component_bytes
  let width = frame.width
  let height = frame.height
  let spans = video_pixel_plane_spans(width, height, video_planes(layout))
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  for plane in 0..<spans.length() {
    if ((1 << plane) & options.planes) == 0 {
      continue
    }
    let span = spans[plane]
    let pw = span.width
    let ph = span.height
    for y in 0..<ph {
      let ym = video_extra20_mirror(y - 1, ph - 1)
      let yp = video_extra20_mirror(y + 1, ph - 1)
      for x in 0..<pw {
        let xm = video_extra20_mirror(x - 1, pw - 1)
        let xp = video_extra20_mirror(x + 1, pw - 1)
        let c0 = video_extra20_read_pixel(src, span, xm, ym, bytes)
        let c1 = video_extra20_read_pixel(src, span, x, ym, bytes)
        let c2 = video_extra20_read_pixel(src, span, xp, ym, bytes)
        let c3 = video_extra20_read_pixel(src, span, xm, y, bytes)
        let c4 = video_extra20_read_pixel(src, span, x, y, bytes)
        let c5 = video_extra20_read_pixel(src, span, xp, y, bytes)
        let c6 = video_extra20_read_pixel(src, span, xm, yp, bytes)
        let c7 = video_extra20_read_pixel(src, span, x, yp, bytes)
        let c8 = video_extra20_read_pixel(src, span, xp, yp, bytes)
        let mut result : Int32 = 0
        if kind == 0 {
          // prewitt
          let suma = -c0 - c1 - c2 + c6 + c7 + c8
          let sumb = -c0 + c2 - c3 + c5 - c6 + c8
          let fa = Float::from_int(suma)
          let fb = Float::from_int(sumb)
          let mag = video_extra20_sqrtf(fa * fa + fb * fb) * scale + delta
          result = video_extra20_clip_result(mag, max_value)
        } else if kind == 1 {
          // sobel
          let suma = -c0 - 2 * c1 - c2 + c6 + 2 * c7 + c8
          let sumb = -c0 + c2 - 2 * c3 + 2 * c5 - c6 + c8
          let fa = Float::from_int(suma)
          let fb = Float::from_int(sumb)
          let mag = video_extra20_sqrtf(fa * fa + fb * fb) * scale + delta
          result = video_extra20_clip_result(mag, max_value)
        } else if kind == 2 {
          // roberts
          let suma = c0 - c1
          let sumb = c4 - c3
          let fa = Float::from_int(suma)
          let fb = Float::from_int(sumb)
          let mag = video_extra20_sqrtf(fa * fa + fb * fb) * scale + delta
          result = video_extra20_clip_result(mag, max_value)
        } else if kind == 3 {
          // kirsch
          let sum0 = c0 * 5 + c1 * 5 + c2 * 5 - c3 * 3 - c5 * 3 - c6 * 3 -
            c7 * 3 - c8 * 3
          let sum1 = -c0 * 3 + c1 * 5 + c2 * 5 + c3 * 5 - c5 * 3 - c6 * 3 -
            c7 * 3 - c8 * 3
          let sum2 = -c0 * 3 - c1 * 3 + c2 * 5 + c3 * 5 + c5 * 5 - c6 * 3 -
            c7 * 3 - c8 * 3
          let sum3 = -c0 * 3 - c1 * 3 - c2 * 3 + c3 * 5 + c5 * 5 + c6 * 5 -
            c7 * 3 - c8 * 3
          let sum4 = -c0 * 3 - c1 * 3 - c2 * 3 - c3 * 3 + c5 * 5 + c6 * 5 +
            c7 * 5 - c8 * 3
          let sum5 = -c0 * 3 - c1 * 3 - c2 * 3 - c3 * 3 - c5 * 3 + c6 * 5 +
            c7 * 5 + c8 * 5
          let sum6 = c0 * 5 - c1 * 3 - c2 * 3 - c3 * 3 - c5 * 3 - c6 * 3 +
            c7 * 5 + c8 * 5
          let sum7 = c0 * 5 + c1 * 5 - c2 * 3 - c3 * 3 - c5 * 3 - c6 * 3 -
            c7 * 3 + c8 * 5
          let mut best = sum0
          if sum1 > best {
            best = sum1
          }
          if sum2 > best {
            best = sum2
          }
          if sum3 > best {
            best = sum3
          }
          if sum4 > best {
            best = sum4
          }
          if sum5 > best {
            best = sum5
          }
          if sum6 > best {
            best = sum6
          }
          if sum7 > best {
            best = sum7
          }
          let abs_best = if best < 0 { -best } else { best }
          let value = Float::from_int(abs_best) * scale + delta
          result = video_extra20_clip_result(value, max_value)
        } else {
          // scharr
          let suma = -47 * c0 - 162 * c1 - 47 * c2 + 47 * c6 + 162 * c7 +
            47 * c8
          let sumb = -47 * c0 + 47 * c2 - 162 * c3 + 162 * c5 - 47 * c6 +
            47 * c8
          let fa = Float::from_int(suma) / 256.0F
          let fb = Float::from_int(sumb) / 256.0F
          let mag = video_extra20_sqrtf(fa * fa + fb * fb) * scale + delta
          result = video_extra20_clip_result(mag, max_value)
        }
        video_pixel_write(
          out,
          span.offset + (y * span.width + x) * span.step,
          bytes,
          false,
          result,
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
