// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_acontrast.c.
// Copyright (c) 2008 Rob Sykes
// Copyright (c) 2017 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-12: run the contrast
// curve over a complete planar PCM buffer in the single precision of the
// upstream float path or in double precision on request.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `M_PI_2`, the C constant the upstream scales every sample with.
let acontrast_pi_2 : Double = 1.5707963267948966

///|
/// Simple audio dynamic range compression/expansion through
/// `sin(d + contrast * sin(4 d))`, with the contrast divided by 750.
///
/// ```mbt check
/// test {
///   assert_eq(
///     @libavfilter.audio_acontrast([[0.0, 1.0]], contrast=0.0).unwrap()[0][0],
///     0.0,
///   )
/// }
/// ```
pub fn audio_acontrast(
  samples : Array[Array[Double]],
  contrast~ : Float = 33.0,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("acontrast requires equally sized PCM planes")
  }
  if double_precision {
    // The double path still reads a float option, widened before the math.
    let contrast = contrast.to_double()
    Ok(
      samples.map(plane =>
        plane.map(sample => {
          let d = sample * acontrast_pi_2
          @libavutil.av_sin(d + contrast * @libavutil.av_sin(d * 4.0))
        }),
      ),
    )
  } else {
    // `float d = src * M_PI_2` multiplies in double, then rounds to float;
    // the rest of the curve runs through `sinf`.
    let scaled = contrast / Float::from_double(750.0)
    let four = Float::from_double(4.0)
    Ok(
      samples.map(plane =>
        plane.map(sample => {
          let d = Float::from_double(sample * acontrast_pi_2)
          let inner = @libavutil.av_sinf(d * four)
          @libavutil.av_sinf(d + scaled * inner).to_double()
        }),
      ),
    )
  }
}
