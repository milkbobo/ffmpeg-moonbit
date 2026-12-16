// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_superequalizer.c.
// Copyright (c) 2002 Naoki Shibata
// Copyright (c) 2017 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "superequalizer defaults and named gains parse as upstream" {
  guard decode_audio_parse_edits("superequalizer")[0]
    is SuperEqualizer(gains~) else {
    fail("expected superequalizer")
  }
  assert_eq(gains.length(), 18)
  for i in 0..<18 {
    assert_eq(gains[i], Float::from_double(1.0))
  }
  guard decode_audio_parse_edits(
      "superequalizer=1b=2:2b=0:17b=19.5:18b=20",
    )[0]
    is SuperEqualizer(gains~) else {
    fail("expected superequalizer")
  }
  assert_eq(gains[0], Float::from_double(2.0))
  assert_eq(gains[1], Float::from_double(0.0))
  assert_eq(gains[16], Float::from_double(19.5))
  assert_eq(gains[17], Float::from_double(20.0))
  assert_eq(gains[2], Float::from_double(1.0))
}

///|
test "superequalizer positional arguments fill the 18 bands" {
  guard decode_audio_parse_edits(
      "superequalizer=2:1.5:1:1:1:1:1:1:1:1:1:1:1:1:1:1:1:0.5",
    )[0]
    is SuperEqualizer(gains~) else {
    fail("expected superequalizer")
  }
  assert_eq(gains[0], Float::from_double(2.0))
  assert_eq(gains[1], Float::from_double(1.5))
  assert_eq(gains[17], Float::from_double(0.5))
  // The range checks the parsed value, then the option stores a float.
  guard decode_audio_parse_edits("superequalizer=5b=0.1:6b=19.9")[0]
    is SuperEqualizer(gains~) else {
    fail("expected superequalizer")
  }
  assert_eq(gains[4], Float::from_double(0.1))
  assert_eq(gains[5], Float::from_double(19.9))
  guard decode_audio_parse_edits("superequalizer=4:5")[0]
    is SuperEqualizer(gains~) else {
    fail("expected superequalizer")
  }
  assert_eq(gains[0], Float::from_double(4.0))
  assert_eq(gains[1], Float::from_double(5.0))
  assert_eq(gains[2], Float::from_double(1.0))
}

///|
test "superequalizer rejects out-of-range and unknown options" {
  let bad = [
    "superequalizer=1b=-0.1", "superequalizer=18b=20.1",
    "superequalizer=0b=1", "superequalizer=19b=1", "superequalizer=bogus=1",
    "superequalizer=1:2:3:4:5:6:7:8:9:10:11:12:13:14:15:16:17:18:19",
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
