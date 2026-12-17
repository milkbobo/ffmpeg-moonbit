// MP4-to-TS muxer setup moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/mpegtsenc.c and adtsenc.c.
// Copyright (c) 2003 Fabrice Bellard.
// Copyright (c) 2006 Baptiste Coudurier <baptiste.coudurier@smartjog.com>
// and Mans Rullgard <mans@mansr.com>.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Configure the TS writer from the selected MP4 tracks' codec metadata.
/// The optional audio tuple contains the codec name, language and extradata.
pub fn mp4_ts_muxer(
  video : Mp4TsVideoConfig,
  audio : (String, String, Bytes?)?,
) -> Result[TsMuxer, String] {
  mp4_ts_muxer_build(Some(video.hevc), audio)
}

///|
/// Configure an audio-only TS writer from one MP4 audio track's codec name,
/// language and extradata.
pub fn mp4_ts_audio_muxer(
  audio : (String, String, Bytes?),
) -> Result[TsMuxer, String] {
  mp4_ts_muxer_build(None, Some(audio))
}

///|
fn mp4_ts_muxer_build(
  video_hevc : Bool?,
  audio : (String, String, Bytes?)?,
) -> Result[TsMuxer, String] {
  let video_stream_type = if video_hevc == Some(true) { 0x24 } else { 0x1b }
  guard audio is Some((codec, language, extradata)) else {
    if video_hevc is Some(_) {
      return Ok(ts_muxer_new(video_stream_type~, audio=false))
    }
    return Err(
      "remux: MP4 to MPEG-TS accepts AAC-LC, AC-3, E-AC-3 or Opus audio",
    )
  }
  let audio_stream_type = match codec {
    "aac" => 0x0f
    "ac3" => 0x81
    "eac3" => 0x87
    "opus" => 0x06
    _ =>
      return Err(
        "remux: MP4 to MPEG-TS accepts AAC-LC, AC-3, E-AC-3 or Opus audio",
      )
  }
  let mut opus_channels = 0
  if audio_stream_type == 0x06 {
    guard extradata is Some(head) else {
      return Err("remux: MP4 Opus track has no OpusHead")
    }
    let parsed = match @opus_shared.opus_parse_head(head) {
      Ok(v) => v
      Err(_) => return Err("remux: MP4 Opus track has no valid OpusHead")
    }
    guard parsed.channels == 1 || parsed.channels == 2 else {
      return Err("remux: MPEG-TS Opus supports only mono or stereo audio")
    }
    opus_channels = parsed.channels
  }
  let base = ts_muxer_new(
    video_stream_type~,
    audio_stream_type~,
    video=video_hevc is Some(_),
    audio_language=if language == "und" { "" } else { language },
    audio_registration=if audio_stream_type == 0x06 { b"Opus" } else { b"" },
  )
  let mux = if audio_stream_type == 0x06 {
    { ..base, audio_opus_config: Some(opus_channels) }
  } else {
    base
  }
  if audio_stream_type == 0x0f {
    guard extradata is Some(asc) && asc.length() >= 2 else {
      return Err("remux: MP4 AAC track has no AudioSpecificConfig")
    }
    let config = @patented_shared.new_mpeg4_audio_config()
    match @patented_shared.ff_mpeg4audio_get_config(config, asc, true) {
      Err(error) =>
        return Err("remux: invalid AAC AudioSpecificConfig: \{error}")
      Ok(_) => ()
    }
    guard config.object_type == 2 &&
      config.sbr != 1 &&
      config.ps != 1 &&
      !config.frame_length_short &&
      config.sampling_index < 13 &&
      config.chan_config >= 1 &&
      config.chan_config <= 7 else {
      return Err("remux: AAC needs an ADTS-compatible AAC-LC configuration")
    }
    if mux.enable_adts(config.sample_rate, config.chan_config) is Err(error) {
      return Err(error)
    }
  }
  Ok(mux)
}
