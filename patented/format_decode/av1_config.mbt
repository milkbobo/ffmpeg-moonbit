// AV1 configuration record reading moved from libavformat on 2026-12-09.
// Field layout based on FFmpeg n9.0.3 libavformat/av1.c.
// Copyright (c) 2018 James Almer <jamrial@gmail.com>.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// AV1 `av1C` record: profile, level, bit depth and chroma format.
pub fn av1c_parse(extra : Bytes) -> (Int32, Int32, Int32, Int32)? {
  if extra.length() < 4 {
    return None
  }
  if (extra[0].to_int() & 0x80) == 0 {
    return None
  }
  let profile = extra[1].to_int() >> 5
  let level = extra[1].to_int() & 0x1F
  let high_bitdepth = (extra[2].to_int() >> 6) & 1
  let twelve_bit = (extra[2].to_int() >> 5) & 1
  let monochrome = (extra[2].to_int() >> 4) & 1
  let sx = (extra[2].to_int() >> 3) & 1
  let sy = (extra[2].to_int() >> 2) & 1
  let depth = if high_bitdepth != 0 {
    if twelve_bit != 0 {
      12
    } else {
      10
    }
  } else {
    8
  }
  let chroma = if monochrome != 0 {
    0
  } else if sx != 0 && sy != 0 {
    1
  } else if sx != 0 {
    2
  } else {
    3
  }
  Some((profile, level, depth, chroma))
}
