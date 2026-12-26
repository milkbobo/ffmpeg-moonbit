// TTA export entry (DecodedAudio facade API). The demuxer moved to
// restricted/format_decode on 2026-12-09 and stays visible here through
// restricted_format_exports.mbt.

///|
/// Write the track at its current sample rate as an unencrypted TTA1 file.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_tta(
  self : DecodedAudio,
  bits~ : Int32 = 24,
) -> Bytes raise MediaError {
  guard bits == 8 || bits == 16 || bits == 24 else {
    raise UnsupportedCodec("tta: sample depth must be 8, 16 or 24 bits")
  }
  guard self.channels >= 1 && self.channels <= 16 else {
    raise UnsupportedCodec("tta: invalid channel count")
  }
  let count = self.samples[0].length()
  guard count <= 2147483647 / self.channels else {
    raise DecodeError("tta: too many PCM samples")
  }
  let pcm = Array::makei(count * self.channels, i => {
    playback_pcm_quantize(
      self.samples[i % self.channels][i / self.channels],
      bits,
    )
  })
  match @libavcodec.encode_tta(pcm[:], self.sample_rate, self.channels, bits) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}
