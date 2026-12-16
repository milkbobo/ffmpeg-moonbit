// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_dialoguenhance.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_dialoguenhance(options : String) -> PcmEdit raise {
  let filter = "dialoguenhance"
  let mut original = 1.0
  let mut enhance = 1.0
  let mut voice = 2.0
  let keys = ["original", "enhance", "voice"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "original" =>
        original = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "enhance" => enhance = pcm_filter_number(filter, key, value, 0.0, 3.0)
      "voice" => voice = pcm_filter_number(filter, key, value, 2.0, 32.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  DialogueEnhance(original~, enhance~, voice~)
}
