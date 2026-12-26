// Moved to the restricted shared package on 2026-12-08 (the MPEG audio
// frame-header half of the root libavcodec audio_headers.mbt; the root keeps
// the AAC ADTS half and re-exports these symbols through the bridge).

///|
/// MoonBit port of FFmpeg 9.0.3 `libavcodec/mpegaudiodecheader.c` and the
/// tables of `libavcodec/mpegaudiotabs.h`.
/// Copyright (c) 2001, 2002 Fabrice Bellard
/// copyright (c) 2002 Fabrice Bellard
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// Deviation: `avpriv_mpegaudio_decode_header`'s free-format return value 1
/// is carried in `free_format`; `frame_size` stays 0 as in the C.

///|
/// `MPA_MONO` (the mode field's mono value). */
let mpa_mono : Int32 = 3

///|
/// `ff_mpa_freq_tab[3]`. */
pub let ff_mpa_freq_tab : Array[Int32] = [44100, 48000, 32000]

///|
/// `ff_mpa_bitrate_tab[2][3][15]`. */
pub let ff_mpa_bitrate_tab : Array[Array[Array[Int32]]] = [
  [
    [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448],
    [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384],
    [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
  ],
  [
    [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256],
    [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
    [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
  ],
]

///|
/// `MPADecodeHeader`. */
pub struct MpaDecodeHeader {
  frame_size : Int32
  error_protection : Int32
  layer : Int32
  sample_rate : Int32
  sample_rate_index : Int32
  bit_rate : Int32
  nb_channels : Int32
  mode : Int32
  mode_ext : Int32
  lsf : Int32
  /// `avpriv_mpegaudio_decode_header` returned 1 (free format).
  free_format : Bool
}

///|
/// `ff_mpa_check_header`: quick resync validation. */
pub fn ff_mpa_check_header(header : UInt32) -> Bool {
  if (header & 0xFFE00000U) != 0xFFE00000U {
    return false
  }
  if (header & (3U << 19)) == 1U << 19 {
    return false
  }
  if (header & (3U << 17)) == 0U {
    return false
  }
  if (header & (0xFU << 12)) == 0xFU << 12 {
    return false
  }
  if (header & (3U << 10)) == 3U << 10 {
    return false
  }
  true
}

///|
/// `avpriv_mpegaudio_decode_header`: decode a 32-bit MPEG audio frame header
/// (`0xFFExxxxx`). The caller must have validated it (or rely on "EINVAL").
pub fn avpriv_mpegaudio_decode_header(
  header : UInt32,
) -> Result[MpaDecodeHeader, String] {
  if !ff_mpa_check_header(header) {
    return Err("EINVAL")
  }
  let mut lsf = 0
  let mut mpeg25 = 0
  if (header & (1U << 20)) != 0U {
    lsf = if (header & (1U << 19)) != 0U { 0 } else { 1 }
  } else {
    lsf = 1
    mpeg25 = 1
  }
  let layer = 4 - ((header >> 17) & 3).reinterpret_as_int()
  let mut sample_rate_index = ((header >> 10) & 3).reinterpret_as_int()
  if sample_rate_index >= ff_mpa_freq_tab.length() {
    sample_rate_index = 0
  }
  let sample_rate = ff_mpa_freq_tab[sample_rate_index] >> (lsf + mpeg25)
  sample_rate_index = sample_rate_index + 3 * (lsf + mpeg25)
  let error_protection = ((header >> 16) & 1).reinterpret_as_int() ^ 1
  let bitrate_index = ((header >> 12) & 0xF).reinterpret_as_int()
  let padding = ((header >> 9) & 1).reinterpret_as_int()
  let mode = ((header >> 6) & 3).reinterpret_as_int()
  let mode_ext = ((header >> 4) & 3).reinterpret_as_int()
  let nb_channels = if mode == mpa_mono { 1 } else { 2 }
  if bitrate_index != 0 {
    let table = ff_mpa_bitrate_tab[lsf][layer - 1][bitrate_index]
    let bit_rate = table * 1000
    let mut frame_size = 0
    if layer == 1 {
      frame_size = table * 12000 / sample_rate
      frame_size = (frame_size + padding) * 4
    } else if layer == 2 {
      frame_size = table * 144000 / sample_rate + padding
    } else {
      frame_size = table * 144000 / (sample_rate << lsf) + padding
    }
    Ok({
      frame_size,
      error_protection,
      layer,
      sample_rate,
      sample_rate_index,
      bit_rate,
      nb_channels,
      mode,
      mode_ext,
      lsf,
      free_format: false,
    })
  } else {
    Ok({
      frame_size: 0,
      error_protection,
      layer,
      sample_rate,
      sample_rate_index,
      bit_rate: 0,
      nb_channels,
      mode,
      mode_ext,
      lsf,
      free_format: true,
    })
  }
}

///|
/// `MPAStreamInfo`: the information `ff_mpa_decode_header` returns through
/// its pointer arguments. `samples_per_frame` is the C's `*frame_size` (which
/// is the number of PCM samples, not bytes). */
pub struct MpaStreamInfo {
  codec : String
  sample_rate : Int32
  channels : Int32
  samples_per_frame : Int32
  bit_rate : Int32
}

///|
/// `ff_mpa_decode_header`. */
pub fn ff_mpa_decode_header(header : UInt32) -> Result[MpaStreamInfo, String] {
  let h = match avpriv_mpegaudio_decode_header(header) {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let (codec, samples_per_frame) = if h.layer == 1 {
    ("mp1", 384)
  } else if h.layer == 2 {
    ("mp2", 1152)
  } else if h.lsf != 0 {
    ("mp3", 576)
  } else {
    ("mp3", 1152)
  }
  Ok({
    codec,
    sample_rate: h.sample_rate,
    channels: h.nb_channels,
    samples_per_frame,
    bit_rate: h.bit_rate,
  })
}
