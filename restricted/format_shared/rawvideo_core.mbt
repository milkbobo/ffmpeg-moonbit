// Moved to the restricted format_shared package on 2026-12-08.
///|
/// Raw video: the picture layout of the planar YUV and gray pixel formats of
/// Y4M, and the `yuv4mpegpipe` (Y4M) demuxer and muxer.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2001, 2002, 2003 Fabrice Bellard
/// Copyright (c) 2009 Michael Niedermayer <michaelni@gmx.at>

///|
/// A raw pixel format: `step` bytes per sample, the chroma shifts of the
/// second and third plane, how many planes there are (1 for gray and for the
/// packed formats, which hold one plane of `step` bytes per pixel).
pub(all) struct RawPixFmt {
  name : String
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  step : Int32
  planes : Int32
  planar : Bool
}

///|
pub fn RawPixFmt::name(self : RawPixFmt) -> String {
  self.name
}

///|
/// The planar YUV and gray formats of Y4M (the 9 to 16 bit ones little-endian,
/// the native order of the files FFmpeg writes on this platform), plus the
/// packed `rgb24`, `bgra`, `rgba`, `argb`, `yuyv422`, `uyvy422`, `nv12` and
/// `nv21`. The packed ones cannot go into Y4M.
pub fn av_raw_pix_fmt(name : String) -> RawPixFmt? {
  let (w, h, step, planes, planar) = match name {
    "yuv420p" => (1, 1, 1, 3, true)
    "yuv420p9le" | "yuv420p10le" | "yuv420p12le" | "yuv420p14le" | "yuv420p16le" =>
      (1, 1, 2, 3, true)
    "yuv422p" => (1, 0, 1, 3, true)
    "yuv422p9le" | "yuv422p10le" | "yuv422p12le" | "yuv422p14le" | "yuv422p16le" =>
      (1, 0, 2, 3, true)
    "yuv444p" => (0, 0, 1, 3, true)
    "yuv444p9le" | "yuv444p10le" | "yuv444p12le" | "yuv444p14le" | "yuv444p16le" =>
      (0, 0, 2, 3, true)
    "yuv411p" => (2, 0, 1, 3, true)
    "yuva444p" => (0, 0, 1, 4, true)
    "gray" => (0, 0, 1, 1, true)
    "gray9le" | "gray10le" | "gray12le" | "gray14le" | "gray16le" =>
      (0, 0, 2, 1, true)
    "rgb24" => (0, 0, 3, 1, false)
    "bgra" | "rgba" | "argb" => (0, 0, 4, 1, false)
    "yuyv422" | "uyvy422" => (1, 0, 2, 1, false)
    "nv12" | "nv21" => (1, 1, 1, 2, false)
    _ => return None
  }
  Some({ name, log2_chroma_w: w, log2_chroma_h: h, step, planes, planar })
}

///|
pub fn raw_ceil(value : Int32, shift : Int32) -> Int64 {
  ((value.to_int64() + ((1L << shift.to_int()) - 1L)) >> shift.to_int())
}

///|
/// `av_image_get_buffer_size` with no line padding: the bytes of one picture.
pub fn av_raw_frame_size(fmt : RawPixFmt, width : Int32, height : Int32) -> Int64 {
  let luma = width.to_int64() * height.to_int64() * fmt.step.to_int64()
  if !fmt.planar {
    if fmt.name == "nv12" || fmt.name == "nv21" {
      // the Cb and Cr samples follow each other in one plane
      luma +
      2L *
      raw_ceil(width, fmt.log2_chroma_w) *
      raw_ceil(height, fmt.log2_chroma_h) *
      fmt.step.to_int64()
    } else {
      luma
    }
  } else if fmt.planes == 1 {
    luma
  } else {
    let chroma = raw_ceil(width, fmt.log2_chroma_w) *
      raw_ceil(height, fmt.log2_chroma_h) *
      fmt.step.to_int64()
    // the Cb and Cr planes, then the alpha plane (as large as the luma)
    luma + 2L * chroma + (fmt.planes == 4).to_int64() * luma
  }
}

///|
/// The `rawvideo` demuxer over a buffer in memory: one entry per picture of
/// `width` x `height` pixels in `pix_fmt`. A partial picture at the end is
/// left out.
pub fn av_rawvideo_split(
  data : Bytes,
  width : Int32,
  height : Int32,
  pix_fmt : String,
) -> Result[Array[Bytes], String] {
  let fmt = match av_raw_pix_fmt(pix_fmt) {
    Some(f) => f
    None => return Err("EINVAL: unknown pixel format: \{pix_fmt}")
  }
  let size = av_raw_frame_size(fmt, width, height)
  let frames : Array[Bytes] = []
  let mut pos = 0L
  while pos + size <= data.length().to_int64() {
    let start = pos.to_int()
    frames.push(data[start:start + size.to_int()].to_owned())
    pos = pos + size
  }
  Ok(frames)
}

