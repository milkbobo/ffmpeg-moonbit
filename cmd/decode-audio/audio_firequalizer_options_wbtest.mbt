// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_firequalizer.c.
// Copyright (c) 2016 Muhammad Faiz <mfcc64@gmail.com>
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "firequalizer defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("firequalizer")
    is [
      Firequalizer(
        gain~,
        gain_entry~,
        delay~,
        accuracy~,
        wfunc~,
        multi~,
        scale~,
        fft2~,
        min_phase~,
      ),
    ] else {
    fail("expected firequalizer")
  }
  assert_eq(gain, "gain_interpolate(f)")
  assert_eq(gain_entry, "")
  assert_eq(delay, 0.01)
  assert_eq(accuracy, 5.0)
  assert_eq(wfunc, @avfilter.FQ_WFUNC_HANN)
  assert_eq(multi, false)
  assert_eq(scale, @avfilter.FQ_SCALE_LINLOG)
  assert_eq(fft2, false)
  assert_eq(min_phase, false)
  guard decode_audio_parse_edits(
      "firequalizer=gain=2:gain_entry=entry(0\\,2);entry(4000\\,2):delay=0.002:accuracy=1000:wfunc=tukey:multi=1:scale=linlin:fft2=1:min_phase=1",
    )
    is [
      Firequalizer(
        gain~,
        gain_entry~,
        delay~,
        accuracy~,
        wfunc~,
        multi~,
        scale~,
        fft2~,
        min_phase~,
      ),
    ] else {
    fail("expected firequalizer")
  }
  assert_eq(gain, "2")
  assert_eq(gain_entry, "entry(0,2);entry(4000,2)")
  assert_eq(delay, 0.002)
  assert_eq(accuracy, 1000.0)
  assert_eq(wfunc, @avfilter.FQ_WFUNC_TUKEY)
  assert_eq(multi, true)
  assert_eq(scale, @avfilter.FQ_SCALE_LINLIN)
  assert_eq(fft2, true)
  assert_eq(min_phase, true)
  guard
    decode_audio_parse_edits(
      "firequalizer=fixed=1:zero_phase=1:dumpfile=out.txt:dumpscale=loglog",
    )
    is [Firequalizer(..)] else {
    fail("expected debug options to parse")
  }
}

///|
test "firequalizer positional arguments fill the upstream order" {
  guard decode_audio_parse_edits("firequalizer=2:entry(0\\,0):0.001:1000:blackman:0:1:0:loglog")
    is [
      Firequalizer(gain~, gain_entry~, delay~, accuracy~, wfunc~, multi~, scale~, ..),
    ]
  else {
    fail("expected firequalizer")
  }
  assert_eq(gain, "2")
  assert_eq(gain_entry, "entry(0,0)")
  assert_eq(delay, 0.001)
  assert_eq(accuracy, 1000.0)
  assert_eq(wfunc, @avfilter.FQ_WFUNC_BLACKMAN)
  assert_eq(multi, true)
  assert_eq(scale, @avfilter.FQ_SCALE_LOGLOG)
}

///|
test "firequalizer rejects out-of-range and unknown options" {
  let bad = [
    "firequalizer=delay=-0.1", "firequalizer=delay=10000000001",
    "firequalizer=accuracy=-0.1", "firequalizer=accuracy=10000000001",
    "firequalizer=wfunc=bogus", "firequalizer=wfunc=10",
    "firequalizer=scale=bogus", "firequalizer=scale=4",
    "firequalizer=multi=2", "firequalizer=fft2=maybe",
    "firequalizer=min_phase=2", "firequalizer=zero_phase=3",
    "firequalizer=bogus=1", "firequalizer=1:2:0.01:5:hann:0:0:0:linlog:null:linlog:0:0:1",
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
