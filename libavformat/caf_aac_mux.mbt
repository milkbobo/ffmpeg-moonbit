///|
/// Encode mono or stereo PCM as AAC-LC CAF at the track's sample rate.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_caf_aac(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("CAF AAC-LC export requires mono or stereo")
  }
  let packets : Array[Bytes] = []
  self.encode_aac_lc(payload => {
    packets.push(payload.to_owned())
    Ok(())
  })
  let asc = Bytes::from_array(mp4_av_asc(self.sample_rate, self.channels))
  match
    av_caf_mux_aac(
      asc,
      packets,
      priming=1024,
      valid_frames=self.samples[0].length().to_int64(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
