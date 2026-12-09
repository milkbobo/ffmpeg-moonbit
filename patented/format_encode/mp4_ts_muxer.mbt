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
  let video_stream_type = if video.hevc { 0x24 } else { 0x1b }
  guard audio is Some((codec, language, extradata)) else {
    return Ok(ts_muxer_new(video_stream_type~, audio=false))
  }
  let audio_stream_type = match codec {
    "aac" => 0x0f
    "ac3" => 0x81
    "eac3" => 0x87
    _ =>
      return Err("remux: MP4 to MPEG-TS accepts AAC-LC, AC-3 or E-AC-3 audio")
  }
  let mux = ts_muxer_new(
    video_stream_type~,
    audio_stream_type~,
    audio_language=if language == "und" { "" } else { language },
  )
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
