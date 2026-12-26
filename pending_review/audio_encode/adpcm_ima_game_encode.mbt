///|
/// Encode mono or stereo PCM as continuous SSI IMA ADPCM (`apm=false`)
/// or APM IMA ADPCM. A missing low nibble in the final pair is zero-filled.
///
/// Copyright (c) 2001-2003 The FFmpeg project
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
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
        let high = @shared.adpcm_ima_qt_quantize(channel, samples[pos])
        let low = if pos + 2 < samples.length() {
          @shared.adpcm_ima_qt_quantize(channel, samples[pos + 2])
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
      let high = @shared.adpcm_ima_qt_quantize(state[0], samples[pos])
      let low = if pos + 1 < samples.length() {
        @shared.adpcm_ima_qt_quantize(state[channels - 1], samples[pos + 1])
      } else {
        0
      }
      ((high << 4) | low).to_byte()
    }),
  )
}
