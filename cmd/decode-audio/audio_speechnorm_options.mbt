// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_speechnorm.c.
// Copyright (c) 2020 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `speechnorm`: the parts after `peak`, `expansion`, `compression`,
/// `threshold`, `raise`, `fall`, `invert`, `link` and `rms`.
priv struct PcmSpeechNorm {
  peak : Double
  expansion : Double
  compression : Double
  threshold : Double
  raise_amount : Double
  fall : Double
  invert : Bool
  link : Bool
  rms : Double
}

///|
fn pcm_parse_speechnorm(options : String) -> PcmEdit raise {
  let filter = "speechnorm"
  let keys = [
    "peak", "expansion", "compression", "threshold", "raise_amount", "fall", "invert", "link",
    "rms",
  ]
  let values = [0.95, 2.0, 2.0, 0.0, 0.001, 0.001, 0.0]
  let mut invert = false
  let mut link = false
  let mut rms = 0.0
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "peak" | "p" => values[0] = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "expansion" | "e" => values[1] = pcm_filter_number(filter, key, value, 1.0, 50.0)
      "compression" | "c" =>
        values[2] = pcm_filter_number(filter, key, value, 1.0, 50.0)
      "threshold" | "t" => values[3] = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "raise_amount" | "r" => values[4] = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "fall" | "f" => values[5] = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "invert" | "i" => invert = pcm_effect_flag(filter, key, value)
      "link" | "l" => link = pcm_effect_flag(filter, key, value)
      "rms" | "m" => rms = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "channels" | "h" => {
        guard value == "all" else {
          fail("decode-audio: speechnorm only supports channels=all")
        }
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  SpeechNorm({
    peak: values[0],
    expansion: values[1],
    compression: values[2],
    threshold: values[3],
    raise_amount: values[4],
    fall: values[5],
    invert,
    link,
    rms,
  })
}
