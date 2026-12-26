///|
/// Concatenated-frame wrappers for the animation encoders. These keep the
/// Wasm/CLI surface byte-oriented: frames arrive as one concatenated raw
/// buffer and delays as comma-separated text.

///|
/// Bytes per pixel for the PNG/APNG encoder's pixel formats.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn apng_pixel_bytes(pixel_format : String) -> Int32 raise {
  match pixel_format {
    "gray" => 1
    "gray16be" | "ya8" => 2
    "rgb24" => 3
    "rgb48be" => 6
    "ya16be" | "rgba" => 4
    "rgba64be" => 8
    _ => fail("restricted: unsupported PNG/APNG encoder pixel format \{pixel_format}")
  }
}

///|
/// Split a concatenated raw frame stream into full-canvas frames.
fn animation_split_frames(data : Bytes, frame_bytes : Int32) -> Array[Bytes] raise {
  guard frame_bytes > 0 else { fail("restricted: frame size must be positive") }
  guard data.length() > 0 && data.length() % frame_bytes == 0 else {
    fail("restricted: raw frame stream is not a whole number of frames")
  }
  let frames : Array[Bytes] = []
  let count = data.length() / frame_bytes
  for i in 0..<count {
    frames.push(data[i * frame_bytes:(i + 1) * frame_bytes].to_owned())
  }
  frames
}

///|
/// Parse a comma-separated `num/den` delay list.
fn animation_parse_delays(delays : String) -> Array[(Int32, Int32)] raise {
  let parsed : Array[(Int32, Int32)] = []
  for part in delays.split(",").filter(part => !part.is_empty()) {
    let fields = part.split("/").collect()
    match fields {
      [num, den] => parsed.push((@string.parse_int(num), @string.parse_int(den)))
      _ => fail("restricted: APNG delay must be num/den")
    }
  }
  parsed
}

///|
/// Encode concatenated full-canvas frames as APNG. `delays` is a
/// comma-separated list of `num/den` seconds, one per frame. `loop_count` is
/// 0 for infinite or the total number of plays.
pub fn encode_apng_concat(
  data : Bytes,
  pixel_format : String,
  width : Int32,
  height : Int32,
  loop_count : Int32,
  delays : String,
) -> Bytes raise {
  let bpp = apng_pixel_bytes(pixel_format)
  guard width > 0 && height > 0 else { fail("restricted: invalid APNG dimensions") }
  let frames = animation_split_frames(data, width * height * bpp)
  let parsed = animation_parse_delays(delays)
  guard parsed.length() == frames.length() else {
    fail("restricted: APNG delay count differs from frame count")
  }
  encode_apng(width, height, pixel_format, frames, parsed, loop_count)
}

///|
/// Encode concatenated RGBA full-canvas frames as GIF. `delays` is a
/// comma-separated list of frame durations in hundredths of a second.
pub fn encode_gif_concat(
  data : Bytes,
  width : Int32,
  height : Int32,
  loop_count : Int32,
  delays : String,
) -> Bytes raise {
  guard width > 0 && height > 0 else { fail("restricted: invalid GIF dimensions") }
  let frames = animation_split_frames(data, width * height * 4)
  let parsed : Array[Int32] = []
  for part in delays.split(",").filter(part => !part.is_empty()) {
    parsed.push(@string.parse_int(part))
  }
  guard parsed.length() == frames.length() else {
    fail("restricted: GIF delay count differs from frame count")
  }
  encode_gif(width, height, frames, parsed, loop_count)
}
