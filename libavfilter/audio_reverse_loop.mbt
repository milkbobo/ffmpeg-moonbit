// Ported from FFmpeg n9.0.3 libavfilter/f_reverse.c and libavfilter/f_loop.c.
// Copyright (c) 2015 Derek Buitenhuis (f_reverse.c)
// Copyright (c) 2016 Paul B Mahol (f_loop.c)
// MoonBit port by the project contributors, 2026-12-08: operate on a
// complete planar PCM buffer with sample-based bounds and finite repeats.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Reverse the samples in each channel while preserving channel order.
pub fn audio_reverse(
  samples : Array[Array[Double]],
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Reverse requires equally sized PCM planes")
  }
  Ok(samples.map(plane => Array::makei(length, i => plane[length - 1 - i])))
}

///|
/// Repeat up to `size` samples at `start` for `count` additional plays.
/// Preserve the prefix and append any remaining input after the repeats.
pub fn audio_loop(
  samples : Array[Array[Double]],
  count~ : Int64,
  size~ : Int64,
  start~ : Int64 = 0L,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(length) else {
    return Err("Loop requires equally sized PCM planes")
  }
  if count < 0L || size < 0L || start < 0L {
    return Err("Loop count, size and start must be nonnegative")
  }
  if count == 0L || size == 0L || start >= length.to_int64() {
    return Ok(samples)
  }
  let size = size.min(length.to_int64() - start)
  let max_length = 0x7fffffffL / samples.length().to_int64()
  if count > (max_length - length.to_int64()) / size {
    return Err("Looped PCM exceeds the addressable sample count")
  }
  let extra = (count * size).to_int()
  let first = start.to_int()
  let count_in_segment = size.to_int()
  let segment_end = first + count_in_segment
  let repeats_end = segment_end + extra
  Ok(
    samples.map(plane => {
      Array::makei(length + extra, i => {
        if i < segment_end {
          plane[i]
        } else if i < repeats_end {
          plane[first + (i - segment_end) % count_in_segment]
        } else {
          plane[i - extra]
        }
      })
    }),
  )
}
