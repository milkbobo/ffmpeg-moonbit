// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_apsyclip.c.
// Copyright (c) 2014 - 2021 Jason Jang
// Copyright (c) 2021 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "apsyclip defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("apsyclip")
    is [
      ApsyClip(
        level_in~,
        level_out~,
        clip~,
        diff_only~,
        adaptive~,
        iterations~,
        auto_level~,
      ),
    ] else {
    fail("expected apsyclip")
  }
  assert_eq(level_in, 1.0)
  assert_eq(level_out, 1.0)
  assert_eq(clip, 1.0)
  assert_eq(diff_only, false)
  assert_eq(adaptive, 0.5)
  assert_eq(iterations, 10)
  assert_eq(auto_level, false)
  guard decode_audio_parse_edits(
      "apsyclip=level_in=4:level_out=0.5:clip=0.25:diff=1:adaptive=0:iterations=20:level=1",
    )
    is [
      ApsyClip(
        level_in~,
        level_out~,
        clip~,
        diff_only~,
        adaptive~,
        iterations~,
        auto_level~,
      ),
    ] else {
    fail("expected apsyclip")
  }
  assert_eq(level_in, 4.0)
  assert_eq(level_out, 0.5)
  assert_eq(clip, 0.25)
  assert_eq(diff_only, true)
  assert_eq(adaptive, 0.0)
  assert_eq(iterations, 20)
  assert_eq(auto_level, true)
  guard decode_audio_parse_edits("apsyclip=diff=true:level=on")
    is [ApsyClip(diff_only=true, auto_level=true, ..)] else {
    fail("expected apsyclip")
  }
}

///|
test "apsyclip positional arguments fill the upstream order" {
  guard decode_audio_parse_edits("apsyclip=4:0.5:0.25:1:0.2:15:1")
    is [
      ApsyClip(
        level_in~,
        level_out~,
        clip~,
        diff_only~,
        adaptive~,
        iterations~,
        auto_level~,
      ),
    ] else {
    fail("expected apsyclip")
  }
  assert_eq(level_in, 4.0)
  assert_eq(level_out, 0.5)
  assert_eq(clip, 0.25)
  assert_eq(diff_only, true)
  assert_eq(adaptive, 0.2)
  assert_eq(iterations, 15)
  assert_eq(auto_level, true)
}

///|
test "apsyclip rejects out-of-range and unknown options" {
  let bad = [
    "apsyclip=level_in=0.015", "apsyclip=level_in=64.1",
    "apsyclip=level_out=0.015", "apsyclip=level_out=64.1",
    "apsyclip=clip=0.015", "apsyclip=clip=1.1", "apsyclip=adaptive=-0.1",
    "apsyclip=adaptive=1.1", "apsyclip=iterations=0",
    "apsyclip=iterations=21", "apsyclip=diff=2", "apsyclip=level=maybe",
    "apsyclip=bogus=1", "apsyclip=0:1:1:0:0.5:10:0:1",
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
