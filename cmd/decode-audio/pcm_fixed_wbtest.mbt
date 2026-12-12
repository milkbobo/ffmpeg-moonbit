// Options tests for the `%.*f` formatting helper.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "pcm_fixed rounds like printf" {
  // C prints these with gcc's printf on x86-64.
  let cases = [
    (0.05, "0.1"), (0.15, "0.1"), (0.25, "0.2"), (0.35, "0.3"), (0.45, "0.5"),
    (-12.25, "-12.2"), (-12.35, "-12.3"), (2.675, "2.7"), (1.05, "1.1"),
    (1.15, "1.1"), (-0.05, "-0.1"), (0.0, "0.0"), (-0.0, "-0.0"),
    (-7.8500000000000005, "-7.9"), (91.0, "91.0"), (-0.4, "-0.4"),
    (-0.049999, "-0.0"), (12345.6789, "12345.7"),
  ]
  for case in cases {
    let (x, want) = case
    assert_eq(pcm_fixed(x, 1), want)
  }
  assert_eq(pcm_fixed(2.5, 0), "2")
  assert_eq(pcm_fixed(3.5, 0), "4")
  assert_eq(pcm_fixed(-2.5, 0), "-2")
  assert_eq(pcm_fixed(-0.5, 0), "-0")
  assert_eq(pcm_fixed(0.125, 2), "0.12")
  assert_eq(pcm_fixed(0.375, 2), "0.38")
  assert_eq(pcm_fixed(-1.005, 2), "-1.00")
  assert_eq(pcm_fixed(0.0000001, 6), "0.000000")
  assert_eq(pcm_fixed(0.0000005, 6), "0.000000")
  assert_eq(pcm_fixed(0.0000015, 6), "0.000002")
}
