// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_astats.c and libavutil/opt.c (flag parsing).
// MoonBit CLI adaptation by the project contributors, 2026-12-13.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// A flags option of `names`: the first name without a sign replaces
/// the default, a leading `+` or `-` adds to or removes from it, and
/// every later name adds or removes from what is there.
fn pcm_filter_flags(
  filter : String,
  key : String,
  text : String,
  names : Array[String],
  default : UInt64,
) -> UInt64 raise {
  let bits_of = fn(name : String) -> UInt64 raise {
    match name {
      "none" => 0UL
      "all" => 0xffffffffffffffffUL
      _ =>
        match @avfilter.astats_measure(name) {
          Some(bit) => bit
          None =>
            if names.contains(name) {
              fail("decode-audio: \{filter} \{key} got \{name}")
            } else {
              fail("decode-audio: unsupported \{filter} \{key} name \{name}")
            }
        }
    }
  }
  let mut value = default
  let mut sign = ""
  let mut name = ""
  let mut first = true
  let term = fn(name : String) -> Unit raise {
    guard name != "" else {
      fail("decode-audio: \{filter} \{key} got an empty flag")
    }
    let bits = bits_of(name)
    if first {
      if sign == "" {
        value = 0UL
      }
      first = false
    }
    if sign == "-" {
      value = value & (bits ^ 0xffffffffffffffffUL)
    } else {
      value = value | bits
    }
  }
  for ch in text {
    if ch == '+' || ch == '-' {
      // A sign in front of the first name modifies the default.
      if !(first && name == "") {
        term(name)
      }
      sign = ch.to_string()
      name = ""
    } else {
      name = name + ch.to_string()
    }
  }
  term(name)
  value
}

///|
fn pcm_parse_astats(options : String) -> PcmEdit raise {
  let filter = "astats"
  let names = [
    "none", "all", "Bit_depth", "Crest_factor", "DC_offset", "Dynamic_range",
    "Entropy", "Flat_factor", "Max_difference", "Max_level", "Mean_difference",
    "Min_difference", "Min_level", "Noise_floor", "Noise_floor_count",
    "Number_of_Infs", "Number_of_NaNs", "Number_of_denormals",
    "Number_of_samples", "Peak_count", "Peak_level", "RMS_difference",
    "RMS_level", "RMS_peak", "RMS_trough", "Zero_crossings",
    "Zero_crossings_rate", "Abs_Peak_count",
  ]
  let mut length = 0.05
  let mut perchannel = 0xffffffffffffffffUL
  let mut overall = 0xffffffffffffffffUL
  for pair in pcm_effect_options(filter, options, ["length"]) {
    let (key, value) = pair
    match key {
      "length" => length = pcm_filter_number(filter, key, value, 0.0, 10.0)
      "measure_perchannel" =>
        perchannel = pcm_filter_flags(filter, key, value, names, perchannel)
      "measure_overall" =>
        overall = pcm_filter_flags(filter, key, value, names, overall)
      // Both act on frames, which this command line does not have.
      "metadata" =>
        if !(value == "0" || value == "false") {
          fail(
            "decode-audio: astats metadata=1 needs frames to attach metadata to; use the log output",
          )
        }
      "reset" =>
        if value != "0" {
          fail("decode-audio: astats reset counts frames, which --af has no size for")
        }
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  AStats(length~, perchannel~, overall~)
}

///|
test "astats parses its options" {
  guard decode_audio_parse_edits("astats")[:] is [AStats(length~, perchannel~, overall~)]
  else {
    fail("expected astats")
  }
  assert_eq(length, 0.05)
  assert_eq(perchannel, 0xffffffffffffffffUL)
  assert_eq(overall, 0xffffffffffffffffUL)
  guard
    decode_audio_parse_edits(
      "astats=length=0.1:measure_perchannel=Min_level+Peak_level:measure_overall=none",
    )[:]
    is [AStats(length~, perchannel~, overall~)]
  else {
    fail("expected astats")
  }
  assert_eq(length, 0.1)
  assert_eq(perchannel, (1UL << 1) | (1UL << 7))
  assert_eq(overall, 0UL)
  guard
    decode_audio_parse_edits("astats=0.5:measure_perchannel=-Entropy")[:]
    is [AStats(length~, perchannel~, ..)]
  else {
    fail("expected astats")
  }
  assert_eq(length, 0.5)
  assert_eq(perchannel, 0xffffffffffffffffUL ^ (1UL << 24))
  assert_true(
    decode_audio_parse_edits("astats=metadata=0:reset=0")[:] is
    [AStats(..)],
  )
  for bad in [
    "astats=foo", "astats=metadata=1", "astats=reset=2", "astats=length=11",
    "astats=measure_perchannel=Nonsense", "astats=measure_overall=Min_level+",
    "astats=measure_perchannel=1",
  ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(bad))
      false
    } catch {
      _ => true
    }
    assert_true(invalid)
  }
}

