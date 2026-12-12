// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_amultiply.c and af_axcorrelate.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_amultiply(name : String, options : String) -> PcmEdit raise {
  guard options == "" else {
    fail("decode-audio: \{name} takes no options")
  }
  AMultiply
}

///|
fn pcm_parse_axcorrelate(options : String) -> PcmEdit raise {
  let filter = "axcorrelate"
  let mut size = 256
  let mut algo : @avfilter.AudioXCorrelateAlgo = Best
  for pair in pcm_effect_options(filter, options, ["size", "algo"]) {
    let (key, value) = pair
    match key {
      "size" =>
        size = pcm_filter_int(filter, key, value, 2, 131072)
      "algo" =>
        algo = match value {
          "slow" => Slow
          "fast" => Fast
          "best" => Best
          "0" => Slow
          "1" => Fast
          "2" => Best
          _ => fail("decode-audio: unsupported \{filter} algo \{value}")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AXCorrelate(size~, algo~)
}
