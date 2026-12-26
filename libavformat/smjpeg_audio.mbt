// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt; the container writer moved to
// pending_review/format_encode.

///|
/// Write an audio-only Loki SMJPEG file with signed 16-bit little-endian PCM.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_smjpeg_pcm(
  self : DecodedAudio,
) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("SMJPEG PCM export requires mono or stereo")
  }
  guard self.sample_rate > 0 && self.sample_rate <= 65535 else {
    raise DecodeError("SMJPEG PCM export requires a 16-bit sample rate")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  match
    @pending_format_encode.smjpeg_pcm_write(
      samples,
      self.sample_rate,
      self.channels,
    ) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
