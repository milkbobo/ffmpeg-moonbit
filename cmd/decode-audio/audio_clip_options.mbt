// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_dcshift.c and libavfilter/af_asoftclip.c.
// Copyright (c) 2000 Chris Ausbrooks and Fabien COELHO (af_dcshift.c).
// Copyright (c) 2019 The FFmpeg Project (af_asoftclip.c).
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_dcshift(options : String) -> PcmEdit raise {
  let mut shift = 0.0
  let mut limiter_gain = 0.0
  for pair in pcm_effect_options("dcshift", options, ["shift", "limitergain"]) {
    let (key, value) = pair
    match key {
      "shift" => shift = pcm_filter_number("dcshift", key, value, -1.0, 1.0)
      "limitergain" => limiter_gain = pcm_effect_gain(value)
      _ => fail("decode-audio: unsupported dcshift option \{key}")
    }
  }
  DcShift(shift~, limiter_gain~)
}

///|
fn pcm_parse_softclip(options : String) -> PcmEdit raise {
  let mut curve : @avfilter.SoftClipCurve = Tanh
  let mut threshold = 1.0
  let mut output = 1.0
  let mut param = 1.0
  let mut oversample = 1
  for
    pair in pcm_effect_options("asoftclip", options, [
      "type", "threshold", "output", "param", "oversample",
    ]) {
    let (key, value) = pair
    match key {
      "type" =>
        curve = match value {
          "hard" | "-1" => Hard
          "tanh" | "0" => Tanh
          "atan" | "1" => Atan
          "cubic" | "2" => Cubic
          "exp" | "3" => Exponential
          "alg" | "4" => Algebraic
          "quintic" | "5" => Quintic
          "sin" | "6" => Sine
          "erf" | "7" => Erf
          _ => fail("decode-audio: unsupported asoftclip curve \{value}")
        }
      "threshold" =>
        threshold = pcm_filter_number("asoftclip", key, value, 0.000001, 1.0)
      "output" =>
        output = pcm_filter_number("asoftclip", key, value, 0.000001, 16.0)
      "param" => param = pcm_filter_number("asoftclip", key, value, 0.01, 3.0)
      "oversample" => {
        oversample = @string.parse_int(value) catch {
          _ => fail("decode-audio: asoftclip oversample expects an integer")
        }
        guard oversample >= 1 && oversample <= 64 else {
          fail("decode-audio: asoftclip oversample must be between 1 and 64")
        }
      }
      _ => fail("decode-audio: unsupported asoftclip option \{key}")
    }
  }
  SoftClip(curve, threshold~, output~, param~, oversample~)
}
