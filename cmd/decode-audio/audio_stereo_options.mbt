// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_extrastereo.c and libavfilter/af_stereowiden.c.
// Copyright (c) 2015 The FFmpeg Project (af_extrastereo.c).
// Copyright (c) 2012 VLC authors and VideoLAN (af_stereowiden.c).
// Author: Sukrit Sangwan <sukritsangwan@gmail.com> (af_stereowiden.c).
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_extra_stereo(options : String) -> PcmEdit raise {
  let mut multiplier : Float = 2.5
  let mut clip = true
  for pair in pcm_effect_options("extrastereo", options, ["m", "c"]) {
    let (key, value) = pair
    match key {
      "m" =>
        multiplier = Float::from_double(
          pcm_filter_number("extrastereo", key, value, -10.0, 10.0),
        )
      "c" =>
        clip = match value {
          "1" | "true" | "on" | "yes" => true
          "0" | "false" | "off" | "no" => false
          _ => fail("decode-audio: extrastereo c expects 0 or 1")
        }
      _ => fail("decode-audio: unsupported extrastereo option \{key}")
    }
  }
  ExtraStereo(multiplier, clip~)
}

///|
fn pcm_parse_stereo_widen(options : String) -> PcmEdit raise {
  let mut delay : Float = 20.0
  let mut feedback : Float = 0.3
  let mut crossfeed : Float = 0.3
  let mut drymix : Float = 0.8
  for
    pair in pcm_effect_options("stereowiden", options, [
      "delay", "feedback", "crossfeed", "drymix",
    ]) {
    let (key, value) = pair
    match key {
      "delay" =>
        delay = Float::from_double(
          pcm_filter_number("stereowiden", key, value, 1.0, 100.0),
        )
      "feedback" =>
        feedback = Float::from_double(
          pcm_filter_number("stereowiden", key, value, 0.0, 0.9),
        )
      "crossfeed" =>
        crossfeed = Float::from_double(
          pcm_filter_number("stereowiden", key, value, 0.0, 0.8),
        )
      "drymix" => drymix = Float::from_double(pcm_effect_gain(value))
      _ => fail("decode-audio: unsupported stereowiden option \{key}")
    }
  }
  StereoWiden(delay~, feedback~, crossfeed~, drymix~)
}
