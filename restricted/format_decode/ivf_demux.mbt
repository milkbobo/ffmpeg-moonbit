// Moved to the restricted format_decode package on 2026-12-08.
///|
/// IVF (On2) demuxer, as `ff_ivf_demuxer`: the 32-byte header gives the
/// fourcc, picture size and time base; each frame is a 12-byte header
/// (little-endian size and PTS) followed by the packet.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub(all) struct IvfPacket {
  pts : Int64
  data : Bytes
}

///|
/// An opened IVF file with all of its frames.
pub(all) struct IvfDemux {
  fourcc : String
  /// `"vp8"`, `"vp9"`, `"av1"` or `""` when the fourcc is not one of those.
  codec : String
  width : Int32
  height : Int32
  time_base_num : Int32
  time_base_den : Int32
  /// Frame count from the header (0xFFFFFFFF when the writer left it open).
  frame_count : Int32
  packets : Array[IvfPacket]
}

///|
fn ivf_rl16(data : Bytes, pos : Int32) -> Int32 {
  data[pos].to_int() | (data[pos + 1].to_int() << 8)
}

///|
fn ivf_rl32(data : Bytes, pos : Int32) -> Int32 {
  ivf_rl16(data, pos) | (ivf_rl16(data, pos + 2) << 16)
}

///|
fn ivf_rl64(data : Bytes, pos : Int32) -> Int64 {
  (ivf_rl32(data, pos).to_int64() & 0xFFFFFFFFL) |
  (ivf_rl32(data, pos + 4).to_int64() << 32)
}

///|
fn ivf_tag(data : Bytes, pos : Int32) -> String {
  let out = StringBuilder()
  for i = 0; i < 4; i = i + 1 {
    out.write_char(data[pos + i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// `ivf_probe`: `DKIF`, version 0 and a 32-byte header at the start of the
/// file.
pub fn av_ivf_probe(buf : Bytes) -> Int32 {
  if buf.length() >= 32 &&
    buf[0] == b'D' &&
    buf[1] == b'K' &&
    buf[2] == b'I' &&
    buf[3] == b'F' &&
    ivf_rl16(buf, 4) == 0 &&
    ivf_rl16(buf, 6) == 32 {
    return probe_score_max - 2
  }
  0
}

///|
/// Key frame flag of one packet, as the AV1 and VP9 parsers set it for the
/// IVF demuxer: an AV1 packet is a key frame when a frame (header) OBU is
/// shown and of type KEY, a VP9 packet when its frame type is KEY.
pub fn ivf_is_keyframe(data : Bytes, codec : String) -> Bool {
  if codec == "vp9" && data.length() >= 2 {
    // byte 0: frame_marker(2) profile_low_bit show_existing_frame
    // frame_type(2) ...
    return (data[0].to_int() & 0x0C) == 0
  }
  if codec == "av1" {
    let mut pos = 0
    let end = data.length()
    while pos + 2 <= end {
      let head = data[pos].to_int()
      let has_size = (head & 0x02) != 0
      let kind = (head >> 3) & 0x0F
      pos = pos + 1 + (if (head & 0x04) != 0 { 1 } else { 0 })
      let mut size = 0
      if has_size {
        let mut shift = 0
        while pos < end {
          let b = data[pos].to_int()
          pos = pos + 1
          size = size | ((b & 0x7F) << shift)
          if (b & 0x80) == 0 {
            break
          }
          shift = shift + 7
        }
      } else {
        size = end - pos
      }
      if pos >= end || pos + size > end {
        return false
      }
      // frame_header: show_frame(1), frame_type(2), showable_frame(1), then
      // the rest. A KEY frame counts when it is shown or showable (libaom
      // starts a stream with a showable one when it has frame lag).
      if (kind == 6 || kind == 3) &&
        (data[pos].to_int() & 0x60) == 0 &&
        (data[pos].to_int() & 0x90) != 0 {
        return true
      }
      pos = pos + size
    }
  }
  false
}

///|
pub fn av_ivf_open(data : Bytes) -> Result[IvfDemux, String] {
  if data.length() < 32 ||
    data[0] != b'D' ||
    data[1] != b'K' ||
    data[2] != b'I' ||
    data[3] != b'F' {
    return Err("EINVAL: not an IVF file")
  }
  let header_size = ivf_rl16(data, 6)
  if header_size < 32 || header_size > data.length() {
    return Err("EINVAL: invalid IVF header size")
  }
  let fourcc = ivf_tag(data, 8)
  let time_base_den = ivf_rl32(data, 16)
  let time_base_num = ivf_rl32(data, 20)
  if time_base_den == 0 || time_base_num == 0 {
    return Err("EINVAL: Invalid frame rate")
  }
  let packets : Array[IvfPacket] = []
  let mut pos = header_size
  while pos + 12 <= data.length() {
    let size = ivf_rl32(data, pos).to_int64() & 0xFFFFFFFFL
    let pts = ivf_rl64(data, pos + 4)
    if size > (data.length() - pos - 12).to_int64() {
      return Err("EINVAL: truncated IVF frame")
    }
    let start = pos + 12
    let end = start + size.to_int()
    packets.push({ pts, data: data[start:end].to_owned() })
    pos = end
  }
  if pos != data.length() {
    return Err("EINVAL: truncated IVF frame header")
  }
  let codec = match fourcc {
    "VP80" => "vp8"
    "VP90" => "vp9"
    "AV01" => "av1"
    _ => ""
  }
  Ok({
    fourcc,
    codec,
    width: ivf_rl16(data, 12),
    height: ivf_rl16(data, 14),
    time_base_num,
    time_base_den,
    frame_count: ivf_rl32(data, 24),
    packets,
  })
}

///|
/// Duration in seconds: the frame count of the header times the time base
/// (0xFFFFFFFF means the count was left open).
pub fn IvfDemux::duration_seconds(self : IvfDemux) -> Double? {
  if self.frame_count == -1 {
    None
  } else {
    Some(
      self.frame_count.to_double() * self.time_base_num.to_double() /
      self.time_base_den.to_double(),
    )
  }
}
