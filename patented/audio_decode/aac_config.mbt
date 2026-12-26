///|
/// Initialize from a raw ADTS frame header plus the desired output channel
/// count. Implicit SBR/PS is left to the decoder (`sbr`/`ps` = -1), matching
/// the `ffmpeg` native decoder's auto-detection; `output_channels` selects the
/// post-PS channel count (use 2 for HE-AACv2 mono-core streams).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn new_aac_decoder_from_adts(
  data : Bytes,
  output_channels : Int32,
) -> Result[AacDecoder, String] {
  let header = match ff_adts_header_parse_buf(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let config = new_mpeg4_audio_config()
  config.object_type = header.object_type
  config.sampling_index = header.sampling_index
  config.sample_rate = header.sample_rate
  config.chan_config = header.chan_config
  config.channels = header.chan_config
  config.frame_length = 1024
  config.sbr = -1
  config.ps = -1
  Ok(new_aac_decoder(config, output_channels))
}

///|
/// Initialize from raw AAC access units (no ADTS header) using the AudioSpecificConfig
/// channel configuration. ADTS can only carry 3 bits, so configurations 11 (6.1)
/// and 14 (5.1.2) are unreachable through `new_aac_decoder_from_adts`; this entry
/// point accepts the full 4-bit ASC values. Implicit SBR/PS detection is left to
/// the decoder, as for ADTS.
pub fn new_aac_decoder_from_asc_channels(
  chan_config : Int32,
  sampling_index : Int32,
  sample_rate : Int32,
  output_channels : Int32,
) -> Result[AacDecoder, String] {
  if chan_config < 1 ||
    (chan_config > 7 && chan_config < 11) ||
    chan_config > 14 {
    return Err("unsupported AAC channel configuration")
  }
  let config = new_mpeg4_audio_config()
  config.object_type = 2
  config.sampling_index = sampling_index
  config.sample_rate = sample_rate
  config.chan_config = chan_config
  config.channels = output_channels
  config.frame_length = 1024
  config.sbr = -1
  config.ps = -1
  Ok(new_aac_decoder(config, output_channels))
}

///|
/// Initialize directly from MP4/MKV AAC-LC extradata; raw packets do not
/// need to repeat the PCE that established the layout in ASC.
pub fn new_aac_decoder_from_asc(data : Bytes) -> Result[AacDecoder, String] {
  let parsed = match aac_parse_audio_specific_config(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let decoder = new_aac_decoder(parsed.config, parsed.layout.length())
  decoder.layout = parsed.layout
  decoder.coupling_tags = parsed.coupling_tags
  Ok(decoder)
}
