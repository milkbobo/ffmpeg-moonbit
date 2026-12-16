// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_superequalizer.c.
// Copyright (c) 2002 Naoki Shibata
// Copyright (c) 2017 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_superequalizer(options : String) -> PcmEdit raise {
  let filter = "superequalizer"
  let gains = Array::make(18, Float::from_double(1.0))
  let keys : Array[String] = [
    "1b", "2b", "3b", "4b", "5b", "6b", "7b", "8b", "9b", "10b", "11b",
    "12b", "13b", "14b", "15b", "16b", "17b", "18b",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match keys.search(key) {
      Some(index) =>
        gains[index] = Float::from_double(
          pcm_filter_float(filter, key, value, 0.0, 20.0),
        )
      None => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  SuperEqualizer(gains~)
}
