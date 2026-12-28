// Game ADPCM variants (APM, MTF) from FFmpeg n9.0.3 libavcodec/adpcm.c.
// Copyright (c) 2001-2003 The FFmpeg project
// Copyright (c) The FFmpeg developers
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The predictor reader is shared with `restricted/audio_decode/adpcm.mbt`.
using @restricted_audio_decode {adpcm_predictor_le32}

///|
/// APM and MTF store two samples in each byte, then alternate channels.
fn decode_ima_channel_pairs(
  states : Array[@shared.AdpcmChannel],
  data : Bytes,
  expand : (@shared.AdpcmChannel, Int32) -> Int32,
) -> Result[@restricted_audio_decode.AdpcmAudio, String] {
  let channels = states.length()
  guard !data.is_empty() &&
    data.length() % channels == 0 &&
    data.length() <= 0x3fffffff else {
    return Err("adpcm: incomplete IMA channel pairs")
  }
  let samples = Array::make(data.length() * 2, 0)
  for pos = 0; pos < data.length(); pos = pos + channels {
    for ch in 0..<channels {
      let code = data[pos + ch].to_int()
      let state = states[ch]
      samples[pos * 2 + ch] = expand(state, code >> 4)
      samples[pos * 2 + ch + channels] = expand(state, code & 15)
    }
  }
  Ok(@restricted_audio_decode.adpcm_audio_from_samples(channels, samples))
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

///|
pub fn adpcm_is_game_codec(codec : String) -> Bool {
  codec == "adpcm_ima_apm" ||
  codec == "adpcm_ima_ssi" ||
  codec == "adpcm_ima_mtf"
}

///|
pub fn adpcm_game_decoder_new(
  codec : String,
  channels : Int32,
  block_align~ : Int32 = 0,
  bits_per_coded_sample~ : Int32 = 4,
  extradata~ : Bytes? = None,
) -> Result[@restricted_audio_decode.AdpcmDecoder, String] {
  guard adpcm_is_game_codec(codec) else {
    return Err("adpcm: unsupported codec \{codec}")
  }
  guard channels >= 1 && channels <= 8 else {
    return Err("adpcm: invalid channel count")
  }
  guard channels <= 2 else {
    return Err("adpcm: only 1-2 channels are supported")
  }
  guard block_align >= 0 else { return Err("adpcm: invalid block align") }
  let states = Array::makei(channels, _ => @shared.adpcm_channel_new())
  if codec == "adpcm_ima_apm" && extradata is Some(data) && data.length() >= 28 {
    for c in 0..<channels {
      let offset = if c == 0 { 16 } else { 4 }
      states[c].predictor = @shared.adpcm_clip(
        adpcm_predictor_le32(data, offset),
        -262144,
        262143,
      )
      states[c].step_index = @shared.adpcm_clip(
        adpcm_predictor_le32(data, offset + 4),
        0,
        88,
      )
    }
  }
  let decode = match codec {
    "adpcm_ima_ssi" =>
      data => {
        @restricted_audio_decode.adpcm_decode_hi_nibbles(
          codec, states, data, @shared.adpcm_ima_expand,
        )
      }
    "adpcm_ima_mtf" =>
      data => decode_ima_channel_pairs(states, data, adpcm_ima_mtf_expand)
    _ =>
      data => decode_ima_channel_pairs(states, data, @shared.adpcm_ima_expand)
  }
  Ok(
    @restricted_audio_decode.adpcm_decoder_with_payload(
      codec, block_align, bits_per_coded_sample, states, decode,
    ),
  )
}
