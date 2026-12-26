// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt; the container writer moved to
// pending_review/format_encode.

///|
/// Write Nintendo AST with signed 16-bit big-endian planar PCM and no loop.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_ast(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.channels <= 256 && self.sample_rate > 0 else {
    raise DecodeError("ast: invalid sample rate or channel count")
  }
  let frames = self.samples[0].length()
  guard frames > 0 else { raise DecodeError("ast: no audio samples") }
  match @pending_format_encode.ast_write_container(self.samples, self.sample_rate) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
