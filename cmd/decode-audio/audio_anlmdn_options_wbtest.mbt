// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_anlmdn.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "anlmdn defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("anlmdn")[0]
    is ANlmdn(strength~, patch~, research~, smooth~, output~) else {
    fail("expected anlmdn")
  }
  assert_eq(strength, 0.00001)
  assert_eq(patch, 2000L)
  assert_eq(research, 6000L)
  assert_eq(smooth, 11.0)
  assert_eq(output, Output)
  guard decode_audio_parse_edits("anlmdn=s=0.5:p=3ms:r=0.02:o=n:m=2.5")[0]
    is ANlmdn(strength~, patch~, research~, smooth~, output~) else {
    fail("expected anlmdn")
  }
  assert_eq(strength, 0.5)
  assert_eq(patch, 3000L)
  assert_eq(research, 20000L)
  assert_eq(smooth, 2.5)
  assert_eq(output, Noise)
}

///|
test "anlmdn positional arguments and integer output modes parse" {
  guard decode_audio_parse_edits("anlmdn=0.001:0.003:0.01:2:20")[0]
    is ANlmdn(strength~, patch~, research~, smooth~, output~) else {
    fail("expected anlmdn")
  }
  assert_eq(strength, 0.001)
  assert_eq(patch, 3000L)
  assert_eq(research, 10000L)
  assert_eq(smooth, 20.0)
  assert_eq(output, Noise)
  guard decode_audio_parse_edits("anlmdn=o=0")[0]
    is ANlmdn(output~, ..) else {
    fail("expected anlmdn")
  }
  assert_eq(output, Input)
  guard decode_audio_parse_edits("anlmdn=p=1500us")[0]
    is ANlmdn(patch~, ..) else {
    fail("expected anlmdn")
  }
  assert_eq(patch, 1500L)
}

///|
test "anlmdn rejects out-of-range and unknown options" {
  let bad = [
    "anlmdn=s=0", "anlmdn=s=10001", "anlmdn=p=0.0005", "anlmdn=p=0.11", "anlmdn=p=1000",
    "anlmdn=p=500us", "anlmdn=r=0.001", "anlmdn=r=0.4", "anlmdn=o=3", "anlmdn=o=x", "anlmdn=m=0.5",
    "anlmdn=m=1001", "anlmdn=bogus=1",
  ]
  for chain in bad {
    let ok = (try {
      ignore(decode_audio_parse_edits(chain))
      true
    } catch {
      _ => false
    })
    assert_false(ok)
  }
}
