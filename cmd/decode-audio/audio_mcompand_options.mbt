// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_mcompand.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The upstream default arguments, commas written as semicolons.
const PCM_MCOMPAND_DEFAULT = "0.005;0.1 6 -47/-40;-34/-34;-17/-33 100|0.003;0.05 6 -47/-40;-34/-34;-17/-33 400|0.000625;0.0125 6 -47/-40;-34/-34;-15/-33 1600|0.0001;0.025 6 -47/-40;-34/-34;-31/-31;-0/-30 6400|0;0.025 6 -38/-31;-28/-28;-0/-25 22000"

///|
/// `mcompand`: the whole argument string of the upstream filter, with a
/// semicolon wherever the upstream writes a comma, since the chain
/// separates filters with commas. Bands are split by `|` and their items
/// by spaces: `attack,decay[,...] curve points topfreq [delay [volume
/// [gain]]]`.
fn pcm_parse_mcompand(options : String) -> PcmEdit raise {
  let filter = "mcompand"
  let args : String = if options == "" {
    PCM_MCOMPAND_DEFAULT
  } else if options.has_prefix("args=") {
    options[5:].to_owned()
  } else {
    options
  }
  let args = args.split(";").map(part => part.to_owned()).collect().join(",")
  let number = (key : String, text : String) =>
    pcm_parse_extended_number(filter, key, text)
  // FFmpeg's tokenizer skips empty items.
  let items = fn(delimiter : Char, list : String) -> Array[String] {
    let found = []
    let mut current = ""
    for char in list {
      if char == delimiter {
        if current != "" {
          found.push(current)
          current = ""
        }
      } else {
        current += char.to_string()
      }
    }
    if current != "" {
      found.push(current)
    }
    found
  }
  let bands = []
  for band_text in items('|', args) {
    let parts = items(' ', band_text)
    guard parts.length() >= 4 else {
      fail("decode-audio: mcompand band \{band_text} needs attack/decay rates, a curve, points and a top frequency")
    }
    let rates = parts[0].split(",").map(item => item.to_owned()).collect()
    guard rates.length() % 2 == 0 && rates.length() > 0 else {
      fail("decode-audio: mcompand needs as many attacks as decays in \{parts[0]}")
    }
    let attacks = []
    let decays = []
    for index, rate in rates {
      if index % 2 == 0 {
        attacks.push(number("attacks", rate))
      } else {
        decays.push(number("decays", rate))
      }
    }
    let points = []
    for point in parts[2].split(",").map(item => item.to_owned()).collect() {
      let halves = point.split("/").map(item => item.to_owned()).collect()
      guard halves.length() == 2 else {
        fail("decode-audio: invalid mcompand point \{point}")
      }
      points.push((number("points", halves[0]), number("points", halves[1])))
    }
    let band : @avfilter.AudioMCompandBand = {
      attacks,
      decays,
      points,
      curve: number("curve", parts[1]),
      topfreq: number("crossover_frequency", parts[3]),
      delay: if parts.length() > 4 { number("delay", parts[4]) } else { 0.0 },
      volume: if parts.length() > 5 { Some(number("volume", parts[5])) } else { None },
      // Upstream reads a seventh item but applies it after the curve is
      // built, so it has no effect; it is accepted and dropped.
    }
    bands.push(band)
  }
  MCompand(bands)
}
