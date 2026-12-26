///|
/// Convert a mono track to raw DFPWM1a with the 48 kHz playback default.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_dfpwm(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 else {
    raise UnsupportedCodec("raw DFPWM export requires a mono track")
  }
  let audio = self.resample_to(48000)
  dfpwm_mono_payload(audio.samples[0])
}

///|
fn dfpwm_mono_payload(samples : Array[Double]) -> Bytes {
  let pcm = Bytes::makei(samples.length(), i => {
    let s16 = @swr.swr_flt_to_s16(samples[i])
    ((s16 >> 8) + 128).to_byte()
  })
  @libavcodec.encode_dfpwm(pcm[:])
}

///|
/// Encode mono DFPWM1a in WAV or Sony Wave64 at the track's sample rate.
/// The fact chunk records the length before codec and container padding.
pub fn DecodedAudio::to_wav_dfpwm(
  self : DecodedAudio,
  wave64~ : Bool = false,
) -> Bytes raise MediaError {
  guard self.channels == 1 else {
    raise UnsupportedCodec("WAV DFPWM export requires a mono track")
  }
  guard self.sample_rate > 0 && !self.samples[0].is_empty() else {
    raise DecodeError("WAV DFPWM: invalid sample rate or empty audio")
  }
  let payload = dfpwm_mono_payload(self.samples[0])
  let fmt = dfpwm_waveformat(self.sample_rate)
  let frames = self.samples[0].length()
  if wave64 {
    w64_mux_fact_data(payload, fmt, frames)
  } else {
    dfpwm_riff(payload, fmt, frames)
  }
}
