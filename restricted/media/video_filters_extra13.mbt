// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_despill.c, libavfilter/vf_yaepblur.c and
// libavfilter/vf_hsvkey.c (including the hsvhold filter).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2017 Paul B Mahol
// Copyright (C) 2019 Leo Zhang <leozhang@qiyi.com>
// Copyright (c) 2021 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `despill` options: screen type, spill parameters and color scales.
pub(all) struct VideoDespillOptions {
  kind : Int32
  mix : Double
  expand : Double
  red : Double
  green : Double
  blue : Double
  brightness : Double
  alpha : Bool
}

///|
/// `yaepblur` options: window radius, edge-preserving strength and planes.
pub(all) struct VideoYaepBlurOptions {
  radius : Int32
  sigma : Int32
  planes : Int32
}

///|
/// `hsvkey`/`hsvhold` options: HSV key parameters.
pub(all) struct VideoHsvKeyOptions {
  hue : Double
  sat : Double
  val : Double
  similarity : Double
  blend : Double
}

///|
fn video_extra13_maxf(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn video_extra13_fabsf(value : Float) -> Float {
  if value < 0.0F {
    -value
  } else {
    value
  }
}

///|
fn video_extra13_sqrtf(value : Float) -> Float {
  Float::from_double(value.to_double().sqrt())
}

///|
fn video_extra13_atan2f(y : Float, x : Float) -> Float {
  Float::from_double(av_atan2(y.to_double(), x.to_double()))
}

///|
fn video_pixel_despill(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDespillOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid = match layout {
    Packed(4) =>
      info.model is RgbModel &&
      info.packed &&
      info.alpha &&
      info.depth == 8 &&
      !info.is_float &&
      info.component_bytes == 1
    _ => false
  }
  if !valid {
    raise VideoGeometryError("despill does not support this pixel format")
  }
  let ro = info.red
  let go = info.green
  let bo = info.blue
  let ao = info.alpha_slot
  let spillmix = Float::from_double(options.mix)
  let spillexpand = Float::from_double(options.expand)
  let redscale = Float::from_double(options.red)
  let greenscale = Float::from_double(options.green)
  let bluescale = Float::from_double(options.blue)
  let brightness = Float::from_double(options.brightness)
  let factor = (1.0F - spillmix) * (1.0F - spillexpand)
  let out = video_pixel_copy(frame)
  let width = frame.width
  let height = frame.height
  for y in 0..<height {
    for x in 0..<width {
      let base = (y * width + x) * 4
      let red = Float::from_int(out[base + ro].to_int() & 0xFF) / 255.0F
      let green = Float::from_int(out[base + go].to_int() & 0xFF) / 255.0F
      let blue = Float::from_int(out[base + bo].to_int() & 0xFF) / 255.0F
      let mut spillmap = 0.0F
      if options.kind != 0 {
        spillmap = video_extra13_maxf(
          blue - (red * spillmix + green * factor),
          0.0F,
        )
      } else {
        spillmap = video_extra13_maxf(
          green - (red * spillmix + blue * factor),
          0.0F,
        )
      }
      let new_red = video_extra13_maxf(
        red + spillmap * redscale + brightness * spillmap,
        0.0F,
      )
      let new_green = video_extra13_maxf(
        green + spillmap * greenscale + brightness * spillmap,
        0.0F,
      )
      let new_blue = video_extra13_maxf(
        blue + spillmap * bluescale + brightness * spillmap,
        0.0F,
      )
      out[base + ro] = video_pixel_clip_uint8_double(
        (new_red * 255.0F).to_double(),
      ).to_byte()
      out[base + go] = video_pixel_clip_uint8_double(
        (new_green * 255.0F).to_double(),
      ).to_byte()
      out[base + bo] = video_pixel_clip_uint8_double(
        (new_blue * 255.0F).to_double(),
      ).to_byte()
      if options.alpha {
        let alpha_map = 1.0F - spillmap
        out[base + ao] = video_pixel_clip_uint8_double(
          (alpha_map * 255.0F).to_double(),
        ).to_byte()
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_yaepblur(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoYaepBlurOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra11_format_compatible(layout, info, true) {
    raise VideoGeometryError("yaepblur does not support this pixel format")
  }
  let min_dim = frame.width.min(frame.height)
  let radius = options.radius.min((min_dim + 1) >> 1)
  let stride = frame.width + 1
  let total = (frame.height + 1) * stride
  let bytes = info.component_bytes
  let sigma_u = options.sigma.to_uint64()
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    if radius == 0 || ((1 << p) & options.planes) == 0 {
      continue
    }
    let span = spans[p]
    let w = span.width
    let h = span.height
    let sat = FixedArray::make(total, 0UL)
    let square_sat = FixedArray::make(total, 0UL)
    for y in 0..<h {
      let row = (y + 1) * stride
      for x in 0..<w {
        let value = video_pixel_read(
          src,
          span.offset + (y * w + x) * span.step,
          bytes,
          false,
        ).to_uint64()
        sat[row + x + 1] = sat[row + x] + value
        square_sat[row + x + 1] = square_sat[row + x] + value * value
      }
    }
    for x in 0..<w {
      for y in 0..<h {
        let idx = (y + 1) * stride + (x + 1)
        let up = idx - stride
        sat[idx] = sat[idx] + sat[up]
        square_sat[idx] = square_sat[idx] + square_sat[up]
      }
    }
    for y in 0..<h {
      let lower_y = if y - radius < 0 { 0 } else { y - radius }
      let higher_y = if y + radius + 1 > h { h } else { y + radius + 1 }
      let dist_y = higher_y - lower_y
      for x in 0..<w {
        let lower_x = if x - radius < 0 { 0 } else { x - radius }
        let higher_x = if x + radius + 1 > w { w } else { x + radius + 1 }
        let count = (dist_y * (higher_x - lower_x)).to_uint64()
        let sum = sat[higher_y * stride + higher_x] -
          sat[higher_y * stride + lower_x] -
          sat[lower_y * stride + higher_x] +
          sat[lower_y * stride + lower_x]
        let square_sum = square_sat[higher_y * stride + higher_x] -
          square_sat[higher_y * stride + lower_x] -
          square_sat[lower_y * stride + higher_x] +
          square_sat[lower_y * stride + lower_x]
        let mean = sum / count
        let variance = (square_sum - sum * sum / count) / count
        let offset = span.offset + (y * w + x) * span.step
        let value = video_pixel_read(src, offset, bytes, false).to_uint64()
        let result = (sigma_u * mean + variance * value) /
          (sigma_u + variance)
        video_pixel_write(out, offset, bytes, false, result.to_int())
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra13_hsv_format_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
  need_alpha : Bool,
  allow_14 : Bool,
) -> Bool {
  if info.is_float || info.big_endian || info.full_range {
    return false
  }
  match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      if !(info.model is YuvModel) ||
        sample_bytes != info.component_bytes ||
        alpha != info.alpha ||
        (need_alpha && !alpha) {
        return false
      }
      let sampling = video_extra8_sampling(chroma_w_shift, chroma_h_shift)
      if !(sampling == 420 || sampling == 422 || sampling == 444) {
        return false
      }
      match info.depth {
        8 | 9 | 10 | 16 => true
        12 =>
          if alpha {
            sampling == 422 || sampling == 444
          } else {
            true
          }
        14 => allow_14 && !alpha
        _ => false
      }
    }
    _ => false
  }
}

///|
fn video_extra13_hsv_param_hue(hue_opt : Float) -> Float {
  let sign : Double = if hue_opt > 0.0F { 1.0 } else { -1.0 }
  let fm = video_extra10_fmodf(
    526.0F - video_extra13_fabsf(hue_opt),
    360.0F,
  )
  Float::from_double(
    sign * 3.14159265358979323846 * fm.to_double() / 180.0,
  )
}

///|
fn video_extra13_hsv_pixel(
  hue_key : Float,
  sat_key : Float,
  val_key : Float,
  y : Int32,
  u : Int32,
  v : Int32,
  scale : Float,
  half : Float,
  maxf : Float,
  imax : Int32,
  similarity : Float,
  blend : Float,
) -> Int32 {
  let uf = Float::from_int(u) - half
  let vf = Float::from_int(v) - half
  let hue = if hue_key < 0.0F {
    -hue_key
  } else {
    Float::from_double(
      video_extra13_atan2f(uf, vf).to_double() + 3.14159265358979323846,
    )
  }
  let sat = if sat_key < 0.0F {
    -sat_key
  } else {
    video_extra13_sqrtf(
      (uf * uf + vf * vf) / (half * half * 2.0F),
    )
  }
  let val = if val_key < 0.0F {
    -val_key
  } else {
    scale * Float::from_int(y)
  }
  let hue_abs = video_extra13_fabsf(hue_key)
  let sat_abs = video_extra13_fabsf(sat_key)
  let val_abs = video_extra13_fabsf(val_key)
  let term1 = (sat * sat) * (val * val)
  let term2 = (sat_abs * sat_abs) * (val_abs * val_abs)
  let cross = 2.0F *
    sat *
    val *
    sat_abs *
    val_abs *
    av_cosf(hue_abs - hue)
  let diff_part = val - val_abs
  let term4 = diff_part * diff_part
  let inside = video_extra13_maxf(
    term1 + term2 - cross + term4,
    0.0F,
  )
  let diff = video_extra13_sqrtf(inside)
  if diff < similarity {
    0
  } else if blend > Float::reinterpret_from_uint(0x00800000U) {
    let ratio = (diff - similarity) / blend
    let clipped = if ratio < 0.0F {
      0.0F
    } else if ratio > 1.0F {
      1.0F
    } else {
      ratio
    }
    video_pixel_trunc((clipped * maxf).to_double())
  } else {
    imax
  }
}

///|
fn video_pixel_hsvkey(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoHsvKeyOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra13_hsv_format_compatible(layout, info, true, false) {
    raise VideoGeometryError("hsvkey does not support this pixel format")
  }
  let (cw, ch) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) => (
      chroma_w_shift,
      chroma_h_shift,
    )
    _ => (0, 0)
  }
  let depth = info.depth
  let bytes = info.component_bytes
  let imax = (1 << depth) - 1
  let maxf = Float::from_int(imax)
  let half = 0.5F * maxf
  let scale = 1.0F / maxf
  let hue = video_extra13_hsv_param_hue(Float::from_double(options.hue))
  let sat = Float::from_double(options.sat)
  let val = Float::from_double(options.val)
  let similarity = Float::from_double(options.similarity)
  let blend = Float::from_double(options.blend)
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let y_span = spans[0]
  let u_span = spans[1]
  let v_span = spans[2]
  let a_span = spans[3]
  let width = frame.width
  let height = frame.height
  for y in 0..<height {
    for x in 0..<width {
      let yv = video_pixel_read(
        src,
        y_span.offset + (y * y_span.width + x) * y_span.step,
        bytes,
        false,
      )
      let cx = x >> cw
      let cy = y >> ch
      let u = video_pixel_read(
        src,
        u_span.offset + (cy * u_span.width + cx) * u_span.step,
        bytes,
        false,
      )
      let v = video_pixel_read(
        src,
        v_span.offset + (cy * v_span.width + cx) * v_span.step,
        bytes,
        false,
      )
      let t = video_extra13_hsv_pixel(
        hue,
        sat,
        val,
        yv,
        u,
        v,
        scale,
        half,
        maxf,
        imax,
        similarity,
        blend,
      )
      video_pixel_write(
        out,
        a_span.offset + (y * a_span.width + x) * a_span.step,
        bytes,
        false,
        t,
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_hsvhold(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoHsvKeyOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra13_hsv_format_compatible(layout, info, false, true) {
    raise VideoGeometryError("hsvhold does not support this pixel format")
  }
  let (cw, ch) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) => (
      chroma_w_shift,
      chroma_h_shift,
    )
    _ => (0, 0)
  }
  let depth = info.depth
  let bytes = info.component_bytes
  let imax = (1 << depth) - 1
  let maxf = Float::from_int(imax)
  let half = 0.5F * maxf
  let scale = 1.0F / maxf
  let hue = video_extra13_hsv_param_hue(Float::from_double(options.hue))
  let sat = Float::from_double(options.sat)
  let val = Float::from_double(options.val)
  let similarity = Float::from_double(options.similarity)
  let blend = Float::from_double(options.blend)
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let y_span = spans[0]
  let u_span = spans[1]
  let v_span = spans[2]
  let width = frame.width >> cw
  let height = frame.height >> ch
  for y in 0..<height {
    let ly = y << ch
    for x in 0..<width {
      let lx = x << cw
      let yv = video_pixel_read(
        src,
        y_span.offset + (ly * y_span.width + lx) * y_span.step,
        bytes,
        false,
      )
      let u_off = u_span.offset + (y * u_span.width + x) * u_span.step
      let v_off = v_span.offset + (y * v_span.width + x) * v_span.step
      let u = video_pixel_read(src, u_off, bytes, false)
      let v = video_pixel_read(src, v_off, bytes, false)
      let t = video_extra13_hsv_pixel(
        hue,
        sat,
        val,
        yv,
        u,
        v,
        scale,
        half,
        maxf,
        imax,
        similarity,
        blend,
      )
      if t > 0 {
        let f = 1.0F - Float::from_int(t) * scale
        let new_u = if depth <= 8 {
          128.0F + Float::from_int(u - 128) * f
        } else {
          half + (Float::from_int(u) - half) * f
        }
        let new_v = if depth <= 8 {
          128.0F + Float::from_int(v - 128) * f
        } else {
          half + (Float::from_int(v) - half) * f
        }
        video_pixel_write(
          out,
          u_off,
          bytes,
          false,
          video_pixel_trunc(new_u.to_double()),
        )
        video_pixel_write(
          out,
          v_off,
          bytes,
          false,
          video_pixel_trunc(new_v.to_double()),
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
