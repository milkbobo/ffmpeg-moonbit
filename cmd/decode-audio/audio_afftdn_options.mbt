// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afftdn.c.
// Copyright (c) 2018 The FFmpeg Project
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR THE PURPOSE.

///|
fn pcm_parse_afftdn(options : String) -> PcmEdit raise {
  let filter = "afftdn"
  let mut noise_reduction = 12.0
  let mut noise_floor = -50.0
  let mut noise_type : @avfilter.FftDnNoiseType = FftDnWhite
  let mut band_noise = ""
  let mut residual_floor = -38.0
  let mut track_noise = false
  let mut track_residual = false
  let mut output_mode : @avfilter.FftDnOutputMode = FftDnOut
  let mut ratio = 0.5
  let mut floor_offset = 1.0
  let mut noise_floor_link : @avfilter.FftDnNoiseLink = FftDnLinkMin
  let mut band_multiplier = 1.25
  let mut sample_noise_mode : @avfilter.FftDnSampleNoise = FftDnSampleNone
  let mut gain_smooth = 0
  let keys = [
    "noise_reduction", "noise_floor", "noise_type", "band_noise", "residual_floor",
    "track_noise", "track_residual", "output_mode", "adaptivity", "floor_offset",
    "noise_link", "band_multiplier", "sample_noise", "gain_smooth",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "noise_reduction" | "nr" =>
        noise_reduction = pcm_filter_float(filter, key, value, 0.01, 97.0)
      "noise_floor" | "nf" =>
        noise_floor = pcm_filter_float(filter, key, value, -80.0, -20.0)
      "noise_type" | "nt" =>
        noise_type = match value {
          "white" | "w" => FftDnWhite
          "vinyl" | "v" => FftDnVinyl
          "shellac" | "s" => FftDnShellac
          "custom" | "c" => FftDnCustom
          _ =>
            match pcm_filter_int(filter, key, value, 0, 3) {
              0 => FftDnWhite
              1 => FftDnVinyl
              2 => FftDnShellac
              _ => FftDnCustom
            }
        }
      "band_noise" | "bn" => band_noise = value
      "residual_floor" | "rf" =>
        residual_floor = pcm_filter_float(filter, key, value, -80.0, -20.0)
      "track_noise" | "tn" => track_noise = pcm_parse_bool(filter, value)
      "track_residual" | "tr" => track_residual = pcm_parse_bool(filter, value)
      "output_mode" | "om" =>
        output_mode = match value {
          "input" | "i" => FftDnIn
          "output" | "o" => FftDnOut
          "noise" | "n" => FftDnNoise
          _ =>
            match pcm_filter_int(filter, key, value, 0, 2) {
              0 => FftDnIn
              1 => FftDnOut
              _ => FftDnNoise
            }
        }
      "adaptivity" | "ad" =>
        ratio = pcm_filter_float(filter, key, value, 0.0, 1.0)
      "floor_offset" | "fo" =>
        floor_offset = pcm_filter_float(filter, key, value, -2.0, 2.0)
      "noise_link" | "nl" =>
        noise_floor_link = match value {
          "none" => FftDnLinkNone
          "min" => FftDnLinkMin
          "max" => FftDnLinkMax
          "average" => FftDnLinkAverage
          _ =>
            match pcm_filter_int(filter, key, value, 0, 3) {
              0 => FftDnLinkNone
              1 => FftDnLinkMin
              2 => FftDnLinkMax
              _ => FftDnLinkAverage
            }
        }
      "band_multiplier" | "bm" =>
        band_multiplier = pcm_filter_float(filter, key, value, 0.2, 5.0)
      "sample_noise" | "sn" =>
        sample_noise_mode = match value {
          "none" => FftDnSampleNone
          "start" | "begin" => FftDnSampleStart
          "stop" | "end" => FftDnSampleStop
          _ =>
            match pcm_filter_int(filter, key, value, 0, 2) {
              0 => FftDnSampleNone
              1 => FftDnSampleStart
              _ => FftDnSampleStop
            }
        }
      "gain_smooth" | "gs" =>
        gain_smooth = pcm_filter_int(filter, key, value, 0, 50)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AFftDn(
    noise_reduction~,
    noise_floor~,
    noise_type~,
    band_noise~,
    residual_floor~,
    track_noise~,
    track_residual~,
    output_mode~,
    ratio~,
    floor_offset~,
    noise_floor_link~,
    band_multiplier~,
    sample_noise_mode~,
    gain_smooth~,
  )
}

///|
/// An `AV_OPT_TYPE_FLOAT` option: the range holds for the parsed value;
/// the option then stores it as a float.
fn pcm_filter_float(
  filter : String,
  key : String,
  value : String,
  min : Double,
  max : Double,
) -> Double raise {
  Float::from_double(pcm_filter_number(filter, key, value, min, max)).to_double()
}
