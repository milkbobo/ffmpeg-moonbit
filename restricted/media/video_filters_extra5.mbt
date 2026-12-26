// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_huesaturation.c, libavfilter/vf_colortemperature.c and
// libavfilter/vf_selectivecolor.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2015-2016 Clément Bœsch <u pkh me>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `huesaturation` options: hue/saturation/intensity shifts, color range
/// flags, strength, RGB weights and lightness preservation.
pub(all) struct VideoHueSaturationOptions {
  hue : Double
  saturation : Double
  intensity : Double
  colors : Int32
  strength : Double
  rw : Double
  gw : Double
  bw : Double
  lightness : Bool
}

///|
/// `colortemperature` options: Kelvin temperature, mix and lightness
/// preservation.
pub(all) struct VideoColorTemperatureOptions {
  temperature : Double
  mix : Double
  preserve : Double
}

///|
/// `selectivecolor` options: 9 color ranges x 4 CMYK adjustments in
/// RGB order (red, yellow, green, cyan, blue, magenta, white, neutral,
/// black) and the absolute/relative correction method.
pub(all) struct VideoSelectiveColorOptions {
  adjustments : Array[Double]
  relative : Bool
}

///|
fn video_extra5_packed_rgb_compatible(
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
    _ => false
  }
}

///|
fn video_extra5_imax(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn video_extra5_imin(a : Int32, b : Int32) -> Int32 {
  if a > b {
    b
  } else {
    a
  }
}

///|
fn video_extra5_imax3(a : Int32, b : Int32, c : Int32) -> Int32 {
  video_extra5_imax(video_extra5_imax(a, b), c)
}

///|
fn video_extra5_imin3(a : Int32, b : Int32, c : Int32) -> Int32 {
  video_extra5_imin(video_extra5_imin(a, b), c)
}

///|
fn video_extra5_mid_pred(a : Int32, b : Int32, c : Int32) -> Int32 {
  let max2 = if a >= b { a } else { b }
  let min2 = if a >= b { b } else { a }
  let m = if c >= max2 { max2 } else { c }
  if m >= min2 {
    m
  } else {
    min2
  }
}

///|
fn video_extra5_iabs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn video_extra5_fast_div255(value : Int32) -> Int32 {
  ((value + 128) * 257) >> 16
}

///|
fn video_extra5_matrix_identity(m : FixedArray[Float]) -> Unit {
  for y in 0..<4 {
    for x in 0..<4 {
      m[y * 4 + x] = if y == x { 1.0F } else { 0.0F }
    }
  }
}

///|
fn video_extra5_matrix_multiply(
  a : FixedArray[Float],
  b : FixedArray[Float],
  c : FixedArray[Float],
) -> Unit {
  let temp = FixedArray::make(16, 0.0F)
  for y in 0..<4 {
    for x in 0..<4 {
      let v = (((b[y * 4] * a[x] + b[y * 4 + 1] * a[4 + x]) +
        b[y * 4 + 2] * a[8 + x]) +
        b[y * 4 + 3] * a[12 + x])
      temp[y * 4 + x] = v
    }
  }
  for i in 0..<16 {
    c[i] = temp[i]
  }
}

///|
fn video_extra5_colorscale_matrix(
  matrix : FixedArray[Float],
  r : Float,
  g : Float,
  b : Float,
) -> Unit {
  let temp = FixedArray::make(16, 0.0F)
  temp[0] = r
  temp[5] = g
  temp[10] = b
  temp[15] = 1.0F
  video_extra5_matrix_multiply(temp, matrix, matrix)
}

///|
fn video_extra5_saturation_matrix(
  matrix : FixedArray[Float],
  saturation : Float,
  rlw : Float,
  glw : Float,
  blw : Float,
) -> Unit {
  let s = 1.0F - saturation
  let a = s * rlw + saturation
  let b = s * rlw
  let c = s * rlw
  let d = s * glw
  let e = s * glw + saturation
  let f = s * glw
  let g = s * blw
  let h = s * blw
  let i = s * blw + saturation
  let m = FixedArray::make(16, 0.0F)
  m[0] = a
  m[1] = b
  m[2] = c
  m[4] = d
  m[5] = e
  m[6] = f
  m[8] = g
  m[9] = h
  m[10] = i
  m[15] = 1.0F
  video_extra5_matrix_multiply(m, matrix, matrix)
}

///|
fn video_extra5_x_rotate_matrix(
  matrix : FixedArray[Float],
  rs : Float,
  rc : Float,
) -> Unit {
  let m = FixedArray::make(16, 0.0F)
  m[0] = 1.0F
  m[5] = rc
  m[6] = rs
  m[9] = -rs
  m[10] = rc
  m[15] = 1.0F
  video_extra5_matrix_multiply(m, matrix, matrix)
}

///|
fn video_extra5_y_rotate_matrix(
  matrix : FixedArray[Float],
  rs : Float,
  rc : Float,
) -> Unit {
  let m = FixedArray::make(16, 0.0F)
  m[0] = rc
  m[2] = -rs
  m[5] = 1.0F
  m[8] = rs
  m[10] = rc
  m[15] = 1.0F
  video_extra5_matrix_multiply(m, matrix, matrix)
}

///|
fn video_extra5_z_rotate_matrix(
  matrix : FixedArray[Float],
  rs : Float,
  rc : Float,
) -> Unit {
  let m = FixedArray::make(16, 0.0F)
  m[0] = rc
  m[1] = rs
  m[4] = -rs
  m[5] = rc
  m[10] = 1.0F
  m[15] = 1.0F
  video_extra5_matrix_multiply(m, matrix, matrix)
}

///|
fn video_extra5_z_shear_matrix(
  matrix : FixedArray[Float],
  dx : Float,
  dy : Float,
) -> Unit {
  let m = FixedArray::make(16, 0.0F)
  m[0] = 1.0F
  m[2] = dx
  m[5] = 1.0F
  m[6] = dy
  m[10] = 1.0F
  m[15] = 1.0F
  video_extra5_matrix_multiply(m, matrix, matrix)
}

///|
fn video_extra5_transform_point(
  matrix : FixedArray[Float],
  x : Float,
  y : Float,
  z : Float,
) -> (Float, Float, Float) {
  let tx = ((x * matrix[0] + y * matrix[4]) + z * matrix[8]) + matrix[12]
  let ty = ((x * matrix[1] + y * matrix[5]) + z * matrix[9]) + matrix[13]
  let tz = ((x * matrix[2] + y * matrix[6]) + z * matrix[10]) + matrix[14]
  (tx, ty, tz)
}

///|
fn video_extra5_hue_rotate_matrix(
  matrix : FixedArray[Float],
  rotation : Float,
  rlw : Float,
  glw : Float,
  blw : Float,
) -> Unit {
  let sqrt2 = 1.4142135623730951
  let mag = Float::from_double(sqrt2)
  let xrs = 1.0F / mag
  let xrc = 1.0F / mag
  video_extra5_x_rotate_matrix(matrix, xrs, xrc)
  let mag3 = Float::from_double(Float::from_double(3.0).to_double().sqrt())
  let yrs = -1.0F / mag3
  let yrc = Float::from_double(sqrt2 / mag3.to_double())
  video_extra5_y_rotate_matrix(matrix, yrs, yrc)
  let (lx, ly, lz) = video_extra5_transform_point(matrix, rlw, glw, blw)
  let zsx = if lz != 0.0F { lx / lz } else { 0.0F }
  let zsy = if lz != 0.0F { ly / lz } else { 0.0F }
  video_extra5_z_shear_matrix(matrix, zsx, zsy)
  let angle = Float::from_double(
    rotation.to_double() * 3.14159265358979323846 / 180.0,
  )
  let zrs = av_sinf(angle)
  let zrc = av_cosf(angle)
  video_extra5_z_rotate_matrix(matrix, zrs, zrc)
  video_extra5_z_shear_matrix(matrix, -zsx, -zsy)
  video_extra5_y_rotate_matrix(matrix, -yrs, yrc)
  video_extra5_x_rotate_matrix(matrix, -xrs, xrc)
}

///|
fn video_extra5_shue_rotate_matrix(
  matrix : FixedArray[Float],
  rotation : Float,
) -> Unit {
  let sqrt2 = 1.4142135623730951
  let mag = Float::from_double(sqrt2)
  let xrs = 1.0F / mag
  let xrc = 1.0F / mag
  video_extra5_x_rotate_matrix(matrix, xrs, xrc)
  let mag3 = Float::from_double(Float::from_double(3.0).to_double().sqrt())
  let yrs = -1.0F / mag3
  let yrc = Float::from_double(sqrt2 / mag3.to_double())
  video_extra5_y_rotate_matrix(matrix, yrs, yrc)
  let angle = Float::from_double(
    rotation.to_double() * 3.14159265358979323846 / 180.0,
  )
  let zrs = av_sinf(angle)
  let zrc = av_cosf(angle)
  video_extra5_z_rotate_matrix(matrix, zrs, zrc)
  video_extra5_y_rotate_matrix(matrix, -yrs, yrc)
  video_extra5_x_rotate_matrix(matrix, -xrs, xrc)
}

///|
fn video_extra5_init_matrix(
  options : VideoHueSaturationOptions,
) -> FixedArray[Int64] {
  let matrix = FixedArray::make(16, 0.0F)
  let intensity = Float::from_double(options.intensity)
  let saturation_shift = Float::from_double(options.saturation)
  let hue = Float::from_double(options.hue)
  let rlw = Float::from_double(options.rw)
  let glw = Float::from_double(options.gw)
  let blw = Float::from_double(options.bw)
  let scale = 1.0F + intensity
  let saturation = 1.0F + saturation_shift
  video_extra5_matrix_identity(matrix)
  video_extra5_colorscale_matrix(matrix, scale, scale, scale)
  video_extra5_saturation_matrix(matrix, saturation, rlw, glw, blw)
  if options.lightness {
    video_extra5_hue_rotate_matrix(matrix, hue, rlw, glw, blw)
  } else {
    video_extra5_shue_rotate_matrix(matrix, hue)
  }
  let imatrix = FixedArray::make(16, 0L)
  for y in 0..<4 {
    for x in 0..<4 {
      let v = matrix[y * 4 + x] * 65536.0F
      imatrix[y * 4 + x] = video_filter_llrint(v.to_double())
    }
  }
  imatrix
}

///|
fn video_extra5_get_triplet(
  m : FixedArray[Int64],
  r : Int32,
  g : Int32,
  b : Int32,
) -> (Int32, Int32, Int32) {
  let ir = r.to_int64()
  let ig = g.to_int64()
  let ib = b.to_int64()
  let tr = (ir * m[0] + ig * m[4] + ib * m[8]) >> 16
  let tg = (ir * m[1] + ig * m[5] + ib * m[9]) >> 16
  let tb = (ir * m[2] + ig * m[6] + ib * m[10]) >> 16
  (tr.to_int(), tg.to_int(), tb.to_int())
}

///|
fn video_huesaturation_pixel(
  ir : Int32,
  ig : Int32,
  ib : Int32,
  matrix : FixedArray[Int64],
  colors : Int32,
  strength : Float,
  xall : Bool,
  depth : Int32,
) -> (Int32, Int32, Int32) {
  let imax = (1 << depth) - 1
  let ro = ir
  let go = ig
  let bo = ib
  let mut r = ir
  let mut g = ig
  let mut b = ib
  if xall {
    let (nr, ng, nb) = video_extra5_get_triplet(matrix, r, g, b)
    r = nr
    g = ng
    b = nb
  } else {
    let minv = video_extra5_imin3(r, g, b)
    let maxv = video_extra5_imax3(r, g, b)
    let mut flags = 0
    if r == maxv {
      flags = flags | (1 << 0)
    }
    if r == minv {
      flags = flags | (1 << 3)
    }
    if g == maxv {
      flags = flags | (1 << 2)
    }
    if g == minv {
      flags = flags | (1 << 5)
    }
    if b == maxv {
      flags = flags | (1 << 4)
    }
    if b == minv {
      flags = flags | (1 << 1)
    }
    if (colors & flags) != 0 {
      let mut f : Int32 = 0
      if (colors & 1) != 0 {
        f = video_extra5_imax(f, r - video_extra5_imax(g, b))
      }
      if (colors & 2) != 0 {
        f = video_extra5_imax(f, video_extra5_imin(r, g) - b)
      }
      if (colors & 4) != 0 {
        f = video_extra5_imax(f, g - video_extra5_imax(r, b))
      }
      if (colors & 8) != 0 {
        f = video_extra5_imax(f, video_extra5_imin(g, b) - r)
      }
      if (colors & 16) != 0 {
        f = video_extra5_imax(f, b - video_extra5_imax(r, g))
      }
      if (colors & 32) != 0 {
        f = video_extra5_imax(f, video_extra5_imin(r, b) - g)
      }
      let fv = Float::from_int(f) * strength
      let capped = if fv > Float::from_int(imax) {
        Float::from_int(imax)
      } else {
        fv
      }
      let fi = video_pixel_trunc(capped.to_double())
      let (tr, tg, tb) = video_extra5_get_triplet(matrix, r, g, b)
      if depth <= 8 {
        r = ro + video_extra5_fast_div255((tr - ro) * fi)
        g = go + video_extra5_fast_div255((tg - go) * fi)
        b = bo + video_extra5_fast_div255((tb - bo) * fi)
      } else {
        let max64 = imax.to_int64()
        let fi64 = fi.to_int64()
        r = ro + ((tr - ro).to_int64() * fi64 / max64).to_int()
        g = go + ((tg - go).to_int64() * fi64 / max64).to_int()
        b = bo + ((tb - bo).to_int64() * fi64 / max64).to_int()
      }
    }
  }
  (
    video_pixel_clip(r, 0, imax),
    video_pixel_clip(g, 0, imax),
    video_pixel_clip(b, 0, imax),
  )
}

///|
fn video_pixel_huesaturation(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoHueSaturationOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra5_packed_rgb_compatible(layout, info) {
    raise VideoGeometryError(
      "huesaturation does not support this pixel format",
    )
  }
  let matrix = video_extra5_init_matrix(options)
  let strength = Float::from_double(options.strength)
  let xall = strength >= 99.0F && options.colors == 0x3F
  let depth = info.depth
  let bytes = info.component_bytes
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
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
    let (nr, ng, nb) = video_huesaturation_pixel(
      r,
      g,
      b,
      matrix,
      options.colors,
      strength,
      xall,
      depth,
    )
    video_pixel_write(out, ro, bytes, false, nr)
    video_pixel_write(out, go, bytes, false, ng)
    video_pixel_write(out, bo, bytes, false, nb)
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra5_kelvin2rgb(k : Float) -> (Float, Float, Float) {
  let kelvin = k / 100.0F
  let mut r : Float = 0.0F
  let mut g : Float = 0.0F
  let mut b : Float = 0.0F
  if kelvin <= 66.0F {
    r = 1.0F
    g = video_extra4_clipf(
      Float::from_double(0.39008157876901960784) * av_logf(kelvin) -
      Float::from_double(0.63184144378862745098),
      0.0F,
      1.0F,
    )
  } else {
    let t = video_extra4_ffmax(kelvin - 60.0F, 0.0F)
    r = video_extra4_clipf(
      Float::from_double(1.29293618606274509804) *
      av_powf(t, Float::from_double(-0.1332047592)),
      0.0F,
      1.0F,
    )
    g = video_extra4_clipf(
      Float::from_double(1.12989086089529411765) *
      av_powf(t, Float::from_double(-0.0755148492)),
      0.0F,
      1.0F,
    )
  }
  if kelvin >= 66.0F {
    b = 1.0F
  } else if kelvin <= 19.0F {
    b = 0.0F
  } else {
    b = video_extra4_clipf(
      Float::from_double(0.54320678911019607843) * av_logf(kelvin - 10.0F) -
      Float::from_double(1.19625408914),
      0.0F,
      1.0F,
    )
  }
  (r, g, b)
}

///|
fn video_colortemperature_process(
  r : Float,
  g : Float,
  b : Float,
  cr : Float,
  cg : Float,
  cb : Float,
  mix : Float,
  preserve : Float,
) -> (Float, Float, Float) {
  let nr0 = r * cr
  let ng0 = g * cg
  let nb0 = b * cb
  let nr1 = video_extra4_lerpf(r, nr0, mix)
  let ng1 = video_extra4_lerpf(g, ng0, mix)
  let nb1 = video_extra4_lerpf(b, nb0, mix)
  let l0 = (video_extra4_ffmax3(r, g, b) + video_extra4_ffmin3(r, g, b)) +
    Float::from_double(1.1920928955078125e-07)
  let l1 = (video_extra4_ffmax3(nr1, ng1, nb1) +
    video_extra4_ffmin3(nr1, ng1, nb1)) +
    Float::from_double(1.1920928955078125e-07)
  let l = l0 / l1
  let rr = nr1 * l
  let gg = ng1 * l
  let bb = nb1 * l
  (
    video_extra4_lerpf(nr1, rr, preserve),
    video_extra4_lerpf(ng1, gg, preserve),
    video_extra4_lerpf(nb1, bb, preserve),
  )
}

///|
fn video_pixel_colortemperature(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorTemperatureOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra4_rgb_compatible(layout, info) {
    raise VideoGeometryError(
      "colortemperature does not support this pixel format",
    )
  }
  let temperature = Float::from_double(options.temperature)
  let mix = Float::from_double(options.mix)
  let preserve = Float::from_double(options.preserve)
  let (cr, cg, cb) = video_extra5_kelvin2rgb(temperature)
  let depth = info.depth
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
        let (nr, ng, nb) = video_colortemperature_process(
          r,
          g,
          b,
          cr,
          cg,
          cb,
          mix,
          preserve,
        )
        video_pixel_write(
          out,
          ro,
          bytes,
          false,
          video_extra4_clip_int(nr, depth),
        )
        video_pixel_write(
          out,
          go,
          bytes,
          false,
          video_extra4_clip_int(ng, depth),
        )
        video_pixel_write(
          out,
          bo,
          bytes,
          false,
          video_extra4_clip_int(nb, depth),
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
        let (nr, ng, nb) = video_colortemperature_process(
          r,
          g,
          b,
          cr,
          cg,
          cb,
          mix,
          preserve,
        )
        video_pixel_write(
          out,
          ro,
          bytes,
          false,
          video_extra4_clip_int(nr, depth),
        )
        video_pixel_write(
          out,
          go,
          bytes,
          false,
          video_extra4_clip_int(ng, depth),
        )
        video_pixel_write(
          out,
          bo,
          bytes,
          false,
          video_extra4_clip_int(nb, depth),
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra5_selective_scale(
  range_id : Int32,
  nbits : Int32,
  r : Int32,
  g : Int32,
  b : Int32,
  min_val : Int32,
  max_val : Int32,
) -> Int32 {
  let one = (1 << nbits) - 1
  match range_id {
    0 | 2 | 4 => max_val - video_extra5_mid_pred(r, g, b)
    1 | 3 | 5 => video_extra5_mid_pred(r, g, b) - min_val
    6 => (min_val << 1) - one
    7 => {
      let abs_max = video_extra5_iabs((max_val << 1) - one)
      let abs_min = video_extra5_iabs((min_val << 1) - one)
      ((one * 2 - (abs_max + abs_min)) + 1) >> 1
    }
    8 => one - (max_val << 1)
    _ => 0
  }
}

///|
fn video_extra5_comp_adjust(
  scale : Int32,
  value : Float,
  adjust : Float,
  k : Float,
  relative : Bool,
) -> Int32 {
  let min = -value
  let max = 1.0F - value
  let mut res = (-1.0F - adjust) * k - adjust
  if relative {
    res = res * max
  }
  let clipped = video_extra4_clipf(res, min, max)
  let scaled = clipped * Float::from_int(scale)
  video_filter_llrint(scaled.to_double()).to_int()
}

///|
fn video_pixel_selectivecolor(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoSelectiveColorOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra5_packed_rgb_compatible(layout, info) {
    raise VideoGeometryError(
      "selectivecolor does not support this pixel format",
    )
  }
  let nbits = info.depth
  let max = (1 << nbits) - 1
  let mid = 1 << (nbits - 1)
  let scale = 1.0F / Float::from_int(max)
  let cmyk = FixedArray::make(36, 0.0F)
  for i in 0..<36 {
    cmyk[i] = Float::from_double(options.adjustments[i])
  }
  let bytes = info.component_bytes
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let span = spans[0]
  let count = span.width * span.height
  for p in 0..<count {
    let base = span.offset + p * span.step
    let ro = base + info.red * bytes
    let go = base + info.green * bytes
    let bo = base + info.blue * bytes
    let r = video_pixel_read(out, ro, bytes, false)
    let g = video_pixel_read(out, go, bytes, false)
    let b = video_pixel_read(out, bo, bytes, false)
    let min_color = video_extra5_imin3(r, g, b)
    let max_color = video_extra5_imax3(r, g, b)
    let is_white = r > mid && g > mid && b > mid
    let is_neutral = (r != 0 || g != 0 || b != 0) &&
      (r != max || g != max || b != max)
    let is_black = r < mid && g < mid && b < mid
    let mut range_flag = 0
    if r == max_color {
      range_flag = range_flag | (1 << 0)
    }
    if r == min_color {
      range_flag = range_flag | (1 << 3)
    }
    if g == max_color {
      range_flag = range_flag | (1 << 2)
    }
    if g == min_color {
      range_flag = range_flag | (1 << 5)
    }
    if b == max_color {
      range_flag = range_flag | (1 << 4)
    }
    if b == min_color {
      range_flag = range_flag | (1 << 1)
    }
    if is_white {
      range_flag = range_flag | (1 << 6)
    }
    if is_neutral {
      range_flag = range_flag | (1 << 7)
    }
    if is_black {
      range_flag = range_flag | (1 << 8)
    }
    let rnorm = Float::from_int(r) * scale
    let gnorm = Float::from_int(g) * scale
    let bnorm = Float::from_int(b) * scale
    let mut adjust_r : Int32 = 0
    let mut adjust_g : Int32 = 0
    let mut adjust_b : Int32 = 0
    for range_id in 0..<9 {
      if (range_flag & (1 << range_id)) == 0 {
        continue
      }
      let idx = range_id * 4
      let adj_c = cmyk[idx]
      let adj_m = cmyk[idx + 1]
      let adj_y = cmyk[idx + 2]
      let k = cmyk[idx + 3]
      if adj_c == 0.0F && adj_m == 0.0F && adj_y == 0.0F && k == 0.0F {
        continue
      }
      let range_scale = video_extra5_selective_scale(
        range_id,
        nbits,
        r,
        g,
        b,
        min_color,
        max_color,
      )
      if range_scale > 0 {
        adjust_r += video_extra5_comp_adjust(
          range_scale,
          rnorm,
          adj_c,
          k,
          options.relative,
        )
        adjust_g += video_extra5_comp_adjust(
          range_scale,
          gnorm,
          adj_m,
          k,
          options.relative,
        )
        adjust_b += video_extra5_comp_adjust(
          range_scale,
          bnorm,
          adj_y,
          k,
          options.relative,
        )
      }
    }
    video_pixel_write(
      out,
      ro,
      bytes,
      false,
      video_pixel_clip(r + adjust_r, 0, max),
    )
    video_pixel_write(
      out,
      go,
      bytes,
      false,
      video_pixel_clip(g + adjust_g, 0, max),
    )
    video_pixel_write(
      out,
      bo,
      bytes,
      false,
      video_pixel_clip(b + adjust_b, 0, max),
    )
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
