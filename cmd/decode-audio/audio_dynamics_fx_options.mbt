// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adynamicsmooth.c and af_adynamicequalizer.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_adynamicsmooth(options : String) -> PcmEdit raise {
  let filter = "adynamicsmooth"
  let mut sensitivity = 2.0
  let mut basefreq = 22050.0
  for pair in pcm_effect_options(filter, options, ["sensitivity", "basefreq"]) {
    let (key, value) = pair
    match key {
      "sensitivity" =>
        sensitivity = pcm_filter_number(filter, key, value, 0.0, 1000000.0)
      "basefreq" => basefreq = pcm_filter_number(filter, key, value, 2.0, 1000000.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ADynamicsSmooth(sensitivity~, basefreq~)
}

///|
fn pcm_parse_adynamicequalizer(options : String) -> PcmEdit raise {
  let filter = "adynamicequalizer"
  let mut threshold = 0.0
  let mut dfrequency = 1000.0
  let mut dqfactor = 1.0
  let mut tfrequency = 1000.0
  let mut tqfactor = 1.0
  let mut attack = 20.0
  let mut release = 200.0
  let mut ratio = 1.0
  let mut makeup = 0.0
  let mut range = 50.0
  let mut mode : @avfilter.AudioDynEqMode = CutBelow
  let mut dftype = 0
  let mut tftype = 0
  let mut detection : @avfilter.AudioDynEqDetection = Off
  let mut precision : @avfilter.AudioBiquadPrecision? = None
  let keys = [
    "threshold", "dfrequency", "dqfactor", "tfrequency", "tqfactor", "attack",
    "release", "ratio", "makeup", "range", "mode", "dftype", "tftype", "auto",
    "precision",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "threshold" => threshold = pcm_filter_number(filter, key, value, 0.0, 100.0)
      "dfrequency" =>
        dfrequency = pcm_filter_number(filter, key, value, 2.0, 1000000.0)
      "dqfactor" => dqfactor = pcm_filter_number(filter, key, value, 0.001, 1000.0)
      "tfrequency" =>
        tfrequency = pcm_filter_number(filter, key, value, 2.0, 1000000.0)
      "tqfactor" => tqfactor = pcm_filter_number(filter, key, value, 0.001, 1000.0)
      "attack" => attack = pcm_filter_number(filter, key, value, 0.01, 2000.0)
      "release" => release = pcm_filter_number(filter, key, value, 0.01, 2000.0)
      "ratio" => ratio = pcm_filter_number(filter, key, value, 0.0, 30.0)
      "makeup" => makeup = pcm_filter_number(filter, key, value, 0.0, 1000.0)
      "range" => range = pcm_filter_number(filter, key, value, 1.0, 2000.0)
      "mode" =>
        mode = match value {
          "listen" => Listen
          "cutbelow" => CutBelow
          "cutabove" => CutAbove
          "boostbelow" => BoostBelow
          "boostabove" => BoostAbove
          _ => fail("decode-audio: unsupported adynamicequalizer mode \{value}")
        }
      "dftype" =>
        dftype = match value {
          "bandpass" => 0
          "lowpass" => 1
          "highpass" => 2
          "peak" => 3
          _ => fail("decode-audio: unsupported adynamicequalizer dftype \{value}")
        }
      "tftype" =>
        tftype = match value {
          "bell" => 0
          "lowshelf" => 1
          "highshelf" => 2
          _ => fail("decode-audio: unsupported adynamicequalizer tftype \{value}")
        }
      "auto" =>
        detection = match value {
          "disabled" => Disabled
          "off" => Off
          "on" => On
          "adaptive" => Adaptive
          _ => fail("decode-audio: unsupported adynamicequalizer auto \{value}")
        }
      "precision" =>
        precision = match value {
          "auto" => None
          "float" => Some(Float)
          "double" => Some(Double)
          _ => fail("decode-audio: unsupported adynamicequalizer precision \{value}")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ADynEq(
    threshold~,
    dfrequency~,
    dqfactor~,
    tfrequency~,
    tqfactor~,
    attack~,
    release~,
    ratio~,
    makeup~,
    range~,
    mode~,
    dftype~,
    tftype~,
    detection~,
    precision~,
  )
}
