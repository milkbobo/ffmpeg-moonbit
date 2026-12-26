// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_amultiply.c.
// Copyright (c) 2018 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: multiplies two
// streams sample by sample. The float path stores float products; the
// double path multiplies as-is.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Multiply two equally sized planes, channel by channel. With
/// `single_precision` both inputs narrow to float and the product
/// rounds to float, as the upstream float path stores it.
pub fn audio_amultiply(
  a : Array[Array[Double]],
  b : Array[Array[Double]],
  single_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard a.length() == b.length() else {
    return Err("amultiply needs the same channel count on both inputs")
  }
  guard audio_plane_length(a) is Some(_) else {
    return Err("amultiply needs equally sized PCM planes")
  }
  Ok(
    Array::makei(a.length(), ch => {
      let pa = a[ch]
      let pb = b[ch]
      if single_precision {
        Array::makei(pa.length(), n =>
          (Float::from_double(pa[n]) * Float::from_double(pb[n])).to_double())
      } else {
        Array::makei(pa.length(), n => pa[n] * pb[n])
      }
    }),
  )
}

///|
test "amultiply multiplies planes pairwise" {
  let a = [[1.0, -2.0], [0.5, 4.0]]
  let b = [[3.0, 5.0], [-2.0, 2.0]]
  assert_eq(audio_amultiply(a, b).unwrap(), [[3.0, -10.0], [-1.0, 8.0]])
}

///|
test "amultiply rounds float products to float" {
  let a = [[1.0000001]]
  let b = [[1.0000001]]
  let out = audio_amultiply(a, b, single_precision=true).unwrap()
  assert_eq(out[0][0], Float::from_double(1.0000001 * 1.0000001).to_double())
}
