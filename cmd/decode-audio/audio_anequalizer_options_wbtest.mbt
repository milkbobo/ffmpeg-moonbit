// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_anequalizer.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-14.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn aneq_test_band(
  channel : Int,
  freq : Double,
  width : Double,
  gain : Double,
  kind : @avfilter.ANEqualizerType,
) -> @avfilter.ANEqualizerBand {
  { channel, freq, width, gain, kind }
}

///|
test "anequalizer parses bands as upstream sscanf does" {
  guard decode_audio_parse_edits(
      "anequalizer=c0 f=1000 w=100 g=10 t=1|c1 f=500 w=2.5e1 g=-6|c0 f=200 w=10 g=20 t=7")[0]
    is ANEqualizer(bands) else {
    fail("expected anequalizer")
  }
  assert_eq(bands.length(), 3)
  assert_eq(
    bands[0],
    aneq_test_band(0, 1000.0, 100.0, 10.0, Chebyshev1),
  )
  assert_eq(bands[1], aneq_test_band(1, 500.0, 25.0, -6.0, Butterworth))
  assert_eq(bands[2], aneq_test_band(0, 200.0, 10.0, 20.0, Chebyshev2))
  guard decode_audio_parse_edits("anequalizer")[0] is ANEqualizer(empty) else {
    fail("expected anequalizer")
  }
  assert_eq(empty.length(), 0)
  guard decode_audio_parse_edits(
      "anequalizer=params=c0 f=1 w=2 g=3:curves=0:size=640x480:mgain=40:fscale=log")[0]
    is ANEqualizer(named) else {
    fail("expected anequalizer")
  }
  assert_eq(named.length(), 1)
  assert_eq(named[0], aneq_test_band(0, 1.0, 2.0, 3.0, Butterworth))
}

///|
test "anequalizer rejects malformed bands and the curves output" {
  let bad = [
    "anequalizer=c0 f=1000 w=100", "anequalizer=c0 f=1000 w=100 g=abc",
    "anequalizer=f=1000 w=100 g=1", "anequalizer=c0 g=1000 w=100 f=1",
    "anequalizer=c0 f=1000 w=100 g=1|c1", "anequalizer=params=c0 f=1000 w=100 g=1:curves=1",
    "anequalizer=bogus=1",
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
