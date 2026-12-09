///|
using @shared {
  type BitReader,
}

///|
using @video_shared {
  h264_hex,
  clip_u8,
  av1_leb128,
  type H264Rbsp,
}

///|
/// The AV1 sequence-header parser moved to the shared parser package on
/// 2026-12-09; re-exported so the encoder, decoder and demuxers keep one path.
pub using @video_shared {
  type Av1SequenceParameters,
  av1_parse_sequence_header,
}
