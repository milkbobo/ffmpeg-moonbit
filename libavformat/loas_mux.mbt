///|
/// Encode mono or stereo PCM as AAC-LC in LOAS, including AAC priming and
/// the final zero padding required to complete a 1024-sample block.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_loas(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("LOAS AAC-LC export requires mono or stereo")
  }
  let asc = Bytes::from_array(mp4_av_asc(self.sample_rate, self.channels))
  let mux = match LoasAacMuxer::new(asc) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  self.encode_aac_lc(payload => mux.write_packet(payload))
  mux.finish()
}

///|
fn DecodedAudio::encode_aac_lc(
  self : DecodedAudio,
  write : (BytesView) -> Result[Unit, String],
) -> Unit raise MediaError {
  // The encoder produces a single raw block and a CRC-free ADTS header.
  self.encode_aac_adts(packet => {
    write(packet[@libavcodec.av_aac_adts_header_size:])
  })
}

///|
fn DecodedAudio::encode_aac_adts(
  self : DecodedAudio,
  write : (Bytes) -> Result[Unit, String],
) -> Unit raise MediaError {
  if @patented_audio_encode.aac_encode_pcm_adts(self.samples, self.sample_rate, write) is Err(error) {
    raise DecodeError(error)
  }
}
