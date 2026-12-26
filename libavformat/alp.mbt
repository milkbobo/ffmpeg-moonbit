///|
/// Write an ALP TUN file at 22.05 kHz, or a PCM variant at the track's rate.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_alp(
  self : DecodedAudio,
  pcm~ : Bool = false,
) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("ALP export requires mono or stereo")
  }
  let audio = if pcm { self } else { self.resample_to(22050) }
  let rate = audio.sample_rate
  guard rate > 0 && rate <= 44100 else {
    raise UnsupportedCodec("ALP PCM sample rate must be between 1 and 44100 Hz")
  }
  let samples = @swr.swr_flt_planar_to_s16(audio.samples, audio.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  let payload = match @libavcodec.encode_ima_alp(samples[:], audio.channels) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
  @pending_format_encode.alp_wrap_adpcm(payload, audio.channels, rate, pcm)
}
