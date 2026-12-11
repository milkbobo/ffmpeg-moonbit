// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_apulsator.c, af_asubboost.c, af_aexciter.c and
// af_afreqshift.c (which also holds aphaseshift).
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_apulsator(options : String) -> PcmEdit raise {
  let filter = "apulsator"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut mode : @avfilter.AudioPulsatorMode = Sine
  let mut amount = 1.0
  let mut offset_l = 0.0
  let mut offset_r = 0.5
  let mut width = 1.0
  let mut timing : @avfilter.AudioPulsatorTiming = Hz
  let mut freq = 2.0
  let keys = [
    "level_in", "level_out", "mode", "amount", "offset_l", "offset_r", "width",
    "timing", "bpm", "ms", "hz",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" => level_in = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "level_out" => level_out = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "mode" =>
        mode = match value {
          "sine" => Sine
          "triangle" => Triangle
          "square" => Square
          "sawup" => SawUp
          "sawdown" => SawDown
          _ => fail("decode-audio: unsupported apulsator mode \{value}")
        }
      "amount" => amount = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "offset_l" => offset_l = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "offset_r" => offset_r = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "width" => width = pcm_filter_number(filter, key, value, 0.0, 2.0)
      "timing" =>
        timing = match value {
          "bpm" => Bpm
          "ms" => Ms
          "hz" => Hz
          _ => fail("decode-audio: unsupported apulsator timing \{value}")
        }
      // The timing picks the unit; the oscillators always run in hertz.
      "bpm" => freq = pcm_filter_number(filter, key, value, 30.0, 300.0) / 60.0
      "ms" => freq = 1000.0 / pcm_filter_number(filter, key, value, 10.0, 2000.0)
      "hz" => freq = pcm_filter_number(filter, key, value, 0.01, 100.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  APulsator(level_in~, level_out~, mode~, amount~, offset_l~, offset_r~, width~, timing~, freq~)
}

///|
fn pcm_parse_asubboost(options : String) -> PcmEdit raise {
  let filter = "asubboost"
  let mut dry = 1.0
  let mut wet = 1.0
  let mut boost = 2.0
  let mut decay = 0.0
  let mut feedback = 0.9
  let mut cutoff = 100.0
  let mut slope = 0.5
  let mut delay = 20.0
  let mut channels = 0U
  let keys = [
    "dry", "wet", "boost", "decay", "feedback", "cutoff", "slope", "delay",
    "channels",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "dry" => dry = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "wet" => wet = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "boost" => boost = pcm_filter_number(filter, key, value, 1.0, 12.0)
      "decay" => decay = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "feedback" => feedback = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "cutoff" => cutoff = pcm_filter_number(filter, key, value, 50.0, 900.0)
      "slope" => slope = pcm_filter_number(filter, key, value, 0.0001, 1.0)
      "delay" => delay = pcm_filter_number(filter, key, value, 1.0, 100.0)
      "channels" if value == "all" => ()
      "channels" =>
        channels = match @avfilter.av_channel_layout_from_name(value) {
          Some(mask) => mask
          None => fail("decode-audio: unsupported asubboost channels \{value}")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ASubBoost(dry~, wet~, boost~, decay~, feedback~, cutoff~, slope~, delay~, channels~)
}

///|
fn pcm_parse_aexciter(options : String) -> PcmEdit raise {
  let filter = "aexciter"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut amount = 1.0
  let mut drive = 8.5
  let mut blend = 0.0
  let mut freq = 7500.0
  let mut ceil = 9999.0
  let mut listen = false
  let keys = [
    "level_in", "level_out", "amount", "drive", "blend", "freq", "ceil",
    "listen",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" => level_in = pcm_filter_number(filter, key, value, 0.0, 64.0)
      "level_out" => level_out = pcm_filter_number(filter, key, value, 0.0, 64.0)
      "amount" => amount = pcm_filter_number(filter, key, value, 0.0, 64.0)
      "drive" => drive = pcm_filter_number(filter, key, value, 0.1, 10.0)
      "blend" => blend = pcm_filter_number(filter, key, value, -10.0, 10.0)
      "freq" => freq = pcm_filter_number(filter, key, value, 2000.0, 12000.0)
      "ceil" => ceil = pcm_filter_number(filter, key, value, 9999.0, 20000.0)
      "listen" => listen = pcm_effect_flag(filter, key, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AExciter(level_in~, level_out~, amount~, drive~, blend~, freq~, ceil~, listen~)
}

///|
fn pcm_parse_afreqshift(name : String, options : String) -> PcmEdit raise {
  let filter = name
  let phase_only = name == "aphaseshift"
  let shift_range : (Double, Double) = if phase_only {
    (-1.0, 1.0)
  } else {
    (-2147483647.0, 2147483647.0)
  }
  let mut shift = 0.0
  let mut level = 1.0
  let mut order = 8
  for pair in pcm_effect_options(filter, options, ["shift", "level", "order"]) {
    let (key, value) = pair
    match key {
      "shift" =>
        shift = pcm_filter_number(filter, key, value, shift_range.0, shift_range.1)
      "level" => level = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "order" => order = pcm_filter_int(filter, key, value, 1, 16)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AFreqShift(shift~, level~, order~, phase_only~, double_precision=false)
}
