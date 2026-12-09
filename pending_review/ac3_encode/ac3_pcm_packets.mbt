///|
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
  let pcm = samples.map(plane => {
    FixedArray::makei(padded, i => {
      if i < frames {
        quantize(plane[i])
      } else {
        0
      }
    })
  })
  ff_ac3_fixed_encode_stream(pcm, sample_rate, 0, mask.reinterpret_as_int())
}
