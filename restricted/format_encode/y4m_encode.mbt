// Moved to the restricted format_encode package on 2026-12-08.

///|
/// The bytes of a Y4M stream (`yuv4_write_header` and `yuv4_write_packet`):
/// the header, then `FRAME` and the planar data of each picture. `frames`
/// holds the pictures of `width` x `height` pixels in `pix_fmt`. The frame
/// rate and the pixel aspect are `num:den`; an aspect of `0:0` is unknown.
/// `chroma_location` picks the chroma position of `yuv420p` (`""` is center,
/// `"left"`, `"topleft"`); the stream is progressive. `color_range` is
/// `"full"`, `"limited"` or unknown.
///
/// Copyright (c) 2001, 2002, 2003 Fabrice Bellard
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn av_y4m_write(
  width : Int32,
  height : Int32,
  pix_fmt : String,
  frames : Array[Bytes],
  frame_rate_num~ : Int32 = 25,
  frame_rate_den~ : Int32 = 1,
  aspect_num~ : Int32 = 0,
  aspect_den~ : Int32 = 0,
  chroma_location~ : String = "",
  color_range~ : String = "",
) -> Result[Bytes, String] {
  let (token, _) = match y4m_colorspace(pix_fmt, chroma_location) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  // `XCOLORRANGE=`: `"full"` or `"limited"`, nothing for unknown
  let range = match color_range {
    "full" => " XCOLORRANGE=FULL"
    "limited" => " XCOLORRANGE=LIMITED"
    _ => ""
  }
  let (raten, rated) = y4m_reduce(frame_rate_num, frame_rate_den)
  let out : Array[Byte] = []
  for b in utf8_from_string(
    "YUV4MPEG2 W\{width} H\{height} F\{raten}:\{rated} Ip A\{aspect_num}:\{aspect_den}\{token}\{range}\n",
  ) {
    out.push(b)
  }
  for frame in frames {
    for b in b"FRAME\n" {
      out.push(b)
    }
    for b in frame {
      out.push(b)
    }
  }
  Ok(Bytes::from_array(out))
}
