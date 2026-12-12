// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_anlms.c, which also holds anlmf.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_anlms(name : String, options : String) -> PcmEdit raise {
  let filter = name
  let mut order = 256
  let mut mu = 0.75
  let mut eps = 1.0
  let mut leakage = 0.0
  let mut output : @avfilter.AudioNLMSOutput = Output
  for
    pair in pcm_effect_options(filter, options, [
      "order", "mu", "eps", "leakage", "out_mode", "precision",
    ]) {
    let (key, value) = pair
    match key {
      "order" => order = pcm_filter_int(filter, key, value, 1, 32767)
      "mu" => mu = pcm_filter_number(filter, key, value, 0.0, 2.0)
      "eps" => eps = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "leakage" => leakage = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "out_mode" =>
        output = match value {
          "i" => Input
          "d" => Desired
          "o" => Output
          "n" => Noise
          "e" => Error
          _ => fail("decode-audio: unsupported \{filter} out_mode \{value}")
        }
      // The n9.0.3 reference runs the filter in single precision whatever
      // this says, so the value is only checked here.
      "precision" =>
        if value != "auto" && value != "float" && value != "double" {
          fail("decode-audio: unsupported \{filter} precision \{value}")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ANLMS(order~, mu~, eps~, leakage~, output~, fourth=name == "anlmf")
}

///|
fn pcm_parse_aap(options : String) -> PcmEdit raise {
  let filter = "aap"
  let mut order = 16
  let mut projection = 2
  let mut mu = 0.0001
  let mut delta = 0.001
  let mut output : @avfilter.AudioNLMSOutput = Output
  let mut precision = "auto"
  for
    pair in pcm_effect_options(filter, options, [
      "order", "projection", "mu", "delta", "out_mode", "precision",
    ]) {
    let (key, value) = pair
    match key {
      "order" => order = pcm_filter_int(filter, key, value, 1, 32767)
      "projection" => projection = pcm_filter_int(filter, key, value, 1, 256)
      "mu" => mu = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "delta" => delta = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "out_mode" =>
        output = match value {
          "i" => Input
          "d" => Desired
          "o" => Output
          "n" => Noise
          "e" => Error
          _ => fail("decode-audio: unsupported \{filter} out_mode \{value}")
        }
      "precision" => {
        guard value == "auto" || value == "float" || value == "double" else {
          fail("decode-audio: unsupported \{filter} precision \{value}")
        }
        precision = value
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  let picked : @avfilter.AudioBiquadPrecision? = match precision {
    "float" => Some(Float)
    "double" => Some(Double)
    _ => None
  }
  AAP(order~, projection~, mu~, delta~, output~, precision=picked)
}

///|
fn pcm_parse_arls(options : String) -> PcmEdit raise {
  let filter = "arls"
  let mut order = 16
  let mut lambda = 1.0
  let mut delta = 2.0
  let mut output : @avfilter.AudioNLMSOutput = Output
  let mut precision = "auto"
  for
    pair in pcm_effect_options(filter, options, [
      "order", "lambda", "delta", "out_mode", "precision",
    ]) {
    let (key, value) = pair
    match key {
      "order" => order = pcm_filter_int(filter, key, value, 1, 32767)
      "lambda" => lambda = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "delta" => delta = pcm_filter_number(filter, key, value, 0.0, 32767.0)
      "out_mode" =>
        output = match value {
          "i" => Input
          "d" => Desired
          "o" => Output
          "n" => Noise
          "e" => Error
          _ => fail("decode-audio: unsupported \{filter} out_mode \{value}")
        }
      "precision" => {
        guard value == "auto" || value == "float" || value == "double" else {
          fail("decode-audio: unsupported \{filter} precision \{value}")
        }
        precision = value
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  let picked : @avfilter.AudioBiquadPrecision? = match precision {
    "float" => Some(Float)
    "double" => Some(Double)
    _ => None
  }
  ARLS(order~, lambda~, delta~, output~, precision=picked)
}
