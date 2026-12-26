// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_tonemap.c, libavfilter/vf_normalize.c and
// libavfilter/vf_nlmeans.c (with libavfilter/vf_nlmeans_init.h).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2017 Vittorio Giovara <vittorio.giovara@gmail.com>
// Copyright (c) 2017 Richard Ling
// Copyright (c) 2016 Clément Bœsch <u pkh me>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `tonemap` options: tone mapping algorithm (0 none, 1 linear, 2 gamma,
/// 3 clip, 4 reinhard, 5 hable, 6 mobius), algorithm parameter (already
/// resolved from FFmpeg's default-NaN initialization), desaturation strength
/// and signal peak override.
pub(all) struct VideoToneMapOptions {
  algorithm : Int32
  param : Double
  desat : Double
  peak : Double
}

///|
/// `normalize` options: output black/white points, temporal smoothing
/// history length, independence ratio and overall strength.
pub(all) struct VideoNormalizeOptions {
  blackpt_red : Int32
  blackpt_green : Int32
  blackpt_blue : Int32
  whitept_red : Int32
  whitept_green : Int32
  whitept_blue : Int32
  smoothing : Int32
  independence : Double
  strength : Double
}

///|
/// `nlmeans` options: denoising strength, luma patch and research window
/// sizes, and chroma overrides.
pub(all) struct VideoNlmeansOptions {
  sigma : Double
  patch : Int32
  patch_chroma : Int32
  research : Int32
  research_chroma : Int32
}

///|
priv struct VideoNormalizeRuntime {
  history_len : Int32
  mut frame_num : Int32
  min_history : Array[FixedArray[Int32]]
  max_history : Array[FixedArray[Int32]]
  min_sum : FixedArray[Int64]
  max_sum : FixedArray[Int64]
}

