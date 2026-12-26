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
/// MJPEG. Use `lxf_decode_argb_frames` for raw ARGB packets.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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

///|
fn lxf_argb_frame_size(width : Int, height : Int) -> Int raise {
  guard width > 0 && height > 0 else {
    fail("restricted: LXF ARGB dimensions must be positive")
  }
  let pixels = width.to_int64() * height.to_int64()
  guard pixels <= 0x7fffffffL / 4L else {
    fail("restricted: LXF ARGB frame is too large")
  }
  pixels.to_int() * 4
}

///|
/// Store tightly packed ARGB8888 pictures as LXF tag 7 at 25 fps.
pub fn argb_to_lxf(data : Bytes, width : Int, height : Int, wav? : Bytes) -> Bytes raise {
  let frame_size = lxf_argb_frame_size(width, height)
  guard data.length() > 0 && data.length() % frame_size == 0 else {
    fail("restricted: LXF ARGB input must contain complete frames")
  }
  let frames = data.length() / frame_size
  guard data.length().to_int64() + frames.to_int64() * 60L + 180L <= 0x7fffffffL else {
    fail("restricted: LXF output is too large")
  }
  if wav is Some(audio) {
    let pcm = lxf_video_pcm(audio)
    let pictures = Array::makei(frames, fn(index) {
      let start = index * frame_size
      data[start:start + frame_size].to_owned()
    })
    return lxf_interleave_video_pcm(pictures, 7U, 0U, false, pcm)
  }
  let out : Array[Byte] = []
  @format_encode.lxf_write_metadata(out, frames, 2, video_tag=7U)
  for index in 0..<frames {
    let start = index * frame_size
    @format_encode.lxf_write_video_packet(
      out, data[start:start + frame_size].to_owned(), 7U,
    )
  }
  Bytes::from_array(out)
}

///|
/// Return tag 7 ARGB packets unchanged. Supply the dimensions from the source.
pub fn lxf_decode_argb_frames(
  data : Bytes,
  width : Int,
  height : Int,
) -> (Json, Array[Bytes]) raise {
  let frame_size = lxf_argb_frame_size(width, height)
  let demux = require(@format_decode.av_lxf_open(data, strict_video=true))
  guard demux.video_tag == 7U else {
    fail("restricted: LXF file has no tag 7 ARGB track")
  }
  let frames : Array[Bytes] = []
  for packet in demux.packets {
    if packet.stream_index == 0 {
      guard packet.data.length() == frame_size else {
        fail("restricted: LXF ARGB packet size does not match dimensions")
      }
      frames.push(packet.data)
    }
  }
  guard !frames.is_empty() else {
    fail("restricted: LXF ARGB track has no frames")
  }
  let info : Json = {
    "format": "lxf",
    "codec": "rawvideo",
    "width": width,
    "height": height,
    "pixel_format": "argb",
    "frame_count": frames.length(),
    "frame_rate_num": demux.video_tb_den,
    "frame_rate_den": demux.video_tb_num,
  }
  (info, frames)
}
