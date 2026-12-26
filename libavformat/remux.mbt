///|
/// Small remux dispatcher and format-specific helpers for the `remux` CLI.
/// Supported matrix: ASF (H.264/MJPEG + WMA), MPEG-TS
/// (H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus, plus H.264/HEVC + AAC-LC/AC-3/
/// E-AC-3/Opus from MP4 (audio-only AAC/AC-3/E-AC-3/Opus too), H.264/HEVC +
/// AAC/MP3/Opus or audio-only AAC/MP3/Opus from FLV, H.264/HEVC +
/// AAC/AC-3/E-AC-3/MP3/Opus or audio-only AAC/AC-3/E-AC-3/MP3/Opus from
/// Matroska, H.264 + optional AAC/MP3, video-only H.264 or audio-only
/// AAC/MP3 from AVI, or audio-only AAC/AC-3/E-AC-3/MP3/Opus from MPEG-TS, and
/// audio-only Opus from Ogg), Matroska
/// (H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus/FLAC, plus H.264/HEVC + optional
/// AAC/Opus/MP3/AC-3/E-AC-3 or audio-only AAC/Opus/MP3/AC-3/E-AC-3 from MP4,
/// H.264/HEVC/VP9/AV1 + optional AAC/MP3/Opus or audio-only AAC/MP3/Opus from
/// FLV, H.264/HEVC +
/// AAC/AC-3/E-AC-3/MP3/Opus from MPEG-TS, H.264 + optional AAC/MP3,
/// video-only H.264 or audio-only AAC/MP3 from AVI,
/// plus audio-only Opus/AAC/AC-3/E-AC-3/MP3 from MPEG-TS, audio-only
/// Opus/Vorbis/FLAC from Ogg, and
/// audio-only AAC/AC-3/E-AC-3/MP3/Opus/Vorbis/FLAC from Matroska/WebM),
/// MP4 (H.264/HEVC/VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3, audio-only
/// AAC/Opus/MP3/AC-3/E-AC-3 or video-only H.264/HEVC/VP9/AV1, plus
/// H.264/HEVC/VP9/AV1 + AAC/Opus/
/// MP3/AC-3/E-AC-3, audio-only AAC/Opus/MP3/AC-3/E-AC-3 or video-only
/// H.264/HEVC/VP9/AV1 from Matroska/WebM,
/// H.264/HEVC/VP9/AV1 + AAC/MP3/Opus, audio-only AAC/MP3/Opus or
/// video-only H.264/HEVC/VP9/AV1 from FLV, H.264/HEVC +
/// AAC/AC-3/E-AC-3/MP3/Opus, audio-only Opus/AAC/AC-3/E-AC-3/MP3 or
/// video-only H.264/HEVC from MPEG-TS, H.264 + optional AAC/MP3, video-only
/// H.264 or audio-only AAC/MP3 from AVI, or audio-only Opus from Ogg),
/// WebM (VP9/AV1 + optional Opus
/// or Vorbis from MP4, audio-only Opus from MP4, VP9/AV1 + optional Opus/Vorbis
/// or Opus/Vorbis-only from Matroska/WebM, audio-only Opus/Vorbis from Ogg,
/// VP9/AV1 + Opus from Enhanced FLV, and audio-only Opus from Enhanced FLV),
/// FLV (H.264/HEVC/VP9/AV1 + optional AAC/MP3/Opus from MP4, Matroska,
/// MPEG-TS, FLV or AVI (VP9/AV1 only from MP4, Matroska or FLV; AVI is
/// H.264 with AAC/MP3), plus audio-only
/// AAC/MP3/Opus from MP4, Matroska, MPEG-TS or FLV, video-only
/// H.264/HEVC/VP9/AV1 and audio-only Opus from Ogg; Opus and VP9/AV1 use
/// Enhanced FLV), AVI (H.264 + AAC/MP3, video-only H.264, or audio-only AAC/MP3
/// from MP4, Matroska/WebM, MPEG-TS or FLV, plus AVI input rewritten in place),
/// and Ogg Opus/Vorbis/FLAC (audio-only Opus from MP4, Matroska/WebM,
/// FLV, MPEG-TS or Ogg, audio-only Vorbis from Matroska/WebM or Ogg, and
/// audio-only FLAC from Matroska/WebM or Ogg).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn remux_mkv_duration(
  packets : Array[MkvPacket],
  index : Int32,
  time_scale : UInt64,
  fallback_ms : Int64,
) -> Int64 {
  let packet = packets[index]
  let mut i = index + 1
  while i < packets.length() {
    if packets[i].stream_index == packet.stream_index {
      let delta = packets[i].pts - packet.pts
      if delta > 0L {
        return @libavutil.av_rescale(
          delta,
          time_scale.reinterpret_as_int64(),
          1000000L,
        )
      }
      return fallback_ms
    }
    i += 1
  }
  let mut i = index - 1
  while i >= 0 {
    if packets[i].stream_index == packet.stream_index {
      let delta = packet.pts - packets[i].pts
      if delta > 0L {
        return @libavutil.av_rescale(
          delta,
          time_scale.reinterpret_as_int64(),
          1000000L,
        )
      }
      return fallback_ms
    }
    i -= 1
  }
  fallback_ms
}

