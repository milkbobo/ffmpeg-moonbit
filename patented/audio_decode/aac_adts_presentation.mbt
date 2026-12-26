///|
/// Determine the presentation scale and channel count of the first AAC block.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn aac_adts_presentation(
  asc : Bytes,
  packet : Bytes,
  duration : Int32,
) -> Result[(Int32, Int32), String] {
  guard duration > 0 && duration <= 0x3fffffff else {
    return Err("adts: unexpected decoded frame length")
  }
  // The ADTS header describes the AAC core. Decode the first access unit to
  // detect implicit SBR/PS and determine the presentation sample rate/layout.
  let decoder = match new_aac_decoder_from_asc(asc) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pcm = match decoder.decode_frame(packet) {
    Ok([_, ..] as v) => v
    Ok(_) => return Err("adts: first frame produced no audio")
    Err(e) => return Err(e)
  }
  let samples = pcm[0].samples.length()
  if samples != duration && samples != 2 * duration {
    return Err("adts: unexpected decoded frame length")
  }
  Ok((samples / duration, pcm.length()))
}
