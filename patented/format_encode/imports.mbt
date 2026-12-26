///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @format_shared {
  aiff_mux_u32be,
  id3_skip,
  tag,
  utf8_from_string,
}

///|
using @restricted_format_encode {
  caf_mux_chunk,
  caf_mux_descr_len,
  caf_mux_double,
  caf_mux_tag,
  caf_mux_u32be,
  caf_mux_u64be,
  flv_audio_header,
  flv_write_audio_tag,
  type MkvAudioEvent,
  mkv_audio_document,
  mkv_sint_elem,
  mkv_seekhead_cues,
  mkv_seekhead_cues_clusters,
  mp4_box,
  mp4_cat,
  mp4_ctts_box,
  mp4_full_box,
  mp4_language_code,
  mp4_matrix,
  mp4_tag,
  mp4_u16,
  mp4_u32,
  mp4_video_document,
  mp4_video_edts,
  mp4_visual_entry,
  webm_elem,
  webm_float_elem,
  webm_string_elem,
  webm_uint_elem,
}

///|
using @patented_format_shared {
  type HlsByteRange,
}

///|
using @opus_mp4_write { mp4_opus_entry }
