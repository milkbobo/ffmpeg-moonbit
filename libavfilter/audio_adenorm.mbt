// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_adenorm.c.
// Upstream libavfilter/af_adenorm.c carries no copyright line (LGPL-2.1-or-later only).
// MoonBit port by the project contributors, 2026-12-12: add a very low level
// noise pattern to a complete planar PCM buffer, in the single precision of
// the upstream float path or in double precision on request. The sample
// position is absolute, as upstream accumulates it across frames.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The noise patterns `adenorm` adds: constant, alternating, 256-sample
/// square wave, or a pulse every 256 samples.
pub(all) enum AudioAdenormKind {
  Dc
  Ac
  Square
  Pulse
}

///|
/// Remedy denormals by adding extremely low-level noise.
///
/// ```mbt check
/// test {
///   assert_eq(
///     @libavfilter.audio_adenorm([[1.0]], level=-20.0).unwrap(),
///     [[1.100000023841858]],
///   )
/// }
/// ```
pub fn audio_adenorm(
  samples : Array[Array[Double]],
  level~ : Double = -351.0,
  kind~ : AudioAdenormKind = Dc,
  double_precision~ : Bool = false,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("adenorm requires equally sized PCM planes")
  }
  let ln10 = 2.302585092994046
  let level = @libavutil.av_exp(level / 20.0 * ln10)
  if double_precision {
    Ok(
      samples.map(plane => {
        plane.mapi((n, sample) => {
          let offset = match kind {
            Dc => level
            Ac => level * (if n % 2 == 1 { -1.0 } else { 1.0 })
            Square => level * (if (n >> 8) % 2 == 1 { -1.0 } else { 1.0 })
            Pulse => level * (if n % 256 == 0 { 1.0 } else { 0.0 })
          }
          sample + offset
        })
      }),
    )
  } else {
    // The float path reads the level through a float.
    let dc = Float::from_double(level)
    let negated = -dc
    let zero = Float::from_double(0.0)
    Ok(
      samples.map(plane => {
        plane.mapi((n, sample) => {
          let source = Float::from_double(sample)
          let offset = match kind {
            Dc => dc
            Ac => if n % 2 == 1 { negated } else { dc }
            Square => if (n >> 8) % 2 == 1 { negated } else { dc }
            Pulse => if n % 256 == 0 { dc } else { zero }
          }
          (source + offset).to_double()
        })
      }),
    )
  }
}
