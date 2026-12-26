///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn aptx_open(
  data : Bytes,
  format : FormatId,
  sample_rate : Int32,
) -> Result[RawAudioTrack, String] {
  if format is AptxHd {
    @pending_format_decode.aptx_hd_open(data, sample_rate)
  } else {
    @format_shared.aptx_index_blocks(data, format.name(), sample_rate, 4)
  }
}

///|
/// Encode a stereo track to raw aptX or aptX HD at its current sample rate.
pub fn DecodedAudio::to_aptx(
  self : DecodedAudio,
  hd~ : Bool = false,
) -> Bytes raise MediaError {
  guard self.channels == 2 else {
    raise UnsupportedCodec("raw aptX export requires a stereo track")
  }
  guard [8000, 16000, 24000, 32000, 44100, 48000].contains(self.sample_rate) else {
    raise UnsupportedCodec(
      "aptx: sample rate must be 8000, 16000, 24000, 32000, 44100 or 48000 Hz",
    )
  }
  let left = self.samples[0].map(sample => playback_pcm_quantize(sample, 32))
  let right = self.samples[1].map(sample => playback_pcm_quantize(sample, 32))
  match @libavcodec.encode_aptx(left[:], right[:], hd~) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
