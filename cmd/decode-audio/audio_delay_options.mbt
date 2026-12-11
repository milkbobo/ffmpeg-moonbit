// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_chorus.c, af_flanger.c, af_aphaser.c and af_haas.c.
// Copyright (c) 2013 Paul B Mahol (af_chorus.c).
// Copyright (c) 2012 Christopher Montgomery (af_flanger.c).
// Copyright (c) 2015 Paul B Mahol (af_aphaser.c).
// Copyright (c) 2017 Paul B Mahol (af_haas.c).
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_float_list(
  filter : String,
  key : String,
  value : String,
) -> Array[Float] raise {
  let items = value.split("|").map(item => item.to_owned()).collect()
  let parsed = []
  for item in items {
    parsed.push(
      Float::from_double(
        pcm_filter_number(
          filter, key, item, -3.4028234663852886e38, 3.4028234663852886e38,
        ),
      ),
    )
  }
  parsed
}

///|
fn pcm_parse_bool(filter : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "on" | "yes" => true
    "0" | "false" | "off" | "no" => false
    _ => fail("decode-audio: \{filter} expects 0 or 1")
  }
}

///|
fn pcm_parse_wave_shape(
  filter : String,
  value : String,
) -> @avfilter.AudioWaveShape raise {
  match value {
    "t" | "triangular" => @avfilter.AudioWaveShape::Triangular
    "s" | "sinusoidal" => @avfilter.AudioWaveShape::Sinusoidal
    _ => fail("decode-audio: unsupported \{filter} wave shape \{value}")
  }
}

///|
fn pcm_parse_chorus(options : String) -> PcmEdit raise {
  let mut in_gain : Float = 0.4
  let mut out_gain : Float = 0.4
  let lists : Array[Array[Float]] = [[], [], [], []]
  let seen = [false, false, false, false]
  for
    pair in pcm_effect_options("chorus", options, [
      "in_gain", "out_gain", "delays", "decays", "speeds", "depths",
    ]) {
    let (key, value) = pair
    match key {
      "in_gain" => in_gain = Float::from_double(pcm_effect_gain(value))
      "out_gain" => out_gain = Float::from_double(pcm_effect_gain(value))
      "delays" | "decays" | "speeds" | "depths" => {
        let index = match key {
          "delays" => 0
          "decays" => 1
          "speeds" => 2
          _ => 3
        }
        lists[index] = pcm_parse_float_list("chorus", key, value)
        seen[index] = true
      }
      _ => fail("decode-audio: unsupported chorus option \{key}")
    }
  }
  guard seen.all(item => item) else {
    fail("decode-audio: chorus needs delays, decays, speeds and depths")
  }
  let count = lists[0].length()
  guard count >= 1 && lists.all(list => list.length() == count) else {
    fail(
      "decode-audio: chorus needs the same number of delays, decays, speeds and depths",
    )
  }
  guard lists[2].all(speed => speed > 0.0) else {
    fail("decode-audio: chorus speeds must be positive")
  }
  let taps = []
  for i in 0..<count {
    let tap : @avfilter.AudioChorusTap = {
      delay: lists[0][i],
      decay: lists[1][i],
      speed: lists[2][i],
      depth: lists[3][i],
    }
    taps.push(tap)
  }
  Chorus(taps, in_gain~, out_gain~)
}

///|
fn pcm_parse_flanger(options : String) -> PcmEdit raise {
  let mut delay = 0.0
  let mut depth = 2.0
  let mut regen = 0.0
  let mut width = 71.0
  let mut speed = 0.5
  let mut shape : @avfilter.AudioWaveShape = @avfilter.AudioWaveShape::Sinusoidal
  let mut phase = 25.0
  let mut interp : @avfilter.AudioDelayInterp = @avfilter.AudioDelayInterp::Linear
  for
    pair in pcm_effect_options("flanger", options, [
      "delay", "depth", "regen", "width", "speed", "shape", "phase", "interp",
    ]) {
    let (key, value) = pair
    match key {
      "delay" => delay = pcm_filter_number("flanger", key, value, 0.0, 30.0)
      "depth" => depth = pcm_filter_number("flanger", key, value, 0.0, 10.0)
      "regen" => regen = pcm_filter_number("flanger", key, value, -95.0, 95.0)
      "width" => width = pcm_filter_number("flanger", key, value, 0.0, 100.0)
      "speed" => speed = pcm_filter_number("flanger", key, value, 0.1, 10.0)
      "shape" => shape = pcm_parse_wave_shape("flanger", value)
      "phase" => phase = pcm_filter_number("flanger", key, value, 0.0, 100.0)
      "interp" =>
        interp = match value {
          "linear" => @avfilter.AudioDelayInterp::Linear
          "quadratic" => @avfilter.AudioDelayInterp::Quadratic
          _ => fail("decode-audio: unsupported flanger interp \{value}")
        }
      _ => fail("decode-audio: unsupported flanger option \{key}")
    }
  }
  Flanger(
    delay~,
    depth~,
    regen~,
    width~,
    speed~,
    shape~,
    channel_phase=phase,
    interpolation=interp,
  )
}

