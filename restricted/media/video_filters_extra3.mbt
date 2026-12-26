// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_gblur.c, libavfilter/gblur.h, libavfilter/vf_gblur_init.h
// and libavfilter/vf_lut.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// vf_gblur.c, gblur.h and vf_gblur_init.h are licensed under the
// following BSD-style terms:
//
// Copyright (c) 2011 Pascal Getreuer
// Copyright (c) 2016 Paul B Mahol
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//  * Redistributions of source code must retain the above copyright
//    notice, this list of conditions and the following disclaimer.
//  * Redistributions in binary form must reproduce the above
//    copyright notice, this list of conditions and the following
//    disclaimer in the documentation and/or other materials provided
//    with the distribution.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// HOLDER BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
// EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO,
// PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR
// PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF
// LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
// NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// vf_lut.c is licensed under LGPL-2.1-or-later:
// Copyright (c) 2011 Stefano Sabatini
//
// Original FFmpeg code is LGPL-2.1-or-later (vf_lut.c) and BSD-style
// (gblur); this port keeps the upstream notices and is distributed under
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY, including the
// implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `gblur` options: Gaussian sigma, iteration steps, plane mask and
/// vertical sigma (-1 means the same as `sigma`).
pub(all) struct VideoGBlurOptions {
  sigma : Double
  steps : Int32
  planes : Int32
  sigma_v : Double
}

///|
/// `lut` / `lutrgb` / `lutyuv` options: four component expressions in
/// FFmpeg option order (`c0`..`c3`, aliased by y/u/v/r/g/b/a) and the
/// filter mode (0 = lut, 1 = lutrgb, 2 = lutyuv).
pub(all) struct VideoLutOptions {
  c0 : String
  c1 : String
  c2 : String
  c3 : String
  mode : Int32
}

///|
fn video_gblur_isnormal(value : Float) -> Bool {
  let d = value.to_double()
  d.is_finite() &&
  d.abs() >= 1.1754943508222875e-38 &&
  d.abs() <= 3.4028234663852886e+38
}

///|
/// `set_params`: the IIR filter coefficients for one axis. All stored
/// coefficients pass through single precision as in `GBlurContext`.
fn video_gblur_params(
  sigma : Float,
  steps : Int32,
) -> (Float, Float, Float) {
  let squared = sigma * sigma
  let lambda = squared.to_double() / (2.0 * steps.to_double())
  let dnu = (1.0 + 2.0 * lambda - (1.0 + 4.0 * lambda).sqrt()) /
    (2.0 * lambda)
  let mut postscale = Float::from_double(av_pow(dnu / lambda, steps.to_double()))
  let mut boundaryscale = Float::from_double(1.0 / (1.0 - dnu))
  let mut nu = Float::from_double(dnu)
  if !video_gblur_isnormal(postscale) {
    postscale = 1.0
  }
  if !video_gblur_isnormal(boundaryscale) {
    boundaryscale = 1.0
  }
  if !video_gblur_isnormal(nu) {
    nu = 0.0
  }
  (postscale, boundaryscale, nu)
}

///|
fn video_gblur_clipf(value : Float, low : Float, high : Float) -> Float {
  let maximum = if value > low { value } else { low }
  if maximum < high {
    maximum
  } else {
    high
  }
}

