// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt; the container writer moved to
// pending_review/format_encode.

///|
/// Encode mono or stereo as unencrypted CRI ADX v3. The last audio block
/// is padded with silence, followed by the standard terminal block.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_adx(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("ADX export requires mono or stereo")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match
    @libavcodec.encode_adx_blocks(samples[:], self.sample_rate, self.channels) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
  match
    @pending_format_encode.adx_write_container(
      payload,
      self.sample_rate,
      self.channels,
    ) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
