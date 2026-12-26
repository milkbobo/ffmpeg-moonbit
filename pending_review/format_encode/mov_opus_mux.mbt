// Opus fMP4 initialization segment, moved from libavformat (fmp4_mux.mbt) on
// 2026-12-09. The `dOps` construction comes from
// `restricted/format_encode/mp4_opus_mux.mbt`; Opus itself is pending review
// (pending_review/opus_* packages), so this glue lives on the same side.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
// Distributed WITHOUT ANY WARRANTY.
// Ported from FFmpeg n9.0.3: libavformat/movenc.c.
// Copyright (c) 2003 Thomas Raivio
// Copyright (c) 2004 Gildas Bazin <gbazin at videolan dot org>
// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>

///|
/// Initialization segment for an Opus track (`Opus`/`dOps`).  The media
/// timescale is normally 48000, the Opus decoder rate.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn fmp4_opus_init_segment(
  channels : Int32,
  pre_skip : Int32,
  input_sample_rate : Int32,
  timescale : Int32,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  if channels < 1 ||
    channels > 2 ||
    pre_skip < 0 ||
    input_sample_rate <= 0 ||
    timescale <= 0 ||
    track_id <= 0 {
    return Err("EINVAL: invalid Opus fMP4 stream parameters")
  }
  @patented_format_encode.fmp4_init_segment(
    track_id,
    timescale,
    "soun",
    mp4_opus_entry(channels, pre_skip, input_sample_rate),
    0,
    0,
    mp4_language_code(language),
    cenc_kid~,
  )
}