///|
fn pcm_parse_phaser(options : String) -> PcmEdit raise {
  let mut in_gain = 0.4
  let mut out_gain = 0.74
  let mut delay = 3.0
  let mut decay = 0.4
  let mut speed = 0.5
  let mut shape : @avfilter.AudioWaveShape = @avfilter.AudioWaveShape::Triangular
  for
    pair in pcm_effect_options("aphaser", options, [
      "in_gain", "out_gain", "delay", "decay", "speed", "type",
    ]) {
    let (key, value) = pair
    match key {
      "in_gain" => in_gain = pcm_filter_number("aphaser", key, value, 0.0, 1.0)
      "out_gain" =>
        out_gain = pcm_filter_number("aphaser", key, value, 0.0, 1.0e9)
      "delay" => delay = pcm_filter_number("aphaser", key, value, 0.0, 5.0)
      "decay" => decay = pcm_filter_number("aphaser", key, value, 0.0, 0.99)
      "speed" => speed = pcm_filter_number("aphaser", key, value, 0.1, 2.0)
      "type" => shape = pcm_parse_wave_shape("aphaser", value)
      _ => fail("decode-audio: unsupported aphaser option \{key}")
    }
  }
  Phaser(in_gain~, out_gain~, delay~, decay~, speed~, shape~)
}

///|
fn pcm_parse_haas(options : String) -> PcmEdit raise {
  let levels = [1.0, 1.0, 1.0]
  let mut source : @avfilter.AudioHaasSource = Mid
  let mut middle_phase = false
  let sides : Array[@avfilter.AudioHaasSide] = [
    { delay: 2.05, balance: -1.0, gain: 1.0, inverted: false, },
    { delay: 2.12, balance: 1.0, gain: 1.0, inverted: true, },
  ]
  for
    pair in pcm_effect_options("haas", options, [
      "level_in", "level_out", "side_gain", "middle_source", "middle_phase", "left_delay",
      "left_balance", "left_gain", "left_phase", "right_delay", "right_balance",
      "right_gain", "right_phase",
    ]) {
    let (key, value) = pair
    let side = if key.has_prefix("right_") { 1 } else { 0 }
    let current = sides[side]
    match key {
      "level_in" =>
        levels[0] = pcm_filter_number("haas", key, value, 0.015625, 64.0)
      "level_out" =>
        levels[1] = pcm_filter_number("haas", key, value, 0.015625, 64.0)
      "side_gain" =>
        levels[2] = pcm_filter_number("haas", key, value, 0.015625, 64.0)
      "middle_source" =>
        source = match value {
          "left" => Left
          "right" => Right
          "mid" => Mid
          "side" => Side
          _ => fail("decode-audio: unsupported haas middle_source \{value}")
        }
      "middle_phase" =>
        middle_phase = pcm_parse_bool("haas middle_phase", value)
      "left_delay" | "right_delay" =>
        sides[side] = {
          ..current,
          delay: pcm_filter_number("haas", key, value, 0.0, 40.0),
        }
      "left_balance" | "right_balance" =>
        sides[side] = {
          ..current,
          balance: pcm_filter_number("haas", key, value, -1.0, 1.0),
        }
      "left_gain" | "right_gain" =>
        sides[side] = {
          ..current,
          gain: pcm_filter_number("haas", key, value, 0.015625, 64.0),
        }
      "left_phase" | "right_phase" =>
        sides[side] = {
          ..current,
          inverted: pcm_parse_bool("haas " + key, value),
        }
      _ => fail("decode-audio: unsupported haas option \{key}")
    }
  }
  Haas(
    source,
    sides[0],
    sides[1],
    level_in=levels[0],
    level_out=levels[1],
    side_gain=levels[2],
    middle_phase~,
  )
}
