///|
/// Raw video: the picture layout of the planar YUV and gray pixel formats of
/// Y4M, and the `yuv4mpegpipe` (Y4M) demuxer and muxer.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A raw pixel format: `step` bytes per sample, the chroma shifts of the
/// second and third plane, how many planes there are (1 for gray and for the
/// packed formats, which hold one plane of `step` bytes per pixel).
pub struct RawPixFmt {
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
fn raw_ceil(value : Int32, shift : Int32) -> Int64 {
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
let y4m_colorspaces : Array[(String, String)] = [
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
let y4m_yscss : Array[(String, String)] = [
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
/// An opened Y4M stream: the header and all of its pictures. Each picture is
/// the planar data of one frame, in the order of the `C` color space.
pub struct Y4m {
  width : Int32
  height : Int32
  /// The FFmpeg name of the pixel format, `"yuv420p"` and so on.
  pix_fmt : String
  frame_rate_num : Int32
  frame_rate_den : Int32
  frames : Array[Bytes]
}

///|
pub fn Y4m::width(self : Y4m) -> Int32 {
  self.width
}

///|
pub fn Y4m::height(self : Y4m) -> Int32 {
  self.height
}

///|
pub fn Y4m::pix_fmt(self : Y4m) -> String {
  self.pix_fmt
}

///|
pub fn Y4m::frame_rate(self : Y4m) -> (Int32, Int32) {
  (self.frame_rate_num, self.frame_rate_den)
}

///|
pub fn Y4m::frames(self : Y4m) -> Array[Bytes] {
  self.frames
}

///|
/// Duration in seconds from the frame rate and the number of frames.
pub fn Y4m::duration_seconds(self : Y4m) -> Double {
  self.frames.length().to_double() * self.frame_rate_den.to_double() /
  self.frame_rate_num.to_double()
}

///|
const Y4M_MAGIC : Bytes = b"YUV4MPEG2"

///|
/// `yuv4_probe`
pub fn av_y4m_probe(data : Bytes) -> Int32 {
  if data.length() >= 9 && data[0:9].to_owned() == Y4M_MAGIC {
    return probe_score_max
  }
  0
}

///|
fn y4m_starts_with(data : Bytes, at : Int, text : String) -> Bool {
  let mut i = at
  for c in text {
    if i >= data.length() || data[i].to_int() != c.to_int() {
      return false
    }
    i = i + 1
  }
  true
}

///|
/// The header of a Y4M stream (`yuv4_read_header`): its end, the picture size,
/// the color space and the frame rate. A frame rate of `0:0` means unknown
/// and gives 25 frames per second.
fn y4m_read_header(
  data : Bytes,
) -> Result[(Int, Int32, Int32, String, Int32, Int32), String] {
  let mut end = 0
  // the header ends at the first line break and may hold 128 bytes
  while end < data.length() && data[end] != b'\n' {
    end = end + 1
  }
  if end == 128 || end >= data.length() {
    return Err("EINVAL: Header too large.")
  }
  if !y4m_starts_with(data, 0, "YUV4MPEG2") {
    return Err("EINVAL: Invalid magic number for yuv4mpeg.")
  }
  let mut width = -1L
  let mut height = -1L
  let mut raten = 0L
  let mut rated = 0L
  let mut pix_fmt = ""
  let mut alt_pix_fmt = ""
  // a space is appended to the header, so "444" and "444alpha" differ
  let header_end = end + 1
  let mut at = 10
  while at < header_end {
    if data[at] == b' ' {
      at = at + 1
      continue
    }
    let kind = data[at]
    at = at + 1
    match kind {
      b'W' =>
        match st_scan_int(data, at) {
          Some((value, next)) => {
            width = value
            at = next
          }
          None => ()
        }
      b'H' =>
        match st_scan_int(data, at) {
          Some((value, next)) => {
            height = value
            at = next
          }
          None => ()
        }
      b'C' => {
        let mut found = false
        for entry in y4m_colorspaces {
          if y4m_starts_with(data, at, entry.0) {
            pix_fmt = entry.1
            found = true
            break
          }
        }
        if !found {
          return Err("Invalid data found when processing input: unknown pixel format")
        }
        at = y4m_skip_token(data, at, header_end)
      }
      b'I' => {
        // progressive, top or bottom field first; mixed is not supported
        let field = if at < header_end { data[at].to_int() } else { -1 }
        if field == 'm'.to_int() {
          return Err("ENOTSUP: mixed interlaced and non-interlaced frames")
        }
        if field != '?'.to_int() &&
          field != 'p'.to_int() &&
          field != 't'.to_int() &&
          field != 'b'.to_int() {
          return Err("EINVAL: YUV4MPEG has invalid header.")
        }
      }
      b'F' | b'A' => {
        // `F` the frame rate and `A` the pixel aspect, `0:0` when unknown
        if kind == b'F' {
          let (num, den) = y4m_ratio(data, at)
          raten = num
          rated = den
        }
        at = y4m_skip_token(data, at, header_end)
      }
      b'X' => {
        // the older `YSCSS=` spelling of the color space; `COLORRANGE=` is
        // not kept
        if y4m_starts_with(data, at, "YSCSS=") {
          for entry in y4m_yscss {
            if y4m_starts_with(data, at + 6, entry.0) {
              alt_pix_fmt = entry.1
              break
            }
          }
        }
        at = y4m_skip_token(data, at, header_end)
      }
      _ => ()
    }
  }
  if width == -1L || height == -1L {
    return Err("Invalid data found when processing input: YUV4MPEG has invalid header.")
  }
  if pix_fmt == "" {
    pix_fmt = if alt_pix_fmt == "" { "yuv420p" } else { alt_pix_fmt }
  }
  if raten <= 0L || rated <= 0L {
    // frame rate unknown
    raten = 25L
    rated = 1L
  }
  let (num, den) = y4m_reduce(st_to_i32(raten), st_to_i32(rated))
  Ok((end + 1, st_to_i32(width), st_to_i32(height), pix_fmt, num, den))
}

///|
/// `sscanf("%d:%d")`: the two numbers of an `F` or `A` token, `0` for a
/// missing one.
fn y4m_ratio(data : Bytes, at : Int) -> (Int64, Int64) {
  match st_scan_int(data, at) {
    None => (0L, 0L)
    Some((num, next)) =>
      match st_scan_char(data, next, ':') {
        None => (num, 0L)
        Some(colon) =>
          match st_scan_int(data, colon) {
            Some((den, _)) => (num, den)
            None => (num, 0L)
          }
      }
  }
}

///|
/// The position after the current token (up to the next space).
fn y4m_skip_token(data : Bytes, at : Int, header_end : Int) -> Int {
  let mut at = at
  while at < header_end && data[at] != b' ' {
    at = at + 1
  }
  at
}

///|
/// Open a Y4M stream (`yuv4_read_header` and repeated `yuv4_read_packet`).
/// The reading stops at the first frame header that is not `FRAME` or at a
/// partial picture, as FFmpeg does.
pub fn av_y4m_open(data : Bytes) -> Result[Y4m, String] {
  let (header_end, width, height, pix_fmt, raten, rated) = match y4m_read_header(data) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let fmt = match av_raw_pix_fmt(pix_fmt) {
    Some(f) => f
    None => return Err("EINVAL: unknown pixel format: \{pix_fmt}")
  }
  let size = av_raw_frame_size(fmt, width, height)
  let frames : Array[Bytes] = []
  let mut pos = header_end
  let mut running = true
  while running {
    if pos + 6 > data.length() || !y4m_starts_with(data, pos, "FRAME\n") {
      running = false
    } else if pos + 6 + size.to_int() > data.length() {
      running = false
    } else {
      let start = pos + 6
      frames.push(data[start:start + size.to_int()].to_owned())
      pos = start + size.to_int()
    }
  }
  Ok({
    width,
    height,
    pix_fmt,
    frame_rate_num: raten,
    frame_rate_den: rated,
    frames,
  })
}

///|
/// (color space token, the `XYSCSS=` name) the muxer writes for a pixel
/// format. `chroma_location` is `""` (center), `"left"` or `"topleft"`.
fn y4m_colorspace(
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

///|
/// `av_reduce` to lowest terms.
fn y4m_reduce(num : Int32, den : Int32) -> (Int32, Int32) {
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
/// The bytes of a Y4M stream (`yuv4_write_header` and `yuv4_write_packet`):
/// the header, then `FRAME` and the planar data of each picture. `frames`
/// holds the pictures of `width` x `height` pixels in `pix_fmt`. The frame
/// rate and the pixel aspect are `num:den`; an aspect of `0:0` is unknown.
/// `chroma_location` picks the chroma position of `yuv420p` (`""` is center,
/// `"left"`, `"topleft"`); the stream is progressive. `color_range` is
/// `"full"`, `"limited"` or unknown.
pub fn av_y4m_write(
  width : Int32,
  height : Int32,
  pix_fmt : String,
  frames : Array[Bytes],
  frame_rate_num~ : Int32 = 25,
  frame_rate_den~ : Int32 = 1,
  aspect_num~ : Int32 = 0,
  aspect_den~ : Int32 = 0,
  chroma_location~ : String = "",
  color_range~ : String = "",
) -> Result[Bytes, String] {
  let (token, _) = match y4m_colorspace(pix_fmt, chroma_location) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  // `XCOLORRANGE=`: `"full"` or `"limited"`, nothing for unknown
  let range = match color_range {
    "full" => " XCOLORRANGE=FULL"
    "limited" => " XCOLORRANGE=LIMITED"
    _ => ""
  }
  let (raten, rated) = y4m_reduce(frame_rate_num, frame_rate_den)
  let out : Array[Byte] = []
  for b in utf8_from_string(
    "YUV4MPEG2 W\{width} H\{height} F\{raten}:\{rated} Ip A\{aspect_num}:\{aspect_den}\{token}\{range}\n",
  ) {
    out.push(b)
  }
  for frame in frames {
    for b in b"FRAME\n" {
      out.push(b)
    }
    for b in frame {
      out.push(b)
    }
  }
  Ok(Bytes::from_array(out))
}
