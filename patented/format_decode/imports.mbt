///|
using @format_shared {
  type MediaType,
  type ProbeData,
  type RawAudioFrame,
  probe_score_max,
  probe_score_extension,
  pb_u8,
  pb_be16,
  pb_be24,
  pb_be32,
  pb_be64,
  pb_match,
  tag,
  utf8_to_string,
}

///|
using @pending_format_decode {
  dts_open,
}

///|
using @patented_format_shared {
  type HlsByteRange,
  hls_iv_from_sequence,
}
