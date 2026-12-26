///|
/// Read video dimensions from the first PES. TS has no codec configuration
/// box, so H.264/HEVC parameter sets and VP9/AV1 uncompressed headers are the
/// source of truth, just as FFmpeg's parser sees them.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn ts_video_parameters(
  codec : String,
  payload : Bytes,
) -> (Bytes?, Int32, Int32) {
  match codec {
    "h264" => {
      let ps = @video_shared.new_h264_param_sets()
      let _ = @video_shared.ff_h264_decode_extradata(payload, ps)
      for sps in ps.sps_list {
        match sps {
          Some(s) =>
            return (
              Some(payload),
              16 * s.mb_width -
              (s.crop_left + s.crop_right) *
              (if s.chroma_format_idc == 1 { 2 } else { 1 }),
              16 * s.mb_height * (2 - s.frame_mbs_only_flag) -
              (s.crop_top + s.crop_bottom) *
              (if s.chroma_format_idc == 1 { 2 } else { 1 }),
            )
          None => ()
        }
      }
      (Some(payload), 0, 0)
    }
    "hevc" => {
      let ps = @video_shared.new_hevc_param_sets()
      let _ = @video_shared.ff_hevc_decode_extradata(payload, ps, true)
      for sps in ps.sps_list {
        match sps {
          Some(s) => return (Some(payload), s.width, s.height)
          None => ()
        }
      }
      (Some(payload), 0, 0)
    }
    "vp9" =>
      match @video_decode.vp9_parse_frame_header(payload) {
        Ok(h) => (None, h.width, h.height)
        Err(_) => (None, 0, 0)
      }
    "av1" =>
      match @video_shared.av1_parse_sequence_header(payload) {
        Ok(seq) => (None, seq.width, seq.height)
        Err(_) => (None, 0, 0)
      }
    "mpeg1video" | "mpeg2video" =>
      match @mpeg12_decode.sequence_dimensions(payload) {
        Some((width, height, _)) => (None, width, height)
        None => (None, 0, 0)
      }
    _ => (None, 0, 0)
  }
}
