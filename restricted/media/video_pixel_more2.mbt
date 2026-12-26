// Additional pixel-domain video filters ported from FFmpeg libavfilter
// (N-78313): vf_colorlevels.c, vf_chromakey.c, vf_convolution.c and
// vf_swapuv.c. Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Copyright (c) 2015 Timo Rothenpieler <timo@rothenpieler.org>
// Copyright (c) 2013 Paul B Mahol
// Copyright (c) 2012-2013 Oka Motofumi (chikuzen.mo at gmail dot com)
// Copyright (c) 2015 Paul B Mahol
// Copyright (c) 2002 Michael Niedermayer <michaelni@gmx.at>
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `colorlevels` component ranges (input and output black/white points).
pub(all) struct VideoColorLevelsOptions {
  rimin : Double
  gimin : Double
  bimin : Double
  aimin : Double
  rimax : Double
  gimax : Double
  bimax : Double
  aimax : Double
  romin : Double
  gomin : Double
  bomin : Double
  aomin : Double
  romax : Double
  gomax : Double
  bomax : Double
  aomax : Double
}

///|
/// `chromakey` options: parsed key color and similarity/blend thresholds.
pub(all) struct VideoChromakeyOptions {
  red : Int32
  green : Int32
  blue : Int32
  similarity : Double
  blend : Double
  yuv : Bool
}

///|
/// `convolution` options: per-plane 3x3/5x5 matrices and rdiv/bias factors.
pub(all) struct VideoConvolutionOptions {
  matrix0 : String
  matrix1 : String
  matrix2 : String
  matrix3 : String
  rdiv0 : Double
  rdiv1 : Double
  rdiv2 : Double
  rdiv3 : Double
  bias0 : Double
  bias1 : Double
  bias2 : Double
  bias3 : Double
}

///|
fn video_more2_clip_uint8_int(value : Int32) -> Int32 {
  if value == -2147483648 {
    255
  } else if value < 0 {
    0
  } else if value > 255 {
    255
  } else {
    value
  }
}

///|
fn video_more2_clip_uint16_int(value : Int32) -> Int32 {
  if value == -2147483648 {
    65535
  } else if value < 0 {
    0
  } else if value > 65535 {
    65535
  } else {
    value
  }
}

///|
fn video_more2_two_sum(a : Double, b : Double) -> (Double, Double) {
  let s = a + b
  let bb = s - a
  (s, (a - (s - bb)) + (b - bb))
}

///|
fn video_more2_split(a : Double) -> (Double, Double) {
  let c = 134217729.0 * a
  let hi = c - (c - a)
  (hi, a - hi)
}

///|
fn video_more2_two_prod(a : Double, b : Double) -> (Double, Double) {
  let p = a * b
  let (ah, al) = video_more2_split(a)
  let (bh, bl) = video_more2_split(b)
  (p, ((ah * bh - p) + ah * bl + al * bh) + al * bl)
}

///|
fn video_more2_dd_to_c_int(hi : Double, lo : Double) -> Int32 {
  let approx = hi + lo
  if approx.is_nan() ||
    approx >= 2147483648.0 ||
    approx <= -2147483648.0 {
    return -2147483648
  }
  let mut q = approx.trunc()
  let (r1, r1e) = video_more2_two_sum(hi, -q)
  let residual = r1 + r1e + lo
  if approx >= 0.0 {
    if residual < 0.0 {
      q -= 1.0
    } else if residual >= 1.0 {
      q += 1.0
    }
  } else {
    if residual > 0.0 {
      q += 1.0
    } else if residual <= -1.0 {
      q -= 1.0
    }
  }
  q.to_int()
}

