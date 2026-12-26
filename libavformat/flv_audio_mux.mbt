///|
/// Encode mono or stereo PCM as AAC-LC in audio-only FLV. The coded
/// output includes encoder delay and completion of the last AAC frame.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
  guard [8000, 16000, 11025, 22050, 44100].contains(self.sample_rate) else {
    raise UnsupportedCodec("Nellymoser requires 8000, 11025, 16000, 22050 or 44100 Hz")
  }
  let encoder = @libavcodec.nellymoser_encoder_new()
  match @pending_format_encode.av_flv_encode_nellymoser(
    self.samples[0], self.sample_rate, pcm => encoder.encode(pcm), () => encoder.flush(),
  ) {
    Ok(file) => file
    Err(error) => raise DecodeError(error)
  }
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
