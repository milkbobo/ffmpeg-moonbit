///|
/// Select the game-specific or general ADPCM implementation.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn adpcm_decoder_new(
  codec : String,
  channels : Int32,
  block_align~ : Int32 = 0,
  bits_per_coded_sample~ : Int32 = 4,
  extradata~ : Bytes? = None,
) -> Result[@audio_decode.AdpcmDecoder, String] {
  if @pending_audio_decode.adpcm_is_game_codec(codec) {
    @pending_audio_decode.adpcm_game_decoder_new(
      codec,
      channels,
      block_align~,
      bits_per_coded_sample~,
      extradata~,
    )
  } else {
    @audio_decode.adpcm_decoder_new(
      codec,
      channels,
      block_align~,
      bits_per_coded_sample~,
      extradata~,
    )
  }
}
