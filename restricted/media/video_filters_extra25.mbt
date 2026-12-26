// Additional video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_fftfilt.c (the fftfilt filter).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2015 Arwa Arif <arwaarif1994@gmail.com>
// Copyright (c) 2017 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `fftfilt` options: DC gain per plane, weight expressions per plane and
/// whether the expressions are evaluated once or on every frame.
pub(all) struct VideoFftFiltOptions {
  dc_y : Int32
  dc_u : Int32
  dc_v : Int32
  weight_y : String
  weight_u : String
  weight_v : String
  eval_frame : Bool
}

///|
/// One plane's RDFT scratch buffers and weight table.
priv struct VideoFftFiltPlane {
  width : Int32
  height : Int32
  hlen : Int32
  vlen : Int32
  htx : AvTxFloat
  ihtx : AvTxFloat
  vtx : AvTxFloat
  ivtx : AvTxFloat
  hdata_in : Array[Array[Float]]
  hdata_out : Array[Array[Float]]
  vdata_in : Array[Array[Float]]
  vdata_out : Array[Array[Float]]
  weight : Array[Double]
}

///|
/// `1 << (32 - ff_clz(w))`: the smallest power of two strictly greater than
/// `w`.
fn video_extra25_rdft_len(value : Int32) -> Int32 {
  let mut len = 1
  while len <= value {
    len = len << 1
  }
  len
}

///|
/// `copy_rev`: mirror extension from `w` up to `w2`.
fn video_extra25_copy_rev(
  dest : Array[Float],
  w : Int32,
  w2 : Int32,
) -> Unit {
  let mut i = w
  let end = w + (w2 - w) / 2
  while i < end {
    dest[i] = dest[2 * w - i - 1]
    i += 1
  }
  while i < w2 {
    dest[i] = dest[w2 - i]
    i += 1
  }
}

///|
fn video_extra25_weight_expr(text : String) -> AvExpr raise VideoGeometryError {
  match
    av_expr_parse(
      text,
      const_names=["X", "Y", "W", "H", "N", "WS", "HS"],
      func2_names=["weight_Y", "weight_U", "weight_V"],
    ) {
    Ok(expr) => expr
    Err(message) =>
      raise VideoGeometryError(
        "Error when evaluating the weight expression '\{text}': \{message}",
      )
  }
}

///|
fn video_extra25_tx(len : Int32, inv : Bool) -> AvTxFloat raise VideoGeometryError {
  match AvTxFloat::init(kind=AvTxRDFT, inv=inv, len=len) {
    Ok(tx) => tx
    Err(message) => raise VideoGeometryError("fftfilt: \{message}")
  }
}

