///|
/// Encode planar PCM and supply each complete ADTS packet to the sink.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn aac_encode_pcm_adts(
  samples : Array[Array[Double]],
  sample_rate : Int32,
  write : (Bytes) -> Result[Unit, String],
) -> Result[Unit, String] {
  let channels = samples.length()
  guard channels > 0 else { return Err("aac: no PCM samples") }
  let frames = samples[0].length()
  guard frames > 0 else { return Err("aac: no PCM samples") }
  guard !samples.any(plane => plane.length() != frames) else {
    return Err("aac: PCM planes have different lengths")
  }
  let encoder = match
    aac_encoder_new(
      aac_encode_config_perceptual(sample_rate, channels, 64000 * channels),
    ) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  for start = 0; start < frames; {
    let count = (frames - start).min(1024)
    let block = samples.map(plane => {
      Array::makei(1024, i => if i < count { plane[start + i] } else { 0.0 })
    })
    match encoder.encode_frame(block) {
      Ok(Some(packet)) => if write(packet) is Err(error) { return Err(error) }
      Ok(None) => ()
      Err(error) => return Err(error)
    }
    continue start + count
  }
  match encoder.flush() {
    Ok(packets) =>
      for packet in packets {
        if write(packet) is Err(error) {
          return Err(error)
        }
      }
    Err(error) => return Err(error)
  }
  Ok(())
}
