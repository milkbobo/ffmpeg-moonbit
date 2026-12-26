///|
///
/// Copyright (c) 2001-2003 The FFmpeg project
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn argo_quantize(
  state : @shared.AdpcmChannel,
  sample : Int32,
  shift : Int32,
  second_order : Bool,
) -> Int32 {
  let delta = sample - @pending_shared.argo_predict(state, second_order)
  let code = (delta >> (shift - 2)) & 15
  ignore(@pending_shared.argo_expand(state, code, shift, second_order))
  code
}

///|
fn argo_encode_channel(
  state : @shared.AdpcmChannel,
  pcm : FixedArray[Int32],
  out : Array[Byte],
) -> Unit {
  let prev1 = state.sample1
  let prev2 = state.sample2
  let mut best_error = 0x7fffffff
  let mut best_shift = 2
  let mut best_second_order = false
  for shift = 2; shift <= 17 && best_error != 0; shift = shift + 1 {
    for order in 0..<2 {
      let second_order = order == 1
      state.sample1 = prev1
      state.sample2 = prev2
      let mut error = 0
      for sample in pcm {
        ignore(argo_quantize(state, sample, shift, second_order))
        error = error + (sample - state.sample1).abs()
      }
      if error < best_error {
        best_error = error
        best_shift = shift
        best_second_order = second_order
      }
      if best_error == 0 {
        break
      }
    }
  }
  state.sample1 = prev1
  state.sample2 = prev2
  out.push(
    (((best_shift - 2) << 4) | (if best_second_order { 4 } else { 0 })).to_byte(),
  )
  for i = 0; i < 32; i = i + 2 {
    let high = argo_quantize(state, pcm[i], best_shift, best_second_order)
    let low = argo_quantize(state, pcm[i + 1], best_shift, best_second_order)
    out.push(((high << 4) | low).to_byte())
  }
}

///|
/// Encode interleaved s16 mono or stereo PCM. Pad the last block with
/// silence to 32 samples per channel.
pub fn encode_adpcm_argo(
  samples : ArrayView[Int32],
  channels : Int32,
) -> Result[Bytes, String] {
  guard channels == 1 || channels == 2 else {
    return Err("argo ADPCM: expected mono or stereo")
  }
  guard !samples.is_empty() && samples.length() % channels == 0 else {
    return Err("argo ADPCM: expected complete PCM frames")
  }
  let states = Array::makei(channels, _ => @shared.adpcm_channel_new())
  let frames = samples.length() / channels
  let blocks = (frames - 1) / 32 + 1
  let out : Array[Byte] = Array(capacity=blocks * 17 * channels)
  let pcm = FixedArray::make(32, 0)
  for block in 0..<blocks {
    let start = block * 32
    for ch in 0..<channels {
      for i in 0..<32 {
        let frame = start + i
        pcm[i] = if frame < frames {
          @shared.adpcm_clip_int16(samples[frame * channels + ch])
        } else {
          0
        }
      }
      argo_encode_channel(states[ch], pcm, out)
    }
  }
  Ok(Bytes::from_array(out))
}
