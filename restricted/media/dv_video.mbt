///|
/// Minimal raw DV (`.dv`) video decoder wiring for the restricted package:
/// splits concatenated DV frames by their frame header profile size and
/// decodes each complete frame with the restricted DV/DVCPRO decoder.

///|
/// Determine the frame size of a raw DV frame from its header bytes, using
/// the same DSF / video_stype fields as FFmpeg's `ff_dv_frame_profile`.
/// Returns 0 when the header does not identify a supported profile.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn dv_raw_frame_size(data : Bytes, off : Int) -> Int {
  if off + 80 * 6 > data.length() {
    return 0
  }
  let hdr = data[off + 3].to_int()
  let vaux = data[off + 80 * 5 + 48 + 3].to_int()
  let dsf = (hdr >> 7) & 1
  let stype = vaux & 0x1F
  let pal = (vaux & 0x20) != 0
  if dsf == 1 && stype == 0 && (data[off + 4].to_int() & 0x07) != 0 {
    return 144000
  }
  if dsf == 0 && pal && stype == 0 {
    return 144000
  }
  match stype {
    0x0 => if dsf == 1 { 144000 } else { 120000 }
    0x1 => 144000
    0x4 => if dsf == 1 { 288000 } else { 240000 }
    0x14 => if dsf == 1 { 576000 } else { 480000 }
    0x18 => if dsf == 1 { 288000 } else { 240000 }
    _ => 0
  }
}

///|
/// DV frame header geometry and rate class (matching `ff_dv_frame_profile`).
priv struct DvHeaderInfo {
  frame_size : Int
  width : Int
  height : Int
  pix_fmt : String
  pal : Bool
}

///|
/// Select the DV profile from frame header bytes for probing.
fn dv_header_info(data : Bytes, off : Int) -> DvHeaderInfo? {
  if off < 0 || off + 80 * 6 > data.length() {
    return None
  }
  let hdr = data[off + 3].to_int()
  let vaux = data[off + 80 * 5 + 48 + 3].to_int()
  let dsf = (hdr >> 7) & 1
  let stype = vaux & 0x1F
  let pal_flag = (vaux & 0x20) != 0
  let available = data.length() - off
  if dsf == 1 && stype == 0 && (data[off + 4].to_int() & 0x07) != 0 {
    return Some({
      frame_size: 144000,
      width: 720,
      height: 576,
      pix_fmt: "yuv411p",
      pal: true,
    })
  }
  if dsf == 0 &&
    pal_flag &&
    stype == 0 &&
    available == 144000 {
    return Some({
      frame_size: 144000,
      width: 720,
      height: 576,
      pix_fmt: "yuv420p",
      pal: true,
    })
  }
  for entry in [
    (0, 0x0, 120000, 720, 480, "yuv411p"),
    (1, 0x0, 144000, 720, 576, "yuv420p"),
    (1, 0x0, 144000, 720, 576, "yuv411p"),
    (0, 0x4, 240000, 720, 480, "yuv422p"),
    (1, 0x4, 288000, 720, 576, "yuv422p"),
    (0, 0x14, 480000, 1280, 1080, "yuv422p"),
    (1, 0x14, 576000, 1440, 1080, "yuv422p"),
    (0, 0x18, 240000, 960, 720, "yuv422p"),
    (1, 0x18, 288000, 960, 720, "yuv422p"),
    (1, 0x1, 144000, 720, 576, "yuv420p"),
  ] {
    let (pdsf, pstype, psize, pwidth, pheight, ppix) = entry
    if dsf == pdsf && stype == pstype {
      return Some({
        frame_size: psize,
        width: pwidth,
        height: pheight,
        pix_fmt: ppix,
        pal: pdsf == 1,
      })
    }
  }
  if (hdr & 0x7f) == 0x3f && vaux == 0xff {
    let (psize, pwidth, pheight, ppix) = if dsf == 0 {
      (120000, 720, 480, "yuv411p")
    } else {
      (144000, 720, 576, "yuv420p")
    }
    return Some({
      frame_size: psize,
      width: pwidth,
      height: pheight,
      pix_fmt: ppix,
      pal: dsf == 1,
    })
  }
  None
}

///|
/// Decode every complete DV frame of a raw `.dv` elementary stream. Returns
/// the summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and packed planar decoded frames (yuv411p, yuv420p or
/// yuv422p, matching the DV profile).
pub fn dv_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  guard data.length() >= 80 * 6 else {
    fail("restricted: truncated DV frame header")
  }
  let frames : Array[Bytes] = []
  let decoder = @dv.DvDecoder::new()
  let mut pos = 0
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""
  while pos < data.length() {
    let size = dv_raw_frame_size(data, pos)
    guard size > 0 else {
      fail("restricted: unsupported DV profile")
    }
    guard pos + size <= data.length() else {
      fail("restricted: truncated DV frame")
    }
    let decoded = decoder.decode(data[pos:pos + size].to_owned())
    guard !decoded.is_empty() else {
      fail("restricted: DV frame failed to decode")
    }
    for frame in decoded {
      if frames.is_empty() {
        width = frame.width
        height = frame.height
        pix_fmt = frame.pix_fmt
      } else {
        guard frame.width == width && frame.height == height else {
          fail("restricted: DV stream changes dimensions")
        }
      }
      frames.push(frame.data)
    }
    pos += size
  }
  guard decoder.error_count() == 0 else {
    fail("restricted: DV decoding produced \{decoder.error_count()} errors")
  }
  guard !frames.is_empty() else {
    fail("restricted: DV stream has no frames")
  }
  let info : Json = {
    "format": "dv",
    "codec": "dvvideo",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "frame_count": frames.length(),
  }
  (info, frames)
}
