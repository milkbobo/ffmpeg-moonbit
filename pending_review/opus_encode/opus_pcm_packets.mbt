///|
/// Encode already-resampled PCM and return packets, priming and valid frames.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn opus_encode_pcm_packets(
  samples : Array[Array[Double]],
  separate_trims~ : Bool = false,
) -> Result[(Array[Bytes], Int32, Int32), String] {
  let channels = samples.length()
  guard channels == 1 || channels == 2 else {
    return Err("Opus export requires mono or stereo")
  }
  let count = samples[0].length()
  guard count > 0 else { return Err("opus: no input samples") }
  guard !samples.any(plane => plane.length() != count) else {
    return Err("opus: PCM planes have different lengths")
  }
  let encoder = match opus_encoder_new(opus_encode_config(channels, 0)) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let block = encoder.frame_size
  let priming = encoder.initial_padding
  // Matroska readers may overwrite final padding metadata when injecting
  // priming on the first packet. Put the two trims on different packets
  // when the whole presentation would otherwise fit in one.
  let lead = if separate_trims && count < block - priming { block } else { 0 }
  let packets : Array[Bytes] = []
  // Feed silence past the final input until the encoder delay has cleared.
  let end = count.to_int64() + priming.to_int64()
  for offset = -lead.to_int64()
      offset < end
      offset = offset + block.to_int64() {
    let remaining = (count.to_int64() - offset).max(0L).to_int()
    let planes = samples.map(plane => {
      Array::makei(block, i => {
        if offset >= 0L && i < remaining {
          Float::from_double(plane[offset.to_int() + i])
        } else {
          0.0F
        }
      })
    })
    match encoder.encode(planes) {
      Ok(Some(packet)) => packets.push(packet)
      Ok(None) => ()
      Err(error) => return Err(error)
    }
  }
  match encoder.flush() {
    Ok(tail) => packets.append(tail)
    Err(error) => return Err(error)
  }
  Ok((packets, lead + priming, count))
}
