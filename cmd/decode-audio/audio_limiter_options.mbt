// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_alimiter.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen and others
// Copyright (c) 2015 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_limiter(options : String) -> PcmEdit raise {
  let limiter = @avfilter.AudioLimiter::new()
  for
    pair in pcm_effect_options("alimiter", options, [
      "level_in", "level_out", "limit", "attack", "release", "asc", "asc_level",
      "level", "latency",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" => limiter.level_in = pcm_dynamics_number(key, value)
      "level_out" => limiter.level_out = pcm_dynamics_number(key, value)
      "limit" => limiter.limit = pcm_dynamics_number(key, value)
      "attack" =>
        limiter.attack = pcm_filter_number("alimiter", key, value, 0.1, 80.0)
      "release" =>
        limiter.release = pcm_filter_number("alimiter", key, value, 1.0, 8000.0)
      "asc_level" => limiter.asc_level = pcm_effect_gain(value)
      "asc" => limiter.asc = pcm_limiter_switch(key, value)
      "level" => limiter.level = pcm_limiter_switch(key, value)
      "latency" => limiter.latency = pcm_limiter_switch(key, value)
      _ => fail("decode-audio: unsupported alimiter option \{key}")
    }
  }
  Limit(limiter)
}

///|
fn pcm_limiter_switch(key : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "on" | "yes" => true
    "0" | "false" | "off" | "no" => false
    _ => fail("decode-audio: alimiter \{key} expects 0 or 1")
  }
}
