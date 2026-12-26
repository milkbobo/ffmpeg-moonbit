///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn wav_probe_dts_cd(payload : BytesView, wave64~ : Bool) -> DtsTrack? {
  // A complete sequence starting at the data chunk boundary distinguishes
  // a PCM carrier from audio that happens to contain a valid DTS sync word.
  guard @pending_audio_decode.parse_dca_core_header(payload) is Ok(first) &&
    first.sample_rate == 44100 else {
    return None
  }
  let max_tail_padding = if wave64 { 7 } else { 3 }
  match dts_open(payload, max_tail_padding~) {
    Ok(track) if track.frames.length() >= 2 => Some(track)
    _ => None
  }
}
