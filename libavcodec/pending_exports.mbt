///|
/// Preserve the `libavcodec` public surface for pending-review audio codecs
/// (`pending_review/audio_decode` and `pending_review/audio_encode`).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub using @pending_audio_decode {
  type AdxDecoder,
  type AdxHeader,
  type AfcDecoder,
  type AmrNbDecoder,
  type AptxHdDecoder,
  type CookDecoder,
  type CookFrame,
  type DcaAudio,
  type DcaCoreDecoder,
  type DcaCoreHeader,
  type NellymoserDecoder,
  type PsxAdpcmDecoder,
  type RsdDspDecoder,
  type SiprDecoder,
  type SiprMode,
  type TakAudio,
  type TakDecoder,
  type TakStreamInfo,
  type ThpAdpcmDecoder,
  adx_decoder_new,
  amrnb_decoder_new,
  amrnb_frame_size,
  cook_samples_per_channel,
  ff_aptx_hd_decode,
  ff_dca_decode_stream,
  ff_tak_decode,
  nellymoser_decoder_new,
  parse_adx_header,
  parse_dca_core_header,
  tak_crc_valid,
  tak_parse_frame_header,
  tak_parse_streaminfo,
}

///|
pub using @pending_audio_encode {
  type NellymoserEncoder,
  encode_adx_blocks,
  encode_aptx_hd,
  encode_nellymoser,
  nellymoser_encoder_new,
}
