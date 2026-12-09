///|
/// Encode mono or stereo PCM as AAC-LC in LOAS, including AAC priming and
/// the final zero padding required to complete a 1024-sample block.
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
  let frames = self.samples[0].length()
  guard frames > 0 else { raise DecodeError("aac: no PCM samples") }
  let encoder = match
    @libavcodec.aac_encoder_new(
      @libavcodec.aac_encode_config_perceptual(
        self.sample_rate,
        self.channels,
        64000 * self.channels,
      ),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  for start = 0; start < frames; {
    let count = (frames - start).min(1024)
    let block = self.samples.map(plane => {
      Array::makei(1024, i => if i < count { plane[start + i] } else { 0.0 })
    })
    match encoder.encode_frame(block) {
      Ok(Some(packet)) =>
        if write(packet) is Err(error) {
          raise DecodeError(error)
        }
      Ok(None) => ()
      Err(error) => raise DecodeError(error)
    }
    continue start + count
  }
  match encoder.flush() {
    Ok(packets) =>
      for packet in packets {
        if write(packet) is Err(error) {
          raise DecodeError(error)
        }
      }
    Err(error) => raise DecodeError(error)
  }
}
