// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_curves.c, libavfilter/vf_colorcontrast.c,
// libavfilter/vf_vibrance.c and libavfilter/vf_colorize.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2013 Clément Bœsch
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2018 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `curves` options: resolved point lists for red/green/blue and the
/// master curve, plus the interpolation method.
pub(all) struct VideoCurvesOptions {
  red : String?
  green : String?
  blue : String?
  master : String?
  pchip : Bool
}

///|
/// `colorcontrast` options: red-cyan, green-magenta and blue-yellow
/// contrast/weights and lightness preservation.
pub(all) struct VideoColorContrastOptions {
  rc : Double
  gm : Double
  by : Double
  rcw : Double
  gmw : Double
  byw : Double
  preserve : Double
}

///|
/// `vibrance` options: intensity, per-channel balances, luma coefficients
/// and alternate color selection.
pub(all) struct VideoVibranceOptions {
  intensity : Double
  rbal : Double
  gbal : Double
  bbal : Double
  rlum : Double
  glum : Double
  blum : Double
  alternate : Bool
}

///|
/// `colorize` options: HSL color and source lightness mix.
pub(all) struct VideoColorizeOptions {
  hue : Double
  saturation : Double
  lightness : Double
  mix : Double
}

///|
/// The preset point strings from `curves_presets`.
fn video_curves_preset_strings(
  preset : Int32,
) -> (String?, String?, String?, String?) {
  match preset {
    1 =>
      (
        Some("0.129/1 0.466/0.498 0.725/0"),
        Some("0.109/1 0.301/0.498 0.517/0"),
        Some("0.098/1 0.235/0.498 0.423/0"),
        None,
      )
    2 =>
      (
        Some("0/0 0.25/0.156 0.501/0.501 0.686/0.745 1/1"),
        Some("0/0 0.25/0.188 0.38/0.501 0.745/0.815 1/0.815"),
        Some("0/0 0.231/0.094 0.709/0.874 1/1"),
        None,
      )
    3 => (None, None, None, Some("0/0 0.5/0.4 1/1"))
    4 =>
      (
        None,
        None,
        None,
        Some("0/0 0.149/0.066 0.831/0.905 0.905/0.98 1/1"),
      )
    5 => (None, None, None, Some("0/0 0.4/0.5 1/1"))
    6 => (None, None, None, Some("0/0 0.305/0.286 0.694/0.713 1/1"))
    7 => (None, None, None, Some("0/0 0.286/0.219 0.639/0.643 1/1"))
    8 => (None, None, None, Some("0/1 1/0"))
    9 =>
      (
        None,
        None,
        None,
        Some("0/0 0.301/0.196 0.592/0.6 0.686/0.737 1/1"),
      )
    10 =>
      (
        Some("0/0.11 0.42/0.51 1/0.95"),
        Some("0/0 0.50/0.48 1/1"),
        Some("0/0.22 0.49/0.44 1/0.8"),
        None,
      )
    _ => (None, None, None, None)
  }
}

///|
/// True for the RGB pixel formats shared by curves, colorcontrast and
/// vibrance (packed RGB/RGBA 8/16-bit, planar GBR/GBRA integer depths).
fn video_extra4_rgb_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.model != RgbModel || info.is_float || info.big_endian {
    return false
  }
  match layout {
    Packed(step) =>
      if info.depth == 8 {
        step == 3 || step == 4
      } else if info.depth == 16 {
        step == 6 || step == 8
      } else {
        false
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
      sample_bytes == info.component_bytes &&
      info.alpha == alpha &&
      depth_ok
    }
    _ => false
  }
}

