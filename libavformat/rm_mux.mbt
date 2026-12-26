///|
/// RealMedia (`.rm`) AC-3 export entry (`DecodedAudio` facade API). The
/// generic `.rm` container writer lives in `restricted/format_encode`; the
/// AC-3 remux logic lives in `pending_review/format_encode` (moved on
/// 2026-12-09).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2000, 2001 Fabrice Bellard

///|
/// Encode PCM audio as AC-3 inside a RealMedia (`.rm`) container.
pub fn DecodedAudio::to_rm_ac3(
  self : DecodedAudio,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  match av_rm_mux_ac3(self.to_ac3(), tags~) {
    Ok(v) => v
    Err(e) => raise DecodeError(e)
  }
}
