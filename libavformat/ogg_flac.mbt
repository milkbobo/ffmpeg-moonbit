// Ogg FLAC export entry (`DecodedAudio` facade API). The demuxer moved to
// `restricted/format_decode` and the writer to `restricted/format_encode`
// on 2026-12-09; both stay visible here through
// `restricted_format_exports.mbt`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Encode 16-, 24- or 32-bit FLAC in Ogg.
pub fn DecodedAudio::to_ogg_flac(
  self : DecodedAudio,
  bits~ : Int32 = 24,
) -> Bytes raise MediaError {
  let encoded = self.encode_flac_pcm(bits)
  guard self.channel_mask == 0U ||
    self.channel_mask == flac_default_channel_mask(encoded.channels) else {
    raise UnsupportedCodec(
      "Ogg FLAC export requires a standard FLAC channel layout",
    )
  }
  let body = vorbis_comment_body("moonbit", [])
  let size = body.length()
  let comment : Array[Byte] = [
    0x84,
    (size >> 16).to_byte(),
    (size >> 8).to_byte(),
    size.to_byte(),
  ]
  comment.append(body)
  let mux = match
    ogg_flac_muxer_new(
      encoded.streaminfo,
      [Bytes::from_array(comment)],
      encoded.total_samples,
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  for packet in encoded.frames {
    guard @libavcodec.flac_frame_samples(packet) is Ok(duration) else {
      raise DecodeError("flac: truncated frame header")
    }
    mux.write_packet(packet, duration)
  }
  mux.finish()
}
