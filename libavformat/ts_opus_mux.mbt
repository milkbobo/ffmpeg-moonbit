// Opus MPEG-TS export entry (`DecodedAudio` facade API). The DVB Opus
// access-unit header generation moved to `pending_review/format_encode`
// (ts_opus.mbt) on 2026-12-09 and stays visible here through
// `pending_format_exports.mbt`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2003 Fabrice Bellard

///|
/// Encode mono or stereo PCM as 48 kHz Opus in audio-only MPEG-TS.
/// DVB Opus access-unit headers carry sample-accurate start and end trims.
pub fn DecodedAudio::to_ts_opus(self : DecodedAudio) -> Bytes raise MediaError {
  let (packets, priming, count) = self.encode_opus()
  match av_ts_mux_opus(packets, self.channels, priming, count.to_int64()) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
