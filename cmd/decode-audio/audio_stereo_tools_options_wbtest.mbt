// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_stereotools.c, libavfilter/af_crossfeed.c and
// libavfilter/af_deesser.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-11.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "stereotools parses its options" {
  guard decode_audio_parse_edits("stereotools=level_in=0.8:balance_in=-0.4:softclip=1:mode=ms>rl:slev=0.6:mlev=1.5:base=0.5:delay=5:phase=30:bmode_in=power:bmode_out=amplitude:muter=1:phasel=1")[:]
    is [Remap(stereo), StereoTools(tools)] else {
    fail("expected a stereo remap and stereotools")
  }
  assert_eq(stereo, @avfilter.AV_CH_LAYOUT_STEREO)
  assert_eq(tools.mode, MsToRl)
  assert_eq(tools.level_in, 0.8)
  assert_eq(tools.balance_in, -0.4)
  assert_true(tools.softclip)
  assert_eq(tools.slev, 0.6)
  assert_eq(tools.mlev, 1.5)
  assert_eq(tools.base, 0.5)
  assert_eq(tools.delay, 5.0)
  assert_eq(tools.phase, 30.0)
  assert_true(tools.balance_mode_in is Power)
  assert_true(tools.balance_mode_out is Amplitude)
  assert_true(tools.muter)
  assert_true(tools.phasel)
  assert_false(tools.mutel)
  // The positional order is the one of FFmpeg's option table.
  guard decode_audio_parse_edits("stereotools=0.5:0.25:-1:1:1")[:]
    is [_, StereoTools(positional)] else {
    fail("expected positional stereotools options")
  }
  assert_eq(positional.level_in, 0.5)
  assert_eq(positional.level_out, 0.25)
  assert_eq(positional.balance_in, -1.0)
  assert_eq(positional.balance_out, 1.0)
  assert_true(positional.softclip)
  assert_eq(positional.mode, LrToLr)
}

///|
test "crossfeed and deesser parse their options" {
  guard decode_audio_parse_edits("crossfeed=strength=0.7:range=0.3:slope=0.3:level_in=0.5:level_out=1,deesser=i=0.6:m=0.3:f=0.7:s=e")[:]
    is [Remap(_), Crossfeed(strength~, range~, slope~, level_in~, level_out~), Deesser(intensity, max, frequency, mode)] else {
    fail("expected crossfeed and deesser")
  }
  assert_eq(strength, 0.7)
  assert_eq(range, 0.3)
  assert_eq(slope, 0.3)
  assert_eq(level_in, 0.5)
  assert_eq(level_out, 1.0)
  assert_eq(intensity, 0.6)
  assert_eq(max, 0.3)
  assert_eq(frequency, 0.7)
  assert_eq(mode, Ess)
  // The defaults of FFmpeg.
  guard decode_audio_parse_edits("crossfeed,deesser")[:]
    is [
      _,
      Crossfeed(strength=0.2, range=0.5, slope=0.5, level_in=0.9, level_out=1.0),
      Deesser(0.0, 0.5, 0.5, Output),
    ] else {
    fail("expected the default options")
  }
}

///|
test "stereotools, crossfeed and deesser reject invalid parameters" {
  for
    spec in [
      "stereotools=level_in=0",
      "stereotools=balance_in=2",
      "stereotools=delay=21",
      "stereotools=sclevel=0.5",
      "stereotools=phase=361",
      "stereotools=mode=lr>xx",
      "stereotools=bmode_in=3",
      "stereotools=mutel=2",
      "stereotools=unknown=1",
      "crossfeed=strength=2",
      "crossfeed=slope=0",
      "crossfeed=level_in=2",
      "crossfeed=block_size=1024",
      "crossfeed=unknown=1",
      "deesser=i=2",
      "deesser=s=x",
      "deesser=unknown=1",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(spec))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=spec)
  }
}
