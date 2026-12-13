// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_acrossover.c.
// Copyright (c) 2018 Paul B Mahol <onemda@gmail.com>.
// MoonBit CLI adaptation by the project contributors, 2026-12-13.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_is_space(char : UInt16) -> Bool {
  char == ' ' ||
  char == '\t' ||
  char == '\n' ||
  char == '\r' ||
  char.to_uint() == 0x0bU ||
  char.to_uint() == 0x0cU
}

///|
/// `text` without its leading whitespace.
fn pcm_trim_start(text : String) -> String {
  let mut start = 0
  while start < text.length() && pcm_is_space(text[start]) {
    start += 1
  }
  text[start:].to_owned()
}

///|
/// The number `sscanf("%f")` reads at the start of `text`, with the text
/// that follows it: the longest prefix that parses, after leading
/// spaces. `None` when none does.
fn pcm_leading_float(text : String) -> (Double, String)? {
  let trimmed = pcm_trim_start(text)
  let mut end = trimmed.length()
  while end > 0 {
    let parsed = try {
      Ok(@string.parse_double(trimmed[:end].to_owned()))
    } catch {
      e => Err(e)
    }
    match parsed {
      Ok(value) => return Some((value, trimmed[end:].to_owned()))
      Err(_) => end -= 1
    }
  }
  None
}

///|
/// The tokens `av_strtok` yields for the separators space and pipe:
/// runs of separators are skipped, so no token is empty.
fn pcm_split_tokens(text : String) -> Array[String] {
  let tokens = []
  let mut token = ""
  for char in text {
    if char == ' ' || char == '|' {
      if token != "" {
        tokens.push(token)
        token = ""
      }
    } else {
      token = token + char.to_string()
    }
  }
  if token != "" {
    tokens.push(token)
  }
  tokens
}

///|
/// `acrossover` options. Upstream reads the first 16 splits and 17
/// gains and ignores the rest; bands without a given gain stay at 1.
fn pcm_parse_acrossover(options : String) -> PcmEdit raise {
  let mut split = "500"
  let mut order = 1
  let mut level = 1.0
  let mut gain = "1.f"
  let mut precision : @avfilter.AudioBiquadPrecision? = None
  for pair in pcm_effect_options(
    "acrossover",
    options,
    ["split", "order", "level", "gain", "precision"],
  ) {
    let (key, value) = pair
    match key {
      "split" => split = value
      "order" =>
        order = match value {
          "2nd" => 0
          "4th" => 1
          "6th" => 2
          "8th" => 3
          "10th" => 4
          "12th" => 5
          "14th" => 6
          "16th" => 7
          "18th" => 8
          "20th" => 9
          _ => pcm_filter_int("acrossover", key, value, 0, 9)
        }
      "level" => level = pcm_filter_number("acrossover", key, value, 0.0, 1.0)
      "gain" => gain = value
      "precision" =>
        precision = match value {
          "auto" | "0" => None
          "float" | "1" => Some(@avfilter.AudioBiquadPrecision::Float)
          "double" | "2" => Some(@avfilter.AudioBiquadPrecision::Double)
          _ => fail("decode-audio: acrossover precision expects auto, float or double")
        }
      _ => fail("decode-audio: unsupported acrossover option \{key}")
    }
  }
  let splits = []
  for arg in pcm_split_tokens(split) {
    if splits.length() == 16 {
      break
    }
    let value = match pcm_leading_float(arg) {
      Some((value, _)) => value
      None =>
        fail(
          "decode-audio: acrossover: Invalid syntax for frequency[\{splits.length()}].",
        )
    }
    guard value > 0.0 && value.is_finite() else {
      fail(
        "decode-audio: acrossover: Frequency \{value} must be a positive finite number.",
      )
    }
    if splits.length() > 0 && value <= splits[splits.length() - 1] {
      fail(
        "decode-audio: acrossover: Frequency \{value} must be in increasing order.",
      )
    }
    splits.push(Float::from_double(value).to_double())
  }
  let gains = []
  for arg in pcm_split_tokens(gain) {
    if gains.length() == 17 {
      break
    }
    let (value, rest) = match pcm_leading_float(arg) {
      Some(found) => found
      None => fail("decode-audio: acrossover: Invalid syntax for gain[\{gains.length()}].")
    }
    let gain = if pcm_trim_start(rest).has_prefix("dB") {
      // `expf` of the decibel scale: `expf` takes a float, so the
      // argument is narrowed first.
      Float::from_double(
        @avu.av_exp(Float::from_double(value * 2.302585092994046 / 20.0).to_double()),
      )
    } else {
      Float::from_double(value)
    }
    guard gain.to_double().is_finite() else {
      fail("decode-audio: acrossover: Gain \{value} must be finite.")
    }
    gains.push(gain)
  }
  // The bands beyond the given gains keep a gain of 1, and gains
  // without a band are dropped.
  let bands = splits.length() + 1
  let gains = Array::makei(bands, i =>
    match gains.get(i) {
      Some(gain) => gain
      None => Float::from_double(1.0)
    })
  ACrossover({
    splits,
    order,
    level_in: Float::from_double(level),
    gains,
    precision,
  })
}
