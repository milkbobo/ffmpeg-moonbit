///|
/// Preserve libavformat API for patented / third-party-pool / regional-caveat containers.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub using @patented_format_shared {
  type HlsByteRange,
  hls_encrypt_aes128,
  hls_iv_from_sequence,
}

///|
pub using @patented_format_decode {
  type MediaFetch,
  av_adts_open,
  av1c_parse,
  av_dash_parse,
  av_dtshd_open,
  av_dtshd_probe,
  av_hls_parse,
  av_mpegps_open,
  av_mpegps_probe,
  av_mpegts_open,
  dash_fill_template,
  dash_parse_duration,
  hevc_hvcc_paramsets,
  hevc_is_annexb,
  dash_parse_sidx,
  dash_resource_range,
  dash_segment_reader_new,
  dash_segments_from_timeline,
  ff_mpegts_stream_type,
  hls_decrypt_aes128,
  hls_parse_attributes,
  hls_parse_byterange,
  hls_parse_iv,
  hls_resolve_uri,
  hls_segment_reader_new,
  hls_split_once,
  hls_subtitle_track_append,
  hls_subtitle_track_open,
  hls_vtt_cue_new,
  hls_vtt_parse,
  hls_vtt_parse_document,
  hls_vtt_parse_time,
  hls_vtt_segment_ms,
  hls_vtt_text,
  hls_write_vtt_segment,
  media_fetch_resource,
  rendition_dash,
  rendition_hls,
  rendition_same,
  subtitle_place_cues,
  subtitle_track_new,
  ts_nopts,
  ts_rb16,
  type DashAdaptationSet,
  type DashMpd,
  type DashPeriod,
  type DashRepresentation,
  type DashSegment,
  type DashSegmentReader,
  type DtshdDemux,
  type HlsKey,
  type HlsMap,
  type HlsPlaylist,
  type HlsRendition,
  type HlsSegment,
  type HlsSegmentReader,
  type HlsStreamInfo,
  type HlsVttCue,
  type HlsVttDocument,
  type HlsVttTimestampMap,
  type MediaSegmentData,
  type MpegPsDemux,
  type MpegPsPacket,
  type MpegPsStream,
  type Rendition,
  type SubtitleTrack,
  type TsDemux,
  type TsPacket,
  type TsPcr,
  type TsProgram,
  type TsStream,
  type XmlNode,
  vp9_parse_vpcc,
  xml_parse,
}

///|
pub using @patented_format_encode {
  type AdtsMuxer,
  type AmrMuxer,
  type Fmp4Sample,
  type Fmp4SidxRef,
  type LoasAacMuxer,
  adts_muxer_new,
  av_3gp_mux_amr,
  av_amr_mux,
  av_caf_mux_aac,
  av_loas_from_adts,
  av_mpegps_mux_audio,
  fmp4_aac_init_segment,
  fmp4_av1_init_segment,
  fmp4_av_init_segment,
  fmp4_av_media_segment,
  fmp4_cenc_media_segment,
  fmp4_h264_init_segment,
  fmp4_hevc_init_segment,
  fmp4_media_segment,
  fmp4_sample,
  fmp4_sidx,
  fmp4_vp9_init_segment,
  dash_write_segment_base_mpd,
  dash_write_segment_list_mpd,
  dash_write_segment_template_mpd,
  dash_write_segment_template_mpd_periods,
  dash_write_timeline_mpd,
  hls_write_master_playlist,
  hls_write_media_playlist,
  hls_write_media_playlist_byterange,
  hls_write_media_playlist_specs,
  mkv_h264_muxer_new,
  mkv_aac_muxer_new,
  mkv_hevc_muxer_new,
  mp4_av1_entry,
  mp4_av1_muxer_new,
  mp4_h264_entry,
  mp4_h264_muxer_new,
  mp4_hevc_entry,
  mp4_hevc_muxer_new,
  mp4_vp9_entry,
  mp4_vp9_muxer_new,
  ts_mux_crc,
  ts_mux_pts,
  ts_mux_u16,
  ts_muxer_new,
  type DashAdaptation,
  type DashBaseAdaptation,
  type DashListAdaptation,
  type DashListSegment,
  type DashPeriodSpec,
  type DashTimelineAdaptation,
  type DashTimelineSegment,
  type HlsMasterRendition,
  type HlsMasterVariant,
  type HlsMediaSegmentSpec,
  type MkvH264Muxer,
  type MkvAacMuxer,
  type MpegPsMuxer,
  type MpegPsStreamConfig,
  type MpegPsVideoConfig,
  type MkvHevcMuxer,
  type Mp4Av1Muxer,
  type Mp4H264Muxer,
  type Mp4HevcMuxer,
  type Mp4Vp9Muxer,
  type TsMuxer,
  type WebmAv1Muxer,
  webm_av1_muxer_new,
}

///|
using @patented_format_decode {
  adts_frame_asc,
  adts_open,
  caf_check_aac_packet,
  flv_aac_sequence,
  flv_aac_tag,
  flv_video_head,
  flv_video_cts,
  avi_h264_annexb_payload,
  mpegps_has_pack_header,
  probe_adts_aac,
  probe_h264,
  probe_hevc,
  probe_loas,
  wav_aac_layout,
  type MovEncSample,
  type MovSubSample,
}

///|
using @patented_format_encode {
  type Mp4TsVideoConfig,
  fmp4_cenc_media_segment_signed,
  fmp4_media_segment_signed,
  hls_h264_annexb,
  hls_hevc_annexb,
  mp4_aac_entry,
  mp4_av_aac_entry,
  mkv_av_aac_asc,
  mp4_av_asc,
  mp4_mux_rates,
}

///|
pub using @patented_format_encode {
  flv_annexb_to_avcc,
  flv_av_muxer_new,
  type FlvAvMuxer,
  type WebmAvEvent,
  type WebmAvMuxer,
  type WebmVp9Muxer,
  webm_av_muxer_new,
  webm_vp9_muxer_new,
}

///|
pub using @patented_format_decode { ivf_is_keyframe }

///|
pub using @h264_raw { type RawH264Packet, type RawH264Track, av_h264_open }

///|
pub using @patented_format_decode { ts_adts_to_asc }

///|
using @patented_format_decode { aac_strip_adts, remux_ts_aac_units }

///|
using @video_packet { mpegps_hevc_units, ts_video_parameters, mpegvideo_is_codec, mpegvideo_reframe_tracks }

///|
pub using @video_packet {
  mxf_essence_keyframe,
  ts_h264_is_idr,
  ts_hevc_is_irap,
  ts_video_keyframe,
}

///|
pub using @patented_format_encode { type Mp4AacMuxer, mp4_aac_muxer_new, mp4_audio_muxer_new }

///|
using @patented_format_encode { mxf_mux_h264_container_ul, mxf_mux_h264_element_key }
