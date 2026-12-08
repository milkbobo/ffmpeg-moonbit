// Moved to the restricted image_decode package on 2026-12-08.
///|
/// APM and APC store their initial predictors as signed 32-bit words.
fn adpcm_predictor_le32(data : Bytes, offset : Int32) -> Int32 {
  data[offset].to_int() |
  (data[offset + 1].to_int() << 8) |
  (data[offset + 2].to_int() << 16) |
  (data[offset + 3].to_int() << 24)
}

///|
/// APM and MTF store two samples in each byte, then alternate channels.
fn AdpcmDecoder::decode_ima_channel_pairs(
  self : AdpcmDecoder,
  data : Bytes,
  expand : (@shared.AdpcmChannel, Int32) -> Int32,
) -> Result[AdpcmAudio, String] {
  let channels = self.channels
  guard !data.is_empty() &&
    data.length() % channels == 0 &&
    data.length() <= 0x3fffffff else {
    return Err("adpcm: incomplete IMA channel pairs")
  }
  let samples = Array::make(data.length() * 2, 0)
  for pos = 0; pos < data.length(); pos = pos + channels {
    for ch in 0..<channels {
      let code = data[pos + ch].to_int()
      let state = self.status[ch]
      samples[pos * 2 + ch] = expand(state, code >> 4)
      samples[pos * 2 + ch + channels] = expand(state, code & 15)
    }
  }
  Ok({ channels, samples, })
}

///|
/// MT Framework quantizer index deltas from FFmpeg 9.0.3 adpcm.c.
let adpcm_mtf_indices : FixedArray[Int32] = [
  8, 6, 4, 2, -1, -1, -1, -1, -1, -1, -1, -1, 2, 4, 6, 8,
]

///|
fn adpcm_ima_mtf_expand(state : @shared.AdpcmChannel, code : Int32) -> Int32 {
  let step = @shared.adpcm_step_table[state.step_index]
  let predictor = (state.predictor + step * (2 * code - 15)) >> 4
  state.predictor = @shared.adpcm_clip_int16(predictor)
  state.step_index = @shared.adpcm_clip(
    state.step_index + adpcm_mtf_indices[code],
    0,
    88,
  )
  state.predictor
}
