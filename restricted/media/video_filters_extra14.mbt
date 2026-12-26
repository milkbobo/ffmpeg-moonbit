// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_chromanr.c, libavfilter/vf_grayworld.c and
// libavfilter/vf_il.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2020 Paul B Mahol
// Copyright (c) 2021 Paul Buxton
// Copyright (c) 2002 Michael Niedermayer <michaelni@gmx.at>
// Copyright (c) 2013 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `chromanr` options: thresholds, patch size/step and distance type.
pub(all) struct VideoChromaNROptions {
  thres : Double
  sizew : Int32
  sizeh : Int32
  stepw : Int32
  steph : Int32
  threy : Double
  threu : Double
  threv : Double
  distance : Int32
}

///|
/// `il` options: luma/chroma/alpha modes and field swaps.
pub(all) struct VideoIlOptions {
  luma_mode : Int32
  chroma_mode : Int32
  alpha_mode : Int32
  luma_swap : Bool
  chroma_swap : Bool
  alpha_swap : Bool
}

///|
fn video_extra14_sqrtf(value : Float) -> Float {
  Float::from_double(value.to_double().sqrt())
}

///|
fn video_extra14_chromanr_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      if !(info.model is YuvModel) ||
        sample_bytes != info.component_bytes ||
        alpha != info.alpha {
        return false
      }
      let sampling = video_extra8_sampling(chroma_w_shift, chroma_h_shift)
      if info.full_range {
        info.depth == 8 &&
          !info.alpha &&
          (sampling == 411 ||
          sampling == 420 ||
          sampling == 422 ||
          sampling == 440 ||
          sampling == 444)
      } else {
        match info.depth {
          8 =>
            if alpha {
              sampling == 420 || sampling == 422 || sampling == 444
            } else {
              sampling == 411 ||
                sampling == 420 ||
                sampling == 422 ||
                sampling == 440 ||
                sampling == 444
            }
          9 =>
            sampling == 420 || sampling == 422 || sampling == 444
          10 =>
            if alpha {
              sampling == 420 || sampling == 422 || sampling == 444
            } else {
              sampling == 420 ||
                sampling == 422 ||
                sampling == 440 ||
                sampling == 444
            }
          12 =>
            if alpha {
              sampling == 422 || sampling == 444
            } else {
              sampling == 420 ||
                sampling == 422 ||
                sampling == 440 ||
                sampling == 444
            }
          14 =>
            !alpha &&
              (sampling == 420 || sampling == 422 || sampling == 444)
          16 =>
            sampling == 420 || sampling == 422 || sampling == 444
          _ => false
        }
      }
    }
    _ => false
  }
}

///|
fn video_extra14_chromanr_distance(
  distance : Int32,
  dy : Int64,
  du : Int64,
  dv : Int64,
  thres_i : Int64,
  thres_f : Float,
) -> Bool {
  if distance == 0 {
    dy + du + dv < thres_i
  } else {
    let square = dy * dy + du * du + dv * dv
    video_extra14_sqrtf(
      Float::from_double(square.to_double()),
    ) < thres_f
  }
}

