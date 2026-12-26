///|
/// Write Argonaut ASF v2.1 at the decoded track rate. The optional embedded
/// name is stored as up to eight bytes and is zero-padded.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_argo_asf(
  self : DecodedAudio,
  name~ : Bytes = b"audio",
) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("argo ASF export requires mono or stereo")
  }
  guard self.sample_rate > 0 && self.sample_rate <= 65535 else {
    raise DecodeError("argo ASF: sample rate must be in 1..=65535 Hz")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match @libavcodec.encode_adpcm_argo(samples[:], self.channels) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
  @pending_format_encode.argo_asf_wrap(payload, self.sample_rate, self.channels, name)
}
