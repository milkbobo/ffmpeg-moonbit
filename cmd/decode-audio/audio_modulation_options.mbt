// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_tremolo.c and libavfilter/af_vibrato.c.
// Copyright (c) 2015 Kyle Swanson.
// MoonBit CLI adaptation by the project contributors, 2026-12-09.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_modulation(filter : String, options : String) -> PcmEdit raise {
  let mut frequency = 5.0
  let mut depth = 0.5
  for pair in pcm_effect_options(filter, options, ["f", "d"]) {
    let (key, value) = pair
    match key {
      "f" => frequency = pcm_filter_number(filter, key, value, 0.1, 20000.0)
      "d" => depth = pcm_filter_number(filter, key, value, 0.0, 1.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  if filter == "tremolo" {
    Tremolo(frequency, depth)
  } else {
    Vibrato(frequency, depth)
  }
}
