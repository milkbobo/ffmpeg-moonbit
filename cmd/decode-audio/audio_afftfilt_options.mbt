// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afftfilt.c and libavfilter/window_func.h.
// Copyright (c) 2016 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_window_func(
  filter : String,
  key : String,
  value : String,
) -> @avfilter.WindowFunc raise {
  match value {
    "rect" => WFUNC_RECT
    "hann" | "hanning" => WFUNC_HANNING
    "hamming" => WFUNC_HAMMING
    "blackman" => WFUNC_BLACKMAN
    "bartlett" => WFUNC_BARTLETT
    "welch" => WFUNC_WELCH
    "flattop" => WFUNC_FLATTOP
    "bharris" => WFUNC_BHARRIS
    "bnuttall" => WFUNC_BNUTTALL
    "sine" => WFUNC_SINE
    "nuttall" => WFUNC_NUTTALL
    "bhann" => WFUNC_BHANN
    "lanczos" => WFUNC_LANCZOS
    "gauss" => WFUNC_GAUSS
    "tukey" => WFUNC_TUKEY
    "dolph" => WFUNC_DOLPH
    "cauchy" => WFUNC_CAUCHY
    "parzen" => WFUNC_PARZEN
    "poisson" => WFUNC_POISSON
    "bohman" => WFUNC_BOHMAN
    "kaiser" => WFUNC_KAISER
    _ =>
      match pcm_filter_int(filter, key, value, 0, 20) {
        0 => WFUNC_RECT
        1 => WFUNC_HANNING
        2 => WFUNC_HAMMING
        3 => WFUNC_BLACKMAN
        4 => WFUNC_BARTLETT
        5 => WFUNC_WELCH
        6 => WFUNC_FLATTOP
        7 => WFUNC_BHARRIS
        8 => WFUNC_BNUTTALL
        9 => WFUNC_SINE
        10 => WFUNC_NUTTALL
        11 => WFUNC_BHANN
        12 => WFUNC_LANCZOS
        13 => WFUNC_GAUSS
        14 => WFUNC_TUKEY
        15 => WFUNC_DOLPH
        16 => WFUNC_CAUCHY
        17 => WFUNC_PARZEN
        18 => WFUNC_POISSON
        19 => WFUNC_BOHMAN
        _ => WFUNC_KAISER
      }
  }
}

///|
fn pcm_parse_afftfilt(options : String) -> PcmEdit raise {
  let filter = "afftfilt"
  let mut real = "re"
  let mut imag = "im"
  let mut win_size = 4096
  let mut win_func : @avfilter.WindowFunc = WFUNC_HANNING
  let mut overlap : Float = Float::from_double(0.75)
  let keys = ["real", "imag", "win_size", "win_func", "overlap"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "real" => real = value
      "imag" => imag = value
      "win_size" => win_size = pcm_filter_int(filter, key, value, 16, 131072)
      "win_func" => win_func = pcm_parse_window_func(filter, key, value)
      "overlap" =>
        overlap = Float::from_double(
          pcm_filter_float(filter, key, value, 0.0, 1.0),
        )
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AFftFilt(real~, imag~, win_size~, win_func~, overlap~)
}
