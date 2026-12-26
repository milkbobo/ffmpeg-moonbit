// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_asubboost.c.
// Upstream libavfilter/af_asubboost.c carries no copyright line (LGPL-2.1-or-later only).
// MoonBit port by the project contributors, 2026-12-12: boost the low
// frequencies with a feedback comb filter whose gain follows the ratio of
// the dry signal to the delayed one.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Apply the filter: `cutoff` and `slope` shape the lowpass that feeds the
/// comb, `delay` is its length in milliseconds, `feedback` and `decay` the
/// comb's gains and `boost` the ceiling of its gain. `channels` is a
/// channel layout mask (0 meaning all) and `channel_mask` the layout of
/// the planes; a channel outside `channels` passes through untouched.
pub fn audio_asubboost(
  samples : Array[Array[Double]],
  dry~ : Double = 1.0,
  wet~ : Double = 1.0,
  boost~ : Double = 2.0,
  decay~ : Double = 0.0,
  feedback~ : Double = 0.9,
  cutoff~ : Double = 100.0,
  slope~ : Double = 0.5,
  delay~ : Double = 20.0,
  channels~ : UInt32 = 0U,
  channel_mask~ : UInt32 = 0xFFFFFFFFU,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("asubboost requires equally sized PCM planes")
  }
  let w0 = 2.0 * @math.PI * cutoff / sample_rate.to_double()
  let alpha = @libavutil.av_sin(w0) / 2.0 * (2.0 * (1.0 / slope - 1.0) + 2.0).sqrt()
  let a0 = 1.0 + alpha
  // The loop adds the negated feedback terms, as upstream's locals do.
  let a1 = 2.0 * @libavutil.av_cos(w0) / a0
  let a2 = -(1.0 - alpha) / a0
  let b0 = (1.0 - @libavutil.av_cos(w0)) / 2.0 / a0
  let b1 = (1.0 - @libavutil.av_cos(w0)) / a0
  let b2 = b0
  let a = 0.00001
  let b = 1.0 - a
  let buffer_samples = (sample_rate.to_double() * delay / 1000.0).to_int()
  let layout = if channel_mask == 0xFFFFFFFFU {
    subboost_all_mask(samples.length())
  } else {
    channel_mask
  }
  Ok(
    Array::makei(samples.length(), ch => {
      let channel_bit : UInt32 = subboost_channel_bit(layout, ch)
      if channels != 0U && (channel_bit & channels) == 0U {
        samples[ch]
      } else {
        let buffer = Array::make(buffer_samples, 0.0)
        let w = [0.0, 0.0, 0.0]
        let mut write_pos = 0
        samples[ch].map(src => {
          let out_sample = src * b0 + w[0]
          w[0] = b1 * src + w[1] + a1 * out_sample
          w[1] = b2 * src + a2 * out_sample
          buffer[write_pos] = buffer[write_pos] * decay + out_sample * feedback
          let comb = buffer[write_pos]
          let gain = subboost_clip(
            (1.0 - (src * dry).abs()) / comb.abs(),
            0.0,
            boost,
          )
          w[2] = if gain > w[2] { w[2] * b + a * gain } else { w[2] * a + b * gain }
          w[2] = subboost_clip(w[2], 0.0, boost)
          let value = (src * dry + w[2] * comb) * wet
          write_pos += 1
          if write_pos >= buffer_samples {
            write_pos = 0
          }
          value
        })
      }
    }),
  )
}

///|
/// Upstream's `av_clipd`: a NaN is outside both bounds and passes through.
fn subboost_clip(value : Double, low : Double, high : Double) -> Double {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// Upstream's `av_channel_layout_channel_from_index`: the bit of the
/// `index`-th channel of a native layout.
fn subboost_channel_bit(layout : UInt32, index : Int) -> UInt32 {
  let mut seen = 0
  for bit in 0..<32 {
    if ((layout >> bit) & 1U) == 1U {
      if seen == index {
        return 1U << bit
      }
      seen += 1
    }
  }
  0U
}

///|
/// The lowest `channels` bits, one per channel index.
fn subboost_all_mask(channels : Int) -> UInt32 {
  (1U << channels) - 1U
}

///|
test "asubboost passes a channel outside the chosen layout" {
  let input = [Array::make(4, 0.5), Array::make(4, 0.25)]
  let out = audio_asubboost(input, sample_rate=48000, channels=2U).unwrap()
  assert_eq(out[0], [0.5, 0.5, 0.5, 0.5])
  assert_eq(out[1].length(), 4)
}
