// RealMedia codec identifiers and dnet packet ordering from FFmpeg rmenc.c.
// The codec-name mapping lives in restricted/format_encode (rm_write.mbt);
// only the AC-3/dnet packet adapter still depends on pending_review/ac3_shared.
// Copyright (c) 2000, 2001 Fabrice Bellard.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub using @restricted_format_encode {type RmAudioMuxer}

///|
pub fn rm_audio_muxer_new(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  bit_rate : Int32,
  frame_size~ : Int32 = 0,
  tags~ : Array[(String, String)] = [],
) -> Result[RmAudioMuxer, String] {
  if sample_rate <= 0 || sample_rate > 65535 {
    return Err("rm_mux: sample rate must be in 1..65535")
  }
  if channels <= 0 || channels > 65535 {
    return Err("rm_mux: channel count must be in 1..65535")
  }
  if bit_rate <= 0 {
    return Err("rm_mux: bit_rate must be positive")
  }
  let (tag, samples) = match
    @restricted_format_encode.rm_mux_codec_tag_and_frame(codec, frame_size) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let prepare_packet = if codec == "ac3" || codec == "dnet" {
    @ac3_shared.realmedia_dnet_packet
  } else {
    packet => packet
  }
  @restricted_format_encode.rm_audio_muxer_new_tag(
    tag,
    sample_rate,
    channels,
    bit_rate,
    samples,
    tags~,
    prepare_packet~,
  )
}