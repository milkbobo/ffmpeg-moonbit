// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_anequalizer.c.
// Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen and others
// Copyright (c) 2015 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The bands, each read by `sscanf("c%d f=%lf w=%lf g=%lf t=%d")` upstream,
/// separated by `|`. The video options are accepted and ignored, except
/// that drawing the curves needs the video output this CLI does not have.
fn pcm_parse_anequalizer(options : String) -> PcmEdit raise {
  let filter = "anequalizer"
  let mut params = ""
  let mut bare = ""
  if options != "" {
    for piece in options.split(":") {
      let piece = piece.to_owned()
      if piece.has_prefix("params=") {
        params = piece[7:].to_owned()
      } else if piece.has_prefix("curves=") {
        guard !pcm_effect_flag(filter, "curves", piece[7:].to_owned()) else {
          fail("decode-audio: anequalizer curves need the video output, which is not supported")
        }
      } else if
        piece.has_prefix("size=") ||
        piece.has_prefix("mgain=") ||
        piece.has_prefix("fscale=") ||
        piece.has_prefix("colors=") {
        // Only the video output reads these.
        ignore(piece)
      } else {
        bare = if bare == "" { piece } else { bare + ":" + piece }
      }
    }
    if params == "" {
      params = bare
    }
  }
  let bands : Array[@avfilter.ANEqualizerBand] = []
  if params != "" {
    for arg in params.split("|") {
      bands.push(anequalizer_scan_band(arg.to_owned()))
    }
  }
  ANEqualizer(bands)
}

///|
fn[T] anequalizer_fail(arg : String) -> T raise {
  fail("decode-audio: anequalizer expects 'c<channel> f=<hz> w=<hz> g=<db> [t=<type>]', got \{arg}")
}

///|
fn anequalizer_skip_spaces(text : String, from : Int) -> Int {
  let mut at = from
  while at < text.length() && (text[at] == ' ' || text[at] == '\t') {
    at += 1
  }
  at
}

///|
fn anequalizer_scan_int(text : String, from : Int) -> (Int, Int)? {
  let at = anequalizer_skip_spaces(text, from)
  let mut sign = 1
  let mut digits = at
  if digits < text.length() && (text[digits] == '-' || text[digits] == '+') {
    if text[digits] == '-' {
      sign = -1
    }
    digits += 1
  }
  let start = digits
  let mut value = 0
  while digits < text.length() && text[digits] >= '0' && text[digits] <= '9' {
    value = value * 10 + (text[digits].to_int() - '0'.to_int())
    digits += 1
  }
  if digits == start {
    return None
  }
  Some((sign * value, digits))
}

///|
/// The longest prefix `strtod` reads: an optional sign, digits with an
/// optional fraction and an optional exponent.
fn anequalizer_scan_double(text : String, from : Int) -> (Double, Int)? {
  let at = anequalizer_skip_spaces(text, from)
  let mut end = at
  if end < text.length() && (text[end] == '-' || text[end] == '+') {
    end += 1
  }
  let digits_start = end
  while end < text.length() && text[end] >= '0' && text[end] <= '9' {
    end += 1
  }
  let mut digits = end > digits_start
  if end < text.length() && text[end] == '.' {
    end += 1
    let dot_start = end
    while end < text.length() && text[end] >= '0' && text[end] <= '9' {
      end += 1
    }
    digits = digits || end > dot_start
  }
  if !digits {
    return None
  }
  let mut number_end = end
  if end < text.length() && (text[end] == 'e' || text[end] == 'E') {
    let mut exp = end + 1
    if exp < text.length() && (text[exp] == '-' || text[exp] == '+') {
      exp += 1
    }
    let exp_start = exp
    while exp < text.length() && text[exp] >= '0' && text[exp] <= '9' {
      exp += 1
    }
    if exp > exp_start {
      number_end = exp
    }
  }
  let value = @string.parse_double(text[at:number_end].to_owned()) catch { _ => return None }
  Some((value, number_end))
}

///|
fn anequalizer_scan_band(arg : String) -> @avfilter.ANEqualizerBand raise {
  guard anequalizer_skip_spaces(arg, 0) < arg.length() &&
    arg[anequalizer_skip_spaces(arg, 0)] == 'c' else {
    anequalizer_fail(arg)
  }
  let (channel, start) = match anequalizer_scan_int(
      arg,
      anequalizer_skip_spaces(arg, 0) + 1,
    ) {
    Some(found) => found
    None => anequalizer_fail(arg)
  }
  let mut at = start
  let values = []
  let keys : Array[Char] = ['f', 'w', 'g']
  for key in keys {
    at = anequalizer_skip_spaces(arg, at)
    guard at < arg.length() && arg[at].to_int() == key.to_int() else {
      anequalizer_fail(arg)
    }
    at = anequalizer_skip_spaces(arg, at + 1)
    guard at < arg.length() && arg[at] == '=' else { anequalizer_fail(arg) }
    let (value, next) = match anequalizer_scan_double(arg, at + 1) {
      Some(found) => found
      None => anequalizer_fail(arg)
    }
    values.push(value)
    at = next
  }
  // The type is optional; an unreadable one leaves the default.
  let mut kind : @avfilter.ANEqualizerType = Butterworth
  let probe = anequalizer_skip_spaces(arg, at)
  if probe < arg.length() && arg[probe] == 't' {
    let after = anequalizer_skip_spaces(arg, probe + 1)
    if after < arg.length() && arg[after] == '=' {
      if anequalizer_scan_int(arg, after + 1) is Some((t, _)) {
        // av_clip to the three designs.
        kind = if t <= 0 {
          Butterworth
        } else if t == 1 {
          Chebyshev1
        } else {
          Chebyshev2
        }
      }
    }
  }
  { channel, freq: values[0], width: values[1], gain: values[2], kind }
}
