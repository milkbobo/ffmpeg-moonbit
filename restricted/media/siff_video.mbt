///|
/// Beam Software SIFF VBV1 video track wiring for the restricted package:
/// parses the SIFF container with the restricted demuxer and decodes each
/// video packet with the restricted VB (Beam Software VB) decoder to packed
/// RGB24 frames.

///|
/// Decode every video frame of a Beam Software SIFF VBV1 file. Returns the
/// summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and packed RGB24 frames. Sound-only SIFF files are rejected.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn siff_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let demux = require(@format_decode.av_siff_open(data))
  guard !demux.is_sound_only else {
    fail("restricted: SIFF file has no video stream")
  }
  guard demux.streams.length() > 0 else {
    fail("restricted: SIFF file has no streams")
  }
  let st = demux.streams[0]
  guard st.codec == "vb" else {
    fail("restricted: unsupported SIFF video codec \{st.codec}")
  }
  let width = st.width
  let height = st.height
  guard width > 0 && height > 0 else {
    fail("restricted: SIFF video stream has invalid dimensions")
  }
  let decoder = @legacy.VbDecoder::new(width, height)
  let frames : Array[Bytes] = []
  for p in demux.packets {
    if p.stream_index != 0 {
      continue
    }
    for frame in decoder.decode(p.data) {
      guard frame.width == width && frame.height == height else {
        fail("restricted: SIFF stream changes dimensions")
      }
      frames.push(frame.data)
    }
  }
  guard decoder.error_count() == 0 else {
    fail(
      "restricted: SIFF VB decoding produced \{decoder.error_count()} errors",
    )
  }
  guard !frames.is_empty() else {
    fail("restricted: SIFF video stream has no decoded frames")
  }
  let info : Json = {
    "format": "siff",
    "codec": "vb",
    "width": width,
    "height": height,
    "pixel_format": "rgb24",
    "frame_count": frames.length(),
  }
  (info, frames)
}
