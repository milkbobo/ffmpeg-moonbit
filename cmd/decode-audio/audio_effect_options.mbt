// Option behavior adapted from FFmpeg n9.0.3 (D:/project/FFmpeg).
// Copyright (c) 2013-2015 Paul B Mahol (libavfilter/af_afade.c)
// Copyright (c) 2013 Paul B Mahol (libavfilter/af_aecho.c)
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct PcmFade {
  direction : @avfilter.FadeDirection
  start : Int64
  duration : Int64
  start_time : PcmEditAmount?
  duration_time : PcmEditAmount?
  curve : @avfilter.FadeCurve
  silence : Double
  unity : Double
}

///|
fn pcm_effect_gain(value : String) -> Double raise {
  let gain = @string.parse_double(value) catch {
    _ => fail("decode-audio: invalid gain \{value}")
  }
  guard gain >= 0.0 && gain <= 1.0 else {
    fail("decode-audio: gain must be from 0 to 1")
  }
  gain
}

///|
fn pcm_filter_number(
  filter : String,
  key : String,
  text : String,
  min : Double,
  max : Double,
) -> Double raise {
  let value = @string.parse_double(text) catch {
    _ => fail("decode-audio: \{filter} \{key} expects a number, got \{text}")
  }
  guard value >= min && value <= max else {
    fail("decode-audio: \{filter} \{key} must be between \{min} and \{max}")
  }
  value
}

///|
fn pcm_effect_options(
  filter : String,
  options : String,
  keys : ArrayView[String],
) -> Array[(String, String)] raise {
  let pairs = []
  let mut position = 0
  if options != "" {
    for option in options.split(":") {
      let (key, value) = pcm_filter_option(option.to_owned())
      if key == "" {
        guard keys.get(position) is Some(key) else {
          fail("decode-audio: unexpected \{filter} argument \{option}")
        }
        pairs.push((key, value))
        position += 1
      } else {
        pairs.push((key, value))
        position = keys.length()
      }
    }
  }
  pairs
}

///|
fn pcm_parse_fade(options : String) -> PcmEdit raise {
  let mut direction : @avfilter.FadeDirection = FadeIn
  let mut start = 0L
  let mut duration = 44100L
  let mut start_time = None
  let mut duration_time = None
  let mut curve : @avfilter.FadeCurve = Linear
  let mut silence = 0.0
  let mut unity = 1.0
  for
    pair in pcm_effect_options("afade", options, [
      "type", "start_sample", "nb_samples", "start_time", "duration", "curve", "silence",
      "unity",
    ]) {
    let (key, value) = pair
    match key {
      "type" | "t" =>
        direction = match value {
          "in" | "0" => FadeIn
          "out" | "1" => FadeOut
          _ => fail("decode-audio: afade type must be in or out")
        }
      "start_sample" | "ss" => start = pcm_count(value)
      "nb_samples" | "ns" => duration = pcm_count(value)
      "start_time" | "st" => start_time = Some(pcm_edit_seconds(value))
      "duration" | "d" => duration_time = Some(pcm_edit_seconds(value))
      "curve" | "c" => {
        guard @avfilter.FadeCurve::from_name(value) is Some(selected) else {
          fail("decode-audio: unsupported afade curve \{value}")
        }
        curve = selected
      }
      "silence" => silence = pcm_effect_gain(value)
      "unity" => unity = pcm_effect_gain(value)
      _ => fail("decode-audio: unsupported afade option \{key}")
    }
  }
  guard duration > 0L else {
    fail("decode-audio: afade needs a positive duration")
  }
  Fade({
    direction,
    start,
    duration,
    start_time,
    duration_time,
    curve,
    silence,
    unity,
  })
}

///|
fn pcm_parse_echo(options : String) -> PcmEdit raise {
  let mut in_gain : Float = 0.6
  let mut out_gain : Float = 0.3
  let mut delays = "1000"
  let mut decays = "0.5"
  for
    pair in pcm_effect_options("aecho", options, [
      "in_gain", "out_gain", "delays", "decays",
    ]) {
    let (key, value) = pair
    match key {
      "in_gain" => in_gain = Float::from_double(pcm_effect_gain(value))
      "out_gain" => out_gain = Float::from_double(pcm_effect_gain(value))
      "delays" => delays = value
      "decays" => decays = value
      _ => fail("decode-audio: unsupported aecho option \{key}")
    }
  }
  let times = delays.split("|").map(value => value.to_owned()).collect()
  let gains = decays.split("|").map(value => value.to_owned()).collect()
  guard times.length() == gains.length() else {
    fail("decode-audio: aecho needs one decay per delay")
  }
  let taps = []
  for i in 0..<times.length() {
    let time = @string.parse_double(times[i]) catch {
      _ => fail("decode-audio: invalid aecho delay \{times[i]}")
    }
    let gain = pcm_effect_gain(gains[i])
    taps.push((Float::from_double(time), Float::from_double(gain)))
  }
  Echo(taps, in_gain~, out_gain~)
}

///|
fn PcmFade::apply(
  self : PcmFade,
  samples : Array[Array[Double]],
  rate : Int32,
  domain~ : PcmDomain = Floating,
  double~ : Bool = false,
) -> Result[Array[Array[Double]], String] raise {
  let start = match self.start_time {
    Some(Microseconds(time)) if time != 0L =>
      PcmEditAmount::Microseconds(time).samples(rate)
    _ => self.start
  }
  let duration = match self.duration_time {
    Some(Microseconds(time)) if time != 0L =>
      PcmEditAmount::Microseconds(time).samples(rate)
    _ => self.duration
  }
  guard start <= 0x7fffffffL && duration > 0L && duration <= 0x7fffffffL else {
    return Err(
      "Fade start and duration must fit in a 32-bit sample count, with a positive duration",
    )
  }
  let output = samples.map(plane => plane.copy())
  let faded = @avfilter.audio_fade_curve(
    output,
    self.direction,
    start=start.to_int(),
    duration=duration.to_int(),
    curve=self.curve,
    silence=self.silence,
    unity=self.unity,
  )
  if faded is Err(message) {
    return Err(message)
  }
  // `afade` multiplies in the sample format of its link and the C conversion
  // to an integer truncates toward zero; the float path rounds to float.
  // The filter takes no u8, so that input is faded as s16.
  let scale = match domain {
    Unsigned8 | Signed16 => Some(32768.0)
    Signed32 => Some(2147483648.0)
    _ => None
  }
  if scale is Some(scale) {
    for plane in output {
      for i in 0..<plane.length() {
        let value = plane[i] * scale
        plane[i] = (if value >= 0.0 { value.floor() } else { value.ceil() }) /
          scale
      }
    }
  } else if !double {
    for plane in output {
      for i in 0..<plane.length() {
        plane[i] = Float::from_double(plane[i]).to_double()
      }
    }
  }
  Ok(output)
}
