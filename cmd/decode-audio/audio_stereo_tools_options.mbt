// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_stereotools.c and libavfilter/af_crossfeed.c.
// Copyright (C) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen
// (af_stereotools.c).
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct PcmStereoTools {
  mode : @avfilter.AudioStereoMode
  balance_mode_in : @avfilter.AudioBalanceMode
  balance_mode_out : @avfilter.AudioBalanceMode
  level_in : Double
  level_out : Double
  balance_in : Double
  balance_out : Double
  slev : Double
  sbal : Double
  mlev : Double
  mpan : Double
  base : Double
  delay : Double
  sclevel : Double
  phase : Double
  softclip : Bool
  mutel : Bool
  muter : Bool
  phasel : Bool
  phaser : Bool
}

///|
fn pcm_effect_flag(filter : String, key : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "on" | "yes" => true
    "0" | "false" | "off" | "no" => false
    _ => fail("decode-audio: \{filter} \{key} expects 0 or 1")
  }
}

///|
fn pcm_parse_stereo_tools(options : String) -> PcmEdit raise {
  let filter = "stereotools"
  let mut mode : @avfilter.AudioStereoMode = LrToLr
  let mut balance_mode_in : @avfilter.AudioBalanceMode = Balance
  let mut balance_mode_out : @avfilter.AudioBalanceMode = Balance
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut balance_in = 0.0
  let mut balance_out = 0.0
  let mut slev = 1.0
  let mut sbal = 0.0
  let mut mlev = 1.0
  let mut mpan = 0.0
  let mut base = 0.0
  let mut delay = 0.0
  let mut sclevel = 1.0
  let mut phase = 0.0
  let mut softclip = false
  let mut mutel = false
  let mut muter = false
  let mut phasel = false
  let mut phaser = false
  for
    pair in pcm_effect_options(filter, options, [
      "level_in", "level_out", "balance_in", "balance_out", "softclip", "mutel",
      "muter", "phasel", "phaser", "mode", "slev", "sbal", "mlev", "mpan", "base",
      "delay", "sclevel", "phase", "bmode_in", "bmode_out",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" =>
        level_in = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "level_out" =>
        level_out = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "slev" => slev = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "mlev" => mlev = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "balance_in" =>
        balance_in = pcm_filter_number(filter, key, value, -1.0, 1.0)
      "balance_out" =>
        balance_out = pcm_filter_number(filter, key, value, -1.0, 1.0)
      "sbal" => sbal = pcm_filter_number(filter, key, value, -1.0, 1.0)
      "mpan" => mpan = pcm_filter_number(filter, key, value, -1.0, 1.0)
      "base" => base = pcm_filter_number(filter, key, value, -1.0, 1.0)
      "softclip" => softclip = pcm_effect_flag(filter, key, value)
      "mutel" => mutel = pcm_effect_flag(filter, key, value)
      "muter" => muter = pcm_effect_flag(filter, key, value)
      "phasel" => phasel = pcm_effect_flag(filter, key, value)
      "phaser" => phaser = pcm_effect_flag(filter, key, value)
      "mode" => {
        guard @avfilter.AudioStereoMode::from_name(value) is Some(selected) else {
          fail("decode-audio: unsupported stereotools mode \{value}")
        }
        mode = selected
      }
      "bmode_in" | "bmode_out" => {
        guard @avfilter.AudioBalanceMode::from_name(value) is Some(selected) else {
          fail("decode-audio: unsupported stereotools balance mode \{value}")
        }
        if key == "bmode_in" {
          balance_mode_in = selected
        } else {
          balance_mode_out = selected
        }
      }
      "delay" => delay = pcm_filter_number(filter, key, value, -20.0, 20.0)
      "sclevel" => sclevel = pcm_filter_number(filter, key, value, 1.0, 100.0)
      "phase" => phase = pcm_filter_number(filter, key, value, 0.0, 360.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  StereoTools({
    mode,
    balance_mode_in,
    balance_mode_out,
    level_in,
    level_out,
    balance_in,
    balance_out,
    slev,
    sbal,
    mlev,
    mpan,
    base,
    delay,
    sclevel,
    phase,
    softclip,
    mutel,
    muter,
    phasel,
    phaser,
  })
}

///|
fn pcm_parse_crossfeed(options : String) -> PcmEdit raise {
  let filter = "crossfeed"
  let mut strength = 0.2
  let mut range = 0.5
  let mut slope = 0.5
  let mut level_in = 0.9
  let mut level_out = 1.0
  for
    pair in pcm_effect_options(filter, options, [
      "strength", "range", "slope", "level_in", "level_out", "block_size",
    ]) {
    let (key, value) = pair
    match key {
      "strength" => strength = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "range" => range = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "slope" => slope = pcm_filter_number(filter, key, value, 0.01, 1.0)
      "level_in" => level_in = pcm_effect_gain(value)
      "level_out" => level_out = pcm_effect_gain(value)
      // A block size selects the block-wise zero-phase path.
      "block_size" if value == "0" => ()
      _ => fail("decode-audio: unsupported \{filter} option \{key}=\{value}")
    }
  }
  Crossfeed(strength~, range~, slope~, level_in~, level_out~)
}
