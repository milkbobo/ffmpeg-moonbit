///|
/// A RIFF/WAVE stream with tightly packed, interleaved integer PCM samples.
/// Eight-bit samples are unsigned. Wider samples are little-endian signed.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub(all) struct PcmWave {
  channels : Int32
  sample_rate : Int32
  bits_per_sample : Int32
  samples : BytesView
}

///|
pub fn pcm_wav_read(data : Bytes) -> Result[PcmWave, String] {
  match @wav_decode.pcm_wav_read(data) {
    Ok(wave) =>
      Ok({
        channels: wave.channels,
        sample_rate: wave.sample_rate,
        bits_per_sample: wave.bits_per_sample,
        samples: wave.samples,
      })
    Err(error) => Err(error)
  }
}

///|
pub fn PcmWave::write(self : PcmWave) -> Result[Bytes, String] {
  @wav_encode.pcm_wav_write({
    channels: self.channels,
    sample_rate: self.sample_rate,
    bits_per_sample: self.bits_per_sample,
    samples: self.samples,
  })
}