///|
fn video_pixel_fftfilt(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoFftFiltOptions,
  state : VideoFrameFilterState,
) -> TransformedVideoFrame raise VideoGeometryError {
  let depth = info.depth
  if info.is_float || info.big_endian {
    raise VideoGeometryError("fftfilt does not support this pixel format")
  }
  let ok_depth = depth == 8 ||
    depth == 9 ||
    depth == 10 ||
    depth == 12 ||
    depth == 14 ||
    depth == 16
  if !ok_depth {
    raise VideoGeometryError("fftfilt does not support this pixel format")
  }
  let expected_bytes = if depth <= 8 { 1 } else { 2 }
  let valid = match layout {
    Packed(step) =>
      (info.model is GrayModel) && !info.alpha && step == expected_bytes
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) => {
      let sampling_ok = (chroma_w_shift == 1 && chroma_h_shift == 1) ||
        (chroma_w_shift == 1 && chroma_h_shift == 0) ||
        (chroma_w_shift == 0 && chroma_h_shift == 0)
      let range_ok = !info.full_range || depth == 8
      (info.model is YuvModel) &&
      sample_bytes == expected_bytes &&
      !alpha &&
      sampling_ok &&
      range_ok
    }
    _ => false
  }
  if !valid {
    raise VideoGeometryError("fftfilt does not support this pixel format")
  }
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let nb_planes = spans.length()
  let weight_texts = [options.weight_y, options.weight_u, options.weight_v]
  let exprs : Array[AvExpr] = []
  for p in 0..<3 {
    exprs.push(video_extra25_weight_expr(weight_texts[p]))
  }
  let planes : Array[VideoFftFiltPlane] = []
  for p in 0..<nb_planes {
    let span = spans[p]
    let w = span.width
    let h = span.height
    let hlen = video_extra25_rdft_len(w)
    let vlen = video_extra25_rdft_len(h)
    let hstride = hlen + 2
    let vstride = vlen + 2
    let htx = video_extra25_tx(hlen, false)
    let ihtx = video_extra25_tx(hlen, true)
    let vtx = video_extra25_tx(vlen, false)
    let ivtx = video_extra25_tx(vlen, true)
    planes.push({
      width: w,
      height: h,
      hlen,
      vlen,
      htx,
      ihtx,
      vtx,
      ivtx,
      hdata_in: Array::makei(h, _ => Array::make(hstride, 0.0)),
      hdata_out: Array::makei(h, _ => Array::make(hstride, 0.0)),
      vdata_in: Array::makei(hlen, _ => Array::make(vstride, 0.0)),
      vdata_out: Array::makei(hlen, _ => Array::make(vstride, 0.0)),
      weight: Array::make(hlen * vlen, 0.0),
    })
  }
  let src = frame.data.to_fixedarray()
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  for p in 0..<nb_planes {
    let plane = planes[p]
    let span = spans[p]
    let w = plane.width
    let h = plane.height
    let hlen = plane.hlen
    let vlen = plane.vlen
    for i in 0..<h {
      let row_in = plane.hdata_in[i]
      let row_out = plane.hdata_out[i]
      let base = span.offset + i * w * span.step
      for j in 0..<w {
        let sample = video_pixel_read(
          src,
          base + j * span.step,
          span.step,
          false,
        )
        row_in[j] = Float::from_int(sample)
      }
      video_extra25_copy_rev(row_in, w, hlen)
      plane.htx.run(row_out, row_in)
    }
    for i in 0..<hlen {
      let vrow = plane.vdata_in[i]
      for j in 0..<h {
        vrow[j] = plane.hdata_out[j][i]
      }
      video_extra25_copy_rev(vrow, h, vlen)
      plane.vtx.run(plane.vdata_out[i], vrow)
    }
  }
  let eval_weights : (Int32, Bool) -> Unit = fn(p, read_data) {
    let plane = planes[p]
    let w = plane.width
    let h = plane.height
    let hlen = plane.hlen
    let vlen = plane.vlen
    let values = Array::make(7, 0.0)
    values[2] = w.to_double()
    values[3] = h.to_double()
    values[4] = if options.eval_frame {
      state.frame_index.to_double()
    } else {
      0.0
    }
    values[5] = hlen.to_double()
    values[6] = vlen.to_double()
    let expr = exprs[p]
    let func2 : (Int32, Double, Double) -> Double = fn(index, x, y) {
      if !read_data || index >= nb_planes {
        return 0.0
      }
      let target = planes[index]
      let ix = video_pixel_trunc(x) & (target.hlen - 1)
      let iy = video_pixel_trunc(y) & (target.vlen - 1)
      target.vdata_out[ix][iy].to_double()
    }
    for i in 0..<hlen {
      values[0] = i.to_double()
      for j in 0..<vlen {
        values[1] = j.to_double()
        plane.weight[i * vlen + j] = expr.eval(values, func2=func2)
      }
    }
  }
  let read_data = options.eval_frame
  for p in 0..<nb_planes {
    eval_weights(p, read_data)
  }
  for p in 0..<nb_planes {
    let plane = planes[p]
    let hlen = plane.hlen
    let vlen = plane.vlen
    for i in 0..<hlen {
      let vrow = plane.vdata_out[i]
      let wbase = i * vlen
      for j in 0..<vlen {
        vrow[j] = Float::from_double(
          vrow[j].to_double() * plane.weight[wbase + j],
        )
      }
    }
    let dc : Int32 = match p {
      0 => options.dc_y
      1 => options.dc_u
      _ => options.dc_v
    }
    let factor = 1 << (depth - 8)
    let delta = Float::from_double(
      hlen.to_double() *
      vlen.to_double() *
      dc.to_double() *
      factor.to_double(),
    )
    plane.vdata_out[0][0] = plane.vdata_out[0][0] + delta
  }
  let max : Int32 = (1 << depth) - 1
  let max64 : Int64 = max.to_int64()
  for p in 0..<nb_planes {
    let plane = planes[p]
    let span = spans[p]
    let w = plane.width
    let h = plane.height
    let hlen = plane.hlen
    let vlen = plane.vlen
    for i in 0..<hlen {
      plane.ivtx.run(plane.vdata_in[i], plane.vdata_out[i])
    }
    for i in 0..<hlen {
      for j in 0..<h {
        plane.hdata_in[j][i] = plane.vdata_in[i][j]
      }
    }
    let denom : Float = Float::from_double(
      hlen.to_double() * vlen.to_double(),
    )
    let scale : Float = 1.0 / denom
    for i in 0..<h {
      plane.ihtx.run(plane.hdata_out[i], plane.hdata_in[i])
      let row = plane.hdata_out[i]
      let base = span.offset + i * w * span.step
      for j in 0..<w {
        let product : Float = row[j] * scale
        let rounded = biquad_lrint(product.to_double())
        let value : Int32 = if rounded < 0L {
          0
        } else if rounded > max64 {
          max
        } else {
          rounded.to_int()
        }
        video_pixel_write(out, base + j * span.step, span.step, false, value)
      }
    }
  }
  {
    width: frame.width,
    height: frame.height,
    data: Bytes::from_array(out[:]),
  }
}
