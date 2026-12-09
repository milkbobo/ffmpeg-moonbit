// AAC IEC 61937 burst parsing moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/spdifdec.c, copyright (c) 2010 Anssi Hannula.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn spdif_aac_frame(
  coded : Bytes,
  kind : Int32,
) -> (Int32, Int32, RawAudioFrame)? {
  guard @patented_format_shared.spdif_adts_header(coded) is Some(header) &&
    @patented_format_shared.spdif_aac_kind(header.num_aac_frames) == Some(kind) &&
    ((header.frame_length + 1) & -2) == coded.length() else {
    return None
  }
  Some(
    (
      header.sample_rate,
      adts_channels(header.chan_config),
      {
        pos: 0L,
        size: header.frame_length,
        pts: 0L,
        duration: header.samples,
        is_keyframe: true,
      },
    ),
  )
}
