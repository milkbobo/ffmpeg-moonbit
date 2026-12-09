// Codec-specific frame detection split from the IVF demuxer.
// FFmpeg libavformat/ivfdec.c copyright (c) 2010 David Conrad.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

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
