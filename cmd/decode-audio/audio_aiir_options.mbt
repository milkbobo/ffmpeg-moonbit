// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_aiir.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_aiir(options : String) -> PcmEdit raise {
  let filter = "aiir"
  let mut zeros = "1+0i 1-0i"
  let mut poles = "1+0i 1-0i"
  let mut gains = "1|1"
  let mut dry = 1.0
  let mut wet = 1.0
  let mut format : @avfilter.AudioIirFormat = ZPole
  let mut process : @avfilter.AudioIirProcess = Serial
  let mut precision : @avfilter.AudioIirPrecision = Dbl
  let mut normalize = true
  let mut mix = 1.0
  for
    pair in pcm_effect_options(filter, options, [
      // Positional values fill one slot per option, skipping the alias
      // entries, as upstream's shorthand walk does.
      "zeros", "poles", "gains", "dry", "wet", "format", "process",
      "precision", "normalize", "mix",
    ]) {
    let (key, value) = pair
    match key {
      "zeros" | "z" => zeros = value
      "poles" | "p" => poles = value
      "gains" | "k" => gains = value
      "dry" => dry = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "wet" => wet = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "format" | "f" =>
        format = match value {
          "ll" => LatticeLadder
          "sf" => AnalogTransfer
          "tf" => Transfer
          "zp" => ZPole
          "pr" => PoleRadians
          "pd" => PoleDegrees
          "sp" => SPlane
          "-2" => LatticeLadder
          "-1" => AnalogTransfer
          "0" => Transfer
          "1" => ZPole
          "2" => PoleRadians
          "3" => PoleDegrees
          "4" => SPlane
          _ => fail("decode-audio: unsupported \{filter} format \{value}")
        }
      "process" | "r" =>
        process = match value {
          "d" => Direct
          "s" => Serial
          "p" => Parallel
          "0" => Direct
          "1" => Serial
          "2" => Parallel
          _ => fail("decode-audio: unsupported \{filter} process \{value}")
        }
      "precision" | "e" =>
        precision = match value {
          "dbl" => Dbl
          "flt" => Flt
          "i32" => I32
          "i16" => I16
          "0" => Dbl
          "1" => Flt
          "2" => I32
          "3" => I16
          _ => fail("decode-audio: unsupported \{filter} precision \{value}")
        }
      "normalize" | "n" => normalize = pcm_effect_flag(filter, key, value)
      "mix" => mix = pcm_filter_number(filter, key, value, 0.0, 1.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  // The response drawing feeds a video pad, which this CLI has no
  // equivalent for; its option keys are rejected outright.
  AIir(
    {
      zeros,
      poles,
      gains,
      dry,
      wet,
      format,
      process,
      precision,
      normalize,
      mix,
    },
  )
}