///|
fn remux_matroska_audio_codec(codec_id : String?) -> String {
  match codec_id {
    Some("A_AAC") => "aac"
    Some("A_AC3") => "ac3"
    Some("A_EAC3") => "eac3"
    Some("A_MPEG/L3") => "mp3"
    Some("A_OPUS") => "opus"
    Some("A_FLAC") => "flac"
    Some("A_VORBIS") => "vorbis"
    _ => ""
  }
}

///|
fn remux_matroska_video_audio(
  source : MatroskaHeader,
  expected_video : String,
  expected_audio : String,
) -> Result[Bytes, String] {
  let expected_codec = match expected_video {
    "h264" => "V_MPEG4/ISO/AVC"
    "hevc" => "V_MPEGH/ISO/HEVC"
    "vp9" => "V_VP9"
    "av1" => "V_AV1"
    _ => ""
  }
  let expected_audio_codec = match expected_audio {
    "aac" => "A_AAC"
    "ac3" => "A_AC3"
    "eac3" => "A_EAC3"
    "mp3" => "A_MPEG/L3"
    "opus" => "A_OPUS"
    "flac" => "A_FLAC"
    "vorbis" => "A_VORBIS"
    _ => ""
  }
  if source.tracks.length() != 2 ||
    source.tracks[0].codec_id != Some(expected_codec) ||
    source.tracks[1].codec_id != Some(expected_audio_codec) {
    return Err(
      "remux: Matroska supports one \{expected_video} video and one \{expected_audio} audio track",
    )
  }
  let video = source.tracks[0]
  let audio = source.tracks[1]
  let sample_rate = audio.audio.samplerate.to_int()
  let video_fallback_ms = if video.default_duration > 0UL {
    @libavutil.av_rescale(
      video.default_duration.reinterpret_as_int64(),
      1000000000L,
      1000L,
    )
  } else {
    40L
  }
  let audio_frame_samples = match expected_audio {
    "aac" => 1024L
    "mp3" => 1152L
    "opus" => 960L
    "flac" => 4096L
    "vorbis" => 1024L
    _ => 1536L
  }
  let priming = @libavutil.av_rescale(
    audio.codec_delay.reinterpret_as_int64(),
    sample_rate.to_int64(),
    1000000000L,
  ).to_int()
  let mut discard_padding_ns = 0L
  for packet in source.packets {
    if packet.stream_index == 1 {
      discard_padding_ns = packet.discard_padding
    }
  }
  let discard_padding = @libavutil.av_rescale(
    discard_padding_ns,
    sample_rate.to_int64(),
    1000000000L,
  ).to_int()
  let mux = match
    mkv_av_muxer_new(
      video.video.pixel_width.to_int(),
      video.video.pixel_height.to_int(),
      video.codec_priv.unwrap_or(b""),
      sample_rate,
      channels=audio.audio.channels.to_int(),
      audio_codec=expected_audio_codec,
      audio_private=audio.codec_priv.unwrap_or(b""),
      audio_bit_depth=audio.audio.bitdepth.to_int(),
      audio_priming=priming,
      audio_discard_padding=discard_padding,
      video_codec=expected_video,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(source.metadata)
  mux.set_chapters(source.chapters)
  for i, packet in source.packets {
    let pts_ms = @libavutil.av_rescale(
      packet.pts,
      source.time_scale.reinterpret_as_int64(),
      1000000L,
    )
    let result = if packet.stream_index == 0 {
      let duration = remux_mkv_duration(
        source.packets,
        i,
        source.time_scale,
        video_fallback_ms,
      )
      mux.write_video(
        packet.data,
        pts_ms,
        duration.to_int(),
        keyframe=packet.is_keyframe,
      )
    } else {
      let duration = remux_mkv_duration(
        source.packets,
        i,
        source.time_scale,
        @libavutil.av_rescale(
          audio_frame_samples,
          1000L,
          audio.audio.samplerate.to_int().to_int64(),
        ),
      )
      mux.write_audio(packet.data, pts_ms, duration.to_int())
    }
    if result is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Remux a Matroska/WebM H.264+AAC file through `MkvAvMuxer`.
pub fn av_matroska_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_matroska_video_audio(source, "h264", "aac")
}

///|
/// Remux a Matroska/WebM HEVC+AAC file through `MkvAvMuxer`.
pub fn av_matroska_remux_hevc_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_matroska_video_audio(source, "hevc", "aac")
}

///|
/// Remux a Matroska/WebM H.264/HEVC/VP9/AV1 +
/// AAC/AC-3/E-AC-3/MP3/Opus/FLAC/Vorbis file, or a single audio-only
/// AAC/AC-3/E-AC-3/MP3/Opus/FLAC/Vorbis track.
pub fn av_matroska_remux(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.tracks.length() == 1 && source.tracks[0].track_type == 2UL {
    return matroska_audio_only_remux(source)
  }
  if source.tracks.length() != 2 {
    return Err(
      "remux: Matroska supports exactly one video and one supported audio track",
    )
  }
  let audio = remux_matroska_audio_codec(source.tracks[1].codec_id)
  if audio == "" {
    return Err(
      "remux: Matroska supports only AAC, AC-3, E-AC-3, MP3, Opus, FLAC and Vorbis audio",
    )
  }
  let video = match source.tracks[0].codec_id {
    Some("V_MPEG4/ISO/AVC") => "h264"
    Some("V_MPEGH/ISO/HEVC") => "hevc"
    Some("V_VP9") => "vp9"
    Some("V_AV1") => "av1"
    _ => return Err("remux: unsupported Matroska video codec")
  }
  remux_matroska_video_audio(source, video, audio)
}

///|
fn remux_ts_mpeg_audio_info(
  payload : Bytes,
) -> Result[@libavcodec.MpaStreamInfo, String] {
  let mut pos = 0
  while pos + 4 <= payload.length() {
    let word = rb32(payload, pos)
    if @libavcodec.ff_mpa_check_header(word) {
      match @libavcodec.avpriv_mpegaudio_decode_header(word) {
        Ok(header) if !header.free_format &&
          header.frame_size > 0 &&
          pos + header.frame_size <= payload.length() =>
          return @libavcodec.ff_mpa_decode_header(word)
        _ => ()
      }
    }
    pos += 1
  }
  Err("remux: TS audio payload has no complete MPEG audio frame")
}

///|
fn remux_mpegts_video_audio(
  source : TsDemux,
  expected_video : String,
  expected_audio : String,
) -> Result[Bytes, String] {
  if source.streams.length() != 2 ||
    source.streams[0].codec != expected_video ||
    source.streams[1].codec != expected_audio {
    return Err(
      "remux: MPEG-TS supports one \{expected_video} video and one \{expected_audio} audio stream",
    )
  }
  let video_stream_type = if expected_video == "hevc" { 0x24 } else { 0x1B }
  let mut audio_stream_type = match expected_audio {
    "aac" => 0x0F
    "ac3" => 0x81
    "eac3" => 0x87
    "opus" => 0x06
    _ => 0
  }
  let mut has_audio = false
  let mut rate = 48000
  let mut channels = 1
  let mut opus_config : Int32? = None
  if expected_audio == "aac" {
    for packet in source.packets {
      if packet.stream_index == 1 && packet.payload.length() >= 4 {
        has_audio = true
        let index = (packet.payload[2].to_int() >> 2) & 0xF
        channels = ((packet.payload[2].to_int() & 1) << 2) |
          (packet.payload[3].to_int() >> 6)
        rate = match index {
          0 => 96000
          1 => 88200
          2 => 64000
          3 => 48000
          4 => 32000
          5 => 24000
          6 => 22050
          7 => 16000
          8 => 12000
          9 => 11025
          10 => 8000
          11 => 7350
          _ => 48000
        }
        break
      }
    }
  } else if expected_audio == "mp3" {
    for packet in source.packets {
      if packet.stream_index == 1 {
        has_audio = true
        let info = match remux_ts_mpeg_audio_info(packet.payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if info.codec != "mp3" {
          return Err("remux: MPEG-TS MPEG-audio track is not Layer III")
        }
        rate = info.sample_rate
        audio_stream_type = if rate < 32000 { 0x04 } else { 0x03 }
        break
      }
    }
  } else if expected_audio == "opus" {
    opus_config = source.streams[1].opus_channel_config
    if opus_config is None {
      return Err("remux: TS Opus stream has no DVB channel configuration")
    }
    for packet in source.packets {
      if packet.stream_index == 1 {
        has_audio = true
        break
      }
    }
  } else {
    for packet in source.packets {
      if packet.stream_index == 1 {
        has_audio = true
        break
      }
    }
  }
  if !has_audio {
    return Err("remux: TS has no audio packets")
  }
  let mux = {
    ..ts_muxer_new(
      video_stream_type~,
      audio_stream_type~,
      audio_registration=if expected_audio == "opus" { b"Opus" } else { b"" },
    ),
    audio_opus_config: opus_config,
  }
  if expected_audio == "aac" && mux.enable_adts(rate, channels) is Err(e) {
    return Err(e)
  }
  for packet in source.packets {
    if packet.stream_index == 0 {
      mux.write_video(packet.pts, packet.payload, dts=packet.dts)
    } else if expected_audio == "aac" {
      let units = match remux_ts_aac_units(packet.payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, unit in units {
        let pts = packet.pts +
          @libavutil.av_rescale(i.to_int64() * 1024L, 90000L, rate.to_int64())
        mux.write_audio(pts, unit)
      }
    } else {
      mux.write_audio(packet.pts, packet.payload)
    }
  }
  Ok(mux.finish())
}

///|
/// Remux an MPEG-TS H.264+AAC file through `TsMuxer`.
pub fn av_mpegts_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_mpegts_video_audio(source, "h264", "aac")
}

///|
/// Remux an MPEG-TS HEVC+AAC file through `TsMuxer`.
pub fn av_mpegts_remux_hevc_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_mpegts_video_audio(source, "hevc", "aac")
}

///|
/// Remux an MPEG-TS H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus file, or a single
/// audio-only AAC/AC-3/E-AC-3/MP3/Opus track.
pub fn av_mpegts_remux(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.streams.length() == 1 && source.streams[0].codec_type == "audio" {
    return mpegts_audio_only_remux(source)
  }
  if source.streams.length() != 2 {
    return Err(
      "remux: MPEG-TS supports exactly one video and one supported audio stream",
    )
  }
  let audio = source.streams[1].codec
  if audio != "aac" &&
    audio != "ac3" &&
    audio != "eac3" &&
    audio != "mp3" &&
    audio != "opus" {
    return Err(
      "remux: MPEG-TS supports only AAC, AC-3, E-AC-3, MP3 and Opus audio",
    )
  }
  let video = match source.streams[0].codec {
    "h264" => "h264"
    "hevc" => "hevc"
    _ => return Err("remux: unsupported MPEG-TS video codec")
  }
  remux_mpegts_video_audio(source, video, audio)
}

///|
/// Remux to an explicitly selected output container.
pub fn av_remux_to(
  data : Bytes,
  output_format~ : String,
) -> Result[Bytes, String] {
  let format = output_format.to_lower()
  match format {
    "asf" | "wmv" | "wma" => av_asf_remux(data)
    "mpegts" | "ts" | "m2ts" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_to_mpegts(data)
      } else if probe_ogg(ProbeData::new(data)) == probe_score_max {
        av_ogg_to_mpegts(data)
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_to_mpegts(data)
      } else if probe_matroska(ProbeData::new(data)) == probe_score_max {
        av_matroska_to_mpegts(data)
      } else if probe_avi(ProbeData::new(data)) == probe_score_max {
        av_avi_to_mpegts(data)
      } else {
        av_mpegts_remux(data)
      }
    "matroska" | "mkv" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_to_matroska(data)
      } else if probe_ogg(ProbeData::new(data)) == probe_score_max {
        av_ogg_to_matroska(data)
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_to_matroska(data)
      } else if probe_mpegts(ProbeData::new(data)) == probe_score_max {
        av_mpegts_to_matroska(data)
      } else if probe_avi(ProbeData::new(data)) == probe_score_max {
        av_avi_to_matroska(data)
      } else {
        av_matroska_remux(data)
      }
    "webm" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_to_webm(data)
      } else if probe_matroska(ProbeData::new(data)) == probe_score_max {
        av_matroska_to_webm(data)
      } else if probe_ogg(ProbeData::new(data)) == probe_score_max {
        av_ogg_to_webm(data)
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_to_webm(data)
      } else {
        Err("remux: WebM output supports only MP4, Matroska, Ogg or FLV input")
      }
    "mp4" | "m4v" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_remux(data)
      } else if probe_matroska(ProbeData::new(data)) == probe_score_max {
        av_matroska_to_mp4(data)
      } else if probe_ogg(ProbeData::new(data)) == probe_score_max {
        av_ogg_to_mp4(data)
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_to_mp4(data)
      } else if probe_mpegts(ProbeData::new(data)) == probe_score_max {
        av_mpegts_to_mp4(data)
      } else if probe_avi(ProbeData::new(data)) == probe_score_max {
        av_avi_to_mp4(data)
      } else {
        Err(
          "remux: MP4 output supports only MP4, Matroska, Ogg, FLV, MPEG-TS or AVI input",
        )
      }
    "flv" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_to_flv(data)
      } else if probe_matroska(ProbeData::new(data)) == probe_score_max {
        av_matroska_to_flv(data)
      } else if probe_mpegts(ProbeData::new(data)) == probe_score_max {
        av_mpegts_to_flv(data)
      } else if probe_ogg(ProbeData::new(data)) == probe_score_max {
        av_ogg_to_flv(data)
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_remux(data)
      } else if probe_avi(ProbeData::new(data)) == probe_score_max {
        av_avi_to_flv(data)
      } else {
        Err(
          "remux: FLV output supports only MP4, Matroska, MPEG-TS, Ogg, FLV or AVI input",
        )
      }
    "avi" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_to_avi(data)
      } else if probe_matroska(ProbeData::new(data)) == probe_score_max {
        av_matroska_to_avi(data)
      } else if probe_mpegts(ProbeData::new(data)) == probe_score_max {
        av_mpegts_to_avi(data)
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_to_avi(data)
      } else if probe_avi(ProbeData::new(data)) == probe_score_max {
        av_avi_remux(data)
      } else {
        Err(
          "remux: AVI output supports only MP4, Matroska, MPEG-TS, FLV or AVI input",
        )
      }
    "ogg" | "oga" | "opus" =>
      if probe_mov(ProbeData::new(data)) == probe_score_max {
        av_mp4_to_ogg_opus(data)
      } else if probe_matroska(ProbeData::new(data)) == probe_score_max {
        if format == "opus" {
          av_matroska_to_ogg_opus(data)
        } else {
          av_matroska_to_ogg(data)
        }
      } else if probe_flv(ProbeData::new(data)) == probe_score_max {
        av_flv_to_ogg_opus(data)
      } else if probe_mpegts(ProbeData::new(data)) == probe_score_max {
        av_mpegts_to_ogg_opus(data)
      } else if probe_ogg(ProbeData::new(data)) == probe_score_max {
        if format == "opus" {
          return av_ogg_opus_remux(data)
        }
        match ogg_remux_audio_kind(data) {
          Some(RemuxOpus) => av_ogg_opus_remux(data)
          Some(RemuxVorbis) => av_ogg_vorbis_remux(data)
          Some(RemuxFlac) => av_ogg_flac_remux(data)
          None =>
            Err("remux: Ogg output supports only Opus, Vorbis and FLAC audio")
        }
      } else if format != "opus" &&
        av_probe_input_format(ProbeData::new(data)).0 is Some(Flac) {
        native_flac_to_ogg(data)
      } else {
        Err(
          "remux: Ogg output supports only MP4, Matroska, FLV, MPEG-TS, Ogg or FLAC input",
        )
      }
    other => Err("remux: unsupported output format '\{other}'")
  }
}
