// GSM export entry (DecodedAudio facade API). The raw GSM framing demuxer
// moved to restricted/format_decode on 2026-12-09 and stays visible here
// through restricted_format_exports.mbt.

///|
/// Encode raw 8 kHz mono GSM, padding the final 160-sample frame with silence.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_gsm(self : DecodedAudio) -> Bytes raise MediaError {
  self.resample_to(8000).encode_gsm(false)
}
