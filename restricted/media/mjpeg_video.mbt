///|
/// Motion JPEG stream decoding: split concatenated JPEG pictures the same
/// way FFmpeg's image2pipe/MJPEG parser does and decode each frame through
/// the restricted stateful MJPEG decoder.

///|
/// Decode every frame of a concatenated JPEG/MJPEG stream. Returns the
/// summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and each frame's native decoded pixel bytes, matching the
/// single-image `decode` layout (concatenated decoder planes) for JPEG.
pub fn mjpeg_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let packets = require(@format_decode.av_image2_split(data, "mjpeg"))
  guard !packets.is_empty() else {
    fail("restricted: MJPEG stream has no frames")
  }
  let decoder = @image.MjpegDecoder::new()
  let frames : Array[Bytes] = []
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pix_fmt = ""
  for packet in packets {
    let image = require(decoder.decode(packet))
    if frames.is_empty() {
      width = image.width
      height = image.height
      pix_fmt = image.pix_fmt
    } else {
      guard image.width == width && image.height == height else {
        fail("restricted: MJPEG stream changes dimensions")
      }
      guard image.pix_fmt == pix_fmt else {
        fail("restricted: MJPEG stream changes pixel format")
      }
    }
    let bytes : Array[Byte] = []
    for plane in image.planes {
      bytes.append(plane.to_array())
    }
    frames.push(Bytes::from_array(bytes))
  }
  let info : Json = {
    "format": "mjpeg",
    "codec": "mjpeg",
    "width": width,
    "height": height,
    "pixel_format": pix_fmt,
    "frame_count": frames.length(),
  }
  (info, frames)
}

///|
/// Extract the first MJPEG (`V_MJPEG`) video track of a Matroska/WebM file
/// into a concatenated JPEG stream: each block is a complete JPEG picture
/// copied unchanged in block order.
pub fn mkv_to_mjpeg(data : Bytes) -> Bytes raise {
  let track = mkv_video_track_info(data)
  guard track.codec_id == "V_MJPEG" && track.track_number > 0 else {
    fail("restricted: Matroska file has no MJPEG video track")
  }
  let packets = mkv_video_collect_packets(data, track.track_number, 1_000_000)
  guard !packets.is_empty() else {
    fail("restricted: Matroska MJPEG track has no frames")
  }
  let out : Array[Byte] = []
  for packet in packets {
    guard packet.length() >= 2 && packet[0].to_int() == 0xFF &&
      packet[1].to_int() == 0xD8 else {
      fail("restricted: Matroska MJPEG block is not a JPEG picture")
    }
    for b in packet {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}
