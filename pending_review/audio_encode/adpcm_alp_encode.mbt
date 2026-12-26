///|
///
/// Copyright (c) 2001-2003 The FFmpeg project
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn alp_quantize(state : @shared.AdpcmChannel, sample : Int32) -> Int32 {
  let diff = @shared.adpcm_clip_int16(sample) - state.predictor
  let step = @shared.adpcm_step_table[state.step_index]
  let magnitude = (diff.abs() * 4 / step).min(7)
  let code = magnitude | (if diff < 0 { 8 } else { 0 })
  let _ = @pending_shared.alp_expand(state, code)
  code
}

///|
/// Encode interleaved mono or stereo s16 PCM as a continuous ALP payload.
/// A final unpaired sample is encoded and followed by a zero-delta code.
pub fn encode_ima_alp(
  samples : ArrayView[Int32],
  channels : Int32,
) -> Result[Bytes, String] {
  guard channels == 1 || channels == 2 else {
    return Err("alp: expected mono or stereo")
  }
  guard !samples.is_empty() && samples.length() % channels == 0 else {
    return Err("alp: expected complete PCM samples")
  }
  let states = Array::makei(channels, _ => @shared.adpcm_channel_new())
  let frames = samples.length() / channels
  let pairs = frames / 2 + frames % 2
  Ok(
    Bytes::makei(pairs * channels, i => {
      let channel = i % channels
      let frame = i / channels * 2
      let state = states[channel]
      let first = alp_quantize(state, samples[frame * channels + channel])
      let second = if frame + 1 < frames {
        alp_quantize(state, samples[(frame + 1) * channels + channel])
      } else {
        0
      }
      ((first << 4) | second).to_byte()
    }),
  )
}
