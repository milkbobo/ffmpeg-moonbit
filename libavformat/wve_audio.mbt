///|
/// Write a mono 8 kHz Psion 3 WVE file with G.711 A-law samples.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_wve(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 && self.sample_rate == 8000 else {
    raise UnsupportedCodec("WVE export requires mono audio at 8000 Hz")
  }
  let plane = self.samples[0]
  guard !plane.is_empty() && plane.length() <= 0x7fffffff - 32 else {
    raise DecodeError("wve: invalid A-law payload length")
  }
  let samples = plane.map(sample => playback_pcm_quantize(sample, 16))
  let payload = @libavcodec.pcm_alaw_encode(samples[:])
  @format_encode.wve_wrap_alaw(payload)
}
