///|
using @format_shared {
  aiff_mux_u32be,
  tag,
  utf8_from_string,
}

///|
using @restricted_format_encode {
  mkv_sint_elem,
  mkv_seekhead_cues,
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
