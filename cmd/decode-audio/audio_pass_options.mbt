// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_biquads.c.
// Copyright (c) 2013 Paul B Mahol
// Copyright (c) 2006-2008 Rob Sykes
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct PcmBiquad {
  kind : @avfilter.AudioBiquadKind
  frequency : Double
  width : Double
  width_type : @avfilter.AudioPassWidth
  mix : Double
  normalize : Bool
}

///|
fn pcm_parse_biquad(filter : String, options : String) -> PcmEdit raise {
  let (default_frequency, default_width) = match filter {
    "lowpass" => (500.0, 0.707)
    "highpass" => (3000.0, 0.707)
    "equalizer" => (0.0, 1.0)
    "bass" => (100.0, 0.5)
    _ => (3000.0, 0.5)
  }
  let shelf = filter == "bass" || filter == "treble"
  let has_poles = shelf || filter == "lowpass" || filter == "highpass"
  let has_gain = shelf || filter == "equalizer"
  let mut frequency = default_frequency
  let mut poles = 2
  let mut gain = 0.0
  let mut width = default_width
  let mut width_type : @avfilter.AudioPassWidth = QFactor
  let mut mix = 1.0
  let mut normalize = false
  let keys = ["frequency", "width_type", "width"]
  if has_gain {
    keys.push("gain")
  }
  if has_poles {
    keys.push("poles")
  }
  for
    key in [
      "mix", "channels", "normalize", "transform", "precision", "blocksize",
    ] {
    keys.push(key)
  }
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "f" | "frequency" =>
        frequency = pcm_filter_number(filter, key, value, 0.0, 999999.0)
      "w" | "width" =>
        width = pcm_filter_number(filter, key, value, 0.0, 99999.0)
      "g" | "gain" if has_gain =>
        gain = pcm_filter_number(filter, key, value, -900.0, 900.0)
      "t" | "width_type" =>
        width_type = match value {
          "h" | "1" => Hertz
          "o" | "2" => Octave
          "q" | "3" => QFactor
          "s" | "4" => Slope
          "k" | "5" => Kilohertz
          _ => fail("decode-audio: unsupported \{filter} width type \{value}")
        }
      "p" | "poles" if has_poles =>
        poles = match value {
          "1" => 1
          "2" => 2
          _ => fail("decode-audio: \{filter} poles must be 1 or 2")
        }
      "m" | "mix" => mix = pcm_effect_gain(value)
      "n" | "normalize" =>
        normalize = match value {
          "1" | "true" => true
          "0" | "false" => false
          _ => fail("decode-audio: \{filter} normalize expects 0 or 1")
        }
      "c" | "channels" if value == "all" => ()
      "a" | "transform" if value == "di" || value == "0" => ()
      "r" | "precision" if value == "f64" || value == "3" => ()
      "b" | "blocksize" if value == "0" => ()
      _ => fail("decode-audio: unsupported \{filter} option \{key}=\{value}")
    }
  }
  let kind : @avfilter.AudioBiquadKind = match filter {
    "lowpass" => LowPass(poles)
    "highpass" => HighPass(poles)
    "equalizer" => Peaking(gain)
    "bass" => Bass(poles, gain)
    "treble" => Treble(poles, gain)
    _ => BandReject
  }
  Biquad({ kind, frequency, width, width_type, mix, normalize, })
}
