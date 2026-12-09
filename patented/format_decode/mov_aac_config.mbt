// AAC container configuration moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/isom.c.
// Copyright (c) 2001 Fabrice Bellard, (c) 2002 Francois Revol <revol@free.fr>,
// and (c) 2006 Baptiste Coudurier <baptiste.coudurier@free.fr>.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// MPEG-4 Systems object type indications that map to AAC.
pub fn mp4_aac_object_type(object_type : Int32) -> Bool {
  object_type == 0x40 || (object_type >= 0x66 && object_type <= 0x68)
}

///|
/// Parse an AAC AudioSpecificConfig and resolve LC channels from a PCE when present.
pub fn aac_container_config(
  extradata : Bytes,
) -> Result[@patented_shared.Mpeg4AudioConfig, String] {
  let config = @patented_shared.new_mpeg4_audio_config()
  if @patented_shared.ff_mpeg4audio_get_config(config, extradata, true) is Err(_) {
    return Err("invalid audio specific config")
  }
  if config.object_type == 2 && config.chan_config == 0 {
    match @patented_shared.aac_parse_audio_specific_config(extradata) {
      Ok(parsed) => Ok(parsed.config)
      Err(_) => Err("invalid AAC PCE in audio specific config")
    }
  } else {
    Ok(config)
  }
}

///|
/// Fields derived from the ASC for a MOV audio sample entry.
pub struct MovAacConfig {
  channels : UInt32
  sample_rate : UInt32
  frame_length : Int32?
  codec_id : String
}

///|
pub fn mov_aac_config(extradata : Bytes) -> Result[MovAacConfig, String] {
  aac_container_config(extradata).map(config => {
    // Old mp3on4 uses an MPEG layer sampling index; SBR uses the extension rate.
    let sample_rate = if config.object_type == 29 && config.sampling_index < 3 {
      @shared.ff_mpa_freq_tab[config.sampling_index]
    } else if config.ext_sample_rate != 0 {
      config.ext_sample_rate
    } else {
      config.sample_rate
    }
    let frame_length = match config.object_type {
      1 | 2 | 3 | 4 | 17 | 23 | 39 | 42 => Some(config.frame_length)
      _ => None
    }
    let codec_id = match config.object_type {
      29 | 32 | 33 | 34 => "mp3on4"
      36 => "mp4als"
      _ => "aac"
    }
    {
      channels: config.channels.reinterpret_as_uint(),
      sample_rate: sample_rate.reinterpret_as_uint(),
      frame_length,
      codec_id,
    }
  })
}
