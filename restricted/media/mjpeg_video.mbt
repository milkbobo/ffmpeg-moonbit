///|
/// Motion JPEG stream decoding: split concatenated JPEG pictures the same
/// way FFmpeg's image2pipe/MJPEG parser does and decode each frame through
/// the restricted stateful MJPEG decoder.

///|
/// Decode every frame of a concatenated JPEG/MJPEG stream. Returns the
/// summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and each frame's native decoded pixel bytes, matching the
/// single-image `decode` layout (concatenated decoder planes) for JPEG.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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

///|
/// Wrap a concatenated JPEG/MJPEG stream in a Matroska document with one
/// `V_MJPEG` video track, splitting pictures like the MJPEG parser and
/// spacing them `frame_duration_ms` apart.
pub fn mjpeg_to_mkv(data : Bytes, frame_duration_ms : Int32) -> Bytes raise {
  guard frame_duration_ms > 0 else {
    fail("restricted: MJPEG frame duration must be positive")
  }
  let packets = require(@format_decode.av_image2_split(data, "mjpeg"))
  guard !packets.is_empty() else {
    fail("restricted: MJPEG stream has no frames")
  }
  guard probe_jpeg_sof(packets[0]) is Some((width, height, _pix_fmt)) else {
    fail("restricted: MJPEG stream header is invalid")
  }
  let events : Array[@format_encode.MkvVideoEvent] = []
  for i, packet in packets {
    events.push({
      pts_ms: i.to_int64() * frame_duration_ms.to_int64(),
      data: packet,
      keyframe: true,
    })
  }
  let frame_ns = frame_duration_ms.to_int64() * 1000000L
  @format_encode.mkv_video_document(
    "V_MJPEG",
    b"",
    width,
    height,
    events,
    default_duration_ns=frame_ns.reinterpret_as_uint64(),
    duration_ms=(packets.length().to_int64() * frame_duration_ms.to_int64()).to_double(),
  )
}
