// Moved to the restricted format_encode package on 2026-12-08.
///|
/// IVF (On2) writer, as `ff_ivf_muxer`: a 32-byte header (`DKIF`, version 0,
/// fourcc, width, height, time base, frame count) and, per frame, a 12-byte
/// frame header (little-endian size and PTS) followed by the packet.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub(all) struct IvfMuxer {
  fourcc : Bytes
  width : Int32
  height : Int32
  time_base_num : Int32
  time_base_den : Int32
  /// One AV1 packet needs a temporal delimiter, as FFmpeg's `av1_metadata`
  /// bitstream filter (`td=insert`) adds before muxing when it is missing.
  insert_td : Bool
  frames : Array[(Bytes, Int64)]
}

///|
/// `codec` is `"vp8"`, `"vp9"` or `"av1"`. `time_base` is written to the
/// header as is (FFmpeg takes it from the output stream).
pub fn ivf_muxer_new(
  codec : String,
  width : Int32,
  height : Int32,
  time_base_num~ : Int32 = 1,
  time_base_den~ : Int32 = 30,
) -> Result[IvfMuxer, String] {
  let fourcc = match codec {
    "vp8" => b"VP80"
    "vp9" => b"VP90"
    "av1" => b"AV01"
    _ => return Err("EINVAL: only VP8, VP9 and AV1 are supported")
  }
  if width <= 0 ||
    width > 0xFFFF ||
    height <= 0 ||
    height > 0xFFFF ||
    time_base_num <= 0 ||
    time_base_den <= 0 {
    return Err("EINVAL: invalid IVF parameters")
  }
  Ok({
    fourcc,
    width,
    height,
    time_base_num,
    time_base_den,
    insert_td: codec == "av1",
    frames: [],
  })
}

///|
fn ivf_le16(dst : Array[Byte], v : Int32) -> Unit {
  dst.push((v & 0xFF).to_byte())
  dst.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn ivf_le32(dst : Array[Byte], v : Int32) -> Unit {
  ivf_le16(dst, v)
  ivf_le16(dst, v >> 16)
}

///|
fn ivf_le64(dst : Array[Byte], v : Int64) -> Unit {
  ivf_le32(dst, v.to_int())
  ivf_le32(dst, (v >> 32).to_int())
}

///|
/// Queue one frame. `pts` is in the time base given to `ivf_muxer_new`.
pub fn IvfMuxer::write_packet(
  self : IvfMuxer,
  packet : Bytes,
  pts~ : Int64,
) -> Result[Unit, String] {
  if packet.length() == 0 {
    return Err("EINVAL: empty IVF frame")
  }
  let has_td = ((packet[0].to_int() >> 3) & 0x0F) == 2
  let data = if self.insert_td && !has_td {
    Bytes::from_array([0x12, 0x00, ..packet.to_array()])
  } else {
    packet
  }
  self.frames.push((data, pts))
  Ok(())
}

///|
/// Write the whole file. The frame count in the header is final.
pub fn IvfMuxer::finish(self : IvfMuxer) -> Bytes {
  let out : Array[Byte] = [b'D', b'K', b'I', b'F']
  ivf_le16(out, 0)
  ivf_le16(out, 32)
  for b in self.fourcc {
    out.push(b)
  }
  ivf_le16(out, self.width)
  ivf_le16(out, self.height)
  ivf_le32(out, self.time_base_den)
  ivf_le32(out, self.time_base_num)
  ivf_le32(out, self.frames.length().to_int())
  ivf_le32(out, 0)
  for frame in self.frames {
    ivf_le32(out, frame.0.length().to_int())
    ivf_le64(out, frame.1)
    for b in frame.0 {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}
