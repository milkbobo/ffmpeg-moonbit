// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_firequalizer.c.
// Copyright (c) 2016 Muhammad Faiz <mfcc64@gmail.com>
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_firequalizer_window(
  filter : String,
  key : String,
  value : String,
) -> @avfilter.FirequalizerWindow raise {
  match value {
    "rectangular" => FQ_WFUNC_RECTANGULAR
    "hann" => FQ_WFUNC_HANN
    "hamming" => FQ_WFUNC_HAMMING
    "blackman" => FQ_WFUNC_BLACKMAN
    "nuttall3" => FQ_WFUNC_NUTTALL3
    "mnuttall3" => FQ_WFUNC_MNUTTALL3
    "nuttall" => FQ_WFUNC_NUTTALL
    "bnuttall" => FQ_WFUNC_BNUTTALL
    "bharris" => FQ_WFUNC_BHARRIS
    "tukey" => FQ_WFUNC_TUKEY
    _ =>
      match pcm_filter_int(filter, key, value, 0, 9) {
        0 => FQ_WFUNC_RECTANGULAR
        1 => FQ_WFUNC_HANN
        2 => FQ_WFUNC_HAMMING
        3 => FQ_WFUNC_BLACKMAN
        4 => FQ_WFUNC_NUTTALL3
        5 => FQ_WFUNC_MNUTTALL3
        6 => FQ_WFUNC_NUTTALL
        7 => FQ_WFUNC_BNUTTALL
        8 => FQ_WFUNC_BHARRIS
        _ => FQ_WFUNC_TUKEY
      }
  }
}

///|
fn pcm_firequalizer_scale(
  filter : String,
  key : String,
  value : String,
) -> @avfilter.FirequalizerScale raise {
  match value {
    "linlin" => FQ_SCALE_LINLIN
    "linlog" => FQ_SCALE_LINLOG
    "loglin" => FQ_SCALE_LOGLIN
    "loglog" => FQ_SCALE_LOGLOG
    _ =>
      match pcm_filter_int(filter, key, value, 0, 3) {
        0 => FQ_SCALE_LINLIN
        1 => FQ_SCALE_LINLOG
        2 => FQ_SCALE_LOGLIN
        _ => FQ_SCALE_LOGLOG
      }
  }
}

///|
fn pcm_parse_firequalizer(options : String) -> PcmEdit raise {
  let filter = "firequalizer"
  let mut gain = "gain_interpolate(f)"
  let mut gain_entry = ""
  let mut delay = 0.01
  let mut accuracy = 5.0
  let mut wfunc : @avfilter.FirequalizerWindow = FQ_WFUNC_HANN
  let mut multi = false
  let mut scale : @avfilter.FirequalizerScale = FQ_SCALE_LINLOG
  let mut fft2 = false
  let mut min_phase = false
  let keys = [
    "gain", "gain_entry", "delay", "accuracy", "wfunc", "fixed", "multi",
    "zero_phase", "scale", "dumpfile", "dumpscale", "fft2", "min_phase",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "gain" => gain = value
      "gain_entry" => gain_entry = value
      "delay" =>
        delay = pcm_filter_number(filter, key, value, 0.0, 10000000000.0)
      "accuracy" =>
        accuracy = pcm_filter_number(filter, key, value, 0.0, 10000000000.0)
      "wfunc" => wfunc = pcm_firequalizer_window(filter, key, value)
      // `fixed` only constrains input frame sizes, which the whole-PCM
      // command line does not model; `zero_phase` only shifts output pts.
      "fixed" | "zero_phase" => ignore(pcm_parse_bool(filter, value))
      "multi" => multi = pcm_parse_bool(filter, value)
      "scale" => scale = pcm_firequalizer_scale(filter, key, value)
      // Debug FIR dump has no effect on the audio output.
      "dumpfile" => ignore(value)
      "dumpscale" => ignore(pcm_firequalizer_scale(filter, key, value))
      "fft2" => fft2 = pcm_parse_bool(filter, value)
      "min_phase" => min_phase = pcm_parse_bool(filter, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  Firequalizer(
    gain~,
    gain_entry~,
    delay~,
    accuracy~,
    wfunc~,
    multi~,
    scale~,
    fft2~,
    min_phase~,
  )
}
