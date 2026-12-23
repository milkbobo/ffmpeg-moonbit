///|
/// Leitch / Harris LXF (VR native stream) video track wiring for the
/// restricted package: demuxes LXF video packets and decodes the DV video
/// track (`dvvideo`, tags 4/5/6) with the restricted DV/DVCPRO decoder and
/// the MJPEG video track (tag 0) with the restricted MJPEG decoder.

///|
/// Decode every video frame of a Leitch/Harris LXF container whose video
/// track is DV (`dvvideo`, tags 4/5/6) or MJPEG (tag 0). Returns the summary
/// (`format`, `codec`, `width`, `height`, `pixel_format`, `frame_count`) and
/// packed planes: yuv411p/yuv420p/yuv422p for DV, and the MJPEG decoder's
/// native planes (`yuvj420p`/`yuvj422p`/`yuvj444p`/`yuvj440p`/`gray`) for
/// MJPEG. Other LXF video codecs (MPEG-1/2, rawvideo) and files without
/// video packets are rejected.
pub fn lxf_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let demux = require(@format_decode.av_lxf_open(data))
  let codec = demux.video_codec
  guard codec != "" else {
    fail("restricted: LXF file has an unsupported video codec tag")
  }
  if codec == "dvvideo" {
    let decoder = @dv.DvDecoder::new()
    let frames : Array[Bytes] = []
    let mut width : Int32 = 0
    let mut height : Int32 = 0
    let mut pix_fmt = ""
    for p in demux.packets {
      if p.stream_index != 0 {
        continue
      }
      let decoded = decoder.decode(p.data)
      for frame in decoded {
        if frames.is_empty() {
          width = frame.width
          height = frame.height
          pix_fmt = frame.pix_fmt
        } else {
          guard frame.width == width && frame.height == height else {
            fail("restricted: LXF stream changes dimensions")
          }
        }
        frames.push(frame.data)
      }
    }
    guard decoder.error_count() == 0 else {
      fail(
        "restricted: LXF DV decoding produced \{decoder.error_count()} errors",
      )
    }
    guard !frames.is_empty() else {
      fail("restricted: LXF video stream has no decoded frames")
    }
    let info : Json = {
      "format": "lxf",
      "codec": "dvvideo",
      "width": width,
      "height": height,
      "pixel_format": pix_fmt,
      "frame_count": frames.length(),
    }
    (info, frames)
  } else if codec == "mjpeg" {
    let decoder = @image.MjpegDecoder::new()
    let frames : Array[Bytes] = []
    let mut width : Int32 = 0
    let mut height : Int32 = 0
    let mut pix_fmt = ""
    for p in demux.packets {
      if p.stream_index != 0 {
        continue
      }
      let image = require(decoder.decode(p.data))
      if frames.is_empty() {
        width = image.width
        height = image.height
        pix_fmt = image.pix_fmt
      } else {
        guard image.width == width && image.height == height else {
          fail("restricted: LXF MJPEG stream changes dimensions")
        }
        guard image.pix_fmt == pix_fmt else {
          fail("restricted: LXF MJPEG stream changes pixel format")
        }
      }
      let bytes : Array[Byte] = []
      for plane in image.planes {
        bytes.append(plane.to_array())
      }
      frames.push(Bytes::from_array(bytes))
    }
    guard !frames.is_empty() else {
      fail("restricted: LXF video stream has no decoded frames")
    }
    let info : Json = {
      "format": "lxf",
      "codec": "mjpeg",
      "width": width,
      "height": height,
      "pixel_format": pix_fmt,
      "frame_count": frames.length(),
    }
    (info, frames)
  } else {
    fail("restricted: unsupported LXF video codec \{codec}")
  }
}
