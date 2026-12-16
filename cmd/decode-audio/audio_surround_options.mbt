// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_surround.c.
// Copyright (c) 2017 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// A `chl_in` or `chl_out` option: a layout name, a `FL+FR` list, a mask or
/// an `Nc` channel count, as `av_channel_layout_from_string` accepts.
fn pcm_surround_layout(
  filter : String,
  key : String,
  value : String,
) -> UInt32 raise {
  guard @avfilter.av_channel_list_from_string(value) is Some(bits) else {
    fail(
      "decode-audio: unable to parse \{filter} \"\{key}\" option value \"\{value}\" as channel layout",
    )
  }
  let mut mask = 0U
  for bit in bits {
    let flag = 1U << bit
    guard (mask & flag) == 0U else {
      fail("decode-audio: duplicate \{filter} \"\{key}\" channel in layout \"\{value}\"")
    }
    mask = mask | flag
  }
  guard mask != 0U else {
    fail("decode-audio: \{filter} \"\{key}\" needs a nonempty channel layout")
  }
  mask
}

///|
/// A `Float` option with an upstream range; the option stores the value as
/// a 32-bit float after the range check.
fn pcm_surround_float(
  filter : String,
  key : String,
  value : String,
  min : Double,
  max : Double,
) -> Float raise {
  Float::from_double(pcm_filter_number(filter, key, value, min, max))
}

///|
fn pcm_parse_surround(options : String) -> PcmEdit raise {
  let filter = "surround"
  let mut chl_out = 0x3FU
  let mut chl_in = 0x3U
  let mut level_in = Float::from_double(1.0)
  let mut level_out = Float::from_double(1.0)
  let mut lfe = true
  let mut lfe_low : Int32 = 128
  let mut lfe_high : Int32 = 256
  let mut lfe_mode : Int32 = 0
  let mut smooth = Float::from_double(0.0)
  let mut angle = Float::from_double(90.0)
  let mut focus = Float::from_double(0.0)
  let f_i = Array::make(9, Float::from_double(1.0))
  let f_o = Array::make(9, Float::from_double(1.0))
  let mut all_x = Float::from_double(-1.0)
  let mut all_y = Float::from_double(-1.0)
  let f_x = Array::make(9, Float::from_double(0.5))
  let f_y = Array::make(9, Float::from_double(0.5))
  let mut win_size : Int32 = 4096
  let mut win_func : @avfilter.WindowFunc = WFUNC_HANNING
  let mut overlap = Float::from_double(0.5)
  let keys = [
    "chl_out", "chl_in", "level_in", "level_out", "lfe", "lfe_low",
    "lfe_high", "lfe_mode", "smooth", "angle", "focus", "fc_in", "fc_out",
    "fl_in", "fl_out", "fr_in", "fr_out", "sl_in", "sl_out", "sr_in",
    "sr_out", "bl_in", "bl_out", "br_in", "br_out", "bc_in", "bc_out",
    "lfe_in", "lfe_out", "allx", "ally", "fcx", "flx", "frx", "blx", "brx",
    "slx", "srx", "bcx", "fcy", "fly", "fry", "bly", "bry", "sly", "sry",
    "bcy", "win_size", "win_func", "overlap",
  ]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "chl_out" => chl_out = pcm_surround_layout(filter, key, value)
      "chl_in" => chl_in = pcm_surround_layout(filter, key, value)
      "level_in" => level_in = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "level_out" =>
        level_out = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "lfe" => lfe = pcm_parse_bool(filter, value)
      "lfe_low" => lfe_low = pcm_filter_int(filter, key, value, 0, 256)
      "lfe_high" => lfe_high = pcm_filter_int(filter, key, value, 0, 512)
      "lfe_mode" =>
        lfe_mode = match value {
          "add" | "0" => 0
          "sub" | "1" => 1
          _ => fail("decode-audio: unsupported \{filter} lfe_mode \{value}")
        }
      "smooth" => smooth = pcm_surround_float(filter, key, value, 0.0, 1.0)
      "angle" => angle = pcm_surround_float(filter, key, value, 0.0, 360.0)
      "focus" => focus = pcm_surround_float(filter, key, value, -1.0, 1.0)
      "fc_in" => f_i[2] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "fc_out" => f_o[2] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "fl_in" => f_i[0] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "fl_out" => f_o[0] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "fr_in" => f_i[1] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "fr_out" => f_o[1] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "sl_in" => f_i[7] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "sl_out" => f_o[7] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "sr_in" => f_i[8] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "sr_out" => f_o[8] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "bl_in" => f_i[4] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "bl_out" => f_o[4] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "br_in" => f_i[5] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "br_out" => f_o[5] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "bc_in" => f_i[6] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "bc_out" => f_o[6] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "lfe_in" => f_i[3] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "lfe_out" => f_o[3] = pcm_surround_float(filter, key, value, 0.0, 10.0)
      "allx" => all_x = pcm_surround_float(filter, key, value, -1.0, 15.0)
      "ally" => all_y = pcm_surround_float(filter, key, value, -1.0, 15.0)
      "fcx" => f_x[2] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "flx" => f_x[0] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "frx" => f_x[1] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "blx" => f_x[4] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "brx" => f_x[5] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "slx" => f_x[7] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "srx" => f_x[8] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "bcx" => f_x[6] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "fcy" => f_y[2] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "fly" => f_y[0] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "fry" => f_y[1] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "bly" => f_y[4] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "bry" => f_y[5] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "sly" => f_y[7] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "sry" => f_y[8] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "bcy" => f_y[6] = pcm_surround_float(filter, key, value, 0.06, 15.0)
      "win_size" => win_size = pcm_filter_int(filter, key, value, 1024, 65536)
      "win_func" => win_func = pcm_parse_window_func(filter, key, value)
      "overlap" => overlap = pcm_surround_float(filter, key, value, 0.0, 1.0)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  Surround({
    chl_out,
    chl_in,
    level_in,
    level_out,
    lfe,
    lfe_low,
    lfe_high,
    lfe_mode,
    smooth,
    angle,
    focus,
    f_i,
    f_o,
    all_x,
    all_y,
    f_x,
    f_y,
    win_size,
    win_func,
    overlap,
  })
}
