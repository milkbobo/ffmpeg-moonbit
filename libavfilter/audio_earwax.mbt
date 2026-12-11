// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_earwax.c.
// Copyright (c) 2011 Mina Nagy Zaki
// Copyright (c) 2000 Edward Beingessner And Sundry Contributors.
// This copyright notice must be maintained.
// MoonBit port by the project contributors, 2026-12-12: widen stereo s16
// audio with the 32-tap cross-feed FIR, computed in the raw 16-bit samples
// the upstream filter uses.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The 32-tap stereo FIR filter, the 30 degrees and 330 degrees columns.
let earwax_filter : Array[Array[Float]] = [
  [4.0, -6.0],
  [4.0, -11.0],
  [-1.0, -5.0],
  [3.0, 3.0],
  [-2.0, 5.0],
  [-5.0, 0.0],
  [9.0, 1.0],
  [6.0, 3.0],
  [-4.0, -1.0],
  [-5.0, -3.0],
  [-2.0, -5.0],
  [-7.0, 1.0],
  [6.0, -7.0],
  [30.0, -29.0],
  [12.0, -3.0],
  [-11.0, 4.0],
  [-3.0, 7.0],
  [-20.0, 23.0],
  [2.0, 0.0],
  [1.0, -6.0],
  [-14.0, -5.0],
  [15.0, -18.0],
  [6.0, 7.0],
  [15.0, -10.0],
  [-14.0, 22.0],
  [-7.0, -2.0],
  [-4.0, 9.0],
  [6.0, -12.0],
  [6.0, -6.0],
  [0.0, -11.0],
  [0.0, -5.0],
  [4.0, 0.0],
]

///|
/// Widen the stereo image. Each input channel runs through both FIR
/// columns; the left output sums the 330 degrees responses of both inputs
/// and the right output the 30 degrees ones. Input and output use
/// normalized s16 values; the tap arithmetic runs on the raw 16-bit
/// samples, floored through the right shift and clipped like
/// `av_clip_int16`.
pub fn audio_earwax(
  samples : Array[Array[Double]],
) -> Result[Array[Array[Double]], String] {
  guard samples.length() == 2 else {
    return Err("earwax requires stereo PCM")
  }
  guard audio_plane_length(samples) is Some(_) else {
    return Err("earwax requires equally sized PCM planes")
  }
  let length = samples[0].length()
  let numtaps = 32
  // Pad the inputs with the zero history the upstream ring buffers start
  // with. The upstream taps window reads samples from one before the
  // current output back to 32 before it, so the padding is a full window
  // and the newest sample enters one output later.
  let padded = samples.map(plane => {
    let values = Array::make(length + numtaps, 0.0)
    for i in 0..<length {
      values[i + numtaps] = plane[i] * 32768.0
    }
    values
  })
  // filtered[side][column]: the FIR of input side through filter column.
  let filtered : Array[Array[Array[Double]]] = Array::make(2, [])
  for side in 0..<2 {
    let source = padded[side]
    let planes : Array[Array[Double]] = Array::make(2, [])
    for column in 0..<2 {
      let plane = Array::make(length, 0.0)
      for i in 0..<length {
        let mut sum = 0L
        for j in 0..<numtaps {
          sum += source[i + j].to_int64() * earwax_filter[j][column].to_int64()
        }
        let clipped = (sum >> 7).max(-32768L).min(32767L)
        plane[i] = clipped.to_double() / 32768.0
      }
      planes[column] = plane
    }
    filtered[side] = planes
  }
  let left = Array::make(length, 0.0)
  let right = Array::make(length, 0.0)
  for i in 0..<length {
    // The sums of two s16 values are exact in double, so rescaling before
    // the clip matches the int16 addition upstream does.
    let left_sum = filtered[0][1][i] + filtered[1][0][i]
    let right_sum = filtered[0][0][i] + filtered[1][1][i]
    left[i] = (left_sum * 32768.0).max(-32768.0).min(32767.0) / 32768.0
    right[i] = (right_sum * 32768.0).max(-32768.0).min(32767.0) / 32768.0
  }
  Ok([left, right])
}
