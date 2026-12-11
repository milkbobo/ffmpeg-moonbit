// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_crystalizer.c, af_acontrast.c, af_adenorm.c,
// af_aderivative.c, af_earwax.c, af_virtualbass.c,
// af_compensationdelay.c and af_acrusher.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `acrusher`: the parts after `level_in`, `level_out`, `bits`, `mix`,
/// `mode`, `dc`, `aa`, `samples`, `lfo`, `lforange` and `lforate`.
priv struct PcmCrusher {
  mut level_in : Double
  mut level_out : Double
  mut bits : Double
  mut mix : Double
  mut mode : @avfilter.AudioCrusherMode
  mut dc : Double
  mut aa : Double
  mut reduction : Double
  mut lfo : Bool
  mut lforange : Double
  mut lforate : Double
}

///|
/// `compensationdelay`: the parts after `mm`, `cm`, `m`, `dry`, `wet` and
/// `temp`.
priv struct PcmCompensationDelay {
  mut mm : Int
  mut cm : Int
  mut m : Int
  mut dry : Double
  mut wet : Double
  mut temp : Int
}

///|
fn pcm_parse_crystalizer(options : String) -> PcmEdit raise {
  let filter = "crystalizer"
  let mut mult : Float = 2.0
  let mut clip = true
  for pair in pcm_effect_options(filter, options, ["i", "c"]) {
    let (key, value) = pair
    match key {
      "i" => mult = Float::from_double(pcm_filter_number(filter, key, value, -10.0, 10.0))
      "c" => clip = pcm_effect_flag(filter, key, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  Crystalizer(mult~, clip~, double_precision=false)
}

///|
fn pcm_parse_acontrast(options : String) -> PcmEdit raise {
  let filter = "acontrast"
  let mut contrast : Float = 33.0
  for pair in pcm_effect_options(filter, options, ["contrast"]) {
    let (key, value) = pair
    match key {
      "contrast" => contrast = Float::from_double(pcm_filter_number(filter, key, value, 0.0, 100.0))
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AContrast(contrast~, double_precision=false)
}

///|
fn pcm_parse_adenorm(options : String) -> PcmEdit raise {
  let filter = "adenorm"
  let mut level = -351.0
  let mut kind : @avfilter.AudioAdenormKind = Dc
  for pair in pcm_effect_options(filter, options, ["level", "type"]) {
    let (key, value) = pair
    match key {
      "level" => level = pcm_filter_number(filter, key, value, -451.0, -90.0)
      "type" =>
        kind = match value {
          "dc" => Dc
          "ac" => Ac
          "square" => Square
          "pulse" => Pulse
          _ => fail("decode-audio: adenorm type must be dc, ac, square or pulse")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ADenorm(level~, kind~, double_precision=false)
}

///|
fn pcm_parse_virtualbass(options : String) -> PcmEdit raise {
  let filter = "virtualbass"
  let mut cutoff = 250.0
  let mut strength = 3.0
  for pair in pcm_effect_options(filter, options, ["cutoff", "strength"]) {
    let (key, value) = pair
    match key {
      "cutoff" => cutoff = pcm_filter_number(filter, key, value, 100.0, 500.0)
      "strength" => strength = pcm_filter_number(filter, key, value, 0.5, 3.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  VirtualBass(cutoff~, strength~)
}

///|
fn pcm_parse_compensationdelay(options : String) -> PcmEdit raise {
  let filter = "compensationdelay"
  let delay : PcmCompensationDelay = {
    mm: 0,
    cm: 0,
    m: 0,
    dry: 0.0,
    wet: 1.0,
    temp: 20,
  }
  for pair in pcm_effect_options(filter, options, ["mm", "cm", "m", "dry", "wet", "temp"]) {
    let (key, value) = pair
    match key {
      "mm" => delay.mm = pcm_filter_int(filter, key, value, 0, 10)
      "cm" => delay.cm = pcm_filter_int(filter, key, value, 0, 100)
      "m" => delay.m = pcm_filter_int(filter, key, value, 0, 100)
      "dry" => delay.dry = pcm_effect_gain(value)
      "wet" => delay.wet = pcm_effect_gain(value)
      "temp" => delay.temp = pcm_filter_int(filter, key, value, -50, 50)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  CompensationDelay(
    mm=delay.mm,
    cm=delay.cm,
    m=delay.m,
    dry=delay.dry,
    wet=delay.wet,
    temp=delay.temp,
  )
}

///|
fn pcm_parse_acrusher(options : String) -> PcmEdit raise {
  let filter = "acrusher"
  let crusher : PcmCrusher = {
    level_in: 1.0,
    level_out: 1.0,
    bits: 8.0,
    mix: 0.5,
    mode: Linear,
    dc: 1.0,
    aa: 0.5,
    reduction: 1.0,
    lfo: false,
    lforange: 20.0,
    lforate: 0.3,
  }
  for
    pair in pcm_effect_options(filter, options, [
      "level_in", "level_out", "bits", "mix", "mode", "dc", "aa", "samples", "lfo",
      "lforange", "lforate",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" => crusher.level_in = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "level_out" => crusher.level_out = pcm_filter_number(filter, key, value, 0.015625, 64.0)
      "bits" => crusher.bits = pcm_filter_number(filter, key, value, 1.0, 64.0)
      "mix" => crusher.mix = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "mode" =>
        crusher.mode = match value {
          "lin" => Linear
          "log" => Logarithmic
          _ => fail("decode-audio: acrusher mode must be lin or log")
        }
      "dc" => crusher.dc = pcm_filter_number(filter, key, value, 0.25, 4.0)
      "aa" => crusher.aa = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "samples" => crusher.reduction = pcm_filter_number(filter, key, value, 1.0, 250.0)
      "lfo" => crusher.lfo = pcm_effect_flag(filter, key, value)
      "lforange" => crusher.lforange = pcm_filter_number(filter, key, value, 1.0, 250.0)
      "lforate" => crusher.lforate = pcm_filter_number(filter, key, value, 0.01, 200.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  ACrusher(
    level_in=crusher.level_in,
    level_out=crusher.level_out,
    bits=crusher.bits,
    mix=crusher.mix,
    mode=crusher.mode,
    dc=crusher.dc,
    aa=crusher.aa,
    reduction=crusher.reduction,
    lfo=crusher.lfo,
    lforange=crusher.lforange,
    lforate=crusher.lforate,
  )
}

///|
/// A plain integer option value, clipped to the upstream range.
fn pcm_filter_int(
  filter : String,
  key : String,
  text : String,
  min : Int,
  max : Int,
) -> Int raise {
  let value = @string.parse_int(text) catch {
    _ => fail("decode-audio: \{filter} \{key} expects an integer, got \{text}")
  }
  guard value >= min && value <= max else {
    fail("decode-audio: \{filter} \{key} must be between \{min} and \{max}")
  }
  value
}
