///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @format_shared {
  raw_pcm_track,
  wav_fourcc,
  wav_u16,
  wav_u32,
  av_mp3_open,
  pb_be16,
  pb_be32,
  pb_byte,
  pb_le32,
  pb_match,
  pb_u8,
  probe_match_ext,
  probe_score_extension,
  probe_score_max,
  type MediaType,
  type ProbeData,
  type RawAudioFrame,
  type RawAudioTrack,
}

///|
/// The SMJPEG signature moved to `pending_review/shared` on 2026-12-09 so the
/// write package can emit it without depending on this read package.
pub using @pending_shared { smjpeg_magic }
