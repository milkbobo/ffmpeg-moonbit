// Moved to the restricted image_decode package on 2026-12-08.
///|
/// Argonaut Games ADPCM from FFmpeg 9.0.3 adpcm.c and adpcmenc.c.
/// LGPL-2.1-or-later.
pub struct ArgoAdpcmDecoder {
  priv states : Array[@shared.AdpcmChannel]
}

///|
/// Start a mono or stereo stream with zero predictor history.
pub fn ArgoAdpcmDecoder::new(
  channels : Int32,
) -> Result[ArgoAdpcmDecoder, String] {
  guard channels == 1 || channels == 2 else {
    return Err("argo ADPCM: expected mono or stereo")
  }
  Ok({ states: Array::makei(channels, _ => @shared.adpcm_channel_new()), })
}

///|
pub fn argo_predict(state : @shared.AdpcmChannel, second_order : Bool) -> Int32 {
  if second_order {
    2 * state.sample1 - state.sample2
  } else {
    state.sample1
  }
}

///|
pub fn argo_expand(
  state : @shared.AdpcmChannel,
  code : Int32,
  shift : Int32,
  second_order : Bool,
) -> Int32 {
  let signed = if code < 8 { code } else { code - 16 }
  let sample = @shared.adpcm_clip_int16(
    argo_predict(state, second_order) + (signed << (shift - 2)),
  )
  state.sample2 = state.sample1
  state.sample1 = sample
  sample
}

///|
/// Decode complete ADPCM blocks to interleaved signed 16-bit PCM.
pub fn ArgoAdpcmDecoder::decode(
  self : ArgoAdpcmDecoder,
  packet : BytesView,
) -> Result[Array[Int32], String] {
  let channels = self.states.length()
  let block_size = 17 * channels
  let blocks = packet.length() / block_size
  guard blocks > 0 &&
    packet.length() % block_size == 0 &&
    blocks <= 0x7fffffff / (32 * channels) else {
    return Err("argo ADPCM: invalid packet length")
  }
  let pcm = Array::make(blocks * 32 * channels, 0)
  for block in 0..<blocks {
    for ch in 0..<channels {
      let offset = block * block_size + ch * 17
      let control = packet[offset].to_int()
      let shift = (control >> 4) + 2
      let second_order = (control & 4) != 0
      let state = self.states[ch]
      for i in 0..<16 {
        let codes = packet[offset + 1 + i].to_int()
        let pos = (block * 32 + i * 2) * channels + ch
        pcm[pos] = argo_expand(state, codes >> 4, shift, second_order)
        pcm[pos + channels] = argo_expand(
          state,
          codes & 15,
          shift,
          second_order,
        )
      }
    }
  }
  Ok(pcm)
}