///|
fn video_extra18_max_f(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn video_extra18_min_f(a : Float, b : Float) -> Float {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn video_extra18_max_i(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn video_extra18_min_i(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn video_extra18_clip_i(value : Int32, low : Int32, high : Int32) -> Int32 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
fn video_extra18_tonemap_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.model != RgbModel || !info.is_float || info.big_endian {
    return false
  }
  match layout {
    PlanarRgb(sample_bytes~, alpha~) =>
      info.depth == 32 &&
      info.component_bytes == 4 &&
      sample_bytes == 4 &&
      info.alpha == alpha
    _ => false
  }
}

///|
fn video_extra18_tonemap_hable(x : Float) -> Float {
  let a = 0.15F
  let b = 0.50F
  let c = 0.10F
  let d = 0.20F
  let e = 0.02F
  let f = 0.30F
  (x * (x * a + b * c) + d * e) / (x * (x * a + b) + d * f) - e / f
}

///|
fn video_extra18_tonemap_mobius(
  input : Float,
  j : Float,
  peak : Double,
) -> Float {
  if input <= j {
    return input
  }
  let jj = j * j
  let a = Float::from_double(
    (-jj).to_double() * (peak - (1.0F).to_double()) /
    ((jj - 2.0F * j).to_double() + peak),
  )
  let num_b = jj.to_double() - (2.0F * j).to_double() * peak + peak
  let denom_b_raw = peak - (1.0F).to_double()
  let denom_b = if denom_b_raw > 1.0e-6 { denom_b_raw } else { 1.0e-6 }
  let b = Float::from_double(num_b / denom_b)
  (b * b + 2.0F * b * j + j * j) / (b - a) * (input + a) / (input + b)
}

///|
fn video_pixel_tonemap(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoToneMapOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra18_tonemap_compatible(layout, info) {
    raise VideoGeometryError("tonemap does not support this pixel format")
  }
  let width = frame.width
  let height = frame.height
  let spans = video_pixel_plane_spans(width, height, video_planes(layout))
  let span_r = spans[info.red]
  let span_g = spans[info.green]
  let span_b = spans[info.blue]
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let peak = if options.peak != 0.0 { options.peak } else { 10.0 }
  for y in 0..<height {
    for x in 0..<width {
      let r_off = video_extra8_plane_offset(span_r, y, x)
      let g_off = video_extra8_plane_offset(span_g, y, x)
      let b_off = video_extra8_plane_offset(span_b, y, x)
      let r_in = video_extra8_read_f32(src, r_off)
      let g_in = video_extra8_read_f32(src, g_off)
      let b_in = video_extra8_read_f32(src, b_off)
      let mut r_out = r_in
      let mut g_out = g_in
      let mut b_out = b_in
      // RGB frames without color metadata use the RGB luma coefficients
      // (1, 1, 1), so FFmpeg's desaturation is active while desat > 0.
      if options.desat > 0.0 {
        let luma = Float::from_double(
          r_in.to_double() + g_in.to_double() + b_in.to_double(),
        )
        let over_num_raw = luma.to_double() - options.desat
        let over_num = if over_num_raw > 1.0e-6 {
          over_num_raw
        } else {
          1.0e-6
        }
        let luma_d = luma.to_double()
        let over_den = if luma_d > 1.0e-6 { luma_d } else { 1.0e-6 }
        let overbright = Float::from_double(over_num / over_den)
        let one_minus = 1.0F - overbright
        r_out = r_in * one_minus + luma * overbright
        g_out = g_in * one_minus + luma * overbright
        b_out = b_in * one_minus + luma * overbright
      }
      let mut sig = video_extra18_max_f(
        video_extra18_max_f(r_out, g_out),
        b_out,
      )
      if sig <= 1.0e-6F {
        sig = 1.0e-6F
      }
      let sig_orig = sig
      let algorithm = options.algorithm
      if algorithm == 1 {
        sig = Float::from_double(
          sig.to_double() * options.param / peak,
        )
      } else if algorithm == 2 {
        if sig > 0.05F {
          sig = Float::from_double(
            av_pow(sig.to_double() / peak, 1.0 / options.param),
          )
        } else {
          let power = av_pow(
            (0.05F).to_double() / peak,
            1.0 / options.param,
          )
          sig = Float::from_double(
            sig.to_double() * power / (0.05F).to_double(),
          )
        }
      } else if algorithm == 3 {
        let scaled = Float::from_double(sig.to_double() * options.param)
        sig = if scaled < 0.0F {
          0.0F
        } else if scaled > 1.0F {
          1.0F
        } else {
          scaled
        }
      } else if algorithm == 4 {
        let s = sig.to_double()
        sig = Float::from_double(
          s / (s + options.param) * (peak + options.param) / peak,
        )
      } else if algorithm == 5 {
        sig = video_extra18_tonemap_hable(sig) /
          video_extra18_tonemap_hable(Float::from_double(peak))
      } else if algorithm == 6 {
        sig = video_extra18_tonemap_mobius(
          sig,
          Float::from_double(options.param),
          peak,
        )
      }
      let ratio = sig / sig_orig
      video_extra8_write_f32(out, r_off, r_out * ratio)
      video_extra8_write_f32(out, g_off, g_out * ratio)
      video_extra8_write_f32(out, b_off, b_out * ratio)
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra18_rgb_slots_valid(
  info : VideoPixelInfo,
  slots : Int32,
) -> Bool {
  info.red >= 0 &&
  info.red < slots &&
  info.green >= 0 &&
  info.green < slots &&
  info.blue >= 0 &&
  info.blue < slots &&
  info.red != info.green &&
  info.red != info.blue &&
  info.green != info.blue
}

///|
fn video_extra18_normalize_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian || info.model != RgbModel {
    return false
  }
  match layout {
    Packed(step) => {
      if info.depth == 8 && info.component_bytes == 1 {
        if step == 3 {
          !info.alpha &&
          info.alpha_slot < 0 &&
          video_extra18_rgb_slots_valid(info, 3)
        } else if step == 4 {
          if info.alpha {
            video_extra18_rgb_slots_valid(info, 4) &&
            info.alpha_slot >= 0 &&
            info.alpha_slot < 4 &&
            info.alpha_slot != info.red &&
            info.alpha_slot != info.green &&
            info.alpha_slot != info.blue
          } else {
            !info.alpha &&
            info.alpha_slot < 0 &&
            video_extra18_rgb_slots_valid(info, 4)
          }
        } else {
          false
        }
      } else if info.depth == 16 && info.component_bytes == 2 {
        if step == 6 {
          !info.alpha &&
          info.alpha_slot < 0 &&
          video_extra18_rgb_slots_valid(info, 3)
        } else if step == 8 {
          info.alpha &&
          video_extra18_rgb_slots_valid(info, 4) &&
          info.alpha_slot >= 0 &&
          info.alpha_slot < 4 &&
          info.alpha_slot != info.red &&
          info.alpha_slot != info.green &&
          info.alpha_slot != info.blue
        } else {
          false
        }
      } else {
        false
      }
    }
    PlanarRgb(sample_bytes~, alpha~) => {
      if info.component_bytes != sample_bytes || info.alpha != alpha {
        return false
      }
      if alpha {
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
    }
    _ => false
  }
}

///|
fn video_extra18_rgb_offset(info : VideoPixelInfo, channel : Int32) -> Int32 {
  if channel == 0 {
    info.red
  } else if channel == 1 {
    info.green
  } else {
    info.blue
  }
}

///|
fn video_extra18_normalize_runtime(
  history_len : Int32,
) -> VideoNormalizeRuntime {
  {
    history_len,
    frame_num: 0,
    min_history: Array::makei(3, _ => FixedArray::make(history_len, 0)),
    max_history: Array::makei(3, _ => FixedArray::make(history_len, 0)),
    min_sum: FixedArray::make(3, 0L),
    max_sum: FixedArray::make(3, 0L),
  }
}

///|
fn video_pixel_normalize(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoNormalizeOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra18_normalize_compatible(layout, info) {
    raise VideoGeometryError("normalize does not support this pixel format")
  }
  if options.smoothing < 0 {
    raise VideoGeometryError("normalize smoothing must be non-negative")
  }
  let width = frame.width
  let height = frame.height
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(width, height, video_planes(layout))
  let bytes = info.component_bytes
  let packed = match layout {
    Packed(_) => true
    _ => false
  }
  let mins = FixedArray::make(3, 0)
  let maxs = FixedArray::make(3, 0)
  // Find per-channel input minimum and maximum.
  if packed {
    let span = spans[0]
    for c in 0..<3 {
      let offset = span.offset + video_extra18_rgb_offset(info, c) * bytes
      let value = video_pixel_read(src, offset, bytes, false)
      mins[c] = value
      maxs[c] = value
    }
    for y in 0..<height {
      for x in 0..<width {
        let base = span.offset + (y * width + x) * span.step
        for c in 0..<3 {
          let offset = base + video_extra18_rgb_offset(info, c) * bytes
          let value = video_pixel_read(src, offset, bytes, false)
          if value < mins[c] {
            mins[c] = value
          }
          if value > maxs[c] {
            maxs[c] = value
          }
        }
      }
    }
  } else {
    let plane_span_r = spans[info.red]
    let plane_span_g = spans[info.green]
    let plane_span_b = spans[info.blue]
    let r0 = video_pixel_read(src, plane_span_r.offset, bytes, false)
    let g0 = video_pixel_read(src, plane_span_g.offset, bytes, false)
    let b0 = video_pixel_read(src, plane_span_b.offset, bytes, false)
    mins[0] = r0
    maxs[0] = r0
    mins[1] = g0
    maxs[1] = g0
    mins[2] = b0
    maxs[2] = b0
    for y in 0..<height {
      for x in 0..<width {
        let ro = plane_span_r.offset + (y * width + x) * plane_span_r.step
        let go = plane_span_g.offset + (y * width + x) * plane_span_g.step
        let bo = plane_span_b.offset + (y * width + x) * plane_span_b.step
        let rv = video_pixel_read(src, ro, bytes, false)
        let gv = video_pixel_read(src, go, bytes, false)
        let bv = video_pixel_read(src, bo, bytes, false)
        if rv < mins[0] {
          mins[0] = rv
        }
        if rv > maxs[0] {
          maxs[0] = rv
        }
        if gv < mins[1] {
          mins[1] = gv
        }
        if gv > maxs[1] {
          maxs[1] = gv
        }
        if bv < mins[2] {
          mins[2] = bv
        }
        if bv > maxs[2] {
          maxs[2] = bv
        }
      }
    }
  }
  let history_len = options.smoothing + 1
  let runtime = match state.normalize_states[index] {
    Some(rt) if rt.history_len == history_len => rt
    _ => {
      let rt = video_extra18_normalize_runtime(history_len)
      state.normalize_states[index] = Some(rt)
      rt
    }
  }
  let history_idx = runtime.frame_num % history_len
  let mut num_history_vals = runtime.frame_num + 1
  if runtime.frame_num >= history_len {
    for c in 0..<3 {
      runtime.min_sum[c] = runtime.min_sum[c] -
        runtime.min_history[c][history_idx].to_int64()
      runtime.max_sum[c] = runtime.max_sum[c] -
        runtime.max_history[c][history_idx].to_int64()
    }
    num_history_vals = history_len
  }
  let min_smoothed = FixedArray::make(3, 0.0F)
  let max_smoothed = FixedArray::make(3, 0.0F)
  let denom = Float::from_int(num_history_vals)
  for c in 0..<3 {
    runtime.min_history[c][history_idx] = mins[c]
    runtime.max_history[c][history_idx] = maxs[c]
    runtime.min_sum[c] = runtime.min_sum[c] + mins[c].to_int64()
    runtime.max_sum[c] = runtime.max_sum[c] + maxs[c].to_int64()
    min_smoothed[c] = Float::from_double(runtime.min_sum[c].to_double()) /
      denom
    max_smoothed[c] = Float::from_double(runtime.max_sum[c].to_double()) /
      denom
  }
  let rgb_min_smoothed = video_extra18_min_f(
    video_extra18_min_f(min_smoothed[0], min_smoothed[1]),
    min_smoothed[2],
  )
  let rgb_max_smoothed = video_extra18_max_f(
    video_extra18_max_f(max_smoothed[0], max_smoothed[1]),
    max_smoothed[2],
  )
  let independence = Float::from_double(options.independence)
  let strength = Float::from_double(options.strength)
  let one_minus_independence = 1.0F - independence
  let one_minus_strength = 1.0F - strength
  let black = FixedArray::from_array([
    options.blackpt_red,
    options.blackpt_green,
    options.blackpt_blue,
  ])
  let white = FixedArray::from_array([
    options.whitept_red,
    options.whitept_green,
    options.whitept_blue,
  ])
  let scale_pt = 1 << (info.depth - 8)
  let bit_pt = 1 << (info.depth - 8)
  let max_value = (1 << info.depth) - 1
  let lut_size = 1 << info.depth
  let luts = Array::makei(3, _ => FixedArray::make(lut_size, 0))
  for c in 0..<3 {
    let min_s = (min_smoothed[c] * independence) +
      (rgb_min_smoothed * one_minus_independence)
    let max_s = (max_smoothed[c] * independence) +
      (rgb_max_smoothed * one_minus_independence)
    let sblackpt = scale_pt * black[c] + (black[c] & bit_pt)
    let swhitept = scale_pt * white[c] + (white[c] & bit_pt)
    let min_out = (Float::from_int(sblackpt) * strength) +
      (Float::from_int(mins[c]) * one_minus_strength)
    let max_out = (Float::from_int(swhitept) * strength) +
      (Float::from_int(maxs[c]) * one_minus_strength)
    if min_s == max_s {
      let mut in_val = mins[c]
      while in_val <= maxs[c] {
        luts[c][in_val] = min_out.to_int()
        in_val += 1
      }
    } else {
      let scale = (max_out - min_out) / (max_s - min_s)
      let mut in_val = mins[c]
      while in_val <= maxs[c] {
        let value = (Float::from_int(in_val) - min_s) * scale + min_out +
          0.5F
        luts[c][in_val] = video_extra18_clip_i(value.to_int(), 0, max_value)
        in_val += 1
      }
    }
  }
  // Apply the lookup tables.
  if packed {
    let span = spans[0]
    for y in 0..<height {
      for x in 0..<width {
        let base = span.offset + (y * width + x) * span.step
        for c in 0..<3 {
          let offset = base + video_extra18_rgb_offset(info, c) * bytes
          let value = video_pixel_read(out, offset, bytes, false)
          video_pixel_write(out, offset, bytes, false, luts[c][value])
        }
      }
    }
  } else {
    for c in 0..<3 {
      let span = spans[video_extra18_rgb_offset(info, c)]
      for y in 0..<height {
        for x in 0..<width {
          let offset = span.offset + (y * span.width + x) * span.step
          let value = video_pixel_read(out, offset, bytes, false)
          video_pixel_write(out, offset, bytes, false, luts[c][value])
        }
      }
    }
  }
  runtime.frame_num += 1
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra18_nlmeans_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian || info.depth != 8 ||
    info.component_bytes != 1 {
    return false
  }
  match layout {
    Packed(step) => info.model is GrayModel && !info.alpha && step == 1
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      sample_bytes == 1 &&
      !alpha &&
      !info.alpha
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      info.model is YuvModel &&
      sample_bytes == 1 &&
      !alpha &&
      !info.alpha &&
      ((chroma_w_shift == 2 && chroma_h_shift == 2) ||
      (chroma_w_shift == 2 && chroma_h_shift == 0) ||
      (chroma_w_shift == 1 && chroma_h_shift == 1) ||
      (chroma_w_shift == 1 && chroma_h_shift == 0) ||
      (chroma_w_shift == 0 && chroma_h_shift == 1) ||
      (chroma_w_shift == 0 && chroma_h_shift == 0))
    _ => false
  }
}

///|
fn video_extra18_nlmeans_plane(
  src : FixedArray[Int32],
  w : Int32,
  h : Int32,
  p : Int32,
  r : Int32,
  max_diff : UInt32,
  weight_lut : FixedArray[Float],
) -> FixedArray[Int32] {
  let e = r + p
  let ii_w = w + 2 * e
  let ii_h = h + 2 * e
  let ii_lz = ((ii_w + 1 + 3) / 4) * 4
  let ii = FixedArray::make((ii_h + 1) * ii_lz, (0 : UInt32))
  let total_weight = FixedArray::make(w * h, 0.0F)
  let sum = FixedArray::make(w * h, 0.0F)
  let dist_b = 2 * p + 1
  let mut offy = -r
  while offy <= r {
    let mut offx = -r
    while offx <= r {
      if offx != 0 || offy != 0 {
        let startx = video_extra18_max_i(0, -offx)
        let endx = video_extra18_min_i(w, w - offx)
        let starty = video_extra18_max_i(0, -offy)
        let endy = video_extra18_min_i(h, h - offy)
        if startx < endx && starty < endy {
          // Sum of squared differences integral image for this offset,
          // keeping the padded top row and left column zero.
          for y in 0..<ii_h {
            let s1y = video_extra18_clip_i(y - e, 0, h - 1)
            let s2y = video_extra18_clip_i(y - e - offy, 0, h - 1)
            let s1_row = s1y * w
            let s2_row = s2y * w
            let cur_row = (y + 1) * ii_lz
            let above_row = y * ii_lz
            let mut left : UInt32 = 0U
            for x in 0..<ii_w {
              let s1x = video_extra18_clip_i(x - e, 0, w - 1)
              let s2x = video_extra18_clip_i(x - e - offx, 0, w - 1)
              let d = src[s1_row + s1x] - src[s2_row + s2x]
              let sq = (d * d).reinterpret_as_uint()
              let above = ii[above_row + x + 1]
              let above_left = ii[above_row + x]
              let value = above + left - above_left + sq
              ii[cur_row + x + 1] = value
              left = value
            }
          }
          for y in starty..<endy {
            let src_row = (y + offy) * w
            let sum_row = y * w
            let cy_a = e + offy + y - p - 1
            let row_a = (cy_a + 1) * ii_lz
            let row_b = (cy_a + dist_b + 1) * ii_lz
            let mut x = startx
            while x < endx {
              let cx_a = e + offx + x - p - 1
              let ax = cx_a + 1
              let bx = cx_a + dist_b + 1
              let a = ii[row_a + ax]
              let b = ii[row_a + bx]
              let d = ii[row_b + ax]
              let e_val = ii[row_b + bx]
              let raw = e_val - d - b + a
              let patch = if raw < max_diff { raw } else { max_diff }
              let weight = weight_lut[patch.reinterpret_as_int()]
              let idx = sum_row + x
              total_weight[idx] = total_weight[idx] + weight
              let source = Float::from_int(src[src_row + x + offx])
              sum[idx] = sum[idx] + weight * source
              x += 1
            }
          }
        }
      }
      offx += 1
    }
    offy += 1
  }
  let dst = FixedArray::make(w * h, 0)
  for y in 0..<h {
    for x in 0..<w {
      let idx = y * w + x
      let tw = total_weight[idx] + 1.0F
      let sv = sum[idx] + Float::from_int(src[idx])
      let value = (sv / tw + 0.5F).to_int()
      dst[idx] = video_extra18_clip_i(value, 0, 255)
    }
  }
  dst
}

///|
fn video_pixel_nlmeans(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoNlmeansOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra18_nlmeans_compatible(layout, info) {
    raise VideoGeometryError("nlmeans does not support this pixel format")
  }
  let sigma = options.sigma
  let h_val = sigma * 10.0
  let pdiff_scale = 1.0 / (h_val * h_val)
  let max_diff_double = av_log(255.0) / pdiff_scale
  let max_diff_int = max_diff_double.to_int()
  let max_diff : UInt32 = max_diff_int.reinterpret_as_uint()
  let weight_lut = FixedArray::make(max_diff_int + 1, 0.0F)
  let mut i = 0
  while i < max_diff_int {
    weight_lut[i] = Float::from_double(
      av_exp(-Float::from_int(i).to_double() * pdiff_scale),
    )
    i += 1
  }
  let mut patch_full = options.patch
  let mut research_full = options.research
  if research_full % 2 == 0 {
    research_full += 1
  }
  if patch_full % 2 == 0 {
    patch_full += 1
  }
  let mut patch_uv_full = options.patch_chroma
  let mut research_uv_full = options.research_chroma
  if research_uv_full == 0 {
    research_uv_full = research_full
  }
  if patch_uv_full == 0 {
    patch_uv_full = patch_full
  }
  if research_uv_full % 2 == 0 {
    research_uv_full += 1
  }
  if patch_uv_full % 2 == 0 {
    patch_uv_full += 1
  }
  let patch_hsize = patch_full / 2
  let research_hsize = research_full / 2
  let patch_uv_hsize = patch_uv_full / 2
  let research_uv_hsize = research_uv_full / 2
  let width = frame.width
  let height = frame.height
  let spans = video_pixel_plane_spans(width, height, video_planes(layout))
  let out = video_pixel_copy(frame)
  for plane in 0..<spans.length() {
    let span = spans[plane]
    let w = span.width
    let h = span.height
    let p = if plane == 0 { patch_hsize } else { patch_uv_hsize }
    let r = if plane == 0 { research_hsize } else { research_uv_hsize }
    let src = FixedArray::make(w * h, 0)
    for y in 0..<h {
      for x in 0..<w {
        let offset = span.offset + (y * w + x) * span.step
        src[y * w + x] = out[offset].to_int() & 0xFF
      }
    }
    let dst = video_extra18_nlmeans_plane(
      src,
      w,
      h,
      p,
      r,
      max_diff,
      weight_lut,
    )
    for y in 0..<h {
      for x in 0..<w {
        let offset = span.offset + (y * w + x) * span.step
        out[offset] = dst[y * w + x].to_byte()
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
