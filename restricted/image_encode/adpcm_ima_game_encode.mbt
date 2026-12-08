// Moved to the restricted image_encode package on 2026-12-08.

///|
/// Greedy IMA QuickTime quantization used by SSI and APM in adpcmenc.c.
fn adpcm_ima_qt_quantize(state : @shared.AdpcmChannel, sample : Int32) -> Int32 {
  let delta = @shared.adpcm_clip_int16(sample) - state.predictor
  let step = @shared.adpcm_step_table[state.step_index]
  let mut remaining = delta.abs()
  let mut code = if delta < 0 { 8 } else { 0 }
  for shift in 0..<3 {
    let part = step >> shift
    if remaining >= part {
      code = code | (4 >> shift)
      remaining = remaining - part
    }
  }
  ignore(@image_decode.adpcm_ima_expand(state, code))
  code
}

///|
/// Encode mono or stereo PCM as continuous SSI IMA ADPCM (`apm=false`)
/// or APM IMA ADPCM. A missing low nibble in the final pair is zero-filled.
pub fn encode_ima_game(
  samples : ArrayView[Int32],
  channels : Int32,
  apm~ : Bool = false,
) -> Result[Bytes, String] {
  guard channels == 1 || channels == 2 else {
    return Err("adpcm: SSI/APM encoding requires mono or stereo")
  }
  guard !samples.is_empty() && samples.length() % channels == 0 else {
    return Err("adpcm: expected complete PCM frames")
  }
  let state = Array::makei(channels, _ => @shared.adpcm_channel_new())
  if apm && channels == 2 {
    let frames = samples.length() / 2
    let pairs = frames / 2 + frames % 2
    return Ok(
      Bytes::makei(pairs * 2, i => {
        let pos = i / 2 * 4 + i % 2
        let channel = state[i % 2]
        let high = adpcm_ima_qt_quantize(channel, samples[pos])
        let low = if pos + 2 < samples.length() {
          adpcm_ima_qt_quantize(channel, samples[pos + 2])
        } else {
          0
        }
        ((high << 4) | low).to_byte()
      }),
    )
  }
  Ok(
    Bytes::makei(samples.length() / 2 + samples.length() % 2, i => {
      let pos = i * 2
      let high = adpcm_ima_qt_quantize(state[0], samples[pos])
      let low = if pos + 1 < samples.length() {
        adpcm_ima_qt_quantize(state[channels - 1], samples[pos + 1])
      } else {
        0
      }
      ((high << 4) | low).to_byte()
    }),
  )
}
