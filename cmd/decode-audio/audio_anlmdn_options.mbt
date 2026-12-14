// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_anlmdn.c.
// Copyright (c) 2019 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_anlmdn(options : String) -> PcmEdit raise {
  let filter = "anlmdn"
  let mut strength = 0.00001
  let mut patch = 2000L
  let mut research = 6000L
  let mut output : @avfilter.AnlmdnOutput = Output
  let mut smooth = 11.0
  let keys = ["strength", "patch", "research", "output", "smooth"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "strength" | "s" =>
        strength = pcm_filter_number(filter, key, value, 0.00001, 10000.0)
      "patch" | "p" => patch = pcm_duration(filter, key, value, 1000L, 100000L)
      "research" | "r" =>
        research = pcm_duration(filter, key, value, 2000L, 300000L)
      "output" | "o" =>
        output = match value {
          "i" => Input
          "o" => Output
          "n" => Noise
          _ =>
            match pcm_filter_int(filter, key, value, 0, 2) {
              0 => Input
              1 => Output
              _ => Noise
            }
        }
      "smooth" | "m" => smooth = pcm_filter_number(filter, key, value, 1.0, 1000.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ANlmdn(strength~, patch~, research~, smooth~, output~)
}

///|
fn pcm_duration(
  filter : String,
  key : String,
  value : String,
  min : Int64,
  max : Int64,
) -> Int64 raise {
  let micros = match pcm_edit_seconds(value) {
    Microseconds(time) => time
    _ => fail("decode-audio: \{filter} \{key} expects a duration")
  }
  guard micros >= min && micros <= max else {
    fail("decode-audio: \{filter} \{key} must be between \{min} and \{max} microseconds")
  }
  micros
}
