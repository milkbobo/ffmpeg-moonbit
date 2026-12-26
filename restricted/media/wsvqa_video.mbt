///|
/// Westwood Studios VQA video track wiring for the restricted package:
/// demuxes `VQFR` packets with the restricted VQA demuxer and decodes the
/// PAL8 v1/v2 or 15-bit hicolor (typically VQA3) video stream with the
/// restricted VqaDecoder to packed RGB24.

///|
/// Decode every video frame of a Westwood Studios VQA file whose video
/// stream is paletted VQA v1/v2 or 15-bit hicolor (RGB555LE codebook).
/// Returns the summary (`format`, `codec`, `width`, `height`,
/// `pixel_format`, `frame_count`) and packed RGB24 frames. VQA3 with a
/// color palette is rejected explicitly.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn wsvqa_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let demux = require(@format_decode.av_wsvqa_open(data))
  guard demux.streams.length() > 0 else {
    fail("restricted: VQA file has no streams")
  }
  let st = demux.streams[0]
  guard st.codec == "ws_vqa" else {
    fail("restricted: unsupported VQA video codec \{st.codec}")
  }
  let width = st.width
  let height = st.height
  guard width > 0 && height > 0 else {
    fail("restricted: VQA video stream has invalid dimensions")
  }
  let decoder = require(@legacy.VqaDecoder::new(st.extradata))
  let frames : Array[Bytes] = []
  for p in demux.packets {
    if p.stream_index != 0 {
      continue
    }
    for frame in decoder.decode(p.data) {
      guard frame.width == width && frame.height == height else {
        fail("restricted: VQA stream changes dimensions")
      }
      frames.push(frame.data)
    }
  }
  guard decoder.error_count() == 0 else {
    fail(
      "restricted: VQA video decoding produced \{decoder.error_count()} errors",
    )
  }
  guard !frames.is_empty() else {
    fail("restricted: VQA video stream has no decoded frames")
  }
  let info : Json = {
    "format": "vqa",
    "codec": "ws_vqa",
    "width": width,
    "height": height,
    "pixel_format": "rgb24",
    "frame_count": frames.length(),
  }
  (info, frames)
}
