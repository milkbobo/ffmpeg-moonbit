// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_headphone.c.
// Copyright (C) 2017 Paul B Mahol
// Copyright (C) 2013-2015 Andreas Fuchs, Wolfgang Hrauda
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_headphone(options : String) -> PcmEdit raise {
  let filter = "headphone"
  let mut map = ""
  let mut map_set = false
  let mut gain = Float::from_double(0.0)
  let mut lfe_gain = Float::from_double(0.0)
  let mut kind : @avfilter.HeadphoneType = @avfilter.HeadphoneFrequency
  let mut size : Int32 = 1024
  let mut hrir_format : @avfilter.HeadphoneHrirFormat = @avfilter.HrirStereo
  let keys = ["map", "gain", "lfe", "type", "size", "hrir"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "map" => {
        map = value
        map_set = true
      }
      "gain" =>
        gain = Float::from_double(
          pcm_filter_number(filter, key, value, -20.0, 40.0),
        )
      "lfe" =>
        lfe_gain = Float::from_double(
          pcm_filter_number(filter, key, value, -20.0, 40.0),
        )
      "type" =>
        kind = match value {
          "time" | "0" => @avfilter.HeadphoneTime
          "freq" | "1" => @avfilter.HeadphoneFrequency
          _ => fail("decode-audio: unsupported \{filter} type \{value}")
        }
      "size" => size = pcm_filter_int(filter, key, value, 1024, 96000)
      "hrir" =>
        hrir_format = match value {
          "stereo" | "0" => @avfilter.HrirStereo
          "multich" | "1" => @avfilter.HrirMultiChannel
          _ => fail("decode-audio: unsupported \{filter} hrir \{value}")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  guard map_set && map != "" else {
    fail("decode-audio: headphone requires map")
  }
  Headphone({ map, gain, lfe_gain, kind, size, hrir_format })
}
