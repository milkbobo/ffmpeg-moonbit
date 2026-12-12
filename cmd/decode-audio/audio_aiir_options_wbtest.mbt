// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_aiir.c, for the CLI's aiir parsing.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "aiir parses its options" {
  guard
    decode_audio_parse_edits(
        "aiir=z=1+0i 0.5+0i:p=0.3+0i 0.2+0i:k=1|0.5:dry=0.8:wet=0.9:f=tf:r=d:e=flt:n=0:mix=0.5",
      )[:]
      is
      [AIir(options)] else {
    fail("expected aiir")
  }
  assert_eq(options.zeros, "1+0i 0.5+0i")
  assert_eq(options.poles, "0.3+0i 0.2+0i")
  assert_eq(options.gains, "1|0.5")
  assert_eq(options.dry, 0.8)
  assert_eq(options.wet, 0.9)
  assert_true(options.format is Transfer)
  assert_true(options.process is Direct)
  assert_true(options.precision is Flt)
  assert_false(options.normalize)
  assert_eq(options.mix, 0.5)
}

///|
test "aiir keeps its upstream defaults" {
  guard decode_audio_parse_edits("aiir")[:] is [AIir(options)] else {
    fail("expected aiir")
  }
  assert_eq(options.zeros, "1+0i 1-0i")
  assert_eq(options.poles, "1+0i 1-0i")
  assert_eq(options.gains, "1|1")
  assert_eq(options.dry, 1.0)
  assert_eq(options.wet, 1.0)
  assert_true(options.format is ZPole)
  assert_true(options.process is Serial)
  assert_true(options.precision is Dbl)
  assert_true(options.normalize)
  assert_eq(options.mix, 1.0)
}

///|
test "aiir fills positional values into distinct options" {
  // The alias entries consume no positional slot, so the third value is
  // the gains, as upstream's shorthand walk does.
  guard
    decode_audio_parse_edits("aiir=1+0i 0.5+0i:0.3+0i 0.2+0i:1")[:]
      is
      [AIir(options)] else {
    fail("expected aiir")
  }
  assert_eq(options.zeros, "1+0i 0.5+0i")
  assert_eq(options.poles, "0.3+0i 0.2+0i")
  assert_eq(options.gains, "1")
}

///|
test "aiir accepts the numeric spellings of its enums" {
  guard decode_audio_parse_edits("aiir=f=0:r=2:e=3")[:] is [AIir(options)] else {
    fail("expected aiir")
  }
  assert_true(options.format is Transfer)
  assert_true(options.process is Parallel)
  assert_true(options.precision is I16)
  guard decode_audio_parse_edits("aiir=f=-2:r=0")[:] is [AIir(options)] else {
    fail("expected aiir")
  }
  assert_true(options.format is LatticeLadder)
  assert_true(options.process is Direct)
}

///|
test "aiir rejects malformed options" {
  for options in [
      "aiir=dry=1.5", "aiir=wet=-0.5", "aiir=mix=2", "aiir=f=xx", "aiir=r=x",
      "aiir=e=x", "aiir=n=maybe", "aiir=response=1", "aiir=size=hd720",
      "aiir=unknown=1",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}
