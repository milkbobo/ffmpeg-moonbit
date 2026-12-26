// Export entry (DecodedAudio facade API). The demuxer moved to
// pending_review/format_decode on 2026-12-09 and stays visible here
// through pending_format_exports.mbt.

///|
/// Write Simon & Schuster KVAG, or Rayman 2 APM with apm=true.
/// Both formats preserve the decoded mono or stereo track's sample rate.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_ima_game(
  self : DecodedAudio,
  apm~ : Bool = false,
) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("SSI/APM export requires mono or stereo")
  }
  let rate = self.sample_rate
  guard rate > 0 && (!apm || rate <= 0x0fffffff) else {
    raise DecodeError("SSI/APM: invalid sample rate")
  }
  let samples = @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match
    @libavcodec.encode_ima_game(samples[:], self.channels, apm~) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
  @pending_format_encode.ima_game_wrap(payload, rate, self.channels, apm~)
}
