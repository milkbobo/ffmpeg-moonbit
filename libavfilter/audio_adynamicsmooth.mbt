// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_adynamicsmooth.c.
// Upstream libavfilter/af_adynamicsmooth.c carries no copyright line (LGPL-2.1-or-later only).
// MoonBit port by the project contributors, 2026-12-12: smooth the input
// with two cascaded one-pole lowpasses whose cutoff rises with the size
// of the band between them.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Apply the filter: `sensitivity` sets how strongly the signal's high
/// band opens the cutoff above `basefreq`, the resting corner frequency.
/// The two lowpass states start from zero.
pub fn audio_adynamicsmooth(
  samples : Array[Array[Double]],
  sensitivity~ : Double = 2.0,
  basefreq~ : Double = 22050.0,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("adynamicsmooth requires equally sized PCM planes")
  }
  let wc = basefreq / sample_rate.to_double()
  Ok(
    samples.map(plane => {
      let mut low1 = 0.0
      let mut low2 = 0.0
      let mut inz = 0.0
      plane.map(src => {
        let band = low2 - low1
        let wd = wc + sensitivity * band.abs()
        let gain = wd * (5.9948827 + wd * (-11.969296 + wd * 15.959062))
        let g = if gain < 1.0 { gain } else { 1.0 }
        let next1 = low1 + g * (0.5 * (src + inz) - low1)
        let next2 = low2 + g * (0.5 * (next1 + low1) - low2)
        low1 = next1
        low2 = next2
        inz = src
        next2
      })
    }),
  )
}

///|
test "adynamicsmooth passes a constant after settling" {
  let input = [Array::make(8, 0.5), Array::make(8, 0.5)]
  let out = audio_adynamicsmooth(input, basefreq=1000000.0, sample_rate=48000).unwrap()
  assert_eq(out[0][7], 0.5)
  let slow = audio_adynamicsmooth(input, basefreq=2.0, sample_rate=48000).unwrap()
  assert_true(slow[0][0] > 0.0 && slow[0][0] < 0.01)
  assert_eq(slow[0][7], 0.5)
}