///|
fn video_pixel_colorlevels(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoColorLevelsOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid_format = match layout {
    Packed(step) =>
      info.model == RgbModel &&
      info.packed &&
      !info.is_float &&
      !info.big_endian &&
      ((info.depth == 8 && (step == 3 || step == 4)) ||
      (info.depth == 16 && (step == 6 || step == 8))) &&
      info.red >= 0 &&
      info.green >= 0 &&
      info.blue >= 0
    _ => false
  }
  if !valid_format {
    raise VideoGeometryError("colorlevels does not support this pixel format")
  }
  let in_min : Array[Double] = [
    options.rimin, options.gimin, options.bimin, options.aimin,
  ]
  let in_max : Array[Double] = [
    options.rimax, options.gimax, options.bimax, options.aimax,
  ]
  let out_min : Array[Double] = [
    options.romin, options.gomin, options.bomin, options.aomin,
  ]
  let out_max : Array[Double] = [
    options.romax, options.gomax, options.bomax, options.aomax,
  ]
  for i in 0..<4 {
    if !in_min[i].is_finite() ||
      !in_max[i].is_finite() ||
      !out_min[i].is_finite() ||
      !out_max[i].is_finite() ||
      in_min[i] < -1.0 ||
      in_min[i] > 1.0 ||
      in_max[i] < -1.0 ||
      in_max[i] > 1.0 ||
      out_min[i] < 0.0 ||
      out_min[i] > 1.0 ||
      out_max[i] < 0.0 ||
      out_max[i] > 1.0 {
      raise VideoGeometryError("Invalid colorlevels options")
    }
  }
  let slots : Array[Int32] = [
    info.red, info.green, info.blue, info.alpha_slot,
  ]
  let components = if info.alpha { 4 } else { 3 }
  let component_bytes = info.component_bytes
  let max_value = if info.depth == 8 { 255 } else { 65535 }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let span = spans[0]
  let pixels = span.width * span.height
  let out = video_pixel_copy(frame)
  for component in 0..<components {
    let slot = slots[component]
    let mut imin = video_filter_llrint(
      in_min[component] * max_value.to_double(),
    ).to_int()
    let mut imax = video_filter_llrint(
      in_max[component] * max_value.to_double(),
    ).to_int()
    let omin = video_filter_llrint(
      out_min[component] * max_value.to_double(),
    ).to_int()
    let omax = video_filter_llrint(
      out_max[component] * max_value.to_double(),
    ).to_int()
    let offset = slot * component_bytes
    if imin < 0 {
      imin = max_value
      for i in 0..<pixels {
        let value = video_pixel_read(
          out,
          span.offset + i * span.step + offset,
          component_bytes,
          info.big_endian,
        )
        if value < imin {
          imin = value
        }
      }
    }
    if imax < 0 {
      imax = 0
      for i in 0..<pixels {
        let value = video_pixel_read(
          out,
          span.offset + i * span.step + offset,
          component_bytes,
          info.big_endian,
        )
        if value > imax {
          imax = value
        }
      }
    }
    let coeff = (omax - omin).to_double() /
      (imax - imin).to_double()
    for i in 0..<pixels {
      let at = span.offset + i * span.step + offset
      let value = video_pixel_read(
        out,
        at,
        component_bytes,
        info.big_endian,
      )
      let (product, product_error) = video_more2_two_prod(
        (value - imin).to_double(),
        coeff,
      )
      let (summed, sum_error) = video_more2_two_sum(omin.to_double(), product)
      let (total, total_error) = video_more2_two_sum(
        summed,
        sum_error + product_error,
      )
      let converted = video_more2_dd_to_c_int(total, total_error)
      let clipped = if info.depth == 8 {
        video_more2_clip_uint8_int(converted)
      } else {
        video_more2_clip_uint16_int(converted)
      }
      video_pixel_write(
        out,
        at,
        component_bytes,
        info.big_endian,
        clipped,
      )
    }
  }
  if !info.alpha &&
    info.depth == 8 &&
    span.step == 4 &&
    info.packed {
    let padding = 6 - info.red - info.green - info.blue
    for i in 0..<pixels {
      video_pixel_write(
        out,
        span.offset + i * span.step + padding,
        1,
        false,
        0,
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_swapuv(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> TransformedVideoFrame raise VideoGeometryError {
  let planar_yuv = match layout {
    PlanarYuv(sample_bytes~, ..) =>
      info.model == YuvModel &&
      !info.is_float &&
      sample_bytes >= 1 &&
      sample_bytes == info.component_bytes
    _ => false
  }
  if !planar_yuv {
    raise VideoGeometryError("swapuv does not support this pixel format")
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  if spans.length() < 3 {
    raise VideoGeometryError("swapuv does not support this pixel format")
  }
  let u = spans[1]
  let v = spans[2]
  let u_size = u.width * u.height * u.step
  let v_size = v.width * v.height * v.step
  if u_size != v_size {
    raise VideoGeometryError("swapuv needs equal chroma planes")
  }
  let out = video_pixel_copy(frame)
  for i in 0..<u_size {
    let temp = out[u.offset + i]
    out[u.offset + i] = out[v.offset + i]
    out[v.offset + i] = temp
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_more2_fixnum10(value : Double) -> Int32 {
  video_filter_llrint(value * 1024.0).to_int()
}

///|
fn video_chromakey_rgb_to_u(r : Int32, g : Int32, b : Int32) -> Int32 {
  let kr = video_more2_fixnum10(0.16874)
  let kg = video_more2_fixnum10(0.33126)
  let kb = video_more2_fixnum10(0.50000)
  (((-kr * r - kg * g + kb * b + 511) >> 10) + 128) & 0xFF
}

///|
fn video_chromakey_rgb_to_v(r : Int32, g : Int32, b : Int32) -> Int32 {
  let kr = video_more2_fixnum10(0.50000)
  let kg = video_more2_fixnum10(0.41869)
  let kb = video_more2_fixnum10(0.08131)
  (((kr * r - kg * g - kb * b + 511) >> 10) + 128) & 0xFF
}

///|
fn video_pixel_chromakey(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoChromakeyOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid_format = match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      alpha &&
      info.model == YuvModel &&
      info.alpha &&
      !info.is_float &&
      !info.big_endian &&
      info.depth == 8 &&
      sample_bytes == 1 &&
      ((chroma_w_shift == 1 && chroma_h_shift == 1) ||
      (chroma_w_shift == 1 && chroma_h_shift == 0) ||
      (chroma_w_shift == 0 && chroma_h_shift == 0))
    _ => false
  }
  if !valid_format ||
    options.red < 0 ||
    options.red > 255 ||
    options.green < 0 ||
    options.green > 255 ||
    options.blue < 0 ||
    options.blue > 255 ||
    !options.similarity.is_finite() ||
    options.similarity < 0.01 ||
    options.similarity > 1.0 ||
    !options.blend.is_finite() ||
    options.blend < 0.0 ||
    options.blend > 1.0 {
    raise VideoGeometryError(
      "chromakey does not support this pixel format or options",
    )
  }
  let (hsub, vsub) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (chroma_w_shift, chroma_h_shift)
    _ => (0, 0)
  }
  let key_u = if options.yuv {
    options.green
  } else {
    video_chromakey_rgb_to_u(options.red, options.green, options.blue)
  }
  let key_v = if options.yuv {
    options.blue
  } else {
    video_chromakey_rgb_to_v(options.red, options.green, options.blue)
  }
  let similarity = Float::from_double(options.similarity).to_double()
  let blend = Float::from_double(options.blend).to_double()
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let u_span = spans[1]
  let v_span = spans[2]
  let a_span = spans[3]
  let out = video_pixel_copy(frame)
  let u : FixedArray[Int32] = FixedArray::make(9, key_u)
  let v : FixedArray[Int32] = FixedArray::make(9, key_v)
  for y in 0..<frame.height {
    for x in 0..<frame.width {
      for yo in 0..<3 {
        for xo in 0..<3 {
          let sx = x + xo - 1
          let sy = y + yo - 1
          if sx >= 0 && sx < frame.width && sy >= 0 && sy < frame.height {
            let cx = sx >> hsub
            let cy = sy >> vsub
            let index = yo * 3 + xo
            u[index] = frame.data[u_span.offset + cy * u_span.width + cx].to_int() & 0xFF
            v[index] = frame.data[v_span.offset + cy * v_span.width + cx].to_int() & 0xFF
          }
        }
      }
      let mut diff = 0.0
      for i in 0..<9 {
        let du = u[i] - key_u
        let dv = v[i] - key_v
        diff += ((du * du + dv * dv).to_double() / (255.0 * 255.0)).sqrt()
      }
      diff = diff / 9.0
      let alpha = if blend > 0.0001 {
        let mapped = video_pixel_clip_double(
          (diff - similarity) / blend,
          0.0,
          1.0,
        )
        video_pixel_c_int(mapped * 255.0)
      } else if diff > similarity {
        255
      } else {
        0
      }
      video_pixel_write(
        out,
        a_span.offset + y * a_span.width + x,
        1,
        false,
        alpha,
      )
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_convolution_token_int(token : String) -> Int32 {
  let length = token.length()
  let mut i = 0
  while i < length {
    let code = token[i].to_int()
    if code == 32 || (code >= 9 && code <= 13) {
      i += 1
    } else {
      break
    }
  }
  let mut sign : Int64 = 1L
  if i < length {
    let code = token[i].to_int()
    if code == 45 {
      sign = -1L
      i += 1
    } else if code == 43 {
      i += 1
    }
  }
  let mut digits = 0
  let mut value : Int64 = 0L
  while i < length {
    let code = token[i].to_int()
    if code >= 48 && code <= 57 {
      value = value * 10L + (code - 48).to_int64()
      digits += 1
      i += 1
    } else {
      break
    }
  }
  if digits == 0 {
    0
  } else {
    (value * sign).to_int()
  }
}

///|
fn video_convolution_parse_matrix(
  source : String,
) -> Array[Int32] raise VideoGeometryError {
  let values : Array[Int32] = []
  for token in source.split(" ") {
    if values.length() >= 25 {
      break
    }
    if token.length() == 0 {
      continue
    }
    values.push(video_convolution_token_int(token.to_owned()))
  }
  if values.length() != 9 && values.length() != 25 {
    raise VideoGeometryError("Invalid convolution matrix")
  }
  values
}

///|
fn video_more2_reflect(index : Int32, size : Int32) -> Int32 {
  if size <= 1 {
    return 0
  }
  let mut i = index
  if i < 0 {
    i = -i
  }
  if i >= size {
    i = 2 * size - 2 - i
  }
  if i < 0 {
    0
  } else if i >= size {
    size - 1
  } else {
    i
  }
}

///|
fn video_more2_float_to_c_int(value : Float) -> Int32 {
  let d = value.to_double()
  if d.is_nan() || d >= 2147483648.0 || d <= -2147483648.0 {
    -2147483648
  } else {
    video_pixel_c_int(d)
  }
}

///|
fn video_pixel_convolution(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoConvolutionOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid_format = match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      !alpha &&
      info.model == YuvModel &&
      !info.is_float &&
      info.depth == 8 &&
      sample_bytes == 1 &&
      ((chroma_w_shift == 0 && chroma_h_shift == 0) ||
      (chroma_w_shift == 1 && chroma_h_shift == 0) ||
      (chroma_w_shift == 1 && chroma_h_shift == 1) ||
      (chroma_w_shift == 2 && chroma_h_shift == 0) ||
      (chroma_w_shift == 2 && chroma_h_shift == 2) ||
      (chroma_w_shift == 0 && chroma_h_shift == 1))
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model == RgbModel &&
      !info.is_float &&
      info.depth == 8 &&
      sample_bytes == 1 &&
      alpha == info.alpha
    Packed(1) =>
      info.model == GrayModel && !info.is_float && info.depth == 8
    _ => false
  }
  if !valid_format {
    raise VideoGeometryError(
      "convolution does not support this pixel format",
    )
  }
  let matrix_sources : Array[String] = [
    options.matrix0, options.matrix1, options.matrix2, options.matrix3,
  ]
  let matrices : Array[Array[Int32]] = []
  for source in matrix_sources {
    matrices.push(video_convolution_parse_matrix(source) catch {
      VideoGeometryError(_) =>
        raise VideoGeometryError("Invalid convolution matrix")
    })
  }
  let rdivs : Array[Double] = [
    options.rdiv0, options.rdiv1, options.rdiv2, options.rdiv3,
  ]
  let biases : Array[Double] = [
    options.bias0, options.bias1, options.bias2, options.bias3,
  ]
  for i in 0..<4 {
    if !rdivs[i].is_finite() ||
      !biases[i].is_finite() ||
      rdivs[i] < 0.0 ||
      rdivs[i] > 2147483647.0 ||
      biases[i] < 0.0 ||
      biases[i] > 2147483647.0 {
      raise VideoGeometryError("Invalid convolution options")
    }
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let out = video_pixel_copy(frame)
  for plane in 0..<spans.length() {
    let span = spans[plane]
    if span.step != 1 {
      raise VideoGeometryError(
        "convolution does not support this pixel format",
      )
    }
    let matrix = matrices[plane]
    let kernel_size = if matrix.length() == 9 { 3 } else { 5 }
    let radius = kernel_size / 2
    let mut identity = matrix.length() == 9 || matrix.length() == 25
    if matrix.length() == 9 {
      for i in 0..<9 {
        let expected = if i == 4 { 1 } else { 0 }
        if matrix[i] != expected {
          identity = false
        }
      }
    } else {
      for i in 0..<25 {
        let expected = if i == 12 { 1 } else { 0 }
        if matrix[i] != expected {
          identity = false
        }
      }
    }
    if identity {
      continue
    }
    let rdiv = Float::from_double(rdivs[plane])
    let bias = Float::from_double(biases[plane])
    let half = Float::from_double(0.5)
    for y in 0..<span.height {
      for x in 0..<span.width {
        let mut sum : Int32 = 0
        for ky in 0..<kernel_size {
          let sy = video_more2_reflect(y + ky - radius, span.height)
          for kx in 0..<kernel_size {
            let sx = video_more2_reflect(x + kx - radius, span.width)
            let pixel = frame.data[span.offset + sy * span.width + sx].to_int() &
              0xFF
            sum = sum + pixel * matrix[ky * kernel_size + kx]
          }
        }
        let scaled = (Float::from_double(sum.to_double()) * rdiv + bias) + half
        let converted = video_more2_float_to_c_int(scaled)
        let clipped = video_more2_clip_uint8_int(converted)
        video_pixel_write(
          out,
          span.offset + y * span.width + x,
          1,
          false,
          clipped,
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
