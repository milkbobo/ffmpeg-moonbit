// Ogg Opus export entry (`DecodedAudio` facade API). The Ogg/Opus writer
// (OggOpusMuxer) moved to `pending_review/format_encode` and the shared Ogg
// page writer to `restricted/format_encode` on 2026-12-09; both stay visible
// here through the export files.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2007 Baptiste Coudurier <baptiste dot coudurier at free dot fr>

///|
/// Encode mono or stereo PCM as Ogg Opus at 48 kHz.
pub fn DecodedAudio::to_ogg_opus(self : DecodedAudio) -> Bytes raise MediaError {
  let (packets, priming, count) = self.encode_opus()
  let mux = match
    ogg_opus_muxer_new(
      channels=self.channels,
      pre_skip=priming,
      input_sample_rate=self.sample_rate,
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  for packet in packets {
    if mux.write_packet(packet) is Err(error) {
      raise DecodeError(error)
    }
  }
  match mux.finish_trimmed(count.to_int64()) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
