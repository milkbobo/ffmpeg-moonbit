// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afade.c, for the CLI's acrossfade parsing.
// Copyright (c) 2013-2015 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "acrossfade options parse defaults and upstream option order" {
  guard decode_audio_parse_edits("acrossfade")[:]
    is [
      AcrossFade(
        inputs~,
        nb_samples~,
        duration~,
        overlap~,
        curve1~,
        curve2~,
      ),
    ] else {
    fail("expected acrossfade")
  }
  assert_eq(inputs, 2)
  assert_eq(nb_samples, 44100L)
  assert_true(duration is None)
  assert_true(overlap)
  assert_true(curve1 is Linear)
  assert_true(curve2 is Linear)
  guard decode_audio_parse_edits(
      "acrossfade=inputs=3:nb_samples=1000:duration=0.5:overlap=0:curve1=qsin:curve2=2",
    )[:]
    is [
      AcrossFade(
        inputs~,
        nb_samples~,
        duration~,
        overlap~,
        curve1~,
        curve2~,
      ),
    ] else {
    fail("expected acrossfade")
  }
  assert_eq(inputs, 3)
  assert_eq(nb_samples, 1000L)
  guard duration is Some(Microseconds(time)) else {
    fail("expected a duration in microseconds")
  }
  assert_eq(time, 500000L)
  assert_true(!overlap)
  assert_true(curve1 is QuarterSine)
  assert_true(curve2 is ExponentialSine)
  guard decode_audio_parse_edits("acrossfade=3:1000:0.5:0:hsin:nofade")[:]
    is [AcrossFade(inputs~, nb_samples~, overlap~, curve1~, curve2~, ..)]
  else {
    fail("expected acrossfade")
  }
  assert_eq(inputs, 3)
  assert_eq(nb_samples, 1000L)
  assert_true(!overlap)
  assert_true(curve1 is HalfSine)
  assert_true(curve2 is NoFade)
}

///|
test "acrossfade rejects invalid options" {
  let bad = [
    "acrossfade=inputs=0", "acrossfade=inputs=2:nb_samples=0",
    "acrossfade=inputs=2:nb_samples=214748365",
    "acrossfade=inputs=2:duration=60.1s",
    "acrossfade=inputs=2:overlap=maybe",
    "acrossfade=inputs=2:curve1=bogus",
    "acrossfade=inputs=2:curve1=23",
    "acrossfade=inputs=2:unknown=1",
    "acrossfade=2:44100:0:1:tri:tri:extra",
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
test "acrossfade apply joins sidechain inputs and honors duration" {
  let first_mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  first_mux.write_samples(Array::make(8, 8192)[:])
  let first = @avf.decode_audio_file(first_mux.finish())
  let second_mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  second_mux.write_samples(Array::make(8, -8192)[:])
  let second = @avf.decode_audio_file(second_mux.finish())
  let expected : Array[Double] = [
    0.25, 0.25, 0.25, 0.25, 0.25, 0.25, 0.125, -0.125, -0.25, -0.25, -0.25,
    -0.25, -0.25, -0.25,
  ]
  let result = decode_audio_apply_edits(
    first,
    decode_audio_parse_edits("acrossfade=nb_samples=2"),
    integer_output=true,
    sidechains=[second],
  )
  assert_eq(result.samples().length(), 1)
  assert_eq(result.samples()[0].length(), expected.length())
  for i in 0..<expected.length() {
    if (result.samples()[0][i] - expected[i]).abs() > 1.0e-12 {
      fail(
        "sample \{i}: got \{result.samples()[0][i]}, expected \{expected[i]}",
      )
    }
  }
  let by_duration = decode_audio_apply_edits(
    first,
    decode_audio_parse_edits("acrossfade=duration=250us"),
    integer_output=true,
    sidechains=[second],
  )
  assert_eq(by_duration.samples(), result.samples())
  let wrong_channels_mux = @avf.wav_muxer_new(8000, 2, 16).unwrap()
  wrong_channels_mux.write_samples(Array::make(16, -8192)[:])
  let wrong = @avf.decode_audio_file(wrong_channels_mux.finish())
  let mut failed = false
  ignore(decode_audio_apply_edits(
    first,
    decode_audio_parse_edits("acrossfade=nb_samples=2"),
    integer_output=true,
    sidechains=[wrong],
  )) catch {
    _ => failed = true
  }
  assert_true(failed)
}
