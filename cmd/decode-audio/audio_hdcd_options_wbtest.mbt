// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_hdcd.c, for the CLI's hdcd parsing.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "hdcd parses its options" {
  guard
    decode_audio_parse_edits(
        "hdcd=process_stereo=0:cdt_ms=500:force_pe=1:analyze_mode=cdt:bits_per_sample=24:disable_autoconvert=1",
      )[:]
      is
      [Hdcd(
        process_stereo~,
        cdt_ms~,
        force_pe~,
        analyze_mode~,
        bits_per_sample~,
      )] else {
    fail("expected hdcd")
  }
  assert_false(process_stereo)
  assert_eq(cdt_ms, 500)
  assert_true(force_pe)
  assert_true(analyze_mode is @avfilter.HdcdAnalyzeMode::Cdt)
  assert_eq(bits_per_sample, 24)
}

///|
test "hdcd keeps its upstream defaults" {
  guard
    decode_audio_parse_edits("hdcd")[:]
      is
      [Hdcd(
        process_stereo~,
        cdt_ms~,
        force_pe~,
        analyze_mode~,
        bits_per_sample~,
      )] else {
    fail("expected hdcd")
  }
  assert_true(process_stereo)
  assert_eq(cdt_ms, 2000)
  assert_false(force_pe)
  assert_true(analyze_mode is @avfilter.HdcdAnalyzeMode::Off)
  assert_eq(bits_per_sample, 16)
}

///|
test "hdcd accepts the numeric spellings of its enums and booleans" {
  guard
    decode_audio_parse_edits("hdcd=process_stereo=false:force_pe=true:analyze_mode=4")[:]
      is
      [Hdcd(process_stereo~, force_pe~, analyze_mode~, ..)] else {
    fail("expected hdcd")
  }
  assert_false(process_stereo)
  assert_true(force_pe)
  assert_true(analyze_mode is @avfilter.HdcdAnalyzeMode::Tgm)
  for pair in [
      ("off", 0), ("0", 0), ("lle", 1), ("1", 1), ("pe", 2),
      ("2", 2), ("cdt", 3), ("3", 3), ("tgm", 4), ("4", 4),
    ] {
    let (spelling, want) = pair
    guard
      decode_audio_parse_edits("hdcd=analyze_mode=\{spelling}")[:]
        is
        [Hdcd(analyze_mode~, ..)] else {
      fail("expected hdcd")
    }
    let got = match analyze_mode {
      Off => 0
      Lle => 1
      Pe => 2
      Cdt => 3
      Tgm => 4
    }
    assert_eq(got, want)
  }
}

///|
test "hdcd rejects malformed options" {
  for options in [
      "hdcd=cdt_ms=99", "hdcd=cdt_ms=60001", "hdcd=cdt_ms=abc",
      "hdcd=process_stereo=maybe", "hdcd=force_pe=2", "hdcd=analyze_mode=5",
      "hdcd=analyze_mode=loud", "hdcd=bits_per_sample=32",
      "hdcd=bits_per_sample=20.0", "hdcd=stereo=0",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid)
  }
}