///|
fn video_pixel_chromanr(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoChromaNROptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra14_chromanr_compatible(layout, info) {
    raise VideoGeometryError("chromanr does not support this pixel format")
  }
  let (cw, ch) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) => (
      chroma_w_shift,
      chroma_h_shift,
    )
    _ => (0, 0)
  }
  let chroma_w = 1 << cw
  let chroma_h = 1 << ch
  let depth = info.depth
  let bytes = info.component_bytes
  let factor = 1 << (depth - 8)
  let thres = video_pixel_trunc(
    (Float::from_double(options.thres) * Float::from_int(factor)).to_double(),
  )
  let thres_y = video_pixel_trunc(
    (Float::from_double(options.threy) * Float::from_int(factor)).to_double(),
  )
  let thres_u = video_pixel_trunc(
    (Float::from_double(options.threu) * Float::from_int(factor)).to_double(),
  )
  let thres_v = video_pixel_trunc(
    (Float::from_double(options.threv) * Float::from_int(factor)).to_double(),
  )
  let extra = Float::from_double(options.threy) < 200.0F ||
    Float::from_double(options.threu) < 200.0F ||
    Float::from_double(options.threv) < 200.0F
  let thres_f = Float::from_int(thres)
  let thres_i = thres.to_int64()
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
  let w = u_span.width
  let h = u_span.height
  let size_w = options.sizew
  let size_h = options.sizeh
  let step_w = options.stepw
  let step_h = options.steph
  for y in 0..<h {
    let yystart = if y - size_h < 0 { 0 } else { y - size_h }
    let yystop = if y + size_h > h - 1 { h - 1 } else { y + size_h }
    for x in 0..<w {
      let xxstart = if x - size_w < 0 { 0 } else { x - size_w }
      let xxstop = if x + size_w > w - 1 { w - 1 } else { x + size_w }
      let cy = video_pixel_read(
        src,
        y_span.offset +
          ((y * chroma_h) * y_span.width + x * chroma_w) * y_span.step,
        bytes,
        false,
      )
      let u_off = u_span.offset + (y * w + x) * u_span.step
      let v_off = v_span.offset + (y * w + x) * v_span.step
      let cu = video_pixel_read(src, u_off, bytes, false)
      let cv = video_pixel_read(src, v_off, bytes, false)
      let mut su : Int64 = cu.to_int64()
      let mut sv : Int64 = cv.to_int64()
      let mut cn : Int64 = 1
      let mut yy = yystart
      while yy <= yystop {
        let mut xx = xxstart
        while xx <= xxstop {
          let yy_val = video_pixel_read(
            src,
            y_span.offset +
              ((yy * chroma_h) * y_span.width + xx * chroma_w) * y_span.step,
            bytes,
            false,
          )
          let uu_val = video_pixel_read(
            src,
            u_span.offset + (yy * w + xx) * u_span.step,
            bytes,
            false,
          )
          let vv_val = video_pixel_read(
            src,
            v_span.offset + (yy * w + xx) * v_span.step,
            bytes,
            false,
          )
          let cy_y = (cy - yy_val).to_int64()
          let abs_y = if cy_y < 0 { -cy_y } else { cy_y }
          let cu_u = (cu - uu_val).to_int64()
          let abs_u = if cu_u < 0 { -cu_u } else { cu_u }
          let cv_v = (cv - vv_val).to_int64()
          let abs_v = if cv_v < 0 { -cv_v } else { cv_v }
          let mut accept = video_extra14_chromanr_distance(
            options.distance,
            abs_y,
            abs_u,
            abs_v,
            thres_i,
            thres_f,
          )
          if extra {
            accept = accept &&
              abs_u < thres_u.to_int64() &&
              abs_v < thres_v.to_int64() &&
              abs_y < thres_y.to_int64()
          }
          if accept {
            su = su + uu_val.to_int64()
            sv = sv + vv_val.to_int64()
            cn += 1
          }
          xx += step_w
        }
        yy += step_h
      }
      let new_u = (su + (cn >> 1)) / cn
      let new_v = (sv + (cn >> 1)) / cn
      video_pixel_write(out, u_off, bytes, false, new_u.to_int())
      video_pixel_write(out, v_off, bytes, false, new_v.to_int())
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra14_rgb2lab(
  rgb : FixedArray[Float],
  lab : FixedArray[Float],
) -> Unit {
  let lms0 = Float::from_double(0.3811) * rgb[0] +
    Float::from_double(0.5783) * rgb[1] +
    Float::from_double(0.0402) * rgb[2]
  let lms1 = Float::from_double(0.1967) * rgb[0] +
    Float::from_double(0.7244) * rgb[1] +
    Float::from_double(0.0782) * rgb[2]
  let lms2 = Float::from_double(0.0241) * rgb[0] +
    Float::from_double(0.1288) * rgb[1] +
    Float::from_double(0.8444) * rgb[2]
  let l0 = if lms0 > 0.0F { av_logf(lms0) } else { -1024.0F }
  let l1 = if lms1 > 0.0F { av_logf(lms1) } else { -1024.0F }
  let l2 = if lms2 > 0.0F { av_logf(lms2) } else { -1024.0F }
  lab[0] = Float::from_double(0.5774) * l0 +
    Float::from_double(0.5774) * l1 +
    Float::from_double(0.5774) * l2
  lab[1] = Float::from_double(0.40825) * l0 +
    Float::from_double(0.40825) * l1 +
    Float::from_double(-0.816458) * l2
  lab[2] = Float::from_double(0.707) * l0 +
    Float::from_double(-0.707) * l1 +
    Float::from_double(0.0) * l2
}

///|
fn video_extra14_lab2rgb(
  lab : FixedArray[Float],
  rgb : FixedArray[Float],
) -> Unit {
  let lms0 = Float::from_double(0.57735) * lab[0] +
    Float::from_double(0.40825) * lab[1] +
    Float::from_double(0.707) * lab[2]
  let lms1 = Float::from_double(0.57735) * lab[0] +
    Float::from_double(0.40825) * lab[1] +
    Float::from_double(-0.707) * lab[2]
  let lms2 = Float::from_double(0.57735) * lab[0] +
    Float::from_double(-0.8165) * lab[1] +
    Float::from_double(0.0) * lab[2]
  let e0 = av_expf(lms0)
  let e1 = av_expf(lms1)
  let e2 = av_expf(lms2)
  rgb[0] = Float::from_double(4.4679) * e0 +
    Float::from_double(-3.5873) * e1 +
    Float::from_double(0.1193) * e2
  rgb[1] = Float::from_double(-1.2186) * e0 +
    Float::from_double(2.3809) * e1 +
    Float::from_double(-0.1624) * e2
  rgb[2] = Float::from_double(0.0497) * e0 +
    Float::from_double(-0.2439) * e1 +
    Float::from_double(1.2045) * e2
}

///|
fn video_pixel_grayworld(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid = match layout {
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      sample_bytes == 4 &&
      info.component_bytes == 4 &&
      info.is_float &&
      info.depth == 32 &&
      !info.big_endian &&
      alpha == info.alpha
    _ => false
  }
  if !valid {
    raise VideoGeometryError("grayworld does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let g_span = spans[0]
  let b_span = spans[1]
  let r_span = spans[2]
  let width = frame.width
  let height = frame.height
  let count = width * height
  let l_arr = FixedArray::make(count, 0.0F)
  let a_arr = FixedArray::make(count, 0.0F)
  let b_arr = FixedArray::make(count, 0.0F)
  let line_a = FixedArray::make(height, 0.0F)
  let line_b = FixedArray::make(height, 0.0F)
  let rgb = FixedArray::make(3, 0.0F)
  let lab = FixedArray::make(3, 0.0F)
  for i in 0..<height {
    let mut row_a = 0.0F
    let mut row_b = 0.0F
    for j in 0..<width {
      let idx = i * width + j
      rgb[0] = video_extra8_read_f32(src, r_span.offset + idx * r_span.step)
      rgb[1] = video_extra8_read_f32(src, g_span.offset + idx * g_span.step)
      rgb[2] = video_extra8_read_f32(src, b_span.offset + idx * b_span.step)
      video_extra14_rgb2lab(rgb, lab)
      l_arr[idx] = lab[0]
      a_arr[idx] = lab[1]
      b_arr[idx] = lab[2]
      row_a = row_a + lab[1]
      row_b = row_b + lab[2]
    }
    line_a[i] = row_a
    line_b[i] = row_b
  }
  let mut asum = 0.0F
  let mut bsum = 0.0F
  let mut pixels = 0
  for y in 0..<height {
    asum = asum + line_a[y]
    bsum = bsum + line_b[y]
    pixels += width
  }
  let a_avg = asum / Float::from_int(pixels)
  let b_avg = bsum / Float::from_int(pixels)
  for i in 0..<height {
    for j in 0..<width {
      let idx = i * width + j
      lab[0] = l_arr[idx]
      lab[1] = a_arr[idx] - a_avg
      lab[2] = b_arr[idx] - b_avg
      video_extra14_lab2rgb(lab, rgb)
      video_extra8_write_f32(out, r_span.offset + idx * r_span.step, rgb[0])
      video_extra8_write_f32(out, g_span.offset + idx * g_span.step, rgb[1])
      video_extra8_write_f32(out, b_span.offset + idx * b_span.step, rgb[2])
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra14_il_plane(
  out : FixedArray[Byte],
  src : FixedArray[Byte],
  offset : Int32,
  row_bytes : Int32,
  height : Int32,
  mode : Int32,
  swap : Bool,
) -> Unit {
  let m = height >> 1
  let a : Int32 = if swap { 1 } else { 0 }
  let b : Int32 = 1 - a
  if mode == 2 {
    for y in 0..<m {
      let dst0 = offset + y * row_bytes
      let src0 = offset + (y * 2 + a) * row_bytes
      let dst1 = offset + (y + m) * row_bytes
      let src1 = offset + (y * 2 + b) * row_bytes
      for i in 0..<row_bytes {
        out[dst0 + i] = src[src0 + i]
        out[dst1 + i] = src[src1 + i]
      }
    }
  } else if mode == 1 {
    for y in 0..<m {
      let dst0 = offset + (y * 2 + a) * row_bytes
      let src0 = offset + y * row_bytes
      let dst1 = offset + (y * 2 + b) * row_bytes
      let src1 = offset + (y + m) * row_bytes
      for i in 0..<row_bytes {
        out[dst0 + i] = src[src0 + i]
        out[dst1 + i] = src[src1 + i]
      }
    }
  } else {
    for y in 0..<m {
      let dst0 = offset + (y * 2) * row_bytes
      let src0 = offset + (y * 2 + a) * row_bytes
      let dst1 = offset + (y * 2 + 1) * row_bytes
      let src1 = offset + (y * 2 + b) * row_bytes
      for i in 0..<row_bytes {
        out[dst0 + i] = src[src0 + i]
        out[dst1 + i] = src[src1 + i]
      }
    }
  }
}

///|
fn video_pixel_il(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoIlOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if layout is Indexed {
    raise VideoGeometryError("il does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let planes_count = spans.length()
  let has_alpha = info.alpha
  let luma_span = spans[0]
  let luma_row_bytes = luma_span.width * luma_span.step
  video_extra14_il_plane(
    out,
    src,
    luma_span.offset,
    luma_row_bytes,
    frame.height,
    options.luma_mode,
    options.luma_swap,
  )
  let chroma_limit = if has_alpha {
    planes_count - 1
  } else {
    planes_count
  }
  if chroma_limit > 1 {
    for comp in 1..<chroma_limit {
      let span = spans[comp]
      let row_bytes = span.width * span.step
      let height = span.height
      video_extra14_il_plane(
        out,
        src,
        span.offset,
        row_bytes,
        height,
        options.chroma_mode,
        options.chroma_swap,
      )
    }
  }
  if has_alpha {
    let comp = planes_count - 1
    let span = spans[comp]
    let row_bytes = span.width * span.step
    video_extra14_il_plane(
      out,
      src,
      span.offset,
      row_bytes,
      frame.height,
      options.alpha_mode,
      options.alpha_swap,
    )
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
