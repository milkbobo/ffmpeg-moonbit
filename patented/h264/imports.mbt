///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @shared {type BitReader, type BitWriter}

///|
using @video_shared {
  h264_probe_slice_header,
  h264_same_picture,
  h264_hex,
  type SeiByteCursor,
  sei_cur_new,
  bcat,
  ff_h2645_packet_split,
  ff_h264_decode_extradata,
  ff_h264_decode_picture_parameter_set,
  ff_h264_decode_seq_parameter_set,
  ff_h264_init_cabac_states,
  ff_init_cabac_decoder,
  h264_cabac_lps_range,
  h264_cabac_mlps_state,
  h264_cabac_mlps_state_offset,
  h264_cabac_tables,
  h264_enc_aud,
  h264_enc_escape,
  h264_enc_nal,
  h264_nal_idr_slice,
  h264_nal_pps,
  h264_nal_sps,
  h264_rc_qp_jump,
  itut_t35_parse_buffer,
  itut_t35_parse_payload,
  itut_t35_unref,
  max_log2_max_frame_num,
  new_h264_param_sets,
  new_h264_pps,
  new_itut_t35_meta,
  type AomFilmGrainParams,
  type CabacContext,
  type H2645Nal,
  type H2645Vui,
  type H264ParamSets,
  type H264Pps,
  type H264Rbsp,
  type H264Sps,
  type ItutT35,
  type ItutT35Meta,
}

///|
pub using @video_shared {
  type H264AccessUnit,
  type H264PredWeight,
  type H264SliceHeader,
  ff_h264_decode_slice_header,
  ff_h264_split_access_units,
  new_h264_pred_weight,
}
