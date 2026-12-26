// AC-3 CAF export entry (`DecodedAudio` facade API). The CAF remux logic
// (`av_caf_mux_ac3`) and the AC-3 channel mask helper moved out on
// 2026-12-09: the remux entry to `pending_review/format_encode`, the channel
// mask to `pending_review/ac3_shared`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2011 Carl Eugen Hoyos

///|
/// Encode PCM as AC-3 in CAF, with the encoder delay and padding in the packet table.
pub fn DecodedAudio::to_caf_ac3(self : DecodedAudio) -> Bytes raise MediaError {
  let raw = self.to_ac3()
  match
    av_caf_mux_ac3(
      raw,
      priming=@ac3_encode.ac3_pcm_priming,
      valid_frames=self.samples[0].length().to_int64(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
/// Encode planar PCM as raw AC-3 syncframes at the source sample rate.
/// The output includes 256 samples of encoder delay and final frame padding.
pub fn DecodedAudio::to_ac3(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.channels <= 6 else {
    raise UnsupportedCodec("AC-3 export requires 1–6 channels")
  }
  match @ac3_encode.ac3_encode_planar_pcm(
    self.samples, self.sample_rate, self.channel_mask, sample => playback_pcm_quantize(sample, 32),
  ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
