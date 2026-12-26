///|
/// Encode mono or stereo PCM as 48 kHz Opus in WebM or Matroska.
/// Set `doctype="matroska"` for an audio-only Matroska file.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_webm_opus(
  self : DecodedAudio,
  doctype~ : String = "webm",
) -> Bytes raise MediaError {
  let (packets, priming, count) = self.encode_opus(separate_trims=true)
  match
    av_webm_mux_opus(
      packets,
      channels=self.channels,
      pre_skip=priming,
      input_sample_rate=self.sample_rate,
      doctype~,
      valid_frames=count.to_int64(),
    ) {
    Ok(file) => file
    Err(error) => raise DecodeError(error)
  }
}
