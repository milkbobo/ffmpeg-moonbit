// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_silenceremove.c.
// Copyright (c) 2001 Heikki Leinonen and Chris Bagwell
// Copyright (c) 2003 Donnie Smith
// Copyright (c) 2014 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-08.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
priv struct PcmSilenceRemove {
  config : @avfilter.SilenceRemoval
  mut start_duration : PcmEditAmount
  mut start_silence : PcmEditAmount
  mut stop_duration : PcmEditAmount
  mut stop_silence : PcmEditAmount
  mut window : PcmEditAmount
}

///|
fn pcm_silence_mode(value : String) -> Bool raise {
  match value {
    "any" | "0" => false
    "all" | "1" => true
    _ => fail("decode-audio: silenceremove channel mode expects any or all")
  }
}

///|
fn pcm_silence_time(value : String, maximum : Int64) -> PcmEditAmount raise {
  let amount = pcm_edit_seconds(value)
  guard amount is Microseconds(time) && time <= maximum else {
    fail("decode-audio: silenceremove duration out of range")
  }
  amount
}

///|
fn pcm_parse_silence_remove(options : String) -> PcmEdit raise {
  let config = @avfilter.SilenceRemoval::new()
  let edit = {
    config,
    start_duration: Samples(0L),
    start_silence: Samples(0L),
    stop_duration: Samples(0L),
    stop_silence: Samples(0L),
    window: Microseconds(20000L),
  }
  for
    pair in pcm_effect_options("silenceremove", options, [
      "start_periods", "start_duration", "start_threshold", "start_silence", "start_mode",
      "stop_periods", "stop_duration", "stop_threshold", "stop_silence", "stop_mode",
      "detection", "window", "timestamp",
    ]) {
    let (key, value) = pair
    match key {
      "start_periods" | "stop_periods" => {
        let periods = @string.parse_int(value) catch {
          _ => fail("decode-audio: silenceremove \{key} must be an integer")
        }
        if key == "start_periods" {
          config.start_periods = periods
        } else {
          config.stop_periods = periods
        }
      }
      "start_duration" =>
        edit.start_duration = pcm_silence_time(value, 0x7fffffffL)
      "start_silence" =>
        edit.start_silence = pcm_silence_time(value, 0x7fffffffL)
      "stop_duration" =>
        edit.stop_duration = pcm_silence_time(value, 0x7fffffffL)
      "stop_silence" => edit.stop_silence = pcm_silence_time(value, 0x7fffffffL)
      "window" => edit.window = pcm_silence_time(value, 100000000L)
      "start_threshold" =>
        config.start_threshold = pcm_dynamics_number(key, value)
      "stop_threshold" =>
        config.stop_threshold = pcm_dynamics_number(key, value)
      "start_mode" => config.start_all = pcm_silence_mode(value)
      "stop_mode" => config.stop_all = pcm_silence_mode(value)
      "detection" =>
        config.detection = match value {
          "avg" | "0" => Average
          "rms" | "1" => Rms
          "peak" | "2" => Peak
          _ =>
            fail(
              "decode-audio: silenceremove supports avg, rms, and peak detection",
            )
        }
      "timestamp" if value == "write" || value == "0" => ()
      _ =>
        fail("decode-audio: unsupported silenceremove option \{key}=\{value}")
    }
  }
  RemoveSilence(edit)
}

///|
fn PcmSilenceRemove::apply(
  self : PcmSilenceRemove,
  samples : Array[Array[Double]],
  rate : Int32,
) -> Result[Array[Array[Double]], String] raise {
  let start_duration = self.start_duration.samples(rate)
  let start_silence = self.start_silence.samples(rate)
  let stop_duration = self.stop_duration.samples(rate)
  let stop_silence = self.stop_silence.samples(rate)
  let window = self.window.samples(rate)
  guard start_duration <= 0x7fffffffL &&
    start_silence < 0x3fffffffL &&
    stop_duration <= 0x7fffffffL &&
    stop_silence <= 0x7fffffffL &&
    window <= 0x7fffffffL else {
    return Err("Silence removal exceeds the addressable sample count")
  }
  let config = {
    ..self.config,
    start_duration: start_duration.to_int(),
    start_silence: start_silence.to_int(),
    stop_duration: stop_duration.to_int(),
    stop_silence: stop_silence.to_int(),
    window: window.to_int(),
  }
  config.apply(samples)
}
