// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_amultiply.c and af_axcorrelate.c, for the CLI parsing.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "axcorrelate parses its options" {
  guard decode_audio_parse_edits("axcorrelate=size=64:algo=slow")[:]
    is [AXCorrelate(size~, algo~)] else {
    fail("expected axcorrelate")
  }
  assert_eq(size, 64)
  assert_true(algo is Slow)
  guard decode_audio_parse_edits("axcorrelate")[:] is [AXCorrelate(size~, algo~)] else {
    fail("expected defaults")
  }
  assert_eq(size, 256)
  assert_true(algo is Best)
  guard decode_audio_parse_edits("axcorrelate=algo=1")[:] is [AXCorrelate(size~, algo~)] else {
    fail("expected numeric algo")
  }
  assert_true(algo is Fast)
}

///|
test "amultiply and axcorrelate reject bad options" {
  for options in ["amultiply=size=4", "axcorrelate=size=1", "axcorrelate=size=131073",
      "axcorrelate=algo=hasty", "axcorrelate=window=4", "axcorrelate=algo=3"] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}
