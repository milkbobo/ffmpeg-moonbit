// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_backgroundkey.c, libavfilter/vf_lagfun.c and
// libavfilter/vf_neighbor.c (erosion/dilation/deflate/inflate).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2019 Paul B Mahol
// Copyright (c) 2012-2013 Oka Motofumi (chikuzen.mo at gmail dot com)
// Copyright (c) 2015 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `backgroundkey` options: scene-change threshold, background similarity
/// and alpha blend width.
pub(all) struct VideoBackgroundKeyOptions {
  threshold : Double
  similarity : Double
  blend : Double
}

///|
/// `lagfun` options: decay factor and plane mask.
pub(all) struct VideoLagFunOptions {
  decay : Double
  planes : Int32
}

///|
/// `erosion`/`dilation`/`deflate`/`inflate` options: neighbor coordinate
/// mask and per-plane thresholds.
pub(all) struct VideoNeighborOptions {
  coordinates : Int32
  threshold0 : Int32
  threshold1 : Int32
  threshold2 : Int32
  threshold3 : Int32
}

///|
fn video_extra16_abs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn video_extra16_read_le(
  data : Bytes,
  offset : Int32,
  bytes : Int32,
) -> Int32 {
  let first = data[offset].to_int() & 0xFF
  if bytes == 1 {
    first
  } else {
    let second = data[offset + 1].to_int() & 0xFF
    first | (second << 8)
  }
}

///|
fn video_extra16_backgroundkey_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  info.alpha && video_extra11_format_compatible(layout, info, true)
}

