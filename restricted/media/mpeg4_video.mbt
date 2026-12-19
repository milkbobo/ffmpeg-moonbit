///|
/// Raw MPEG-4 Part 2 Visual elementary stream (`.m4v`) decoder wiring for
/// the restricted package: splits the stream at VOP start codes, keeps the
/// preceding VOS/VOL headers in the first packet, and feeds each packet to
/// the restricted MPEG-4 decoder (Simple/Advanced Simple 8-bit 4:2:0
/// subset including quarter-pel; GMC/studio-profile streams are rejected by
/// it).

///|
fn mpeg4_is_vop_start(data : Bytes, i : Int) -> Bool {
  i + 4 <= data.length() &&
  data[i].to_int() == 0 &&
  data[i + 1].to_int() == 0 &&
  data[i + 2].to_int() == 1 &&
  data[i + 3].to_int() == 0xB6
}

///|
/// First 00 00 01 start code at or after `from` (-1 when none).
fn mpeg4_find_start_code(data : Bytes, from : Int) -> Int {
  let mut i = if from < 0 { 0 } else { from }
  while i + 3 <= data.length() {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      return i
    }
    i += 1
  }
  -1
}

///|
/// First VOP (00 00 01 B6) start code at or after `from` (-1 when none).
fn mpeg4_find_vop(data : Bytes, from : Int) -> Int {
  let mut i = if from < 0 { 0 } else { from }
  while i + 4 <= data.length() {
    if mpeg4_is_vop_start(data, i) {
      return i
    }
    i += 1
  }
  -1
}

///|
/// Decode every frame of a raw MPEG-4 Part 2 elementary stream (`.m4v`)
/// in one pass. Returns the summary (`format`, `codec`, `width`, `height`,
/// `pixel_format`, `frame_count`) and packed planar yuv420p frames.
///
/// Packets are split like FFmpeg's MPEG-4 video parser: a frame starts at
/// the first start code after the previous VOP, so VOS/VOL/user-data/GOP
/// headers repeated before a VOP stay attached to that VOP's packet.
pub fn mpeg4_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let first_vop = mpeg4_find_vop(data, 0)
  guard first_vop >= 0 else {
    fail("restricted: MPEG-4 stream has no VOP start code")
  }
  let starts : Array[Int] = [0]
  let mut scan_from = first_vop + 4
  while scan_from < data.length() {
    let next_sc = mpeg4_find_start_code(data, scan_from)
    if next_sc < 0 {
      break
    }
    let vop = mpeg4_find_vop(data, next_sc)
    if vop < 0 {
      break
    }
    starts.push(next_sc)
    scan_from = vop + 4
  }
  let decoder = @mpeg4.Mpeg4Decoder::new()
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""

  fn mpeg4_append(
    decoded : Array[@mpeg4.Mpeg4Frame],
    frames : Array[Bytes],
    width : Int32,
    height : Int32,
    pix_fmt : String,
  ) -> (Int32, Int32, String) raise {
    let mut w = width
    let mut h = height
    let mut fmt = pix_fmt
    for frame in decoded {
      if frames.is_empty() {
        w = frame.width
        h = frame.height
        fmt = frame.pix_fmt
      } else {
        guard frame.width == w && frame.height == h else {
          fail("restricted: MPEG-4 stream changes dimensions")
        }
      }
      frames.push(frame.data)
    }
    (w, h, fmt)
  }

  for k in 0..<starts.length() {
    let start = starts[k]
    let end = if k + 1 < starts.length() {
      starts[k + 1]
    } else {
      data.length()
    }
    guard start < end else {
      fail("restricted: malformed MPEG-4 packet boundaries")
    }
    let packet = data[start:end].to_owned()
    let decoded = decoder.decode(packet)
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: MPEG-4 decoding produced \{decoder.error_count()} errors",
      )
    }
    let (w, h, fmt) = mpeg4_append(decoded, frames, width, height, pix_fmt)
    width = w
    height = h
    pix_fmt = fmt
  }
  let flushed = decoder.flush()
  guard decoder.error_count() == 0 else {
    fail(
      "restricted: MPEG-4 decoding produced \{decoder.error_count()} errors",
    )
  }
  let (w, h, fmt) = mpeg4_append(flushed, frames, width, height, pix_fmt)
  width = w
  height = h
  pix_fmt = fmt
  guard !frames.is_empty() else {
    fail("restricted: MPEG-4 stream has no decoded frames")
  }
  let info : Json = {
    "format": "m4v",
    "codec": "mpeg4",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "frame_count": frames.length(),
  }
  (info, frames)
}
