// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_arnndn.c, for the CLI's arnndn parsing.
// Copyright (c) 2018 Gregor Richards
// Copyright (c) 2017 Mozilla
// Copyright (c) 2005-2009 Xiph.Org Foundation
// Copyright (c) 2007-2008 CSIRO
// Copyright (c) 2008-2011 Octasic Inc.
// Copyright (c) Jean-Marc Valin
// Copyright (c) 2019 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "arnndn options parse model and mix in upstream order" {
  guard decode_audio_parse_edits("arnndn=model=m.rnnn")
    is [Resample(48000), ARnndn(model~, mix~)] else {
    fail("expected arnndn after the 48000 Hz resample")
  }
  assert_eq(model, "m.rnnn")
  assert_eq(mix, Float::from_double(1.0))
  guard decode_audio_parse_edits("arnndn=model=m.rnnn:mix=0.25")
    is [Resample(48000), ARnndn(model~, mix~)] else {
    fail("expected arnndn")
  }
  assert_eq(model, "m.rnnn")
  assert_eq(mix, Float::from_double(0.25))
  guard decode_audio_parse_edits("arnndn=m=m2.rnnn:mix=-0.5")
    is [Resample(48000), ARnndn(model~, mix~)] else {
    fail("expected arnndn")
  }
  assert_eq(model, "m2.rnnn")
  assert_eq(mix, Float::from_double(-0.5))
  guard decode_audio_parse_edits("arnndn=pos.rnnn:-1")
    is [Resample(48000), ARnndn(model~, mix~)] else {
    fail("expected arnndn")
  }
  assert_eq(model, "pos.rnnn")
  assert_eq(mix, Float::from_double(-1.0))
  guard
    decode_audio_parse_edits(
      "volume=0.5,arnndn=model=m.rnnn,aresample=44100",
    )[:]
    is [Volume(_, _), Resample(48000), ARnndn(..), Resample(44100)] else {
    fail("unexpected filter chain")
  }
}

///|
test "arnndn rejects missing model, out-of-range and unknown options" {
  let bad = [
    "arnndn", "arnndn=model=", "arnndn=mix=0.5", "arnndn=model=a:mix=1.1",
    "arnndn=model=a:mix=-1.1", "arnndn=model=a:mix=big",
    "arnndn=model=a:unknown=1", "arnndn=model=a:0.5:1",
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
test "arnndn apply reports a missing model file" {
  let mux = @avf.wav_muxer_new(8000, 1, 16).unwrap()
  let samples : Array[Int32] = [8192, -4096, 8192, -4096]
  mux.write_samples(samples[:])
  let audio = @avf.decode_audio_file(mux.finish())
  let mut failed = false
  ignore(decode_audio_apply_edits(
    audio,
    decode_audio_parse_edits(
      "arnndn=model=decode-audio-missing-arnndn-model.tmp:mix=0",
    ),
    integer_output=true,
  )) catch {
    _ => failed = true
  }
  assert_true(failed)
}
