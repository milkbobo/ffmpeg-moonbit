// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_biquads.c.
// Copyright (c) 2013 Paul B Mahol
// Copyright (c) 2006-2008 Rob Sykes
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Added bandpass and allpass options, 2026-12-09.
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
  /// `None` follows the upstream `auto` rule at apply time.
  precision : @avfilter.AudioBiquadPrecision?
  transform : @avfilter.AudioBiquadTransform
  block_size : Int
}

///|
fn pcm_parse_biquad(filter : String, options : String) -> PcmEdit raise {
  let (default_frequency, default_width) = match filter {
    "lowpass" => (500.0, 0.707)
    "highpass" => (3000.0, 0.707)
    "equalizer" => (0.0, 1.0)
    "bass" | "lowshelf" => (100.0, 0.5)
    "allpass" => (3000.0, 0.707)
    "tiltshelf" => (3000.0, 0.5)
    "biquad" => (0.0, 0.0)
    _ => (3000.0, 0.5)
  }
  let raw_biquad = filter == "biquad"
  let shelf = filter == "bass" ||
    filter == "treble" ||
    filter == "lowshelf" ||
    filter == "highshelf" ||
    filter == "tiltshelf"
  let has_poles = shelf || filter == "lowpass" || filter == "highpass"
  let has_gain = shelf || filter == "equalizer"
  let bandpass = filter == "bandpass"
  let allpass = filter == "allpass"
  let mut frequency = default_frequency
  let mut poles = 2
  let mut gain = 0.0
  let mut width = default_width
  let mut width_type : @avfilter.AudioPassWidth = QFactor
  let mut mix = 1.0
  let mut normalize = false
  let mut precision : @avfilter.AudioBiquadPrecision? = None
  let mut transform : @avfilter.AudioBiquadTransform = DirectFormI
  let mut block_size = 0
  let mut constant_skirt_gain = false
  let mut a0 = 1.0
  let mut a1 = 0.0
  let mut a2 = 0.0
  let mut b0 = 0.0
  let mut b1 = 0.0
  let mut b2 = 0.0
  let keys : Array[String] = if raw_biquad {
    [
      "a0", "a1", "a2", "b0", "b1", "b2", "mix", "channels",
      "normalize", "transform", "precision", "blocksize",
    ]
  } else {
    let keys = ["frequency", "width_type", "width"]
    if has_gain {
      keys.push("gain")
    }
    if has_poles {
      keys.push("poles")
    }
    if bandpass {
      keys.push("csg")
    }
    for key in ["mix", "channels", "normalize"] {
      keys.push(key)
    }
    if allpass {
      keys.push("order")
    }
    keys.push("transform")
    keys.push("precision")
    if !allpass {
      keys.push("blocksize")
    }
    keys
  }
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "a0" if raw_biquad =>
        a0 = pcm_filter_number(filter, key, value, -2147483648.0, 2147483647.0)
      "a1" if raw_biquad =>
        a1 = pcm_filter_number(filter, key, value, -2147483648.0, 2147483647.0)
      "a2" if raw_biquad =>
        a2 = pcm_filter_number(filter, key, value, -2147483648.0, 2147483647.0)
      "b0" if raw_biquad =>
        b0 = pcm_filter_number(filter, key, value, -2147483648.0, 2147483647.0)
      "b1" if raw_biquad =>
        b1 = pcm_filter_number(filter, key, value, -2147483648.0, 2147483647.0)
      "b2" if raw_biquad =>
        b2 = pcm_filter_number(filter, key, value, -2147483648.0, 2147483647.0)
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
      "o" | "order" if allpass =>
        poles = match value {
          "1" => 1
          "2" => 2
          _ => fail("decode-audio: allpass order must be 1 or 2")
        }
      "csg" if bandpass =>
        constant_skirt_gain = match value {
          "1" | "true" | "yes" | "on" => true
          "0" | "false" | "no" | "off" => false
          _ => fail("decode-audio: bandpass csg expects 0 or 1")
        }
      "m" | "mix" => mix = pcm_effect_gain(value)
      "n" | "normalize" =>
        normalize = match value {
          "1" | "true" => true
          "0" | "false" => false
          _ => fail("decode-audio: \{filter} normalize expects 0 or 1")
        }
      "c" | "channels" if value == "all" => ()
      "a" | "transform" =>
        transform = match value {
          "di" | "0" => DirectFormI
          "dii" | "1" => DirectFormII
          "tdi" | "2" => TransposedDirectFormI
          "tdii" | "3" => TransposedDirectFormII
          "latt" | "4" => Lattice
          "svf" | "5" => StateVariable
          "zdf" | "6" => ZeroDelay
          _ => fail("decode-audio: unsupported \{filter} transform \{value}")
        }
      "r" | "precision" =>
        precision = match value {
          "auto" | "-1" => None
          "s16" | "i16" | "0" => Some(Int16)
          "s32" | "i32" | "1" => Some(Int32)
          "f32" | "2" => Some(Float)
          "f64" | "3" => Some(Double)
          _ => fail("decode-audio: unsupported \{filter} precision \{value}")
        }
      "b" | "blocksize" if !allpass => {
        block_size = @string.parse_int(value) catch {
          _ => fail("decode-audio: \{filter} blocksize expects a sample count, got \{value}")
        }
        guard block_size >= 0 && block_size <= 32768 else {
          fail(
            "decode-audio: \{filter} blocksize must be between 0 and 32768, got \{block_size}",
          )
        }
      }
      _ => fail("decode-audio: unsupported \{filter} option \{key}=\{value}")
    }
  }
  let kind : @avfilter.AudioBiquadKind = match filter {
    "lowpass" => LowPass(poles)
    "highpass" => HighPass(poles)
    "equalizer" => Peaking(gain)
    "bass" => Bass(poles, gain)
    "treble" => Treble(poles, gain)
    "lowshelf" => LowShelf(poles, gain)
    "highshelf" => HighShelf(poles, gain)
    "tiltshelf" => TiltShelf(poles, gain)
    "biquad" => Biquad(a0~, a1~, a2~, b0~, b1~, b2~)
    "bandpass" => BandPass(constant_skirt_gain~)
    "allpass" => AllPass(poles)
    _ => BandReject
  }
  Biquad({
    kind,
    frequency,
    width,
    width_type,
    mix,
    normalize,
    precision,
    transform,
    block_size,
  })
}
