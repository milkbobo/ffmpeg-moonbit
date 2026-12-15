// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afir.c.
// Copyright (c) 2017 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
test "afir defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("afir")[0]
    is AFir(
      dry_gain~,
      wet_gain~,
      length~,
      ir_norm~,
      ir_link~,
      ir_gain~,
      ir_format~,
      max_ir_len~,
      minp~,
      maxp~,
      precision~,
    ) else {
    fail("expected afir")
  }
  assert_eq(dry_gain, 1.0)
  assert_eq(wet_gain, 1.0)
  assert_eq(length, 1.0)
  assert_eq(ir_norm, 1.0)
  assert_true(ir_link)
  assert_eq(ir_gain, 1.0)
  assert_eq(ir_format, AFirInput)
  assert_eq(max_ir_len, 30.0)
  assert_eq(minp, 8192)
  assert_eq(maxp, 8192)
  assert_eq(precision, None)
  guard decode_audio_parse_edits(
      "afir=dry=0.5:wet=0.8:length=0.5:irnorm=-1:irlink=0:irgain=0.5:irfmt=mono:maxir=2:minp=64:maxp=1024:precision=double",
    )[0]
    is AFir(
      dry_gain~,
      wet_gain~,
      length~,
      ir_norm~,
      ir_link~,
      ir_gain~,
      ir_format~,
      max_ir_len~,
      minp~,
      maxp~,
      precision~,
    ) else {
    fail("expected afir")
  }
  assert_eq(dry_gain, 0.5)
  assert_eq(wet_gain, Float::from_double(0.8).to_double())
  assert_eq(length, 0.5)
  assert_eq(ir_norm, -1.0)
  assert_false(ir_link)
  assert_eq(ir_gain, 0.5)
  assert_eq(ir_format, AFirMono)
  assert_eq(max_ir_len, 2.0)
  assert_eq(minp, 64)
  assert_eq(maxp, 1024)
  assert_eq(precision, Some(Double))
}

///|
test "afir positional arguments fill the upstream order" {
  guard decode_audio_parse_edits("afir=0.7:0.9:0.3:2")[0]
    is AFir(dry_gain~, wet_gain~, length~, ..) else {
    fail("expected afir")
  }
  assert_eq(dry_gain, Float::from_double(0.7).to_double())
  assert_eq(wet_gain, Float::from_double(0.9).to_double())
  assert_eq(length, Float::from_double(0.3).to_double())
  // The numeric constants and the deprecated, ignored options are accepted.
  guard decode_audio_parse_edits(
      "afir=irfmt=0:precision=1:gtype=-1:nbirs=1:ir=0:irload=access:response=1:channel=1:size=hd720:rate=25",
    )[0]
    is AFir(ir_format~, precision~, ..) else {
    fail("expected afir")
  }
  assert_eq(ir_format, AFirMono)
  assert_eq(precision, Some(Float))
}

///|
test "afir float options narrow to the float the option stores" {
  guard decode_audio_parse_edits(
      "afir=dry=1.1:wet=2.2:length=0.3:irnorm=0.7:irgain=0.9",
    )[0]
    is AFir(dry_gain~, wet_gain~, length~, ir_norm~, ir_gain~, ..) else {
    fail("expected afir")
  }
  assert_eq(dry_gain, Float::from_double(1.1).to_double())
  assert_eq(wet_gain, Float::from_double(2.2).to_double())
  assert_eq(length, Float::from_double(0.3).to_double())
  assert_eq(ir_norm, Float::from_double(0.7).to_double())
  assert_eq(ir_gain, Float::from_double(0.9).to_double())
}

///|
test "afir rejects out-of-range and unknown options" {
  let bad = [
    "afir=dry=-0.1", "afir=wet=10.1", "afir=length=1.1", "afir=irnorm=-1.1", "afir=irnorm=2.1",
    "afir=irlink=maybe", "afir=irgain=1.1", "afir=irfmt=x", "afir=maxir=0.05", "afir=maxir=61",
    "afir=minp=0", "afir=minp=65537", "afir=maxp=7", "afir=maxp=65537", "afir=nbirs=2",
    "afir=ir=1", "afir=precision=3", "afir=irload=x", "afir=gtype=5", "afir=bogus=1",
    "afir=1:2:3:4:5",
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
