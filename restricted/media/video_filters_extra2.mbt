// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_median.c, libavfilter/median_template.c and
// libavfilter/vf_fade.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2019 Paul B Mahol
// Copyright (c) 2010 Brandon Mintern
// Copyright (c) 2007 Bobby Bingham
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `median` options: horizontal/vertical radius, percentile and plane mask.
pub(all) struct VideoMedianOptions {
  radius : Int32
  radius_v : Int32
  percentile : Double
  planes : Int32
}

///|
/// `fade` options: direction, frame or time range, alpha mode and color.
pub(all) struct VideoFadeOptions {
  fade_out : Bool
  start_frame : Int32
  nb_frames : Int32
  alpha : Bool
  start_time : Double
  duration : Double
  color : String
}

///|
fn video_extra_sample(
  data : FixedArray[Byte],
  offset : Int32,
  width : Int32,
  bytes : Int32,
  row : Int32,
  col : Int32,
) -> Int32 {
  video_pixel_read(data, offset + (row * width + col) * bytes, bytes, false)
}

///|
fn video_pixel_median(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoMedianOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let compatible = match layout {
    PlanarYuv(sample_bytes~, ..) =>
      info.model is YuvModel &&
      !info.is_float &&
      !info.big_endian &&
      info.depth >= 8 &&
      info.depth <= 16 &&
      sample_bytes == info.component_bytes
    PlanarRgb(sample_bytes~, ..) =>
      info.model is RgbModel &&
      !info.is_float &&
      !info.big_endian &&
      info.depth >= 8 &&
      info.depth <= 16 &&
      sample_bytes == info.component_bytes
    Packed(step) =>
      info.model is GrayModel &&
      !info.is_float &&
      !info.big_endian &&
      info.depth >= 8 &&
      info.depth <= 16 &&
      step == info.component_bytes
    _ => false
  }
  if !compatible {
    raise VideoGeometryError("median does not support this pixel format")
  }
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(frame.width, frame.height, planes)
  let mut radius = options.radius
  let mut radius_v = if options.radius_v == 0 {
    radius
  } else {
    options.radius_v
  }
  for i in 0..<spans.length() {
    if (options.planes & (1 << i)) == 0 {
      continue
    }
    if spans[i].width < radius * 2 + 1 {
      radius = (spans[i].width - 1) / 2
    }
    if spans[i].height < radius_v * 2 + 1 {
      radius_v = (spans[i].height - 1) / 2
    }
  }
  let shift = (info.depth + 1) / 2
  let bins = 1 << shift
  let mask = bins - 1
  let base_count = 2 * radius * radius_v + radius_v + radius
  let percentile_f = Float::from_double(options.percentile)
  let t = (Float::from_int(base_count) *
    Float::from_int(2) *
    percentile_f).to_int()
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let bytes = info.component_bytes
  for p in 0..<spans.length() {
    if (options.planes & (1 << p)) == 0 {
      continue
    }
    let span = spans[p]
    let width = span.width
    let height = span.height
    let offset = span.offset
    let cfine = Array::make((bins * bins * width).to_int(), 0)
    let ccoarse = Array::make((bins * width).to_int(), 0)
    // jobnr == 0 initialization
    for col in 0..<width {
      let value = video_extra_sample(src, offset, width, bytes, 0, col)
      let coarse_bin = (value >> shift) & mask
      let fine_bin = value & mask
      cfine[bins * (width * coarse_bin + col) + fine_bin] += radius_v + 1
      ccoarse[bins * col + coarse_bin] += radius_v + 1
    }
    for row in 0..<radius_v {
      for col in 0..<width {
        let value = video_extra_sample(src, offset, width, bytes, row, col)
        let coarse_bin = (value >> shift) & mask
        let fine_bin = value & mask
        cfine[bins * (width * coarse_bin + col) + fine_bin] += 1
        ccoarse[bins * col + coarse_bin] += 1
      }
    }
    let fine_len = (bins * bins).to_int()
    for i in 0..<height {
      let coarse = Array::make(bins.to_int(), 0)
      let fine = Array::make(fine_len, 0)
      let luc = Array::make(bins.to_int(), 0)
      let sub_row = (i - radius_v - 1).max(0)
      for col in 0..<width {
        let value = video_extra_sample(src, offset, width, bytes, sub_row, col)
        let coarse_bin = (value >> shift) & mask
        let fine_bin = value & mask
        cfine[bins * (width * coarse_bin + col) + fine_bin] -= 1
        ccoarse[bins * col + coarse_bin] -= 1
      }
      let add_row = (i + radius_v).min(height - 1)
      for col in 0..<width {
        let value = video_extra_sample(src, offset, width, bytes, add_row, col)
        let coarse_bin = (value >> shift) & mask
        let fine_bin = value & mask
        cfine[bins * (width * coarse_bin + col) + fine_bin] += 1
        ccoarse[bins * col + coarse_bin] += 1
      }
      for k in 0..<bins {
        coarse[k] = radius * ccoarse[k]
      }
      for j in 0..<radius {
        for k in 0..<bins {
          coarse[k] += ccoarse[bins * j + k]
        }
      }
      for k in 0..<bins {
        for b in 0..<bins {
          fine[k * bins + b] = (2 * radius + 1) *
          cfine[bins * (width * k) + b]
        }
      }
      for j in 0..<width {
        let right_col = (j + radius).min(width - 1)
        for k in 0..<bins {
          coarse[k] += ccoarse[bins * right_col + k]
        }
        let mut sum = 0
        let mut ksel = 0
        while ksel < bins {
          sum += coarse[ksel]
          if sum > t {
            sum -= coarse[ksel]
            break
          }
          ksel += 1
        }
        if ksel >= bins {
          ksel = bins - 1
        }
        let fine_base = ksel * bins
        if luc[ksel] <= j - radius {
          for b in 0..<bins {
            fine[fine_base + b] = 0
          }
          luc[ksel] = j - radius
          let limit = (j + radius + 1).min(width)
          while luc[ksel] < limit {
            let col = luc[ksel]
            for b in 0..<bins {
              fine[fine_base + b] += cfine[bins * (width * ksel + col) + b]
            }
            luc[ksel] += 1
          }
          if luc[ksel] < j + radius + 1 {
            let mul = j + radius + 1 - width
            let last_col = width - 1
            for b in 0..<bins {
              fine[fine_base + b] += mul *
              cfine[bins * (width * ksel + last_col) + b]
            }
            luc[ksel] = j + radius + 1
          }
        } else {
          while luc[ksel] < j + radius + 1 {
            let old_col = (luc[ksel] - 2 * radius - 1).max(0)
            let new_col = luc[ksel].min(width - 1)
            for b in 0..<bins {
              fine[fine_base + b] -= cfine[
                bins * (width * ksel + old_col) + b
              ]
              fine[fine_base + b] += cfine[
                bins * (width * ksel + new_col) + b
              ]
            }
            luc[ksel] += 1
          }
        }
        let left_col = (j - radius).max(0)
        for k in 0..<bins {
          coarse[k] -= ccoarse[bins * left_col + k]
        }
        let mut sum_fine = sum
        let mut bsel = 0
        while bsel < bins {
          sum_fine += fine[fine_base + bsel]
          if sum_fine > t {
            break
          }
          bsel += 1
        }
        if bsel >= bins {
          bsel = bins - 1
        }
        let value = bins * ksel + bsel
        video_pixel_write(
          out,
          offset + (i * width + j) * bytes,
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
fn video_extra_fade_rescale(
  seconds : Double,
  fps_num : Int32,
  fps_den : Int32,
) -> Int64 {
  if seconds == 0.0 || fps_num <= 0 || fps_den <= 0 {
    return 0L
  }
  let us = if seconds >= 0.0 {
    (seconds * 1000000.0 + 0.5).to_int64()
  } else {
    (seconds * 1000000.0 - 0.5).to_int64()
  }
  let num = us * fps_num.to_int64()
  let den = 1000000L * fps_den.to_int64()
  if den <= 0L {
    return 0L
  }
  if num >= 0L {
    (num + den / 2L) / den
  } else {
    -((-num + den / 2L) / den)
  }
}

///|
fn video_extra_clip_uint8_int(value : Int32) -> Int32 {
  if value < 0 {
    0
  } else if value > 255 {
    255
  } else {
    value
  }
}

///|
fn video_pixel_fade(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoFadeOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid = match layout {
    PlanarYuv(sample_bytes~, alpha~, ..) =>
      info.model is YuvModel &&
      !info.is_float &&
      !info.big_endian &&
      info.depth >= 8 &&
      info.depth <= 16 &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      !info.is_float &&
      !info.big_endian &&
      info.depth == 8 &&
      sample_bytes == 1 &&
      alpha == info.alpha
    Packed(step) =>
      info.model is RgbModel &&
      !info.is_float &&
      info.depth == 8 &&
      ((step == 3 && !info.alpha) || (step == 4 && info.alpha))
    _ => false
  }
  if !valid {
    raise VideoGeometryError("fade does not support this pixel format")
  }
  if index < 0 || index >= state.fade_state.length() {
    raise VideoGeometryError("fade state is unavailable")
  }
  let fps_num = state.fps_num
  let fps_den = state.fps_den
  let pts = state.frame_index.to_int64()
  let frame_count = state.frame_index
  let start_time_pts_default = video_extra_fade_rescale(
    options.start_time,
    fps_num,
    fps_den,
  )
  let duration_pts = video_extra_fade_rescale(
    options.duration,
    fps_num,
    fps_den,
  )
  let mut start_frame = state.fade_start_frame[index]
  if start_frame < 0 {
    start_frame = options.start_frame
    state.fade_start_frame[index] = start_frame
  }
  let mut start_time_pts = state.fade_start_time[index]
  if start_time_pts < 0L {
    start_time_pts = start_time_pts_default
    state.fade_start_time[index] = start_time_pts
  }
  let mut fade_state = state.fade_state[index]
  let mut factor = 0
  let fade_per_frame = 65536 / options.nb_frames
  if fade_state == 0 {
    factor = 0
    if pts >= start_time_pts && frame_count >= start_frame {
      fade_state = 1
      if start_time_pts == 0L && start_frame != 0 {
        start_time_pts = pts
        state.fade_start_time[index] = start_time_pts
      }
      if start_time_pts != 0L && start_frame == 0 {
        start_frame = frame_count
        state.fade_start_frame[index] = start_frame
      }
    }
  }
  if fade_state == 1 {
    if duration_pts == 0L {
      factor = ((frame_count - start_frame) * fade_per_frame)
      if frame_count > start_frame + options.nb_frames {
        fade_state = 2
      }
    } else {
      let f64 = (pts - start_time_pts) * 65535L / duration_pts
      factor = f64.to_int()
      if pts > start_time_pts + duration_pts {
        fade_state = 2
      }
    }
  }
  if fade_state == 2 {
    factor = 65535
  }
  if factor < 0 {
    factor = 0
  } else if factor > 65535 {
    factor = 65535
  }
  state.fade_state[index] = fade_state
  state.fade_factor[index] = factor
  if options.fade_out {
    factor = 65535 - factor
  }
  let out = video_pixel_copy(frame)
  if factor < 65535 {
    let (cr, cg, cb, ca) = video_parse_color(options.color) catch {
      VideoGeometryError(message) =>
        raise VideoGeometryError("fade: \{message}")
    }
    let black_fade = cr == 0 && cg == 0 && cb == 0 && ca == 255
    let effective_alpha = options.alpha && info.alpha
    let studio = info.model is YuvModel && !info.full_range
    let black_level = if studio && !effective_alpha {
      16 << (info.depth - 8)
    } else {
      0
    }
    let black_level_scaled = (black_level << 16) + 32768
    let planes = video_planes(layout)
    let spans = video_pixel_plane_spans(
      frame.width,
      frame.height,
      planes,
    )
    let is_planar = match layout {
      Packed(_) => false
      _ => true
    }
    let is_rgb = info.model is RgbModel
    let is_packed_rgb = !is_planar && is_rgb
    let bytes = info.component_bytes
    if effective_alpha {
      if is_packed_rgb {
        let span = spans[0]
        let alpha_offset = info.alpha_slot * bytes
        for y in 0..<span.height {
          for x in 0..<span.width {
            let at = span.offset + (y * span.width + x) * span.step +
              alpha_offset
            let p = video_pixel_read(out, at, bytes, false)
            let value = ((p - black_level) * factor + black_level_scaled) >> 16
            video_pixel_write(out, at, bytes, false, value)
          }
        }
      } else if spans.length() > 3 {
        let span = spans[3]
        let count = span.width * span.height
        for i in 0..<count {
          let at = span.offset + i * span.step
          let p = video_pixel_read(out, at, bytes, false)
          let value = if bytes == 1 {
            ((p - black_level) * factor + black_level_scaled) >> 16
          } else {
            (((p - black_level).to_int64() * factor.to_int64() +
              black_level_scaled.to_int64()) >>
              16).to_int() &
            0xFFFF
          }
          video_pixel_write(out, at, bytes, false, value)
        }
      }
    } else if is_rgb && !black_fade {
      if is_packed_rgb {
        let span = spans[0]
        let channels : Array[(Int32, Int32)] = [
          (info.red * bytes, cr),
          (info.green * bytes, cg),
          (info.blue * bytes, cb),
        ]
        for y in 0..<span.height {
          for x in 0..<span.width {
            let base = span.offset + (y * span.width + x) * span.step
            for ch in channels {
              let (offset, color) = ch
              let at = base + offset
              let p = video_pixel_read(out, at, bytes, false)
              let value = ((color << 16) +
                (p - color) * factor +
                (1 << 15)) >>
                16
              video_pixel_write(
                out,
                at,
                bytes,
                false,
                video_extra_clip_uint8_int(value),
              )
            }
          }
        }
      } else if spans.length() >= 3 {
        let plane_colors : Array[Int32] = [cg, cb, cr]
        for p in 0..<3 {
          let span = spans[p]
          let color = plane_colors[p]
          let count = span.width * span.height
          for i in 0..<count {
            let at = span.offset + i * span.step
            let value0 = video_pixel_read(out, at, bytes, false)
            let value = ((color << 16) +
              (value0 - color) * factor +
              (1 << 15)) >>
              16
            video_pixel_write(
              out,
              at,
              bytes,
              false,
              video_extra_clip_uint8_int(value),
            )
          }
        }
      }
    } else if is_rgb && is_packed_rgb {
      let span = spans[0]
      let stride = span.width * span.step
      for y in 0..<span.height {
        let row = span.offset + y * stride
        for j in 0..<stride {
          let at = row + j
          let p = out[at].to_int()
          let value = ((p - black_level) * factor + black_level_scaled) >> 16
          out[at] = (value & 0xFF).to_byte()
        }
      }
    } else if is_rgb {
      for p in 0..<spans.length().min(3) {
        let span = spans[p]
        let count = span.width * span.height
        for i in 0..<count {
          let at = span.offset + i * span.step
          let p0 = video_pixel_read(out, at, bytes, false)
          let value = ((p0 - black_level) * factor + black_level_scaled) >> 16
          video_pixel_write(out, at, bytes, false, value)
        }
      }
    } else {
      if spans.length() > 0 {
        let span = spans[0]
        let count = span.width * span.height
        for i in 0..<count {
          let at = span.offset + i * span.step
          let p0 = video_pixel_read(out, at, bytes, false)
          let value = if bytes == 1 {
            ((p0 - black_level) * factor + black_level_scaled) >> 16
          } else {
            (((p0 - black_level).to_int64() * factor.to_int64() +
              black_level_scaled.to_int64()) >>
              16).to_int() &
            0xFFFF
          }
          video_pixel_write(out, at, bytes, false, value)
        }
      }
      for p in 1..<spans.length().min(3) {
        let span = spans[p]
        let count = span.width * span.height
        if bytes == 1 {
          for i in 0..<count {
            let at = span.offset + i * span.step
            let p0 = video_pixel_read(out, at, bytes, false)
            let value = ((p0 - 128) * factor + 8421367) >> 16
            video_pixel_write(out, at, bytes, false, value)
          }
        } else {
          let mid = 1 << (info.depth - 1)
          let add = ((mid << 1) + 1) << 15
          for i in 0..<count {
            let at = span.offset + i * span.step
            let p0 = video_pixel_read(out, at, bytes, false)
            let value = (((p0 - mid).to_int64() * factor.to_int64() +
              add.to_int64()) >>
              16).to_int() &
            0xFFFF
            video_pixel_write(out, at, bytes, false, value)
          }
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
