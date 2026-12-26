// RoQ audio export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
/// Convert the track to 22.05 kHz and write an audio-only RoQ file.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_roq(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("RoQ export requires mono or stereo")
  }
  let audio = self.resample_to(22050)
  let pcm = @swr.swr_flt_planar_to_s16(audio.samples, audio.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match @libavcodec.encode_roq_dpcm(pcm[:], audio.channels) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
  Bytes::makei(roq_file_header.length() + payload.length(), i => {
    if i < roq_file_header.length() {
      roq_file_header[i]
    } else {
      payload[i - roq_file_header.length()]
    }
  })
}
