// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_sidechaincompress.c and libavfilter/af_agate.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen,
// Damien Zammit (af_agate.c), and others (af_sidechaincompress.c).
// Copyright (c) 2015 Paul B Mahol (af_sidechaincompress.c).
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_dynamics_number(key : String, text : String) -> Double raise {
  let decibels = match key {
    "level_in"
    | "level_out"
    | "limit"
    | "threshold"
    | "makeup"
    | "range"
    | "level_sc"
    | "start_threshold"
    | "stop_threshold" => text.has_suffix("dB")
    _ => false
  }
  let number = if decibels { text[:text.length() - 2].to_owned() } else { text }
  let value = @string.parse_double(number) catch {
    _ => fail("decode-audio: \{key} expects a number, got \{text}")
  }
  guard value.is_finite() else {
    fail("decode-audio: \{key} expects a finite value")
  }
  if decibels {
    @avu.av_pow(10.0, value / 20.0)
  } else {
    value
  }
}

///|
fn pcm_parse_dynamics(filter : String, options : String) -> PcmEdit raise {
  let compressor = filter == "acompressor" || filter == "sidechaincompress"
  let sidechain = filter == "sidechaincompress" || filter == "sidechaingate"
  let mut detector_gain = 1.0
  let effect = @avfilter.AudioDynamics::new(
    if compressor {
      Compressor
    } else {
      Gate
    },
  )
  let keys = if compressor {
    [
      "level_in", "mode", "threshold", "ratio", "attack", "release", "makeup", "knee",
      "link", "detection", "level_sc", "mix",
    ]
  } else {
    [
      "level_in", "mode", "range", "threshold", "ratio", "attack", "release", "makeup",
      "knee", "detection", "link", "level_sc",
    ]
  }
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" => effect.level_in = pcm_dynamics_number(key, value)
      "threshold" => effect.threshold = pcm_dynamics_number(key, value)
      "ratio" => effect.ratio = pcm_dynamics_number(key, value)
      "attack" => effect.attack = pcm_dynamics_number(key, value)
      "release" => effect.release = pcm_dynamics_number(key, value)
      "makeup" => effect.makeup = pcm_dynamics_number(key, value)
      "knee" => effect.knee = pcm_dynamics_number(key, value)
      "mix" if compressor => effect.mix = pcm_effect_gain(value)
      "range" if !compressor => effect.range = pcm_dynamics_number(key, value)
      "mode" =>
        effect.upward = match value {
          "upward" | "1" => true
          "downward" | "0" => false
          _ => fail("decode-audio: \{filter} mode expects downward or upward")
        }
      "detection" =>
        effect.rms = match value {
          "rms" | "1" => true
          "peak" | "0" => false
          _ => fail("decode-audio: \{filter} detection expects peak or rms")
        }
      "link" =>
        effect.maximum = match value {
          "maximum" | "1" => true
          "average" | "0" => false
          _ => fail("decode-audio: \{filter} link expects average or maximum")
        }
      "level_sc" => {
        let gain = pcm_dynamics_number(key, value)
        guard gain >= 0.015625 && gain <= 64.0 else {
          fail("decode-audio: level_sc must be between 0.015625 and 64")
        }
        detector_gain = gain
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  if sidechain {
    SidechainDynamics(effect, detector_gain)
  } else {
    Dynamics(effect)
  }
}