///|
/// (name in the `C` token, pixel format) in the order the demuxer tries them.
pub let y4m_colorspaces : Array[(String, String)] = [
  ("420jpeg", "yuv420p"),
  ("420mpeg2", "yuv420p"),
  ("420paldv", "yuv420p"),
  ("420p16", "yuv420p16le"),
  ("422p16", "yuv422p16le"),
  ("444p16", "yuv444p16le"),
  ("420p14", "yuv420p14le"),
  ("422p14", "yuv422p14le"),
  ("444p14", "yuv444p14le"),
  ("420p12", "yuv420p12le"),
  ("422p12", "yuv422p12le"),
  ("444p12", "yuv444p12le"),
  ("420p10", "yuv420p10le"),
  ("422p10", "yuv422p10le"),
  ("444p10", "yuv444p10le"),
  ("420p9", "yuv420p9le"),
  ("422p9", "yuv422p9le"),
  ("444p9", "yuv444p9le"),
  ("420", "yuv420p"),
  ("411", "yuv411p"),
  ("422", "yuv422p"),
  ("444alpha", "yuva444p"),
  ("444", "yuv444p"),
  ("mono16", "gray16le"),
  ("mono12", "gray12le"),
  ("mono10", "gray10le"),
  ("mono9", "gray9le"),
  ("mono", "gray"),
]

///|
/// The older `XYSCSS=` spelling of the color space.
pub let y4m_yscss : Array[(String, String)] = [
  ("420JPEG", "yuv420p"),
  ("420MPEG2", "yuv420p"),
  ("420PALDV", "yuv420p"),
  ("420P9", "yuv420p9le"),
  ("422P9", "yuv422p9le"),
  ("444P9", "yuv444p9le"),
  ("420P10", "yuv420p10le"),
  ("444P10", "yuv444p10le"),
  ("420P12", "yuv420p12le"),
  ("422P12", "yuv422p12le"),
  ("444P12", "yuv444p12le"),
  ("420P14", "yuv420p14le"),
  ("422P14", "yuv422p14le"),
  ("444P14", "yuv444p14le"),
  ("420P16", "yuv420p16le"),
  ("422P16", "yuv422p16le"),
  ("444P16", "yuv444p16le"),
  ("411", "yuv411p"),
  ("422", "yuv422p"),
  ("444", "yuv444p"),
]


///|
/// `av_reduce` to lowest terms.
pub fn y4m_reduce(num : Int32, den : Int32) -> (Int32, Int32) {
  let mut a = num
  let mut b = den
  while b != 0 {
    let t = a % b
    a = b
    b = t
  }
  if a == 0 {
    (num, den)
  } else {
    (num / a, den / a)
  }
}

///|
/// (color space token, the `XYSCSS=` name) the muxer writes for a pixel
/// format. `chroma_location` is `""` (center), `"left"` or `"topleft"`.
pub fn y4m_colorspace(
  pix_fmt : String,
  chroma_location : String,
) -> Result[(String, String), String] {
  let ok = fn(token : String) { (" " + token, "") }
  match pix_fmt {
    "gray" => Ok(ok("Cmono"))
    "gray9le" => Ok(ok("Cmono9"))
    "gray10le" => Ok(ok("Cmono10"))
    "gray12le" => Ok(ok("Cmono12"))
    "gray16le" => Ok(ok("Cmono16"))
    "yuv411p" => Ok(ok("C411 XYSCSS=411"))
    "yuv420p" =>
      match chroma_location {
        "topleft" => Ok(ok("C420paldv XYSCSS=420PALDV"))
        "left" => Ok(ok("C420mpeg2 XYSCSS=420MPEG2"))
        _ => Ok(ok("C420jpeg XYSCSS=420JPEG"))
      }
    "yuv422p" => Ok(ok("C422 XYSCSS=422"))
    "yuv444p" => Ok(ok("C444 XYSCSS=444"))
    "yuva444p" => Ok(ok("C444alpha XYSCSS=444"))
    "yuv420p9le" => Ok(ok("C420p9 XYSCSS=420P9"))
    "yuv422p9le" => Ok(ok("C422p9 XYSCSS=422P9"))
    "yuv444p9le" => Ok(ok("C444p9 XYSCSS=444P9"))
    "yuv420p10le" => Ok(ok("C420p10 XYSCSS=420P10"))
    "yuv422p10le" => Ok(ok("C422p10 XYSCSS=422P10"))
    "yuv444p10le" => Ok(ok("C444p10 XYSCSS=444P10"))
    "yuv420p12le" => Ok(ok("C420p12 XYSCSS=420P12"))
    "yuv422p12le" => Ok(ok("C422p12 XYSCSS=422P12"))
    "yuv444p12le" => Ok(ok("C444p12 XYSCSS=444P12"))
    "yuv420p14le" => Ok(ok("C420p14 XYSCSS=420P14"))
    "yuv422p14le" => Ok(ok("C422p14 XYSCSS=422P14"))
    "yuv444p14le" => Ok(ok("C444p14 XYSCSS=444P14"))
    "yuv420p16le" => Ok(ok("C420p16 XYSCSS=420P16"))
    "yuv422p16le" => Ok(ok("C422p16 XYSCSS=422P16"))
    "yuv444p16le" => Ok(ok("C444p16 XYSCSS=444P16"))
    other => Err("EINVAL: yuv4mpeg cannot hold \{other}")
  }
}
