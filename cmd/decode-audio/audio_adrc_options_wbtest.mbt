// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adrc.c.
// Copyright (c) 2022 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "adrc defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("adrc")[0]
    is ADrc(transfer~, attack~, release~, channels~) else {
    fail("expected adrc")
  }
  assert_eq(transfer, "p")
  assert_eq(attack, 50.0)
  assert_eq(release, 100.0)
  assert_eq(channels, 0U)
  guard decode_audio_parse_edits(
      "adrc=transfer=p+6:attack=1:release=5:channels=FL+FR",
    )[0]
    is ADrc(transfer~, attack~, release~, channels~) else {
    fail("expected adrc")
  }
  assert_eq(transfer, "p+6")
  assert_eq(attack, 1.0)
  assert_eq(release, 5.0)
  assert_eq(channels, 3U)
}

///|
test "adrc positional arguments and channel layouts parse" {
  guard decode_audio_parse_edits(
      "adrc=if(gt(p\\,-20)\\,p\\,-20):10:20:stereo",
    )[0]
    is ADrc(transfer~, attack~, release~, channels~) else {
    fail("expected adrc")
  }
  assert_eq(transfer, "if(gt(p,-20),p,-20)")
  assert_eq(attack, 10.0)
  assert_eq(release, 20.0)
  assert_eq(channels, 3U)
  let cases : Array[(String, UInt32)] = [
    ("all", 0U), ("mono", 4U), ("FL", 1U), ("FR+FL", 3U), ("1", 1U),
    ("2c", 3U), ("0x603", 0x603U), ("5.1", 0x3FU),
  ]
  for item in cases {
    let (layout, mask) = item
    guard decode_audio_parse_edits("adrc=channels=\{layout}")[0]
      is ADrc(channels~, ..) else {
      fail("expected adrc")
    }
    assert_eq(channels, mask)
  }
}

///|
test "adrc rejects out-of-range and unknown options" {
  let bad = [
    "adrc=attack=0.9", "adrc=attack=1000.1", "adrc=release=4.9",
    "adrc=release=2000.1", "adrc=channels=bogus", "adrc=bogus=1",
    "adrc=p:10:20:all:extra",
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
