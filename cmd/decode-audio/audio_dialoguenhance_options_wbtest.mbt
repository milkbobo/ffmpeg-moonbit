// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_dialoguenhance.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "dialoguenhance defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("dialoguenhance")
    is [Remap(layout), DialogueEnhance(original~, enhance~, voice~)] else {
    fail("expected dialoguenhance")
  }
  assert_eq(layout, @avfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(original, 1.0)
  assert_eq(enhance, 1.0)
  assert_eq(voice, 2.0)
  guard decode_audio_parse_edits(
      "dialoguenhance=original=0.5:enhance=2.5:voice=12",
    )
    is [Remap(_), DialogueEnhance(original~, enhance~, voice~)] else {
    fail("expected dialoguenhance")
  }
  assert_eq(original, 0.5)
  assert_eq(enhance, 2.5)
  assert_eq(voice, 12.0)
}

///|
test "dialoguenhance positional arguments fill the upstream order" {
  guard decode_audio_parse_edits("dialoguenhance=0.25:1.5:8")
    is [Remap(_), DialogueEnhance(original~, enhance~, voice~)] else {
    fail("expected dialoguenhance")
  }
  assert_eq(original, 0.25)
  assert_eq(enhance, 1.5)
  assert_eq(voice, 8.0)
}

///|
test "dialoguenhance rejects out-of-range and unknown options" {
  let bad = [
    "dialoguenhance=original=-0.1", "dialoguenhance=original=1.1",
    "dialoguenhance=enhance=-0.1", "dialoguenhance=enhance=3.1",
    "dialoguenhance=voice=1.9", "dialoguenhance=voice=32.1",
    "dialoguenhance=bogus=1", "dialoguenhance=0.5:1:2:3",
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