///|
fn video_gblur_plane(
  out : FixedArray[Byte],
  span : VideoPlaneSpan,
  info : VideoPixelInfo,
  steps : Int32,
  nu : Float,
  boundaryscale : Float,
  nu_v : Float,
  boundaryscale_v : Float,
  postscale : Float,
) -> Unit {
  let width = span.width
  let height = span.height
  let count = width * height
  let buffer = FixedArray::make(count, (0.0 : Float))
  let bytes = info.component_bytes
  for y in 0..<height {
    let base = y * width
    for x in 0..<width {
      let offset = span.offset + (base + x) * span.step
      let value = video_pixel_read(out, offset, bytes, info.big_endian)
      buffer[base + x] = Float::from_int(value)
    }
  }
  // Horizontally slice each row.
  for y in 0..<height {
    let base = y * width
    for _step in 0..<steps {
      buffer[base] = buffer[base] * boundaryscale
      for x in 1..<width {
        buffer[base + x] = buffer[base + x] + nu * buffer[base + x - 1]
      }
      buffer[base + width - 1] = buffer[base + width - 1] * boundaryscale
      let mut x = width - 1
      while x > 0 {
        buffer[base + x - 1] = buffer[base + x - 1] + nu * buffer[base + x]
        x -= 1
      }
    }
  }
  // Vertically slice each column.
  for x in 0..<width {
    for _step in 0..<steps {
      buffer[x] = buffer[x] * boundaryscale_v
      let mut i = width
      while i < count {
        buffer[i + x] = buffer[i + x] + nu_v * buffer[i - width + x]
        i += width
      }
      let bottom = count - width
      buffer[bottom + x] = buffer[bottom + x] * boundaryscale_v
      let mut j = bottom
      while j > 0 {
        buffer[j - width + x] = buffer[j - width + x] + nu_v * buffer[j + x]
        j -= width
      }
    }
  }
  let max_value = Float::from_int((1 << info.depth) - 1)
  for i in 0..<count {
    let scaled = video_gblur_clipf(
      buffer[i] * postscale,
      0.0,
      max_value,
    )
    let rounded = video_filter_llrint(scaled.to_double()).to_int()
    if bytes == 1 {
      out[span.offset + i * span.step] = (rounded & 0xFF).to_byte()
    } else {
      video_pixel_write(
        out,
        span.offset + i * span.step,
        2,
        info.big_endian,
        rounded & 0xFFFF,
      )
    }
  }
}

///|
fn video_pixel_gblur(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoGBlurOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if options.steps < 1 ||
    options.steps > 6 ||
    options.planes < 0 ||
    options.planes > 15 ||
    options.sigma < 0.0 ||
    options.sigma > 1024.0 ||
    options.sigma_v < -1.0 ||
    options.sigma_v > 1024.0 {
    raise VideoGeometryError("Invalid gblur options")
  }
  let compatible = match layout {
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
      } else if info.depth == 9 || info.depth == 10 {
        sampling == 420 || sampling == 422 || sampling == 444
      } else if info.depth == 12 {
        if alpha {
          sampling == 422 || sampling == 444
        } else {
          sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          sampling == 440
        }
      } else if info.depth == 14 {
        !alpha && (sampling == 420 || sampling == 422 || sampling == 444)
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
      !info.is_float &&
      !info.big_endian &&
      info.alpha == alpha &&
      sample_bytes == info.component_bytes &&
      depth_ok
    }
    Packed(step) => {
      let depth_ok = info.depth == 8 ||
        info.depth == 9 ||
        info.depth == 10 ||
        info.depth == 12 ||
        info.depth == 14 ||
        info.depth == 16
      info.model is GrayModel &&
      !info.is_float &&
      !info.big_endian &&
      step == info.component_bytes &&
      depth_ok
    }
    _ => false
  }
  if !compatible {
    raise VideoGeometryError("gblur does not support this pixel format")
  }
  let sigma = Float::from_double(options.sigma)
  let sigma_v = Float::from_double(
    if options.sigma_v < 0.0 {
      options.sigma
    } else {
      options.sigma_v
    },
  )
  let (postscale, boundaryscale, nu) = video_gblur_params(sigma, options.steps)
  let (postscale_v, boundaryscale_v, nu_v) = video_gblur_params(
    sigma_v,
    options.steps,
  )
  let combined = postscale * postscale_v
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    if (options.planes & (1 << p)) == 0 {
      continue
    }
    video_gblur_plane(
      out,
      spans[p],
      info,
      options.steps,
      nu,
      boundaryscale,
      nu_v,
      boundaryscale_v,
      combined,
    )
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
priv struct VideoLutEvalState {
  mut clip_value : Double
  min_value : Double
  max_value : Double
}

