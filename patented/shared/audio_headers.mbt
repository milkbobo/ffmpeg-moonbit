// Moved to patented/shared on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavcodec/adts_header.c` and
/// `libavcodec/adts_parser.c`: the AAC ADTS header. The MPEG audio (MP1/2/3)
/// frame header lives in `restricted/shared/mpa_headers.mbt` and is
/// re-exported through the still_image bridge.
/// Copyright (c) 2003 Fabrice Bellard
/// Copyright (c) 2003 Michael Niedermayer
/// Copyright (c) 2009 Alex Converse
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// Deviations:
///   * `ff_adts_header_parse` returns the whole `AACADTSHeaderInfo` instead of
///     the duplicated frame length; `frame_length` carries the C return value.
///   * `avpriv_mpegaudio_decode_header`'s free-format return value 1 is carried
///     in `free_format`; `frame_size` stays 0 as in the C.
///   * Error values are strings: "AAC_SYNC", "AAC_SAMPLE_RATE",
///     "AAC_FRAME_SIZE", "EINVAL".

///|
/// `AV_AAC_ADTS_HEADER_SIZE`. */
pub let av_aac_adts_header_size : Int32 = 7

///|
/// `MODE_EXT_MS_STEREO`. */
pub let mode_ext_ms_stereo : Int32 = 2

///|
/// `MODE_EXT_I_STEREO`. */
pub let mode_ext_i_stereo : Int32 = 1

// ---------------------------------------------------------------------------
// AAC ADTS
// ---------------------------------------------------------------------------

///|
/// `AACADTSHeaderInfo`. */
pub(all) struct AacAdtsHeaderInfo {
  sample_rate : Int32
  samples : Int32
  bit_rate : Int32
  crc_absent : Int32
  object_type : Int32
  sampling_index : Int32
  chan_config : Int32
  num_aac_frames : Int32
  frame_length : Int32
}

///|
/// `ff_adts_header_parse`: parse the 54-bit ADTS fixed + variable header.
/// The reader must be positioned at the start of the frame.
pub fn ff_adts_header_parse(
  gb : BitReader,
) -> Result[AacAdtsHeaderInfo, String] {
  if gb.read(12) != 0xFFFU {
    return Err("AAC_SYNC")
  }
  let _ = gb.read1() // id
  let _ = gb.read(2) // layer
  let crc_absent = gb.read1().reinterpret_as_int()
  let aot = gb.read(2).reinterpret_as_int()
  let sr = gb.read(4).reinterpret_as_int()
  if sr < 0 ||
    sr >= mpeg4audio_sample_rates.length() ||
    mpeg4audio_sample_rates[sr] == 0 {
    return Err("AAC_SAMPLE_RATE")
  }
  let _ = gb.read1() // private_bit
  let ch = gb.read(3).reinterpret_as_int()
  let _ = gb.read1() // original/copy
  let _ = gb.read1() // home
  let _ = gb.read1() // copyright_identification_bit
  let _ = gb.read1() // copyright_identification_start
  let size = gb.read(13).reinterpret_as_int()
  if size < av_aac_adts_header_size {
    return Err("AAC_FRAME_SIZE")
  }
  let _ = gb.read(11) // adts_buffer_fullness
  let rdb = gb.read(2).reinterpret_as_int()
  let samples = (rdb + 1) * 1024
  let sample_rate = mpeg4audio_sample_rates[sr]
  Ok({
    sample_rate,
    samples,
    bit_rate: size * 8 * sample_rate / samples,
    crc_absent,
    object_type: aot + 1,
    sampling_index: sr,
    chan_config: ch,
    num_aac_frames: rdb + 1,
    frame_length: size,
  })
}

///|
/// `ff_adts_header_parse_buf`: parse a 7-byte ADTS header. */
pub fn ff_adts_header_parse_buf(
  buf : Bytes,
) -> Result[AacAdtsHeaderInfo, String] {
  if buf.length() < av_aac_adts_header_size {
    return Err("EINVAL")
  }
  let gb = BitReader::with_size(buf, av_aac_adts_header_size * 8)
  ff_adts_header_parse(gb)
}

///|
/// Build a 7-byte ADTS header without CRC. `object_type` is the AAC object
/// type (2 for AAC-LC), `channels` is the channel_configuration field and
/// `frame_length` includes the header.
pub fn aac_adts_header_write(
  sample_rate : Int32,
  channels : Int32,
  object_type : Int32,
  frame_length : Int32,
) -> Result[Bytes, String] {
  if channels < 1 ||
    channels > 7 ||
    object_type < 1 ||
    object_type > 4 ||
    frame_length < av_aac_adts_header_size ||
    frame_length > 0x1FFF {
    return Err("EINVAL: invalid ADTS header fields")
  }
  let mut sampling_index = -1
  for i in 0..<mpeg4audio_sample_rates.length() {
    if mpeg4audio_sample_rates[i] == sample_rate {
      sampling_index = i
    }
  }
  if sampling_index < 0 {
    return Err("EINVAL: unsupported AAC sample rate")
  }
  let profile = object_type - 1
  let out : Array[Byte] = [
    0xFF,
    0xF1,
    ((profile << 6) | (sampling_index << 2) | (channels >> 2)).to_byte(),
    (((channels & 3) << 6) | ((frame_length >> 11) & 3)).to_byte(),
    ((frame_length >> 3) & 0xFF).to_byte(),
    (((frame_length & 7) << 5) | 0x1F).to_byte(),
    0xFC,
  ]
  Ok(Bytes::from_array(out))
}

// ---------------------------------------------------------------------------
// MPEG audio
// ---------------------------------------------------------------------------
//
// The MPEG audio (MP1/MP2/MP3) frame header (`MPADecodeHeader`,
// `ff_mpa_check_header`, `avpriv_mpegaudio_decode_header`, `MPAStreamInfo`,
// `ff_mpa_decode_header` and the `ff_mpa_freq_tab`/`ff_mpa_bitrate_tab`
// tables) moved to the restricted shared package on 2026-12-08 and is
// re-exported through the still_image bridge.
