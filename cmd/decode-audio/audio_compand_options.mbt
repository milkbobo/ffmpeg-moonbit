// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_compand.c.
// Copyright (c) 2007-2010 Rob Sykes, 2012-2013 Andrew Kelly.
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// A number as C's `strtod` reads it, including the infinities the
/// documentation uses for the outer points.
fn pcm_parse_extended_number(filter : String, key : String, text : String) -> Double raise {
  match text.to_lower() {
    "inf" | "+inf" | "infinity" | "+infinity" => return 1.0 / 0.0
    "-inf" | "-infinity" => return -1.0 / 0.0
    "nan" => return 0.0 / 0.0
    _ => ()
  }
  pcm_filter_number(filter, key, text, -1.7976931348623157e308, 1.7976931348623157e308)
}

///|
fn pcm_parse_compand(options : String) -> PcmEdit raise {
  let mut attacks = "0"
  let mut decays = "0.8"
  let mut points = "-70/-70|-60/-20|1/0"
  let mut soft_knee = 0.01
  let mut gain = 0.0
  let mut volume = 0.0
  let mut delay = 0.0
  for
    pair in pcm_effect_options("compand", options, [
      "attacks", "decays", "points", "soft-knee", "gain", "volume", "delay",
    ]) {
    let (key, value) = pair
    match key {
      "attacks" => attacks = value
      "decays" => decays = value
      "points" => points = value
      "soft-knee" => soft_knee = pcm_filter_number("compand", key, value, 0.01, 900.0)
      "gain" => gain = pcm_filter_number("compand", key, value, -900.0, 900.0)
      "volume" => volume = pcm_filter_number("compand", key, value, -900.0, 0.0)
      "delay" => delay = pcm_filter_number("compand", key, value, 0.0, 20.0)
      _ => fail("decode-audio: unsupported compand option \{key}")
    }
  }
  // FFmpeg's tokenizer splits on spaces and bars and skips empty items.
  let items = fn(list : String) -> Array[String] {
    let found = []
    let mut current = ""
    for char in list {
      if char == ' ' || char == '|' {
        if current != "" {
          found.push(current)
          current = ""
        }
      } else {
        current += char.to_string()
      }
    }
    if current != "" {
      found.push(current)
    }
    found
  }
  let times = fn(list : String, key : String) -> Array[Double] raise {
    items(list).map(item => pcm_parse_extended_number("compand", key, item))
  }
  let attack_values = times(attacks, "attacks")
  let decay_values = times(decays, "decays")
  guard attack_values.length() == decay_values.length() else {
    fail(
      "decode-audio: compand needs as many attacks (\{attack_values.length()}) as decays (\{decay_values.length()})",
    )
  }
  let curve = []
  for item in items(points) {
    let halves = item.split("/").map(item => item.to_owned()).collect()
    guard halves.length() == 2 else {
      fail("decode-audio: invalid compand point \{item}")
    }
    curve.push((
      pcm_parse_extended_number("compand", "points", halves[0]),
      pcm_parse_extended_number("compand", "points", halves[1]),
    ))
  }
  Compand(
    attack_values,
    decay_values,
    curve,
    soft_knee~,
    gain~,
    volume~,
    delay~,
  )
}
