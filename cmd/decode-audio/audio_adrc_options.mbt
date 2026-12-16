// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adrc.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_adrc(options : String) -> PcmEdit raise {
  let filter = "adrc"
  let mut transfer = "p"
  let mut attack = 50.0
  let mut release = 100.0
  let mut channels = 0U
  let keys = ["transfer", "attack", "release", "channels"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "transfer" => transfer = value
      "attack" => attack = pcm_filter_number(filter, key, value, 1.0, 1000.0)
      "release" =>
        release = pcm_filter_number(filter, key, value, 5.0, 2000.0)
      "channels" =>
        if value == "all" {
          channels = 0U
        } else {
          guard @avfilter.av_channel_list_from_string(value) is Some(bits) else {
            fail("decode-audio: unsupported adrc channels \{value}")
          }
          let mut mask = 0U
          for bit in bits {
            mask = mask | (1U << bit)
          }
          channels = mask
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ADrc(transfer~, attack~, release~, channels~)
}
