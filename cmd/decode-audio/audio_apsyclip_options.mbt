// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_apsyclip.c.
// Copyright (c) 2014 - 2021 Jason Jang
// Copyright (c) 2021 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_apsyclip(options : String) -> PcmEdit raise {
  let filter = "apsyclip"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut clip = 1.0
  let mut diff_only = false
  let mut adaptive = 0.5
  let mut iterations = 10
  let mut auto_level = false
  let keys = [
    "level_in", "level_out", "clip", "diff", "adaptive", "iterations", "level",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" =>
        level_in = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "level_out" =>
        level_out = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "clip" => clip = pcm_filter_number(filter, key, value, 0.015625, 1.0)
      "diff" => diff_only = pcm_parse_bool(filter, value)
      "adaptive" =>
        adaptive = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "iterations" => iterations = pcm_filter_int(filter, key, value, 1, 20)
      "level" => auto_level = pcm_parse_bool(filter, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ApsyClip(
    level_in~,
    level_out~,
    clip~,
    diff_only~,
    adaptive~,
    iterations~,
    auto_level~,
  )
}
