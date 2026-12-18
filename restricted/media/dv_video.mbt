///|
/// Minimal raw DV (`.dv`) video decoder wiring for the restricted package:
/// splits concatenated DV frames by their frame header profile size and
/// decodes each complete frame with the restricted DV/DVCPRO decoder.

///|
/// Determine the frame size of a raw DV frame from its header bytes, using
/// the same DSF / video_stype fields as FFmpeg's `ff_dv_frame_profile`.
/// Returns 0 when the header does not identify a supported profile.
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
