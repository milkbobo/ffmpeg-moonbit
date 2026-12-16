// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/aeval.c, for the CLI's aeval parsing.
// Copyright (c) 2011 Stefano Sabatini
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "aeval options parse expressions and channel layout" {
  guard decode_audio_parse_edits("aeval=n")[:] is [Aeval(exprs~, channel_layout~)]
  else {
    fail("expected an aeval filter")
  }
  assert_eq(exprs, "n")
  assert_eq(channel_layout, "")
  guard decode_audio_parse_edits(
      "aeval=exprs=val(ch)|n:channel_layout=same",
    )[:]
    is [Aeval(exprs~, channel_layout~)] else {
    fail("expected an aeval filter")
  }
  assert_eq(exprs, "val(ch)|n")
  assert_eq(channel_layout, "same")
  guard decode_audio_parse_edits("aeval=val(0)|val(1):c=stereo")[:]
    is [Aeval(exprs~, channel_layout~)] else {
    fail("expected an aeval filter")
  }
  assert_eq(exprs, "val(0)|val(1)")
  assert_eq(channel_layout, "stereo")
  guard decode_audio_parse_edits("aeval=n,volume=0.5")[:]
    is [Aeval(exprs~, channel_layout~), Volume(_, _)] else {
    fail("expected an aeval filter followed by volume")
  }
  assert_eq(exprs, "n")
  assert_eq(channel_layout, "")
}

///|
test "aeval rejects missing or malformed options" {
  let bad = [
    "aeval", "aeval=exprs=", "aeval=exprs=n:unknown=1",
    "aeval=n:stereo:extra",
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
test "aeval apply changes channels and preserves expression values" {
  let mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  mux.write_samples([8192, 16384, 0, -8192])
  let audio = @avf.decode_audio_file(mux.finish())
  let result = decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits(
      "aeval=exprs=n|val(0):channel_layout=stereo",
    ),
    integer_output=true,
  )
  assert_eq(result.sample_rate(), 8000)
  assert_eq(result.channels(), 2)
  assert_eq(result.channel_mask(), @avfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(result.samples()[0].length(), 4)
  assert_eq(result.samples()[0], [0.0, 1.0, 2.0, 3.0])
  assert_eq(result.samples()[1], [0.25, 0.5, 0.0, -0.25])

  let stereo_mux = @avf.wav_muxer_new(8000, 2, 16).unwrap()
  stereo_mux.write_samples([8192, -8192, 16384, 0, 0, 16384, -8192, 0])
  let stereo_audio = @avf.decode_audio_file(stereo_mux.finish())
  let same = decode_audio_apply_edits(
    stereo_audio,
    decode_audio_parse_edits("aeval=exprs=val(ch):channel_layout=same"),
    integer_output=true,
  )
  assert_eq(same.channels(), 2)
  assert_eq(same.channel_mask(), @avfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(same.samples(), stereo_audio.samples())

  let mut failed = false
  ignore(decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits("aeval=exprs=bad("),
    integer_output=true,
  )) catch {
    _ => failed = true
  }
  assert_true(failed)
}
