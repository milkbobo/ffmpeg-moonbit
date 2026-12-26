// QOA export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
/// Encode a QOA file at the decoded track's sample rate and channel count.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_qoa(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.channels <= 8 else {
    raise UnsupportedCodec("QOA export supports up to eight channels")
  }
  let pcm = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  match @libavcodec.encode_qoa(pcm[:], self.sample_rate, self.channels) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