///|
fn video_pixel_backgroundkey(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoBackgroundKeyOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra16_backgroundkey_compatible(layout, info) {
    raise VideoGeometryError(
      "backgroundkey does not support this pixel format",
    )
  }
  match state.backgrounds[index] {
    None => state.backgrounds[index] = Some(frame.data)
    Some(_) => ()
  }
  let background = match state.backgrounds[index] {
    Some(value) => value
    None => raise VideoGeometryError("backgroundkey: missing background")
  }
  if background.length() != frame.data.length() {
    raise VideoGeometryError("backgroundkey: background frame size changed")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  if spans.length() < 4 {
    raise VideoGeometryError(
      "backgroundkey does not support this pixel format",
    )
  }
  let (hsub, vsub) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (chroma_w_shift, chroma_h_shift)
    _ => (0, 0)
  }
  let bytes = info.component_bytes
  let depth = info.depth
  let max_value = (1 << depth) - 1
  let threshold = Float::from_double(options.threshold)
  let similarity = Float::from_double(options.similarity)
  let blend = Float::from_double(options.blend)
  let min_diff = video_pixel_trunc(
    (similarity * Float::from_int(max_value * 3)).to_double(),
  )
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let y_span = spans[0]
  let u_span = spans[1]
  let v_span = spans[2]
  let a_span = spans[3]
  let width = frame.width
  let height = frame.height
  let mut sum : Int64 = 0L
  for y in 0..<height {
    let yy = y >> vsub
    for x in 0..<width {
      let xx = x >> hsub
      let y_at = y_span.offset + (y * width + x) * y_span.step
      let cy = video_pixel_read(src, y_at, bytes, false)
      let by = video_extra16_read_le(background, y_at, bytes)
      let u_at = u_span.offset + (yy * u_span.width + xx) * u_span.step
      let cu = video_pixel_read(src, u_at, bytes, false)
      let bu = video_extra16_read_le(background, u_at, bytes)
      let v_at = v_span.offset + (yy * v_span.width + xx) * v_span.step
      let cv = video_pixel_read(src, v_at, bytes, false)
      let bv = video_extra16_read_le(background, v_at, bytes)
      let diff = video_extra16_abs(cy - by) +
        video_extra16_abs(cu - bu) +
        video_extra16_abs(cv - bv)
      sum += diff.to_int64()
      let alpha = if blend > 0.0F {
        let raw = Float::from_int(min_diff - diff) / blend
        let max_f = Float::from_int(max_value)
        let clipped = if raw < 0.0F {
          0.0F
        } else if raw > max_f {
          max_f
        } else {
          raw
        }
        video_pixel_trunc((max_f - clipped).to_double())
      } else if diff > min_diff {
        max_value
      } else {
        0
      }
      let a_at = a_span.offset + (y * a_span.width + x) * a_span.step
      video_pixel_write(out, a_at, bytes, false, alpha)
    }
  }
  let w64 = width.to_int64()
  let h64 = height.to_int64()
  let chroma_w = (width >> hsub).to_int64()
  let chroma_h = (height >> vsub).to_int64()
  let max_value64 = max_value.to_int64()
  let max_sum = w64 * h64 * max_value64 +
    2L * chroma_w * chroma_h * max_value64
  let sum_f = Float::from_double(sum.to_double())
  let max_sum_f = Float::from_double(max_sum.to_double())
  if max_sum_f * threshold < sum_f {
    state.backgrounds[index] = Some(frame.data)
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra16_lagfun_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float {
    if info.big_endian || info.depth != 32 || info.component_bytes != 4 {
      return false
    }
    match layout {
      Packed(step) =>
        step == 4 && (info.model is GrayModel) && !info.alpha
      PlanarRgb(sample_bytes~, alpha~) =>
        sample_bytes == 4 &&
        (info.model is RgbModel) &&
        alpha == info.alpha
      _ => false
    }
  } else {
    if info.alpha {
      return false
    }
    if video_extra11_format_compatible(layout, info, false) {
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
}

///|
fn video_pixel_lagfun(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoLagFunOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra16_lagfun_compatible(layout, info) {
    raise VideoGeometryError("lagfun does not support this pixel format")
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  if state.lag_old[index].length() == 0 {
    let planes_old : Array[FixedArray[Float]] = []
    for p in 0..<spans.length() {
      let span = spans[p]
      planes_old.push(FixedArray::make(span.width * span.height, 0.0F))
    }
    state.lag_old[index] = planes_old
  }
  let old_planes = state.lag_old[index]
  if old_planes.length() != spans.length() {
    raise VideoGeometryError("lagfun: frame plane count changed")
  }
  for p in 0..<spans.length() {
    let span = spans[p]
    if old_planes[p].length() != span.width * span.height {
      raise VideoGeometryError("lagfun: frame size changed")
    }
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let bytes = info.component_bytes
  let max_value = if info.is_float { 255 } else { (1 << info.depth) - 1 }
  let decay = Float::from_double(options.decay)
  for p in 0..<spans.length() {
    if (options.planes & (1 << p)) == 0 {
      continue
    }
    let span = spans[p]
    let old = old_planes[p]
    let count = span.width * span.height
    for i in 0..<count {
      let at = span.offset + i * span.step
      if info.is_float {
        let source = video_extra8_read_f32(src, at)
        let lagged = old[i] * decay
        let value = if source > lagged { source } else { lagged }
        old[i] = value
        video_extra8_write_f32(out, at, value)
      } else {
        let source = video_pixel_read(src, at, bytes, false)
        let lagged = old[i] * decay
        let source_f = Float::from_int(source)
        let value = if source_f > lagged { source_f } else { lagged }
        old[i] = value
        let rounded = video_filter_llrint(value.to_double()).to_int()
        let clipped = video_pixel_clip(rounded, 0, max_value)
        video_pixel_write(out, at, bytes, false, clipped)
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra16_neighbor_threshold(
  options : VideoNeighborOptions,
  plane : Int32,
) -> Int32 {
  if plane == 0 {
    options.threshold0
  } else if plane == 1 {
    options.threshold1
  } else if plane == 2 {
    options.threshold2
  } else {
    options.threshold3
  }
}

///|
fn video_extra16_neighbor_read(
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
fn video_pixel_neighbor(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoNeighborOptions,
  mode : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra11_format_compatible(layout, info, true) {
    raise VideoGeometryError(
      "neighbor filter does not support this pixel format",
    )
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  let max_value = (1 << info.depth) - 1
  let neighbors = FixedArray::make(8, 0)
  for p in 0..<spans.length() {
    let threshold = video_extra16_neighbor_threshold(options, p)
    if threshold == 0 {
      continue
    }
    let span = spans[p]
    let width = span.width
    let height = span.height
    for y in 0..<height {
      let up = if y > 0 { y - 1 } else { y }
      let down = if y + 1 < height { y + 1 } else { y }
      for x in 0..<width {
        let center = video_extra16_neighbor_read(src, span, x, y, bytes)
        if width == 1 {
          for i in 0..<8 {
            neighbors[i] = center
          }
        } else if x == 0 {
          let up0 = video_extra16_neighbor_read(src, span, 0, up, bytes)
          let up1 = video_extra16_neighbor_read(src, span, 1, up, bytes)
          let right = video_extra16_neighbor_read(src, span, 1, y, bytes)
          let down0 = video_extra16_neighbor_read(src, span, 0, down, bytes)
          let down1 = video_extra16_neighbor_read(src, span, 1, down, bytes)
          neighbors[0] = up1
          neighbors[1] = up0
          neighbors[2] = up1
          neighbors[3] = right
          neighbors[4] = right
          neighbors[5] = down1
          neighbors[6] = down0
          neighbors[7] = down1
        } else if x == width - 1 {
          let left_x = width - 2
          let up_left = video_extra16_neighbor_read(
            src,
            span,
            left_x,
            up,
            bytes,
          )
          let up_center = video_extra16_neighbor_read(
            src,
            span,
            x,
            up,
            bytes,
          )
          let left = video_extra16_neighbor_read(
            src,
            span,
            left_x,
            y,
            bytes,
          )
          let down_left = video_extra16_neighbor_read(
            src,
            span,
            left_x,
            down,
            bytes,
          )
          let down_center = video_extra16_neighbor_read(
            src,
            span,
            x,
            down,
            bytes,
          )
          neighbors[0] = up_left
          neighbors[1] = up_center
          neighbors[2] = up_left
          neighbors[3] = left
          neighbors[4] = left
          neighbors[5] = down_left
          neighbors[6] = down_center
          neighbors[7] = down_left
        } else {
          neighbors[0] = video_extra16_neighbor_read(
            src,
            span,
            x - 1,
            up,
            bytes,
          )
          neighbors[1] = video_extra16_neighbor_read(
            src,
            span,
            x,
            up,
            bytes,
          )
          neighbors[2] = video_extra16_neighbor_read(
            src,
            span,
            x + 1,
            up,
            bytes,
          )
          neighbors[3] = video_extra16_neighbor_read(
            src,
            span,
            x - 1,
            y,
            bytes,
          )
          neighbors[4] = video_extra16_neighbor_read(
            src,
            span,
            x + 1,
            y,
            bytes,
          )
          neighbors[5] = video_extra16_neighbor_read(
            src,
            span,
            x - 1,
            down,
            bytes,
          )
          neighbors[6] = video_extra16_neighbor_read(
            src,
            span,
            x,
            down,
            bytes,
          )
          neighbors[7] = video_extra16_neighbor_read(
            src,
            span,
            x + 1,
            down,
            bytes,
          )
        }
        let result = if mode == 0 {
          let limit = if center - threshold > 0 { center - threshold } else { 0 }
          let mut min = center
          for i in 0..<8 {
            if (options.coordinates & (1 << i)) != 0 && neighbors[i] < min {
              min = neighbors[i]
            }
            if min < limit {
              min = limit
            }
          }
          min
        } else if mode == 1 {
          let limit = if center + threshold < max_value {
            center + threshold
          } else {
            max_value
          }
          let mut max = center
          for i in 0..<8 {
            if (options.coordinates & (1 << i)) != 0 && neighbors[i] > max {
              max = neighbors[i]
            }
            if max > limit {
              max = limit
            }
          }
          max
        } else {
          let mut sum = 0
          for i in 0..<8 {
            sum += neighbors[i]
          }
          let avg = sum / 8
          if mode == 2 {
            let limit = if center - threshold > 0 { center - threshold } else { 0 }
            let capped = if avg < center { avg } else { center }
            if capped > limit {
              capped
            } else {
              limit
            }
          } else {
            let limit = if center + threshold < max_value {
              center + threshold
            } else {
              max_value
            }
            let floored = if avg > center { avg } else { center }
            if floored < limit {
              floored
            } else {
              limit
            }
          }
        }
        let at = span.offset + (y * width + x) * span.step
        video_pixel_write(out, at, bytes, false, result)
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