///|
fn video_lut_func1(
  index : Int32,
  x : Double,
  clip_value : Double,
  min_value : Double,
  max_value : Double,
) -> Double {
  match index {
    0 => video_pixel_clip_double(x, min_value, max_value)
    1 => {
      let value = clip_value
      av_pow((value - min_value) / (max_value - min_value), x) *
      (max_value - min_value) +
      min_value
    }
    _ => {
      let value = clip_value
      let mut level = (value - min_value) / (max_value - min_value)
      level = if level < 0.018 {
        4.5 * level
      } else {
        1.099 * av_pow(level, 1.0 / x) - 0.099
      }
      level * (max_value - min_value) + min_value
    }
  }
}

///|
fn video_lut_build_table(
  filter_name : String,
  source : String,
  min_value : Int32,
  max_value : Int32,
  clip_limit : Int32,
  width : Int32,
  height : Int32,
) -> FixedArray[Int32] raise VideoGeometryError {
  let names : Array[String] = [
    "w", "h", "val", "maxval", "minval", "negval", "clipval",
  ]
  let func_names : Array[String] = ["clip", "gammaval", "gammaval709"]
  let expr = match
    av_expr_parse(source, const_names=names, func1_names=func_names) {
    Ok(expr) => expr
    Err(message) =>
      raise VideoGeometryError(
        "\{filter_name}: Error when parsing the expression '\{source}': \{message}",
      )
  }
  let table = FixedArray::make(65536, (0 : Int32))
  let values : Array[Double] = Array::make(7, 0.0)
  values[0] = width.to_double()
  values[1] = height.to_double()
  let min_d = min_value.to_double()
  let max_d = max_value.to_double()
  let state : VideoLutEvalState = {
    clip_value: 0.0,
    min_value: min_d,
    max_value: max_d,
  }
  let func1 : (Int32, Double) -> Double = fn(index, x) {
    video_lut_func1(index, x, state.clip_value, state.min_value, state.max_value)
  }
  for val in 0..<65536 {
    values[2] = val.to_double()
    values[3] = max_d
    values[4] = min_d
    let clipped = video_pixel_clip(val, min_value, max_value)
    values[5] = video_pixel_clip(
      min_value + max_value - val,
      min_value,
      max_value,
    ).to_double()
    values[6] = clipped.to_double()
    state.clip_value = values[6]
    let result = expr.eval(values, func1=func1)
    if result.is_nan() {
      raise VideoGeometryError(
        "\{filter_name}: Error when evaluating the expression '\{source}' for the value \{val}",
      )
    }
    table[val] = video_pixel_clip(
      video_pixel_c_int(result),
      0,
      clip_limit,
    )
  }
  table
}

