// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afwtdn.c.
// Copyright (c) 2020 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_afwtdn(options : String) -> PcmEdit raise {
  let filter = "afwtdn"
  let mut sigma = 0.0
  let mut levels = 10
  let mut wavelet : @avfilter.AfwtdnWavelet = Sym10
  let mut percent = 85.0
  let mut profile = false
  let mut adaptive = false
  let mut nb_samples = 8192
  let mut softness = 1.0
  let keys = [
    "sigma", "levels", "wavet", "percent", "profile", "adaptive", "samples",
    "softness",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "sigma" => sigma = pcm_filter_number(filter, key, value, 0.0, 1.0)
      "levels" => levels = pcm_filter_int(filter, key, value, 1, 12)
      "wavet" =>
        wavelet = match @avfilter.AfwtdnWavelet::from_name(value) {
          Some(w) => w
          None => fail("decode-audio: unsupported \{filter} wavet \{value}")
        }
      "percent" => percent = pcm_filter_number(filter, key, value, 0.0, 100.0)
      "profile" => profile = pcm_effect_flag(filter, key, value)
      "adaptive" => adaptive = pcm_effect_flag(filter, key, value)
      "samples" => nb_samples = pcm_filter_int(filter, key, value, 512, 65536)
      "softness" => softness = pcm_filter_number(filter, key, value, 0.0, 10.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AFwtdn(
    sigma~,
    levels~,
    wavelet~,
    percent~,
    profile~,
    adaptive~,
    nb_samples~,
    softness~,
  )
}
