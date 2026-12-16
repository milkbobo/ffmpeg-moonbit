// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_aspectralstats.c and libavfilter/window_func.h.
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2015 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_aspectralstats_measure(
  filter : String,
  key : String,
  text : String,
) -> UInt64 raise {
  let bits_of = fn(name : String) -> UInt64 raise {
    match name {
      "none" => 0UL
      "all" => 0xffffffffffffffffUL
      "mean" => 1UL << 0
      "variance" => 1UL << 1
      "centroid" => 1UL << 2
      "spread" => 1UL << 3
      "skewness" => 1UL << 4
      "kurtosis" => 1UL << 5
      "entropy" => 1UL << 6
      "flatness" => 1UL << 7
      "crest" => 1UL << 8
      "flux" => 1UL << 9
      "slope" => 1UL << 10
      "decrease" => 1UL << 11
      "rolloff" => 1UL << 12
      _ => fail("decode-audio: unsupported \{filter} \{key} name \{name}")
    }
  }
  let mut value = 0xffffffffffffffffUL
  let mut sign = ""
  let mut name = ""
  let mut first = true
  let term = fn(name : String) -> Unit raise {
    guard name != "" else {
      fail("decode-audio: \{filter} \{key} got an empty flag")
    }
    let bits = bits_of(name)
    if first {
      if sign == "" {
        value = 0UL
      }
      first = false
    }
    if sign == "-" {
      value = value & (bits ^ 0xffffffffffffffffUL)
    } else {
      value = value | bits
    }
  }
  for ch in text {
    if ch == '+' || ch == '-' {
      if !(first && name == "") {
        term(name)
      }
      sign = ch.to_string()
      name = ""
    } else {
      name = name + ch.to_string()
    }
  }
  term(name)
  value
}

///|
fn pcm_parse_aspectralstats(options : String) -> PcmEdit raise {
  let filter = "aspectralstats"
  let mut win_size = 2048
  let mut win_func : @avfilter.WindowFunc = WFUNC_HANNING
  let mut overlap = Float::from_double(0.5)
  let mut measure = 0xffffffffffffffffUL
  let keys = ["win_size", "win_func", "overlap", "measure"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "win_size" => win_size = pcm_filter_int(filter, key, value, 32, 65536)
      "win_func" => win_func = pcm_parse_window_func(filter, key, value)
      "overlap" =>
        overlap = Float::from_double(
          pcm_filter_float(filter, key, value, 0.0, 1.0),
        )
      "measure" => measure = pcm_aspectralstats_measure(filter, key, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AspectralStats(win_size~, win_func~, overlap~, measure~)
}