///|
/// True for the planar YUV/YUVA formats accepted by `colorize`.
fn video_extra4_yuv_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, alpha~, sample_bytes~) => {
      let sampling = if chroma_w_shift == 1 && chroma_h_shift == 1 {
        420
      } else if chroma_w_shift == 1 && chroma_h_shift == 0 {
        422
      } else if chroma_w_shift == 0 && chroma_h_shift == 0 {
        444
      } else if chroma_w_shift == 2 && chroma_h_shift == 0 {
        411
      } else if chroma_w_shift == 2 && chroma_h_shift == 2 {
        410
      } else if chroma_w_shift == 0 && chroma_h_shift == 1 {
        440
      } else {
        0
      }
      let allowed = if info.depth == 8 {
        if info.full_range {
          !alpha &&
          (sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          sampling == 411 ||
          sampling == 440)
        } else if alpha {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          sampling == 411 ||
          sampling == 410 ||
          sampling == 440
        }
      } else if info.depth == 9 {
        !info.full_range &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 10 {
        let alpha_ok = if alpha {
          sampling == 420 || sampling == 422 || sampling == 444
        } else {
          sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          sampling == 440
        }
        !info.full_range && alpha_ok
      } else if info.depth == 12 {
        let alpha_ok = if alpha {
          sampling == 422 || sampling == 444
        } else {
          sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          sampling == 440
        }
        !info.full_range && alpha_ok
      } else if info.depth == 14 {
        !info.full_range &&
        !alpha &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else if info.depth == 16 {
        !info.full_range &&
        (sampling == 420 || sampling == 422 || sampling == 444)
      } else {
        false
      }
      info.model is YuvModel &&
      !info.is_float &&
      !info.big_endian &&
      info.alpha == alpha &&
      sample_bytes == info.component_bytes &&
      allowed
    }
    _ => false
  }
}

