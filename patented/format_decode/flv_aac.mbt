// AAC audio-tag parsing moved from libavformat on 2026-12-09.
// FFmpeg n9.0.3 libavformat/flvdec.c, copyright (c) 2003 The FFmpeg Project.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn flv_aac_tag(
  data : Bytes,
  body : Int32,
  end : Int32,
) -> Result[(String, Int32, Int32), String] {
  if body < 0 || end > data.length() || body > end || end - body < 2 {
    return Err("flv: truncated AAC tag")
  }
  Ok(("aac", data[body + 1].to_int(), body + 2))
}

///|
pub fn flv_aac_sequence(data : Bytes) -> Result[(Int32, Int32, Int32), String] {
  @patented_shared.aac_parse_audio_specific_config(data).map(parsed => {
    let config = parsed.config
    (config.sample_rate, config.channels, config.frame_length)
  })
}
