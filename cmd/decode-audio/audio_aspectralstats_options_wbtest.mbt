// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_aspectralstats.c and libavfilter/window_func.h.
// Copyright (c) 2021 Paul B Mahol
// Copyright (c) 2015 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "aspectralstats defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("aspectralstats")
    is [AspectralStats(win_size~, win_func~, overlap~, measure~)] else {
    fail("expected aspectralstats")
  }
  assert_eq(win_size, 2048)
  assert_eq(win_func, @avfilter.WFUNC_HANNING)
  assert_true(overlap == Float::from_double(0.5))
  assert_eq(measure, 0xffffffffffffffffUL)
  guard decode_audio_parse_edits(
      "aspectralstats=win_size=1024:win_func=blackman:overlap=0.25:measure=mean+crest",
    )
    is [AspectralStats(win_size~, win_func~, overlap~, measure~)] else {
    fail("expected aspectralstats")
  }
  assert_eq(win_size, 1024)
  assert_eq(win_func, @avfilter.WFUNC_BLACKMAN)
  assert_true(overlap == Float::from_double(0.25))
  assert_eq(measure, (1UL << 0) | (1UL << 8))
  guard
    decode_audio_parse_edits(
      "aspectralstats=measure=-mean+mean:win_func=hanning",
    )
    is [AspectralStats(win_func~, measure~, ..)] else {
    fail("expected aspectralstats")
  }
  assert_eq(win_func, @avfilter.WFUNC_HANNING)
  assert_eq(measure, 0xffffffffffffffffUL)
}

///|
test "aspectralstats positional arguments and measure flags" {
  guard decode_audio_parse_edits("aspectralstats=512:kaiser:0.75:none+flux+rolloff")
    is [AspectralStats(win_size~, win_func~, overlap~, measure~)] else {
    fail("expected aspectralstats")
  }
  assert_eq(win_size, 512)
  assert_eq(win_func, @avfilter.WFUNC_KAISER)
  assert_true(overlap == Float::from_double(0.75))
  assert_eq(measure, (1UL << 9) | (1UL << 12))
  guard decode_audio_parse_edits("aspectralstats=measure=-mean")
    is [AspectralStats(measure~, ..)] else {
    fail("expected aspectralstats")
  }
  assert_eq(measure, 0xffffffffffffffffUL ^ 1UL)
}

///|
test "aspectralstats rejects out-of-range and unknown options" {
  let bad = [
    "aspectralstats=win_size=31", "aspectralstats=win_size=65537",
    "aspectralstats=win_size=abc", "aspectralstats=win_func=bogus",
    "aspectralstats=overlap=-0.1", "aspectralstats=overlap=1.1",
    "aspectralstats=measure=1", "aspectralstats=measure=bogus",
    "aspectralstats=measure=mean+", "aspectralstats=measure=-",
    "aspectralstats=bogus=1", "aspectralstats=2048:hann:0.5:all:1",
  ]
  for chain in bad {
    let mut rejected = false
    ignore(decode_audio_parse_edits(chain)) catch {
      _ => rejected = true
    }
    if !rejected {
      fail("\{chain} should have been rejected")
    }
  }
}
