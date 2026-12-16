// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_silencedetect.c, for the CLI's silencedetect parsing.
// Copyright (c) 2012 Clément Bœsch
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "silencedetect options parse defaults, aliases and positional order" {
  guard decode_audio_parse_edits("silencedetect")[:]
    is [SilenceDetect(noise~, duration~, mono~)] else {
    fail("expected silencedetect")
  }
  assert_eq(noise, 0.001)
  guard duration is Microseconds(microseconds) else {
    fail("expected a duration in microseconds")
  }
  assert_eq(microseconds, 2000000L)
  assert_true(!mono)
  guard decode_audio_parse_edits("silencedetect=n=0.05:d=0.25:m=1")[:]
    is [SilenceDetect(noise~, duration~, mono~)] else {
    fail("expected silencedetect")
  }
  assert_eq(noise, 0.05)
  guard duration is Microseconds(microseconds) else {
    fail("expected a duration in microseconds")
  }
  assert_eq(microseconds, 250000L)
  assert_true(mono)
  guard decode_audio_parse_edits("silencedetect=0.05:0.25:1")[:]
    is [SilenceDetect(noise~, duration~, mono~)] else {
    fail("expected silencedetect")
  }
  assert_eq(noise, 0.05)
  guard duration is Microseconds(microseconds) else {
    fail("expected a duration in microseconds")
  }
  assert_eq(microseconds, 250000L)
  assert_true(mono)
}

///|
test "silencedetect rejects invalid options" {
  let bad = [
    "silencedetect=n=-0.1", "silencedetect=noise=bad",
    "silencedetect=d=86400.1", "silencedetect=m=maybe",
    "silencedetect=unknown=1", "silencedetect=0.01:0.1:0:extra",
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

///|
test "silencedetect apply logs intervals and passes audio through" {
  let mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  mux.write_samples([0, 0, 8192, 0, 0, 0])
  let audio = @avf.decode_audio_file(mux.finish())
  pcm_stat_lines.val.clear()
  let result = decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits("silencedetect=d=0.00025"),
    integer_output=true,
  )
  assert_eq(result.samples(), audio.samples())
  let lines = pcm_stat_lines.val.copy()
  pcm_stat_lines.val.clear()
  assert_eq(lines, [
    "[Parsed_silencedetect] silence_start: 0",
    "[Parsed_silencedetect] silence_end: 0.00025 | silence_duration: 0.00025",
    "[Parsed_silencedetect] silence_start: 0.000375",
    "[Parsed_silencedetect] silence_end: 0.00075 | silence_duration: 0.000375",
  ])
}
