///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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

///|
/// H.264/HEVC container parameter extraction lives in `patented/video_shared`
/// (it only walks the shared SPS parsers); re-exported so the facade and the
/// read-only subpackages keep one import path.
pub using @patented_video_shared {
  type H264HevcContainerParams,
  h264_container_params,
  hevc_container_params,
  pix_fmt_name,
}
