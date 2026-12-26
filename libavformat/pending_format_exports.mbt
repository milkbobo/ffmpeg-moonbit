///|
/// Preserve libavformat API for pending-review demuxers (`pending_review/format_decode`).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub using @pending_format_decode {
  ast_open,
  av_aa_open,
  av_aa_probe,
  av_adx_open,
  av_mca_open,
  av_mca_probe,
  av_redspark_open,
  av_redspark_probe,
  av_thp_open,
  av_thp_probe,
  av_aax_open,
  av_aax_probe,
  av_ads_open,
  av_ads_probe,
  av_aix_open,
  av_aix_probe,
  av_argo_cvg_open,
  av_argo_cvg_probe,
  av_bfstm_open,
  av_bfstm_probe,
  av_boa_open,
  av_boa_probe,
  av_brstm_open,
  av_brstm_probe,
  av_dcstr_open,
  av_dcstr_probe,
  av_dts_open,
  av_fsb_open,
  av_fsb_probe,
  av_genh_open,
  av_genh_probe,
  av_msf_open,
  av_msf_probe,
  av_musx_open,
  av_musx_probe,
  av_scd_open,
  av_scd_probe,
  av_sdx_open,
  av_sdx_probe,
  av_svag_open,
  av_svag_probe,
  av_svs_open,
  av_svs_probe,
  av_tak_open,
  av_vag_open,
  av_vag_probe,
  av_vpk_open,
  av_vpk_probe,
  av_xvag_open,
  av_xvag_probe,
  film_adx_payload,
  film_audio_open,
  probe_adx,
  probe_apm,
  probe_ast,
  probe_film,
  probe_fwse,
  probe_gdv,
  probe_kvag,
  probe_nsp,
  probe_pp_bnk,
  probe_smjpeg,
  smjpeg_audio_open,
  fwse_open,
  gdv_audio_open,
  ima_game_open,
  nsp_open,
  pp_bnk_next_packet,
  pp_bnk_open,
  smjpeg_magic,
  dts_has_extension,
  dts_next_boundary,
  dts_open,
  probe_dts,
  probe_ac3,
  probe_eac3,
  probe_rsd,
  probe_tak,
  rsd_dsp_extradata,
  rsd_open,
  type AaChapter,
  type AaDemux,
  type AaPacket,
  type AaxDemux,
  type AaxPacket,
  type AixDemux,
  type AixPacket,
  type AixStream,
  type BrstmDemux,
  type BrstmPacket,
  type ConsoleAudioDemux,
  type ConsoleAudioPacket,
  type AdxTrack,
  type DtsTrack,
  type PpBnk,
  type ThpAudioDemux,
  type ThpAudioPacket,
  type ThpDemux,
  type ThpPacket,
  type ThpStream,
  type FsbDemux,
  type FsbPacket,
  type GenhDemux,
  type GenhPacket,
  type MsfDemux,
  type PsAudioPacket,
  type PsxContainerDemux,
  type PsxContainerPacket,
  type ScdDemux,
  type ScdPacket,
  type ScdTrack,
  type SimpleAudioDemux,
  type SimpleAudioPacket,
  type TakTrack,
  type VagDemux,
}

///|
/// Preserve libavformat API for pending-review MP4/fMP4 AC-3 writing
/// (`pending_review/format_encode`).
pub using @pending_format_encode {
  av_caf_mux_ac3,
  av_caf_mux_opus,
  av_rm_mux_ac3,
  av_ts_mux_ac3,
  av_ts_mux_eac3,
  fmp4_ac3_init_segment,
  fmp4_eac3_init_segment,
  fmp4_opus_init_segment,
  mkv_ac3_muxer_new,
  mkv_eac3_muxer_new,
  mkv_mp3_muxer_new,
  mp4_ac3_entry,
  mp4_eac3_entry,
  ogg_opus_muxer_new,
  ogg_opus_tags,
  ts_opus_access_unit,
  type MkvAc3Muxer,
  type OggOpusMuxer,
}

///|
pub using @opus_shared { caf_opus_head }

///|
/// Preserve libavformat API for pending-review DVB Opus parsing
/// (`pending_review/format_decode`).
pub using @pending_format_decode {
  ts_opus_control,
  ts_opus_head,
  type TsOpusControl,
}

///|
/// Preserve libavformat API for the shared AC-3 stream splitter
/// (`pending_review/ac3_shared`).
pub using @ac3_shared {
  av_ac3_open,
  av_ac3_open_fixed,
}

///|
/// Keep the facade's direct calls to the shared AC-3 channel mask working
/// (`caf.mbt`, `playback.mbt`); the helper moved to `ac3_shared` on
/// 2026-12-09.
using @ac3_shared {
  ac3_channel_mask,
}

///|
using @pending_format_decode { alp_open, iss_open, probe_alp, probe_iss }

///|
pub using @pending_format_decode { type OggOpusDemux, type OggOpusPacket, av_ogg_opus_open, opus_wave_channel_mask }

///|
pub using @pending_format_encode { type Mp4OpusMuxer, type WebmOpusMuxer, mp4_opus_entry, mp4_opus_muxer_new, webm_opus_muxer_new, av_webm_mux_opus }

///|
using @pending_format_decode {
  flv_dolby_parameters,
  flv_nellymoser_parameters,
  realmedia_sipr_subpk_size,
  realmedia_reorder_sipr,
  rm_check_genr_params,
  rm_deinterleave_genr,
}

///|
pub using @pending_format_encode { type RmAudioMuxer, rm_audio_muxer_new }

///|
using @pending_format_decode { wav_probe_dts_cd }

///|
/// Game/console private container writers (`pending_review/format_encode`).
pub using @pending_format_encode {
  av_argo_cvg_mux,
  adx_write_container,
  ast_write_container,
  smjpeg_pcm_write,
}

///|
pub using @pending_format_encode { mp4_ac3_muxer_new, mp4_eac3_muxer_new }

///|
pub using @pending_format_decode { av_swf_open }

///|
pub using @pending_format_encode { av_ts_mux_opus }

///|
using @pending_format_decode { argo_asf_open, probe_argo_asf }
