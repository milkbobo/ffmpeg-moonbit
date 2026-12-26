// CAF Opus export entry (`DecodedAudio` facade API). The CAF Opus remux
// logic (`av_caf_mux_opus`) and the OpusHead cookie moved to
// `pending_review/format_encode` (caf_opus_mux.mbt) on 2026-12-09 and stay
// visible here through `pending_format_exports.mbt`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2011 Carl Eugen Hoyos

///|
/// Encode mono or stereo PCM as 48 kHz CAF Opus, resampling when needed.
pub fn DecodedAudio::to_caf_opus(self : DecodedAudio) -> Bytes raise MediaError {
  let (packets, priming, count) = self.encode_opus()
  match
    av_caf_mux_opus(
      packets,
      self.channels,
      priming~,
      valid_frames=count.to_int64(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
fn DecodedAudio::encode_opus(
  self : DecodedAudio,
  separate_trims~ : Bool = false,
) -> (Array[Bytes], Int32, Int32) raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("Opus export requires mono or stereo")
  }
  match @opus_encode.opus_encode_pcm_packets(self.resample_to(48000).samples, separate_trims~) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
