// Moved to the restricted format_decode package on 2026-12-08.

///|
/// An opened Y4M stream: the header and all of its pictures. Each picture is
/// the planar data of one frame, in the order of the `C` color space.
///
/// Copyright (c) 2001, 2002, 2003 Fabrice Bellard
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub(all) struct Y4m {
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

