// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_deesser.c,
// which is MIT licensed and not under the LGPL.
// MoonBit port by the project contributors, 2026-12-11: process a complete
// planar PCM buffer in double precision.
// Upstream notice:
// Copyright (c) 2018 Chris Johnson
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

///|
/// What a `deesser` filter writes: the input, the processed signal, or only
/// the sibilance it removed.
#derive(Eq, Debug)
pub(all) enum AudioDeesserMode {
  Input
  Output
  Ess
}

///|
pub fn AudioDeesserMode::from_name(name : String) -> AudioDeesserMode? {
  match name {
    "i" | "0" => Some(Input)
    "o" | "1" => Some(Output)
    "e" | "2" => Some(Ess)
    _ => None
  }
}

///|
/// Attenuate sibilance with the two alternating detectors of FFmpeg's
/// `deesser` filter. `intensity`, `max` and `frequency` are 0 to 1; `mode`
/// selects what is written. Each channel has its own detector state and
/// keeps its length.
///
/// ```mbt check
/// test {
///   let pcm = [[0.5, 0.25, -0.125, 0.0625]]
///   let out = @libavfilter.audio_deesser(
///     pcm,
///     sample_rate=44100,
///     intensity=0.5,
///   ).unwrap()
///   assert_true(out[0][0] > 0.0 && out[0][0] < 0.5)
///   // The input mode passes every sample through.
///   assert_eq(
///     @libavfilter.audio_deesser(pcm, sample_rate=44100, mode=Input).unwrap(),
///     pcm,
///   )
/// }
/// ```
pub fn audio_deesser(
  samples : Array[Array[Double]],
  sample_rate~ : Int32,
  intensity~ : Double = 0.0,
  max~ : Double = 0.5,
  frequency~ : Double = 0.5,
  mode~ : AudioDeesserMode = Output,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("Deesser requires equally sized PCM planes")
  }
  guard sample_rate > 0 &&
    intensity >= 0.0 &&
    intensity <= 1.0 &&
    max >= 0.0 &&
    max <= 1.0 &&
    frequency >= 0.0 &&
    frequency <= 1.0 else {
    return Err("Deesser option out of range")
  }
  let scale = if sample_rate < 44100 {
    44100.0 / sample_rate.to_double()
  } else {
    sample_rate.to_double() / 44100.0
  }
  let strength = @libavutil.av_pow(intensity, 5.0) * (8192.0 / scale)
  let max_deess = 1.0 / @libavutil.av_pow(10.0, ((max - 1.0) * 48.0) / 20.0)
  let iir_amount = @libavutil.av_pow(frequency, 2.0) / scale
  Ok(
    samples.map(plane => {
      // The sample history is shared; the ratio and IIR state of the
      // detectors A and B alternate sample by sample.
      let mut s1 = 0.0
      let mut s2 = 0.0
      let mut s3 = 0.0
      let mut ratio_a = 1.0
      let mut ratio_b = 1.0
      let mut iir_a = 0.0
      let mut iir_b = 0.0
      let mut flip = false
      plane.map(sample => {
        s3 = s2
        s2 = s1
        s1 = sample
        let m1 = (s1 - s2) * ((s1 - s2) / 1.3)
        let m2 = (s2 - s3) * ((s1 - s2) / 1.3)
        let raw = (m1 - m2) * ((m1 - m2) / 1.3)
        let attack_speed = 7.0 + raw * 1024.0
        let sense = (1.0 + strength * strength * raw).min(strength)
        let recovery = 1.0 + 0.01 / sense
        let blend = (1.0 - sample.abs()) * iir_amount
        let mut ratio = if flip { ratio_a } else { ratio_b }
        let mut iir = if flip { iir_a } else { iir_b }
        iir = iir * (1.0 - blend) + sample * blend
        ratio = if ratio < sense {
          (ratio * attack_speed + sense) / (attack_speed + 1.0)
        } else {
          1.0 + ((ratio - 1.0) / recovery)
        }
        ratio = ratio.min(max_deess)
        let processed = iir + ((sample - iir) / ratio)
        if flip {
          ratio_a = ratio
          iir_a = iir
        } else {
          ratio_b = ratio
          iir_b = iir
        }
        flip = !flip
        match mode {
          Input => sample
          Output => processed
          Ess => sample - processed
        }
      })
    }),
  )
}
