///|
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
  ff_init_cabac_decoder,
  h264_cabac_lps_range,
  h264_cabac_mlps_state,
  h264_cabac_mlps_state_offset,
  h264_cabac_tables,
  h264_enc_escape,
  h264_rc_qp_jump,
  hevc_nal_pps,
  hevc_nal_sps,
  hevc_nal_vps,
  new_h2645_vui,
  type CabacContext,
  type H2645Nal,
  type H2645Packet,
  type H2645Vui,
  type H264Rbsp,
}
