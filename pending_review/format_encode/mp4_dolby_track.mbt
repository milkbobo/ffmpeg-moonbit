///|
/// One-track AC-3-in-MP4 muxer.  `first_frame` supplies the sample rate,
/// channel count and `dac3` fields; the caller writes every frame (including
/// this one) with a 1536-sample duration. The `ac-3`/`dac3` entry lives in
/// `pending_review/format_encode`; this slice only wires the shared audio
/// muxer.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn mp4_ac3_muxer_new(
  first_frame : Bytes,
  language~ : String = "und",
) -> Result[@patented_format_encode.Mp4AacMuxer, String] {
  let hdr = match @ac3_shared.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id > 10 {
    return Err("EINVAL: E-AC-3 frame in an AC-3 muxer")
  }
  @patented_format_encode.mp4_audio_muxer_new(
    mp4_ac3_entry(hdr),
    hdr.sample_rate,
    hdr.channels,
    language~,
  )
}

///|
/// One-track E-AC-3-in-MP4 muxer (independent frames, one substream); the
/// `ec-3`/`dec3` entry lives in `pending_review/format_encode`. */
pub fn mp4_eac3_muxer_new(
  first_frame : Bytes,
  language~ : String = "und",
) -> Result[@patented_format_encode.Mp4AacMuxer, String] {
  let hdr = match @ac3_shared.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
    return Err("EINVAL: frame is not an independent E-AC-3 frame")
  }
  @patented_format_encode.mp4_audio_muxer_new(
    mp4_eac3_entry(hdr),
    hdr.sample_rate,
    hdr.channels,
    language~,
  )
}
