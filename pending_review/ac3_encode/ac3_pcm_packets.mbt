///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub let ac3_pcm_priming : Int32 = 256

///|
/// Encode planar PCM as raw AC-3 syncframes at the source sample rate.
/// The output includes 256 samples of encoder delay and final frame padding.
pub fn ac3_encode_planar_pcm(
  samples : Array[Array[Double]],
  sample_rate : Int32,
  channel_mask : UInt32,
  quantize : (Double) -> Int32,
) -> Result[Bytes, String] {
  let (mask, frames, padded) = match ac3_pcm_layout(samples, channel_mask) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let pcm = samples.map(plane => {
    FixedArray::makei(padded, i => {
      if i < frames {
        quantize(plane[i])
      } else {
        0
      }
    })
  })
  ff_ac3_fixed_encode_stream(pcm, sample_rate, 0, mask)
}

///|
/// Encode planar PCM as raw E-AC-3 at the source sample rate. The default
/// bitrate uses six blocks per frame. Includes 256 samples of encoder delay.
pub fn eac3_encode_planar_pcm(
  samples : Array[Array[Double]],
  sample_rate : Int32,
  channel_mask : UInt32,
) -> Result[Bytes, String] {
  let (mask, frames, padded) = match ac3_pcm_layout(samples, channel_mask) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let pcm = samples.map(plane => {
    FixedArray::makei(padded, i => {
      if i < frames {
        Float::from_double(plane[i])
      } else {
        0.0
      }
    })
  })
  ff_eac3_encode_stream(pcm, sample_rate, 0, mask)
}

///|
fn ac3_pcm_layout(
  samples : Array[Array[Double]],
  channel_mask : UInt32,
) -> Result[(Int32, Int32, Int32), String] {
  let channels = samples.length()
  let defaults : FixedArray[UInt32] = [4U, 3U, 7U, 0x107U, 0x607U, 0x60fU]
  guard channels >= 1 && channels <= defaults.length() else {
    return Err("AC-3 export requires 1–6 channels")
  }
  let mask = if channel_mask.popcnt() == channels {
    channel_mask
  } else {
    defaults[channels - 1]
  }
  let frames = samples[0].length()
  guard frames > 0 && frames <= 0x7fffffff - ac3_pcm_priming - 1535 else {
    return Err("ac3: invalid PCM length")
  }
  guard !samples.any(plane => plane.length() != frames) else {
    return Err("ac3: PCM planes have different lengths")
  }
  let padded = (frames + ac3_pcm_priming + 1535) / 1536 * 1536
  Ok((mask.reinterpret_as_int(), frames, padded))
}