///|
fn video_extra4_ffmax(a : Float, b : Float) -> Float {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn video_extra4_ffmin(a : Float, b : Float) -> Float {
  if a > b {
    b
  } else {
    a
  }
}

///|
fn video_extra4_ffmax3(a : Float, b : Float, c : Float) -> Float {
  video_extra4_ffmax(video_extra4_ffmax(a, b), c)
}

///|
fn video_extra4_ffmin3(a : Float, b : Float, c : Float) -> Float {
  video_extra4_ffmin(video_extra4_ffmin(a, b), c)
}

///|
fn video_extra4_clipf(value : Float, low : Float, high : Float) -> Float {
  let maximum = if value > low { value } else { low }
  if maximum < high {
    maximum
  } else {
    high
  }
}

///|
fn video_extra4_lerpf(v0 : Float, v1 : Float, f : Float) -> Float {
  v0 + (v1 - v0) * f
}

///|
fn video_extra4_ffsign(value : Float) -> Float {
  if value > 0.0F {
    1.0F
  } else {
    -1.0F
  }
}

///|
fn video_extra4_clip_int(value : Float, depth : Int32) -> Int32 {
  let converted = video_pixel_c_int(value.to_double())
  video_pixel_clip(converted, 0, (1 << depth) - 1)
}

///|
fn video_colorcontrast_process(
  r : Float,
  g : Float,
  b : Float,
  gm : Float,
  by : Float,
  rc : Float,
  gmw : Float,
  byw : Float,
  rcw : Float,
  scale : Float,
  preserve : Float,
  maximum : Float,
) -> (Float, Float, Float) {
  let br = (b + r) * 0.5F
  let gb = (g + b) * 0.5F
  let rg = (r + g) * 0.5F
  let gd = g - br
  let bd = b - rg
  let rd = r - gb
  let g0 = g + gd * gm
  let b0 = b - gd * gm
  let r0 = r - gd * gm
  let g1 = g - bd * by
  let b1 = b + bd * by
  let r1 = r - bd * by
  let g2 = g - rd * rc
  let b2 = b - rd * rc
  let r2 = r + rd * rc
  let ng = video_extra4_clipf(
    (g0 * gmw + g1 * byw + g2 * rcw) * scale,
    0.0F,
    maximum,
  )
  let nb = video_extra4_clipf(
    (b0 * gmw + b1 * byw + b2 * rcw) * scale,
    0.0F,
    maximum,
  )
  let nr = video_extra4_clipf(
    (r0 * gmw + r1 * byw + r2 * rcw) * scale,
    0.0F,
    maximum,
  )
  let li = video_extra4_ffmax3(r, g, b) + video_extra4_ffmin3(r, g, b)
  let lo = video_extra4_ffmax3(nr, ng, nb) +
    video_extra4_ffmin3(nr, ng, nb) +
    Float::from_double(1.1920928955078125e-07)
  let lf = li / lo
  let rr = nr * lf
  let gg = ng * lf
  let bb = nb * lf
  (
    video_extra4_lerpf(nr, rr, preserve),
    video_extra4_lerpf(ng, gg, preserve),
    video_extra4_lerpf(nb, bb, preserve),
  )
}

///|
fn video_pixel_colorcontrast(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorContrastOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra4_rgb_compatible(layout, info) {
    raise VideoGeometryError(
      "colorcontrast does not support this pixel format",
    )
  }
  let preserve = Float::from_double(options.preserve)
  let gm = Float::from_double(options.gm) * 0.5F
  let by = Float::from_double(options.by) * 0.5F
  let rc = Float::from_double(options.rc) * 0.5F
  let gmw = Float::from_double(options.gmw)
  let byw = Float::from_double(options.byw)
  let rcw = Float::from_double(options.rcw)
  let sum = gmw + byw + rcw
  if !(sum > Float::from_double(1.1920928955078125e-07)) {
    return frame
  }
  let scale = 1.0F / sum
  let maximum = Float::from_int((1 << info.depth) - 1)
  let bytes = info.component_bytes
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  match layout {
    Packed(_) => {
      let span = spans[0]
      let count = span.width * span.height
      for i in 0..<count {
        let base = span.offset + i * span.step
        let ro = base + info.red * bytes
        let go = base + info.green * bytes
        let bo = base + info.blue * bytes
        let r = Float::from_int(video_pixel_read(out, ro, bytes, false))
        let g = Float::from_int(video_pixel_read(out, go, bytes, false))
        let b = Float::from_int(video_pixel_read(out, bo, bytes, false))
        let (nr, ng, nb) = video_colorcontrast_process(
          r,
          g,
          b,
          gm,
          by,
          rc,
          gmw,
          byw,
          rcw,
          scale,
          preserve,
          maximum,
        )
        video_pixel_write(
          out,
          ro,
          bytes,
          false,
          video_extra4_clip_int(nr, info.depth),
        )
        video_pixel_write(
          out,
          go,
          bytes,
          false,
          video_extra4_clip_int(ng, info.depth),
        )
        video_pixel_write(
          out,
          bo,
          bytes,
          false,
          video_extra4_clip_int(nb, info.depth),
        )
      }
    }
    _ => {
      let rspan = spans[info.red]
      let gspan = spans[info.green]
      let bspan = spans[info.blue]
      let count = rspan.width * rspan.height
      for i in 0..<count {
        let ro = rspan.offset + i * rspan.step
        let go = gspan.offset + i * gspan.step
        let bo = bspan.offset + i * bspan.step
        let r = Float::from_int(video_pixel_read(out, ro, bytes, false))
        let g = Float::from_int(video_pixel_read(out, go, bytes, false))
        let b = Float::from_int(video_pixel_read(out, bo, bytes, false))
        let (nr, ng, nb) = video_colorcontrast_process(
          r,
          g,
          b,
          gm,
          by,
          rc,
          gmw,
          byw,
          rcw,
          scale,
          preserve,
          maximum,
        )
        video_pixel_write(
          out,
          ro,
          bytes,
          false,
          video_extra4_clip_int(nr, info.depth),
        )
        video_pixel_write(
          out,
          go,
          bytes,
          false,
          video_extra4_clip_int(ng, info.depth),
        )
        video_pixel_write(
          out,
          bo,
          bytes,
          false,
          video_extra4_clip_int(nb, info.depth),
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_vibrance_process(
  g_in : Float,
  b_in : Float,
  r_in : Float,
  gc : Float,
  bc : Float,
  rc : Float,
  scale : Float,
  gintensity : Float,
  bintensity : Float,
  rintensity : Float,
  sgintensity : Float,
  sbintensity : Float,
  srintensity : Float,
) -> (Float, Float, Float) {
  let g = g_in * scale
  let b = b_in * scale
  let r = r_in * scale
  let max_color = video_extra4_ffmax3(r, g, b)
  let min_color = video_extra4_ffmin3(r, g, b)
  let color_saturation = max_color - min_color
  let luma = (g * gc + r * rc) + b * bc
  let cg = 1.0F + gintensity * (1.0F - sgintensity * color_saturation)
  let cb = 1.0F + bintensity * (1.0F - sbintensity * color_saturation)
  let cr = 1.0F + rintensity * (1.0F - srintensity * color_saturation)
  let g2 = video_extra4_lerpf(luma, g, cg)
  let b2 = video_extra4_lerpf(luma, b, cb)
  let r2 = video_extra4_lerpf(luma, r, cr)
  (r2, g2, b2)
}

///|
fn video_pixel_vibrance(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoVibranceOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra4_rgb_compatible(layout, info) {
    raise VideoGeometryError("vibrance does not support this pixel format")
  }
  let depth = info.depth
  let max_int = (1 << depth) - 1
  let max_float = Float::from_int(max_int)
  let scale = 1.0F / max_float
  let gc = Float::from_double(options.glum)
  let bc = Float::from_double(options.blum)
  let rc = Float::from_double(options.rlum)
  let intensity = Float::from_double(options.intensity)
  let alternate = if options.alternate { 1.0F } else { -1.0F }
  let gintensity = intensity * Float::from_double(options.gbal)
  let bintensity = intensity * Float::from_double(options.bbal)
  let rintensity = intensity * Float::from_double(options.rbal)
  let sgintensity = alternate * video_extra4_ffsign(gintensity)
  let sbintensity = alternate * video_extra4_ffsign(bintensity)
  let srintensity = alternate * video_extra4_ffsign(rintensity)
  let bytes = info.component_bytes
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  match layout {
    Packed(_) => {
      let span = spans[0]
      let count = span.width * span.height
      for i in 0..<count {
        let base = span.offset + i * span.step
        let ro = base + info.red * bytes
        let go = base + info.green * bytes
        let bo = base + info.blue * bytes
        let r = Float::from_int(video_pixel_read(out, ro, bytes, false))
        let g = Float::from_int(video_pixel_read(out, go, bytes, false))
        let b = Float::from_int(video_pixel_read(out, bo, bytes, false))
        let (nr, ng, nb) = video_vibrance_process(
          g,
          b,
          r,
          gc,
          bc,
          rc,
          scale,
          gintensity,
          bintensity,
          rintensity,
          sgintensity,
          sbintensity,
          srintensity,
        )
        video_pixel_write(
          out,
          ro,
          bytes,
          false,
          video_extra4_clip_int(nr * max_float, depth),
        )
        video_pixel_write(
          out,
          go,
          bytes,
          false,
          video_extra4_clip_int(ng * max_float, depth),
        )
        video_pixel_write(
          out,
          bo,
          bytes,
          false,
          video_extra4_clip_int(nb * max_float, depth),
        )
      }
    }
    _ => {
      let rspan = spans[info.red]
      let gspan = spans[info.green]
      let bspan = spans[info.blue]
      let count = rspan.width * rspan.height
      for i in 0..<count {
        let ro = rspan.offset + i * rspan.step
        let go = gspan.offset + i * gspan.step
        let bo = bspan.offset + i * bspan.step
        let r = Float::from_int(video_pixel_read(out, ro, bytes, false))
        let g = Float::from_int(video_pixel_read(out, go, bytes, false))
        let b = Float::from_int(video_pixel_read(out, bo, bytes, false))
        let (nr, ng, nb) = video_vibrance_process(
          g,
          b,
          r,
          gc,
          bc,
          rc,
          scale,
          gintensity,
          bintensity,
          rintensity,
          sgintensity,
          sbintensity,
          srintensity,
        )
        video_pixel_write(
          out,
          ro,
          bytes,
          false,
          video_extra4_clip_int(nr * max_float, depth),
        )
        video_pixel_write(
          out,
          go,
          bytes,
          false,
          video_extra4_clip_int(ng * max_float, depth),
        )
        video_pixel_write(
          out,
          bo,
          bytes,
          false,
          video_extra4_clip_int(nb * max_float, depth),
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_colorize_hue2rgb(p : Float, q : Float, t_in : Float) -> Float {
  let mut t = t_in
  if t < 0.0F {
    t = t + 1.0F
  }
  if t > 1.0F {
    t = t - 1.0F
  }
  if t < 1.0F / 6.0F {
    p + (q - p) * 6.0F * t
  } else if t < 1.0F / 2.0F {
    q
  } else if t < 2.0F / 3.0F {
    p + (q - p) * (2.0F / 3.0F - t) * 6.0F
  } else {
    p
  }
}

///|
fn video_colorize_hsl2rgb(
  hue : Float,
  saturation : Float,
  lightness : Float,
) -> (Float, Float, Float) {
  let h = hue / 360.0F
  if saturation == 0.0F {
    (lightness, lightness, lightness)
  } else {
    let q = if lightness < 0.5F {
      lightness * (1.0F + saturation)
    } else {
      lightness + saturation - lightness * saturation
    }
    let p = 2.0F * lightness - q
    (
      video_colorize_hue2rgb(p, q, h + 1.0F / 3.0F),
      video_colorize_hue2rgb(p, q, h),
      video_colorize_hue2rgb(p, q, h - 1.0F / 3.0F),
    )
  }
}

///|
fn video_pixel_colorize(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorizeOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra4_yuv_compatible(layout, info) {
    raise VideoGeometryError("colorize does not support this pixel format")
  }
  let hue = Float::from_double(options.hue)
  let saturation = Float::from_double(options.saturation)
  let lightness = Float::from_double(options.lightness)
  let mix = Float::from_double(options.mix)
  let (cr, cg, cb) = video_colorize_hsl2rgb(hue, saturation, lightness)
  let rd = cr.to_double()
  let gd = cg.to_double()
  let bd = cb.to_double()
  let max_int = (1 << info.depth) - 1
  let max_d = max_int.to_double()
  let y_d = ((0.21260 * 219.0 / 255.0) * rd +
    (0.71520 * 219.0 / 255.0) * gd +
    (0.07220 * 219.0 / 255.0) * bd) *
    max_d
  let u_d = (-(0.11457 * 224.0 / 255.0) * rd -
    (0.38543 * 224.0 / 255.0) * gd +
    (0.50000 * 224.0 / 255.0) * bd +
    0.5) *
    max_d
  let v_d = ((0.50000 * 224.0 / 255.0) * rd -
    (0.45415 * 224.0 / 255.0) * gd -
    (0.04585 * 224.0 / 255.0) * bd +
    0.5) *
    max_d
  let yv = video_pixel_c_int(y_d)
  let uv = video_pixel_c_int(u_d)
  let vv = video_pixel_c_int(v_d)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  let yspan = spans[0]
  let ycount = yspan.width * yspan.height
  let yv_f = Float::from_int(yv)
  for i in 0..<ycount {
    let offset = yspan.offset + i * yspan.step
    let source = Float::from_int(
      video_pixel_read(out, offset, bytes, false),
    )
    let value = yv_f + (source - yv_f) * mix
    let converted = video_pixel_trunc(value.to_double())
    video_pixel_write(out, offset, bytes, false, converted)
  }
  let uspan = spans[1]
  let ucount = uspan.width * uspan.height
  for i in 0..<ucount {
    let offset = uspan.offset + i * uspan.step
    video_pixel_write(out, offset, bytes, false, uv)
  }
  let vspan = spans[2]
  let vcount = vspan.width * vspan.height
  for i in 0..<vcount {
    let offset = vspan.offset + i * vspan.step
    video_pixel_write(out, offset, bytes, false, vv)
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_curves_clip(value : Double, nbits : Int32) -> Int32 {
  let converted = video_pixel_c_int(value)
  video_pixel_clip(converted, 0, (1 << nbits) - 1)
}

///|
/// `av_strtod`: a strtod number followed by FFmpeg's optional SI suffix,
/// `dB` or `B` postfix.
fn video_curves_strtod(text : Array[Int], at : Int) -> (Double, Int) {
  let n = text.length()
  if at >= n {
    return (0.0, at)
  }
  let mut value = 0.0
  let mut next = at
  if at + 1 < n && text[at] == 48 && (text[at + 1] | 0x20) == 120 {
    let mut i = at + 2
    let mut parsed = 0.0
    let mut any = false
    while i < n && eval_is_hex_digit(text[i]) {
      let c = text[i] | 0x20
      let digit = if c >= 97 { c - 87 } else { c - 48 }
      parsed = parsed * 16.0 + digit.to_double()
      any = true
      i += 1
    }
    if any {
      value = parsed
      next = i
    } else {
      value = 0.0
      next = at + 1
    }
  } else {
    let end = eval_strtod_end(text, at)
    if end == at {
      return (0.0, at)
    }
    value = eval_strtod_value(text, at, end)
    next = end
  }
  let mut pos = next
  if pos + 1 < n && text[pos] == 100 && text[pos + 1] == 66 {
    value = eval_ff_exp10(value / 20.0)
    pos += 2
  } else if pos < n && text[pos] >= 69 && text[pos] <= 122 {
    let prefix = eval_si_prefix(text[pos])
    if prefix.exp != 0 {
      if pos + 1 < n && text[pos + 1] == 105 {
        value = value * prefix.bin
        pos += 2
      } else {
        value = value * prefix.dec
        pos += 1
      }
    }
  }
  if pos < n && text[pos] == 66 {
    value = value * 8.0
    pos += 1
  }
  (value, pos)
}

///|
/// `parse_points_str`: key point coordinates validated against the
/// selected bit depth's quantized x-axis.
fn video_curves_parse_points(
  source : String,
  depth : Int32,
) -> Array[(Double, Double)] raise VideoGeometryError {
  let chars = source.to_array()
  let text : Array[Int] = Array::makei(chars.length(), i => chars[i].to_int())
  let scale = (1 << depth) - 1
  let scale_d = scale.to_double()
  let points : Array[(Double, Double)] = []
  let n = text.length()
  let mut at = 0
  while at < n {
    let (x, after_x) = video_curves_strtod(text, at)
    at = after_x
    if at < n {
      at += 1
    }
    let (y, after_y) = video_curves_strtod(text, at)
    at = after_y
    if at < n {
      at += 1
    }
    if x < 0.0 || x > 1.0 || y < 0.0 || y > 1.0 {
      raise VideoGeometryError(
        "curves: Invalid key point coordinates, x and y must be in [0;1]",
      )
    }
    if points.length() > 0 {
      let previous = points[points.length() - 1].0
      if video_pixel_trunc(previous * scale_d) >=
        video_pixel_trunc(x * scale_d) {
        raise VideoGeometryError(
          "curves: Key points are too close or not strictly increasing on the x-axis",
        )
      }
    }
    points.push((x, y))
  }
  points
}

///|
/// Natural cubic spline interpolation of the curve points.
fn video_curves_interpolate_natural(
  y : FixedArray[Int32],
  points : Array[(Double, Double)],
  nbits : Int32,
) -> Unit {
  let lut_size = 1 << nbits
  let scale = lut_size - 1
  let scale_d = scale.to_double()
  let n = points.length()
  if n == 0 {
    for i in 0..<lut_size {
      y[i] = i
    }
    return
  }
  if n == 1 {
    let value = video_curves_clip(points[0].1 * scale_d, nbits)
    for i in 0..<lut_size {
      y[i] = value
    }
    return
  }
  let h = FixedArray::make(n - 1, 0.0)
  let r = FixedArray::make(n, 0.0)
  let matrix = FixedArray::make(n * 3, 0.0)
  let mut xprev = 0.0
  for i in 0..<n {
    if i != 0 {
      h[i - 1] = points[i].0 - xprev
    }
    xprev = points[i].0
  }
  for i in 1..<(n - 1) {
    let yp = points[i - 1].1
    let yc = points[i].1
    let yn = points[i + 1].1
    r[i] = 6.0 * ((yn - yc) / h[i] - (yc - yp) / h[i - 1])
  }
  matrix[1] = 1.0
  matrix[(n - 1) * 3 + 1] = 1.0
  for i in 1..<(n - 1) {
    matrix[i * 3] = h[i - 1]
    matrix[i * 3 + 1] = 2.0 * (h[i - 1] + h[i])
    matrix[i * 3 + 2] = h[i]
  }
  for i in 1..<n {
    let den = matrix[i * 3 + 1] - matrix[i * 3] * matrix[(i - 1) * 3 + 2]
    let k = if den != 0.0 { 1.0 / den } else { 1.0 }
    matrix[i * 3 + 2] = matrix[i * 3 + 2] * k
    r[i] = (r[i] - matrix[i * 3] * r[i - 1]) * k
  }
  let mut i = n - 2
  while i >= 0 {
    r[i] = r[i] - matrix[i * 3 + 2] * r[i + 1]
    i -= 1
  }
  let first_x = video_pixel_trunc(points[0].0 * scale_d)
  let first_y = video_curves_clip(points[0].1 * scale_d, nbits)
  for x in 0..<first_x {
    y[x] = first_y
  }
  let mut interval = 0
  while interval < n - 1 {
    let yc = points[interval].1
    let yn = points[interval + 1].1
    let a = yc
    let h_i = h[interval]
    let b = (yn - yc) / h_i -
      h_i * r[interval] / 2.0 -
      h_i * (r[interval + 1] - r[interval]) / 6.0
    let c = r[interval] / 2.0
    let d = (r[interval + 1] - r[interval]) / (6.0 * h_i)
    let x_start = video_pixel_trunc(points[interval].0 * scale_d)
    let x_end = video_pixel_trunc(points[interval + 1].0 * scale_d)
    for x in x_start..<(x_end + 1) {
      let xx = (x - x_start).to_double() * 1.0 / scale_d
      let yy = a + b * xx + c * xx * xx + d * xx * xx * xx
      y[x] = video_curves_clip(yy * scale_d, nbits)
    }
    interval += 1
  }
  let last_x = video_pixel_trunc(points[n - 1].0 * scale_d)
  let last_y = video_curves_clip(points[n - 1].1 * scale_d, nbits)
  for x in last_x..<lut_size {
    y[x] = last_y
  }
}

///|
fn video_curves_sign(value : Double) -> Int32 {
  if value > 0.0 {
    1
  } else if value < 0.0 {
    -1
  } else {
    0
  }
}

///|
fn video_curves_pchip_edge_case(
  h0 : Double,
  h1 : Double,
  m0 : Double,
  m1 : Double,
) -> Double {
  let d = ((2.0 * h0 + h1) * m0 - h0 * m1) / (h0 + h1)
  let mask = video_curves_sign(d) != video_curves_sign(m0)
  let mask2 = (video_curves_sign(m0) != video_curves_sign(m1)) &&
    (d.abs() > 3.0 * m0.abs())
  if mask {
    0.0
  } else if mask2 {
    3.0 * m0
  } else {
    d
  }
}

///|
fn video_curves_pchip_find_derivatives(
  n : Int,
  hk : FixedArray[Double],
  mk : FixedArray[Double],
  dk : FixedArray[Double],
) -> Unit {
  let m = n - 1
  let smk = FixedArray::make(n, 0)
  for i in 0..<n {
    smk[i] = video_curves_sign(mk[i])
  }
  for i in 0..<m {
    let condition = (smk[i + 1] != smk[i]) ||
      (mk[i + 1] == 0.0) ||
      (mk[i] == 0.0)
    if condition {
      dk[i + 1] = 0.0
    } else {
      let w1 = 2.0 * hk[i + 1] + hk[i]
      let w2 = hk[i + 1] + 2.0 * hk[i]
      dk[i + 1] = (w1 + w2) / (w1 / mk[i] + w2 / mk[i + 1])
    }
  }
  dk[0] = video_curves_pchip_edge_case(hk[0], hk[1], mk[0], mk[1])
  dk[n] = video_curves_pchip_edge_case(
    hk[n - 1],
    hk[n - 2],
    mk[n - 1],
    mk[n - 2],
  )
}

///|
fn video_curves_hermite_half(x : Double, f : Double, d : Double) -> Double {
  let x2 = x * x
  let x3 = x2 * x
  f * (3.0 * x2 - 2.0 * x3) + d * (x3 - x2)
}

///|
/// Piecewise monotonic cubic interpolation (PCHIP).
fn video_curves_interpolate_pchip(
  y : FixedArray[Int32],
  points : Array[(Double, Double)],
  nbits : Int32,
) -> Unit {
  let lut_size = 1 << nbits
  let scale = lut_size - 1
  let scale_d = scale.to_double()
  let n = points.length()
  if n == 0 {
    for i in 0..<lut_size {
      y[i] = i
    }
    return
  }
  if n == 1 {
    let value = video_curves_clip(points[0].1 * scale_d, nbits)
    for i in 0..<lut_size {
      y[i] = value
    }
    return
  }
  let xi = FixedArray::make(n, 0.0)
  let fi = FixedArray::make(n, 0.0)
  let di = FixedArray::make(n, 0.0)
  let hi = FixedArray::make(n - 1, 0.0)
  let mi = FixedArray::make(n - 1, 0.0)
  for i in 0..<n {
    xi[i] = points[i].0 * scale_d
    fi[i] = points[i].1 * scale_d
  }
  for i in 0..<(n - 1) {
    let val = xi[i + 1] - xi[i]
    hi[i] = val
    mi[i] = (fi[i + 1] - fi[i]) / val
  }
  if n == 2 {
    let m = mi[0]
    let b = fi[0] - xi[0] * m
    for i in 0..<lut_size {
      y[i] = video_curves_clip(i.to_double() * m + b, nbits)
    }
    return
  }
  video_curves_pchip_find_derivatives(n - 1, hi, mi, di)
  let mut x : Int32 = 0
  if xi[0] > 0.0 {
    let xi0 = xi[0]
    let yi0 = fi[0]
    let yval = video_curves_clip(yi0, nbits)
    while x.to_double() < xi0 {
      y[x] = yval
      x += 1
    }
  }
  let mut interval = 0
  while interval < n - 1 {
    let xi0 = xi[interval]
    let xi1 = xi[interval + 1]
    let h = hi[interval]
    let f0 = fi[interval]
    let f1 = fi[interval + 1]
    let d0 = di[interval]
    let d1 = di[interval + 1]
    while x.to_double() < xi1 {
      let xx = (x.to_double() - xi0) / h
      let yy = video_curves_hermite_half(1.0 - xx, f0, -h * d0) +
        video_curves_hermite_half(xx, f1, h * d1)
      y[x] = video_curves_clip(yy, nbits)
      x += 1
    }
    interval += 1
  }
  if x != 0 && x < lut_size {
    let yi1 = fi[n - 1]
    let yval = video_curves_clip(yi1, nbits)
    while x != 0 && x < lut_size {
      y[x] = yval
      x += 1
    }
  }
}

///|
fn video_pixel_curves(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoCurvesOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra4_rgb_compatible(layout, info) {
    raise VideoGeometryError("curves does not support this pixel format")
  }
  let depth = info.depth
  let lut_size = 1 << depth
  let graphs : Array[FixedArray[Int32]] = []
  for i in 0..<4 {
    let table = FixedArray::make(lut_size, (0 : Int32))
    let source = match i {
      0 => options.red
      1 => options.green
      2 => options.blue
      _ => options.master
    }
    match source {
      None => {
        for j in 0..<lut_size {
          table[j] = j
        }
      }
      Some(text) => {
        let points = video_curves_parse_points(text, depth)
        if options.pchip {
          video_curves_interpolate_pchip(table, points, depth)
        } else {
          video_curves_interpolate_natural(table, points, depth)
        }
      }
    }
    graphs.push(table)
  }
  if options.master is Some(_) {
    let master = graphs[3]
    for i in 0..<3 {
      let table = graphs[i]
      for j in 0..<lut_size {
        table[j] = master[table[j]]
      }
    }
  }
  let bytes = info.component_bytes
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  match layout {
    Packed(_) => {
      let span = spans[0]
      let count = span.width * span.height
      for i in 0..<count {
        let base = span.offset + i * span.step
        let ro = base + info.red * bytes
        let go = base + info.green * bytes
        let bo = base + info.blue * bytes
        let r = video_pixel_read(out, ro, bytes, false)
        let g = video_pixel_read(out, go, bytes, false)
        let b = video_pixel_read(out, bo, bytes, false)
        video_pixel_write(out, ro, bytes, false, graphs[0][r])
        video_pixel_write(out, go, bytes, false, graphs[1][g])
        video_pixel_write(out, bo, bytes, false, graphs[2][b])
      }
    }
    _ => {
      let components : Array[(Int32, Int32)] = [
        (info.red, 0),
        (info.green, 1),
        (info.blue, 2),
      ]
      for entry in components {
        let (plane, color) = entry
        let span = spans[plane]
        let table = graphs[color]
        let count = span.width * span.height
        for i in 0..<count {
          let offset = span.offset + i * span.step
          let value = video_pixel_read(out, offset, bytes, false)
          video_pixel_write(out, offset, bytes, false, table[value])
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
