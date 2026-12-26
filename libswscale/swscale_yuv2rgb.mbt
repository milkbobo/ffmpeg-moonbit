///|
/// libswscale port, slice 1: the 24-bit packed-RGB output path for planar
/// 8-bit YUV 4:2:0 (`yuv2rgb_1_c_template` + `yuv2rgb_write`). The lookup
/// tables are the official FFmpeg n9.0.3 probe (see
/// swscale_official_data.mbt) - FFmpeg 9 builds them through the
/// double-precision color-management pass, so byte-exactness comes from
/// consuming the probed data rather than re-deriving it.
/// Copyright (C) 2009 Konstantin Shishkov
/// Copyright (C) 2001-2012 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (C) 2001-2011 Michael Niedermayer <michaelni@gmx.at>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A reusable YUV420P -> packed 24-bit RGB converter (BT.601 limited
/// range, the swscale default).
pub struct Yuv2Rgb {
  priv bgr : Bool
}

///|
/// The swscale default: BT.601 limited (MPEG) range.
pub fn Yuv2Rgb::mpeg() -> Yuv2Rgb {
  { bgr: false, }
}

///|
/// Convert one compact planar YUV 4:2:0 frame (`y` is w*h bytes, `u`/`v`
/// are (w/2)*(h/2); exactly the layout `VideoFrame::yuv_bytes` emits) to
/// packed RGB24 (`bgr=false`, R first) or BGR24 (`bgr=true`).
pub fn Yuv2Rgb::yuv420_to_rgb24(
  self : Yuv2Rgb,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  width : Int32,
  height : Int32,
  bgr~ : Bool = false,
) -> Bytes raise {
  if width <= 0 || height <= 0 || width % 2 != 0 || height % 2 != 0 {
    fail("yuv2rgb: width and height must be positive and even")
  }
  let cw = width / 2
  let ch = height / 2
  if y.length() < width * height || u.length() < cw * ch || v.length() < cw * ch {
    fail("yuv2rgb: plane too small for the given geometry")
  }
  yuv_rows_to_rgb24(y, u, v, width, height, cw, true, self.bgr || bgr)
}

///|
/// Shared per-row conversion core: `crow`/`cw_c` describe the chroma row
/// the planar lookup uses for this luma row (4:2:0 rows pair up, 4:2:2 and
/// 4:4:4 map one-to-one).
#cfg(not(any(target="wasm", target="wasm-gc")))
fn yuv_rows_to_rgb24(
  y : Bytes,
  u : Bytes,
  v : Bytes,
  w : Int32,
  h : Int32,
  cw : Int32,
  paired : Bool,
  bgr : Bool,
) -> Bytes {
  yuv_rows_to_rgb24_scalar(y, u, v, w, h, cw, paired, bgr)
}

///|
#cfg(any(target="wasm", target="wasm-gc"))
fn yuv_rows_to_rgb24(
  y : Bytes,
  u : Bytes,
  v : Bytes,
  w : Int32,
  h : Int32,
  cw : Int32,
  paired : Bool,
  bgr : Bool,
) -> Bytes {
  if w < 4 {
    yuv_rows_to_rgb24_scalar(y, u, v, w, h, cw, paired, bgr)
  } else {
    yuv_rows_to_rgb24_v128(y, u, v, w, h, cw, paired, bgr)
  }
}

///|
fn yuv_rows_to_rgb24_scalar(
  y : Bytes,
  u : Bytes,
  v : Bytes,
  w : Int32,
  h : Int32,
  cw : Int32,
  paired : Bool,
  bgr : Bool,
) -> Bytes {
  let hshift = if cw == w { 0 } else { 1 }
  let out : Array[Byte] = []
  for row = 0; row < h; row = row + 1 {
    let crow = if paired { row / 2 } else { row }
    let yrow = row * w
    let crow_off = crow * cw
    for col = 0; col < w; col = col + 1 {
      let yv = y[yrow + col].to_int()
      let chroma = crow_off + (col >> hshift)
      let uv = u[chroma].to_int() + 512
      let vv = v[chroma].to_int() + 512
      let r = official_y_table[official_base_r[vv] + yv]
      let g = (
          official_y_table[official_base_gu[uv] + yv] + official_off_gv[vv]
        ) &
        0xFF
      let b = official_y_table[official_base_b[uv] + yv]
      if bgr {
        out.push(b.to_byte())
        out.push(g.to_byte())
        out.push(r.to_byte())
      } else {
        out.push(r.to_byte())
        out.push(g.to_byte())
        out.push(b.to_byte())
      }
    }
  }
  Bytes::from_array(out[:])
}

///|
/// Convert one compact planar YUV 4:2:2 frame (`u`/`v` are (w/2)*h) to
/// packed RGB24/BGR24.
pub fn Yuv2Rgb::yuv422_to_rgb24(
  self : Yuv2Rgb,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  width : Int32,
  height : Int32,
  bgr~ : Bool = false,
) -> Bytes raise {
  if width <= 0 || height <= 0 || width % 2 != 0 {
    fail("yuv2rgb: width must be positive and even")
  }
  let cw = width / 2
  if y.length() < width * height ||
    u.length() < cw * height ||
    v.length() < cw * height {
    fail("yuv2rgb: plane too small for the given geometry")
  }
  yuv_rows_to_rgb24(y, u, v, width, height, cw, false, self.bgr || bgr)
}

///|
/// Convert one compact planar YUV 4:4:4 frame (`u`/`v` are w*h) to packed
/// RGB24/BGR24.
pub fn Yuv2Rgb::yuv444_to_rgb24(
  self : Yuv2Rgb,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  width : Int32,
  height : Int32,
  bgr~ : Bool = false,
) -> Bytes raise {
  if width <= 0 || height <= 0 {
    fail("yuv2rgb: width and height must be positive")
  }
  if y.length() < width * height ||
    u.length() < width * height ||
    v.length() < width * height {
    fail("yuv2rgb: plane too small for the given geometry")
  }
  yuv_rows_to_rgb24(y, u, v, width, height, width, false, self.bgr || bgr)
}
