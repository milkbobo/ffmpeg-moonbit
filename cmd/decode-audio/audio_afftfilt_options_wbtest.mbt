// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_afftfilt.c and libavfilter/window_func.h.
// Copyright (c) 2016 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "afftfilt defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("afftfilt")[0]
    is AFftFilt(real~, imag~, win_size~, win_func~, overlap~) else {
    fail("expected afftfilt")
  }
  assert_eq(real, "re")
  assert_eq(imag, "im")
  assert_eq(win_size, 4096)
  assert_eq(win_func, @avfilter.WFUNC_HANNING)
  assert_eq(overlap, Float::from_double(0.75))
  guard decode_audio_parse_edits(
      "afftfilt=real=re*2|im:imag=im*0.5:win_size=1024:win_func=kaiser:overlap=0.25",
    )[0]
    is AFftFilt(real~, imag~, win_size~, win_func~, overlap~) else {
    fail("expected afftfilt")
  }
  assert_eq(real, "re*2|im")
  assert_eq(imag, "im*0.5")
  assert_eq(win_size, 1024)
  assert_eq(win_func, WFUNC_KAISER)
  assert_eq(overlap, Float::from_double(0.25))
}

///|
test "afftfilt window functions accept every name and numeric constant" {
  let names = [
    "rect", "hann", "hamming", "blackman", "bartlett", "welch", "flattop",
    "bharris", "bnuttall", "sine", "nuttall", "bhann", "lanczos", "gauss",
    "tukey", "dolph", "cauchy", "parzen", "poisson", "bohman", "kaiser",
  ]
  let expected : Array[@avfilter.WindowFunc] = [
    @avfilter.WFUNC_RECT, @avfilter.WFUNC_HANNING, @avfilter.WFUNC_HAMMING,
    @avfilter.WFUNC_BLACKMAN, @avfilter.WFUNC_BARTLETT, @avfilter.WFUNC_WELCH,
    @avfilter.WFUNC_FLATTOP, @avfilter.WFUNC_BHARRIS, @avfilter.WFUNC_BNUTTALL,
    @avfilter.WFUNC_SINE, @avfilter.WFUNC_NUTTALL, @avfilter.WFUNC_BHANN,
    @avfilter.WFUNC_LANCZOS, @avfilter.WFUNC_GAUSS, @avfilter.WFUNC_TUKEY,
    @avfilter.WFUNC_DOLPH, @avfilter.WFUNC_CAUCHY, @avfilter.WFUNC_PARZEN,
    @avfilter.WFUNC_POISSON, @avfilter.WFUNC_BOHMAN, @avfilter.WFUNC_KAISER,
  ]
  for i in 0..<names.length() {
    guard decode_audio_parse_edits("afftfilt=win_func=\{names[i]}")[0]
      is AFftFilt(win_func~, ..) else {
      fail("expected afftfilt")
    }
    assert_eq(win_func, expected[i])
    guard decode_audio_parse_edits("afftfilt=win_func=\{i}")[0]
      is AFftFilt(win_func~, ..) else {
      fail("expected afftfilt")
    }
    assert_eq(win_func, expected[i])
  }
  guard decode_audio_parse_edits("afftfilt=win_func=hanning")[0]
    is AFftFilt(win_func~, ..) else {
    fail("expected afftfilt")
  }
  assert_eq(win_func, @avfilter.WFUNC_HANNING)
}

///|
test "afftfilt positional arguments fill the upstream order" {
  guard decode_audio_parse_edits("afftfilt=re:im:64:hamming:0.5")[0]
    is AFftFilt(real~, imag~, win_size~, win_func~, overlap~) else {
    fail("expected afftfilt")
  }
  assert_eq(real, "re")
  assert_eq(imag, "im")
  assert_eq(win_size, 64)
  assert_eq(win_func, WFUNC_HAMMING)
  assert_eq(overlap, Float::from_double(0.5))
}

///|
test "afftfilt float option narrows and escaped commas reach expressions" {
  guard decode_audio_parse_edits("afftfilt=overlap=0.1")[0]
    is AFftFilt(overlap~, ..) else {
    fail("expected afftfilt")
  }
  assert_eq(overlap, Float::from_double(0.1))
  guard decode_audio_parse_edits(
      "afftfilt=real=if(gt(re\\,0)\\,re\\,0):imag=im",
    )[0]
    is AFftFilt(real~, imag~, ..) else {
    fail("expected afftfilt")
  }
  assert_eq(real, "if(gt(re,0),re,0)")
  assert_eq(imag, "im")
  let chain = decode_audio_parse_edits(
    "volume=0.5,afftfilt=real=if(gt(re\\,0)\\,re\\,0),volume=0.5",
  )
  assert_eq(chain.length(), 3)
  assert_true(chain[1] is AFftFilt(real~, ..) && real == "if(gt(re,0),re,0)")
}

///|
test "afftfilt rejects out-of-range and unknown options" {
  let bad = [
    "afftfilt=win_size=15", "afftfilt=win_size=131073", "afftfilt=win_func=21",
    "afftfilt=win_func=x", "afftfilt=overlap=-0.1", "afftfilt=overlap=1.1",
    "afftfilt=bogus=1", "afftfilt=re:im:64:hamming:0.5:extra",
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
