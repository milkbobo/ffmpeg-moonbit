// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_adeclick.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "adeclick defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("adeclick")[0]
    is ADeclick(
      declip~,
      window~,
      overlap~,
      ar~,
      threshold~,
      burst~,
      histogram~,
      overlap_mode~,
    ) else {
    fail("expected adeclick")
  }
  assert_false(declip)
  assert_eq(window, 55.0)
  assert_eq(overlap, 75.0)
  assert_eq(ar, 2.0)
  assert_eq(threshold, 2.0)
  assert_eq(burst, 2.0)
  assert_eq(histogram, 1000)
  assert_eq(overlap_mode, Add)
  guard decode_audio_parse_edits("adeclick=w=100:o=50:a=25:t=1:b=10:m=save")[0]
    is ADeclick(window~, overlap~, ar~, threshold~, burst~, overlap_mode~, ..) else {
    fail("expected adeclick")
  }
  assert_eq(window, 100.0)
  assert_eq(overlap, 50.0)
  assert_eq(ar, 25.0)
  assert_eq(threshold, 1.0)
  assert_eq(burst, 10.0)
  assert_eq(histogram, 1000)
  assert_eq(overlap_mode, Save)
  guard decode_audio_parse_edits("adeclick=m=a")[0] is ADeclick(overlap_mode~, ..) else {
    fail("expected adeclick")
  }
  assert_eq(overlap_mode, Add)
  guard decode_audio_parse_edits("adeclick=m=s")[0] is ADeclick(overlap_mode~, ..) else {
    fail("expected adeclick")
  }
  assert_eq(overlap_mode, Save)
}

///|
test "adeclick positional arguments fill the upstream shorthand order" {
  guard decode_audio_parse_edits("adeclick=40:70:2:2:2:save")[0]
    is ADeclick(window~, overlap~, ar~, threshold~, burst~, overlap_mode~, ..) else {
    fail("expected adeclick")
  }
  assert_eq(window, 40.0)
  assert_eq(overlap, 70.0)
  assert_eq(ar, 2.0)
  assert_eq(threshold, 2.0)
  assert_eq(burst, 2.0)
  assert_eq(overlap_mode, Save)
  // A named option ends the positional run.
  guard decode_audio_parse_edits("adeclick=20:m=a:o=80")[0]
    is ADeclick(window~, overlap~, overlap_mode~, ..) else {
    fail("expected adeclick")
  }
  assert_eq(window, 20.0)
  assert_eq(overlap, 80.0)
  assert_eq(overlap_mode, Add)
}

///|
test "adeclip defaults and its own options parse as upstream" {
  guard decode_audio_parse_edits("adeclip")[0]
    is ADeclick(
      declip~,
      window~,
      overlap~,
      ar~,
      threshold~,
      burst~,
      histogram~,
      overlap_mode~,
    ) else {
    fail("expected adeclip")
  }
  assert_true(declip)
  assert_eq(window, 55.0)
  assert_eq(overlap, 75.0)
  // adeclip starts from a higher autoregression order and threshold.
  assert_eq(ar, 8.0)
  assert_eq(threshold, 10.0)
  assert_eq(histogram, 1000)
  assert_eq(burst, 2.0)
  assert_eq(overlap_mode, Add)
  guard decode_audio_parse_edits("adeclip=w=80:o=90:a=0:t=3:n=500:m=s")[0]
    is ADeclick(window~, overlap~, ar~, threshold~, histogram~, overlap_mode~, ..) else {
    fail("expected adeclip")
  }
  assert_eq(window, 80.0)
  assert_eq(overlap, 90.0)
  assert_eq(ar, 0.0)
  assert_eq(threshold, 3.0)
  assert_eq(histogram, 500)
  assert_eq(overlap_mode, Save)
  // adeclip's sixth positional is the histogram size.
  guard decode_audio_parse_edits("adeclip=55:75:8:10:1000:save")[0]
    is ADeclick(histogram~, overlap_mode~, ..) else {
    fail("expected adeclip")
  }
  assert_eq(histogram, 1000)
  assert_eq(overlap_mode, Save)
}

///|
test "adeclick and adeclip reject out-of-range and unknown options" {
  let bad = [
    "adeclick=w=9", "adeclick=w=101", "adeclick=o=49", "adeclick=o=96", "adeclick=a=-1",
    "adeclick=a=26", "adeclick=t=0.5", "adeclick=t=101", "adeclick=b=-1", "adeclick=b=11",
    "adeclick=m=x", "adeclick=n=500", "adeclick=bogus=1", "adeclick=1:2:3:4:5:6:7",
    "adeclip=b=1", "adeclip=n=99", "adeclip=n=10000", "adeclip=m=2", "adeclip=w=0",
  ]
  for chain in bad {
    let ok = (try {
      ignore(decode_audio_parse_edits(chain))
      true
    } catch {
      _ => false
    })
    assert_false(ok)
  }
}