///|
fn video_pixel_lut(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoLutOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let filter_name = if options.mode == 1 {
    "lutrgb"
  } else if options.mode == 2 {
    "lutyuv"
  } else {
    "lut"
  }
  let mut nb_components = 0
  if info.model is RgbModel {
    if options.mode == 2 || info.is_float || info.big_endian {
      raise VideoGeometryError(
        "\{filter_name} does not support this pixel format",
      )
    }
    let compatible = match layout {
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
      Packed(step) =>
        if info.depth == 8 {
          (step == 3 && !info.alpha) || (step == 4 && info.alpha)
        } else if info.depth == 16 {
          ((step == 6 && !info.alpha) || (step == 8 && info.alpha)) &&
          info.red == 0 &&
          info.green == 1 &&
          info.blue == 2 &&
          (!info.alpha || info.alpha_slot == 3)
        } else {
          false
        }
      _ => false
    }
    if !compatible {
      raise VideoGeometryError(
        "\{filter_name} does not support this pixel format",
      )
    }
    nb_components = if info.alpha { 4 } else { 3 }
  } else if info.model is YuvModel {
    if options.mode == 1 || info.is_float || info.big_endian {
      raise VideoGeometryError(
        "\{filter_name} does not support this pixel format",
      )
    }
    let compatible = match layout {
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
            sampling == 440 ||
            sampling == 411)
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
        } else if info.depth == 9 || info.depth == 14 {
          !alpha &&
          (sampling == 420 || sampling == 422 || sampling == 444)
        } else if info.depth == 10 || info.depth == 12 {
          !alpha &&
          (sampling == 420 ||
          sampling == 422 ||
          sampling == 444 ||
          sampling == 440)
        } else if info.depth == 16 {
          !info.full_range &&
          (sampling == 420 || sampling == 422 || sampling == 444)
        } else {
          false
        }
        sample_bytes == info.component_bytes &&
        info.alpha == alpha &&
        allowed
      }
      _ => false
    }
    if !compatible {
      raise VideoGeometryError(
        "\{filter_name} does not support this pixel format",
      )
    }
    nb_components = if info.alpha { 4 } else { 3 }
  } else if info.model is GrayModel {
    if options.mode != 0 || info.is_float || info.big_endian {
      raise VideoGeometryError(
        "\{filter_name} does not support this pixel format",
      )
    }
    let compatible = match layout {
      Packed(step) => {
        let depth_ok = info.depth == 8 ||
          info.depth == 9 ||
          info.depth == 10 ||
          info.depth == 12 ||
          info.depth == 14 ||
          info.depth == 16
        step == info.component_bytes && depth_ok
      }
      _ => false
    }
    if !compatible {
      raise VideoGeometryError(
        "\{filter_name} does not support this pixel format",
      )
    }
    nb_components = 1
  } else {
    raise VideoGeometryError(
      "\{filter_name} does not support this pixel format",
    )
  }
  let mins = Array::make(4, 0)
  let maxs = Array::make(4, 0)
  if info.model is YuvModel {
    if info.full_range {
      let maximum = 255 * (1 << (info.depth - 8))
      for i in 0..<4 {
        maxs[i] = maximum
      }
    } else {
      let scale = 1 << (info.depth - 8)
      mins[0] = 16 * scale
      mins[1] = 16 * scale
      mins[2] = 16 * scale
      mins[3] = 0
      maxs[0] = 235 * scale
      maxs[1] = 240 * scale
      maxs[2] = 240 * scale
      maxs[3] = (1 << info.depth) - 1
    }
  } else if info.model is RgbModel && info.packed && info.depth == 16 {
    for i in 0..<4 {
      maxs[i] = 65535
    }
  } else {
    let maximum = 255 * (1 << (info.depth - 8))
    for i in 0..<4 {
      maxs[i] = maximum
    }
  }
  let tables : Array[FixedArray[Int32]] = Array::make(
    4,
    FixedArray::make(1, 0),
  )
  let clip_limit = maxs[3]
  for color in 0..<nb_components {
    let source = match color {
      0 => options.c0
      1 => options.c1
      2 => options.c2
      _ => options.c3
    }
    let slot = if info.model is RgbModel {
      match color {
        0 => info.red
        1 => info.green
        2 => info.blue
        _ => info.alpha_slot
      }
    } else {
      color
    }
    tables[slot] = video_lut_build_table(
      filter_name,
      source,
      mins[color],
      maxs[color],
      clip_limit,
      frame.width,
      frame.height,
    )
  }
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  if info.model is RgbModel && info.packed {
    let span = spans[0]
    let step = span.step
    let slots = step / bytes
    for y in 0..<span.height {
      for x in 0..<span.width {
        let base = span.offset + (y * span.width + x) * step
        for slot in 0..<slots {
          let offset = base + slot * bytes
          let value = video_pixel_read(out, offset, bytes, info.big_endian)
          video_pixel_write(
            out,
            offset,
            bytes,
            info.big_endian,
            tables[slot][value],
          )
        }
      }
    }
  } else {
    for p in 0..<spans.length() {
      let span = spans[p]
      let table = tables[p]
      let count = span.width * span.height
      for i in 0..<count {
        let offset = span.offset + i * span.step
        let value = video_pixel_read(out, offset, bytes, info.big_endian)
        video_pixel_write(
          out,
          offset,
          bytes,
          info.big_endian,
          table[value],
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
