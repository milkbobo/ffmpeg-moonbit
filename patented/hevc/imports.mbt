///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @shared {
  type BitReader,
  type BitWriter,
}

///|
using @video_shared {
  h264_hex,
  bcat,
  ff_h2645_decode_common_vui_params,
  ff_h2645_packet_split,
  ff_hevc_compute_poc2,
  ff_hevc_decode_extradata,
  ff_hevc_decode_nal_pps,
  ff_hevc_decode_nal_sps,
  ff_hevc_decode_nal_vps,
  ff_hevc_decode_short_term_rps,
  ff_init_cabac_decoder,
  h264_cabac_lps_range,
  h264_cabac_mlps_state,
  h264_cabac_mlps_state_offset,
  h264_cabac_tables,
  h264_enc_escape,
  h264_rc_qp_jump,
  av_profile_hevc_rext,
  hevc_decode_extradata_nals,
  hevc_diag_scan4x4_x,
  hevc_diag_scan4x4_y,
  hevc_diag_scan8x8_x,
  hevc_diag_scan8x8_y,
  hevc_ceil_log2,
  hevc_is_idr,
  hevc_is_irap,
  hevc_max_pps_count,
  hevc_max_sps_count,
  hevc_max_vps_count,
  hevc_nal_pps,
  hevc_nal_sps,
  hevc_nal_vps,
  hevc_sub_height_c,
  hevc_sub_width_c,
  new_h2645_vui,
  new_hevc_param_sets,
  new_hevc_st_rps,
  type CabacContext,
  type H2645Nal,
  type H2645Packet,
  type H2645Vui,
  type H264Rbsp,
  type HevcExtradataInfo,
  type HevcParamSets,
  type HevcPps,
  type HevcPtl,
  type HevcPtlCommon,
  type HevcScalingList,
  type HevcSps,
  type HevcStRps,
  type HevcVps,
  type HevcVui,
  type HevcWindow,
}

///|
/// Access-unit grouping moved to the shared parser package on 2026-12-09.
pub using @video_shared {
  type HevcAccessUnit,
  ff_hevc_split_access_units,
}