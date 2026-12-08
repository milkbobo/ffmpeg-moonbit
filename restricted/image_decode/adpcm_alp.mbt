// Moved to the restricted image_decode package on 2026-12-08.
///|
/// IMA ALP from FFmpeg 9.0.3 `adpcm.c` and `adpcmenc.c` (LGPL-2.1-or-later).
pub struct AlpDecoder {
  priv states : Array[@shared.AdpcmChannel]
}

///|
/// Start a mono or stereo stream at the initial IMA predictor state.
pub fn AlpDecoder::new(channels : Int32) -> Result[AlpDecoder, String] {
  guard channels == 1 || channels == 2 else {
    return Err("alp: expected mono or stereo")
  }
  Ok({ states: Array::makei(channels, _ => @shared.adpcm_channel_new()), })
}

///|
pub fn alp_expand(state : @shared.AdpcmChannel, code : Int32) -> Int32 {
  let step = @shared.adpcm_step_table[state.step_index]
  let magnitude = (step * (code & 7)) >> 2
  let delta = if code < 8 { magnitude } else { -magnitude }
  state.predictor = @shared.adpcm_clip_int16(state.predictor + delta)
  state.step_index = @shared.adpcm_clip(
    state.step_index + @shared.adpcm_index_table[code],
    0,
    88,
  )
  state.predictor
}

///|
/// Decode a packet to interleaved s16 PCM, preserving the stream predictors.
pub fn AlpDecoder::decode(
  self : AlpDecoder,
  data : BytesView,
) -> Result[Array[Int32], String] {
  let channels = self.states.length()
  guard data.length() % channels == 0 && data.length() <= 0x3fffffff else {
    return Err("alp: invalid packet length")
  }
  let pcm = Array::make(data.length() * 2, 0)
  for pos = 0; pos < data.length(); pos = pos + channels {
    for ch in 0..<channels {
      let code = data[pos + ch].to_int()
      let state = self.states[ch]
      pcm[pos * 2 + ch] = alp_expand(state, code >> 4)
      pcm[pos * 2 + ch + channels] = alp_expand(state, code & 15)
    }
  }
  Ok(pcm)
}
