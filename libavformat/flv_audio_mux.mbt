///|
/// Encode mono or stereo PCM as AAC-LC in audio-only FLV. The coded
/// output includes encoder delay and completion of the last AAC frame.
pub fn DecodedAudio::to_flv_aac(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("FLV AAC-LC export requires mono or stereo")
  }
  let mux = match @patented_format_encode.FlvAacWriter::new(self.sample_rate, self.channels) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  self.encode_aac_lc(payload => mux.write_packet(payload))
  mux.finish()
}

///|
/// Write an audio-only FLV with Nellymoser. The input must be mono at
/// 8000, 11025, 16000, 22050 or 44100 Hz. Like FFmpeg's own output, the
/// stream ends with the encoder's final block, and the tag timestamps are
/// the ones its frame queue and the FLV muxer produce.
pub fn DecodedAudio::to_flv_nellymoser(
  self : DecodedAudio,
) -> Bytes raise MediaError {
  guard self.channels == 1 else {
    raise UnsupportedCodec("Nellymoser export requires a mono track")
  }
  let (format, rate_code) = match self.sample_rate {
    8000 => (5, 0)
    16000 => (4, 0)
    11025 => (6, 1)
    22050 => (6, 2)
    44100 => (6, 3)
    _ =>
      raise UnsupportedCodec(
        "Nellymoser requires 8000, 11025, 16000, 22050 or 44100 Hz",
      )
  }
  let pcm = self.samples[0]
  guard !pcm.is_empty() else {
    raise DecodeError("Nellymoser FLV: no audio samples")
  }
  let encoder = @libavcodec.nellymoser_encoder_new()
  let out = flv_audio_header.to_array()
  let prefix = Bytes::make(
    1,
    ((format << 4) | (rate_code << 2) | 0x02).to_byte(),
  )
  let rate = self.sample_rate.to_int64()
  let tail = pcm.length().to_int64() % 256L
  // The frame queue stamps a block with its first sample minus the encoder's
  // 128-sample lookahead; the FLV muxer shifts the stream so that the first
  // timestamp is zero.
  let shift = @libavutil.av_rescale(128L, 1000L, rate)
  let mut blocks = 0L
  let mut pos = 0
  while pos < pcm.length() {
    let end = (pos + 256).min(pcm.length())
    match encoder.encode(pcm[pos:end]) {
      Some(Ok(block)) => {
        let start = blocks * 256L - 128L
        blocks += 1L
        let timestamp = @libavutil.av_rescale(start, 1000L, rate) + shift
        if flv_write_audio_tag(out, timestamp, prefix, block[:]) is Err(error) {
          raise DecodeError(error)
        }
      }
      Some(Err(e)) => raise DecodeError(e)
      None => ()
    }
    pos = end
  }
  match encoder.flush() {
    Some(Ok(block)) => {
      // The queue is drained: the timestamp comes from its first entry, moved
      // on by the samples the last block was short of. A short frame that no
      // full frame preceded is that entry itself, already past them.
      let short = if blocks == 1L { 0L } else { tail }
      let start = blocks * 256L - 128L - short
      let timestamp = @libavutil.av_rescale(start, 1000L, rate) + shift
      if flv_write_audio_tag(out, timestamp, prefix, block[:]) is Err(error) {
        raise DecodeError(error)
      }
    }
    Some(Err(e)) => raise DecodeError(e)
    None => ()
  }
  Bytes::from_array(out)
}

///|
/// Wrap native FLAC in Enhanced FLV, preserving STREAMINFO and coded frames.
pub fn av_flv_mux_flac(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flac_open(data) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  guard !track.frames.is_empty() else { return Err("flv: empty FLAC stream") }
  let out = flv_audio_header.to_array()
  if flv_write_audio_tag(out, 0L, b"\x90fLaC", track.streaminfo[:])
    is Err(error) {
    return Err(error)
  }
  let rate = track.sample_rate.to_int64()
  for frame in track.frames {
    let start = frame.pos.to_int()
    let pts = @libavutil.av_rescale(frame.pts, 1000L, rate)
    if flv_write_audio_tag(
        out,
        pts,
        b"\x91fLaC",
        data[start:start + frame.size],
      )
      is Err(error) {
      return Err(error)
    }
  }
  Ok(Bytes::from_array(out))
}

///|
/// Encode 16-, 24- or 32-bit FLAC in Enhanced FLV with standard FLAC layout.
pub fn DecodedAudio::to_flv_flac(
  self : DecodedAudio,
  bits~ : Int32 = 24,
) -> Bytes raise MediaError {
  let encoded = self.encode_flac_pcm(bits)
  guard self.channel_mask == 0U ||
    self.channel_mask == flac_default_channel_mask(encoded.channels) else {
    raise UnsupportedCodec(
      "FLV FLAC export requires a standard FLAC channel layout",
    )
  }
  match av_flv_mux_flac(encoded.file()) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}
