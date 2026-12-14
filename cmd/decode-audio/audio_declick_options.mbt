// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adeclick.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_adeclick(name : String, options : String) -> PcmEdit raise {
  let filter = name
  let declip = name == "adeclip"
  let mut window = 55.0
  let mut overlap = 75.0
  // adeclip's autoregression order and threshold start higher.
  let mut ar = if declip { 8.0 } else { 2.0 }
  let mut threshold = if declip { 10.0 } else { 2.0 }
  let mut burst = 2.0
  let mut histogram = 1000
  let mut overlap_mode : @avfilter.DeclickOverlap = Add
  let keys : Array[String] = if declip {
    ["window", "overlap", "arorder", "threshold", "hsize", "method"]
  } else {
    ["window", "overlap", "arorder", "threshold", "burst", "method"]
  }
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "window" | "w" =>
        window = pcm_filter_number(filter, key, value, 10.0, 100.0)
      "overlap" | "o" =>
        overlap = pcm_filter_number(filter, key, value, 50.0, 95.0)
      "arorder" | "a" =>
        ar = pcm_filter_number(filter, key, value, 0.0, 25.0)
      "threshold" | "t" =>
        threshold = pcm_filter_number(filter, key, value, 1.0, 100.0)
      "burst" | "b" => {
        guard !declip else { fail("decode-audio: unsupported \{filter} option \{key}") }
        burst = pcm_filter_number(filter, key, value, 0.0, 10.0)
      }
      "hsize" | "n" => {
        guard declip else { fail("decode-audio: unsupported \{filter} option \{key}") }
        histogram = pcm_filter_int(filter, key, value, 100, 9999)
      }
      "method" | "m" =>
        overlap_mode = match value {
          "add" | "a" | "0" => Add
          "save" | "s" | "1" => Save
          _ => fail("decode-audio: unsupported \{filter} method \{value}")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ADeclick(
    declip~,
    window~,
    overlap~,
    ar~,
    threshold~,
    burst~,
    histogram~,
    overlap_mode~,
  )
}
