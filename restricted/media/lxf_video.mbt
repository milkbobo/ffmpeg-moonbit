///|
/// Leitch / Harris LXF (VR native stream) video track wiring for the
/// restricted package: demuxes LXF video packets and decodes the DV video
/// track (`dvvideo`, tags 4/5/6) with the restricted DV/DVCPRO decoder.

///|
/// Decode every video frame of a Leitch/Harris LXF container whose video
/// track is DV (`dvvideo`, tags 4/5/6). Returns the summary (`format`,
/// `codec`, `width`, `height`, `pixel_format`, `frame_count`) and packed
/// planar decoded frames (yuv411p, yuv420p or yuv422p matching the DV
/// profile). Other LXF video codecs (MJPEG, MPEG-1/2, rawvideo) and files
/// without video packets are rejected.
pub fn lxf_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let demux = require(@format_decode.av_lxf_open(data))
  guard demux.video_codec != "" else {
    fail("restricted: LXF file has an unsupported video codec tag")
  }
  guard demux.video_codec == "dvvideo" else {
    fail("restricted: unsupported LXF video codec \{demux.video_codec}")
  }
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
}
