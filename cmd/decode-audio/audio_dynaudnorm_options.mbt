// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_dynaudnorm.c.
// Copyright (c) 2015 LoRd_MuldeR <mulder2@gmx.de>. Some rights reserved.
// Copyright (c) 2020 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct PcmDynaudnorm {
  frame_length : Int
  gaussian_size : Int
  peak : Double
  max_gain : Double
  target_rms : Double
  coupling : Bool
  dc_correction : Bool
  alt_boundary : Bool
  compress : Double
  threshold : Double
  overlap : Double
}

///|
fn pcm_parse_dynaudnorm(options : String) -> PcmEdit raise {
  let filter = "dynaudnorm"
  let keys = [
    "framelen", "gausssize", "peak", "maxgain", "targetrms", "coupling",
    "correctdc", "altboundary", "compress", "threshold", "overlap",
  ]
  let mut frame_length = 500
  let mut gaussian_size = 31
  let mut peak = 0.95
  let mut max_gain = 10.0
  let mut target_rms = 0.0
  let mut coupling = true
  let mut dc_correction = false
  let mut alt_boundary = false
  let mut compress = 0.0
  let mut threshold = 0.0
  let mut overlap = 0.0
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "framelen" | "f" =>
        frame_length = pcm_filter_integer(filter, key, value, 10, 8000)
      "gausssize" | "g" =>
        gaussian_size = pcm_filter_integer(filter, key, value, 3, 301)
      "peak" | "p" => peak = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "maxgain" | "m" =>
        max_gain = pcm_filter_number(filter, key, value, 1.0, 100.0)
      "targetrms" | "r" =>
        target_rms = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "coupling" | "n" => coupling = pcm_effect_flag(filter, key, value)
      "correctdc" | "c" => dc_correction = pcm_effect_flag(filter, key, value)
      "altboundary" | "b" => alt_boundary = pcm_effect_flag(filter, key, value)
      "compress" | "s" =>
        compress = pcm_filter_number(filter, key, value, 0.0, 30.0)
      "threshold" | "t" =>
        threshold = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "overlap" | "o" =>
        overlap = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "channels" | "h" => {
        guard value == "all" else {
          fail("decode-audio: dynaudnorm only supports channels=all")
        }
      }
      "curve" | "v" =>
        fail("decode-audio: dynaudnorm curve is not supported")
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  Dynaudnorm({
    frame_length,
    gaussian_size,
    peak,
    max_gain,
    target_rms,
    coupling,
    dc_correction,
    alt_boundary,
    compress,
    threshold,
    overlap,
  })
}

///|
fn pcm_filter_integer(
  filter : String,
  key : String,
  text : String,
  min : Int,
  max : Int,
) -> Int raise {
  let value = @string.parse_int(text) catch {
    _ => fail("decode-audio: \{filter} \{key} expects an integer, got \{text}")
  }
  guard value >= min && value <= max else {
    fail("decode-audio: \{filter} \{key} must be between \{min} and \{max}")
  }
  value
}
