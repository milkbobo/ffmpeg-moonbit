///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @restricted_format_encode {
  mp4_box,
  mp4_language_code,
  mp4_u16,
  mp4_u32,
  caf_mux_chunk,
  caf_mux_descr_len,
  caf_mux_double,
  caf_mux_tag,
  caf_mux_u32be,
  caf_mux_u64be,
  mkv_audio_document,
  webm_float_elem,
  webm_uint_elem,
  type MkvAudioEvent,
}

///|
pub using @opus_mp4_write { type Mp4OpusMuxer, mp4_opus_entry, mp4_opus_muxer_new }

///|
using @format_shared {
  aiff_mux_tag,
  aiff_mux_u16be,
  aiff_mux_u32be,
}

///|
using @restricted_format_encode {
  wav_mux_tag,
  wav_mux_u16,
  wav_mux_u32,
}
