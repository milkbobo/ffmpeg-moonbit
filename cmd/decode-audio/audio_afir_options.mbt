// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afir.c.
// Copyright (c) 2017 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR THE PURPOSE.

///|
fn pcm_parse_afir(options : String) -> PcmEdit raise {
  let filter = "afir"
  let mut dry_gain = 1.0
  let mut wet_gain = 1.0
  let mut length = 1.0
  let mut ir_norm = 1.0
  let mut ir_link = true
  let mut ir_gain = 1.0
  let mut ir_format : @avfilter.AFirFormat = AFirInput
  let mut max_ir_len = 30.0
  let mut minp = 8192
  let mut maxp = 8192
  let mut precision : @avfilter.AudioBiquadPrecision? = None
  let keys = [
    "dry", "wet", "length", "gtype", "irnorm", "irlink", "irgain", "irfmt", "maxir",
    "response", "channel", "size", "rate", "minp", "maxp", "nbirs", "ir", "precision",
    "irload",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "dry" => dry_gain = pcm_filter_float(filter, key, value, 0.0, 10.0)
      "wet" => wet_gain = pcm_filter_float(filter, key, value, 0.0, 10.0)
      "length" => length = pcm_filter_float(filter, key, value, 0.0, 1.0)
      // `gtype` is deprecated upstream and does nothing.
      "gtype" => ignore(pcm_filter_int(filter, key, value, -1, 4))
      "irnorm" => ir_norm = pcm_filter_float(filter, key, value, -1.0, 2.0)
      "irlink" => ir_link = pcm_parse_bool(filter, value)
      "irgain" => ir_gain = pcm_filter_float(filter, key, value, 0.0, 1.0)
      "irfmt" =>
        ir_format = match value {
          "mono" | "0" => AFirMono
          "input" | "1" => AFirInput
          _ => fail("decode-audio: unsupported \{filter} irfmt \{value}")
        }
      "maxir" => max_ir_len = pcm_filter_float(filter, key, value, 0.1, 60.0)
      // The video response options are deprecated upstream.
      "response" => ignore(pcm_parse_bool(filter, value))
      "channel" => ignore(pcm_filter_int(filter, key, value, 0, 1024))
      "size" | "rate" => {
        guard value != "" else {
          fail("decode-audio: \{filter} \{key} needs a value")
        }
      }
      "minp" => minp = pcm_filter_int(filter, key, value, 1, 65536)
      "maxp" => maxp = pcm_filter_int(filter, key, value, 8, 65536)
      // One side input carries one impulse response.
      "nbirs" => {
        guard pcm_filter_int(filter, key, value, 1, 32) == 1 else {
          fail("decode-audio: \{filter} supports nbirs=1 only")
        }
      }
      "ir" => {
        guard pcm_filter_int(filter, key, value, 0, 31) == 0 else {
          fail("decode-audio: \{filter} supports ir=0 only")
        }
      }
      "precision" =>
        precision = match value {
          "auto" | "0" => None
          "float" | "1" => Some(Float)
          "double" | "2" => Some(Double)
          _ => fail("decode-audio: unsupported \{filter} precision \{value}")
        }
      "irload" => {
        guard value == "init" ||
          value == "access" ||
          value == "0" ||
          value == "1" else {
          fail("decode-audio: unsupported \{filter} irload \{value}")
        }
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AFir(
    dry_gain~,
    wet_gain~,
    length~,
    ir_norm~,
    ir_link~,
    ir_gain~,
    ir_format~,
    max_ir_len~,
    minp~,
    maxp~,
    precision~,
  )
}
