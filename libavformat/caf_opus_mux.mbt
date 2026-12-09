// CAF Opus export entry (`DecodedAudio` facade API). The CAF Opus remux
// logic (`av_caf_mux_opus`) and the OpusHead cookie moved to
// `pending_review/format_encode` (caf_opus_mux.mbt) on 2026-12-09 and stay
// visible here through `pending_format_exports.mbt`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Encode mono or stereo PCM as 48 kHz CAF Opus, resampling when needed.
pub fn DecodedAudio::to_caf_opus(self : DecodedAudio) -> Bytes raise MediaError {
  let (packets, priming, count) = self.encode_opus()
  match
    av_caf_mux_opus(
      packets,
      self.channels,
      priming~,
      valid_frames=count.to_int64(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
fn DecodedAudio::encode_opus(
  self : DecodedAudio,
  separate_trims~ : Bool = false,
) -> (Array[Bytes], Int32, Int32) raise MediaError {
  let channels = self.channels
  guard channels == 1 || channels == 2 else {
    raise UnsupportedCodec("Opus export requires mono or stereo")
  }
  let audio = self.resample_to(48000)
  let count = audio.samples[0].length()
  guard count > 0 else { raise DecodeError("opus: no input samples") }
  let encoder = match
    @libavcodec.opus_encoder_new(@libavcodec.opus_encode_config(channels, 0)) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let block = encoder.frame_size
  let priming = encoder.initial_padding
  // Matroska readers may overwrite final padding metadata when injecting
  // priming on the first packet. Put the two trims on different packets
  // when the whole presentation would otherwise fit in one.
  let lead = if separate_trims && count < block - priming { block } else { 0 }
  let packets : Array[Bytes] = []
  // Feed silence past the final input until the encoder delay has cleared.
  let end = count.to_int64() + priming.to_int64()
  for offset = -lead.to_int64()
      offset < end
      offset = offset + block.to_int64() {
    let remaining = (count.to_int64() - offset).max(0L).to_int()
    let planes = audio.samples.map(plane => {
      Array::makei(block, i => {
        if offset >= 0L && i < remaining {
          Float::from_double(plane[offset.to_int() + i])
        } else {
          0.0F
        }
      })
    })
    match encoder.encode(planes) {
      Ok(Some(packet)) => packets.push(packet)
      Ok(None) => ()
      Err(error) => raise DecodeError(error)
    }
  }
  match encoder.flush() {
    Ok(tail) => packets.append(tail)
    Err(error) => raise DecodeError(error)
  }
  (packets, lead + priming, count)
}
