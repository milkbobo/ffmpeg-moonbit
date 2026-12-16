// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/aeval.c.
// Copyright (c) 2011 Stefano Sabatini
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_aeval(options : String) -> PcmEdit raise {
  let filter = "aeval"
  let mut exprs = ""
  let mut channel_layout = ""
  let keys = ["exprs", "channel_layout"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "exprs" => exprs = value
      "channel_layout" | "c" => channel_layout = value
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  guard exprs != "" else {
    fail("decode-audio: aeval requires exprs")
  }
  Aeval(exprs~, channel_layout~)
}
