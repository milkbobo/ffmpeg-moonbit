// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): the audio frames `ffprobe
// -show_frames` reports for the codecs whose decoder releases one frame per
// packet: PCM in RIFF WAVE (`ff_pcm_read_packet`, `pcm_decode_frame`: a
// packet of `packet size / block align` samples in the `fmt ` chunk's
// format) and FLAC (`ff_flac_decode_frame`: the block size of the frame
// header, the sample format of STREAMINFO's bits per sample).
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2027-01-01.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// PCM in RIFF WAVE: the `fmt ` chunk's (block align, sample format), the
/// format as ffprobe names it (`u8`, `s16`, `s32`, `f32`, `f64`); `(0, "")`
/// for any other input or a format tag this index does not read.
pub fn probe_pcm_format(bytes : Bytes) -> (Int32, String) {
  let n = bytes.length()
  if n < 12 || !probe_at(bytes, 0, "RIFF") || !probe_at(bytes, 8, "WAVE") {
    return (0, "")
  }
  let mut at = 12
  while at + 8 <= n {
    let size = asf_u32(bytes, at + 4)
    if probe_at(bytes, at, "fmt ") && at + 24 <= n {
      let tag = asf_u16(bytes, at + 8)
      let bits = asf_u16(bytes, at + 22)
      let align = asf_u16(bytes, at + 20)
      // WAVE_FORMAT_EXTENSIBLE: the format is the sub-format GUID's first
      // bytes, which repeat the PCM and IEEE float tags
      let effective = if tag == 0xFFFE && at + 8 + 40 <= n {
        asf_u32(bytes, at + 8 + 24)
      } else {
        tag
      }
      let fmt = match effective {
        1 =>
          match bits {
            8 => "u8"
            16 => "s16"
            24 | 32 => "s32"
            _ => ""
          }
        3 =>
          match bits {
            32 => "f32"
            64 => "f64"
            _ => ""
          }
        _ => ""
      }
      return (align, fmt)
    }
    at = at + 8 + size + (size & 1)
  }
  (0, "")
}

///|
/// FLAC, native or in Ogg: (bits per sample, the sample format ffprobe
/// names) from STREAMINFO; `(0, "")` for any other input. The frames are
/// one per packet, of the block size the frame header states
/// (`@audio_decode.flac_frame_samples`).
pub fn probe_flac_format(bytes : Bytes) -> (Int32, String) {
  let bits = if bytes.length() >= 4 && probe_at(bytes, 0, "fLaC") {
    match @format_decode.av_flac_open(bytes) {
      Ok(track) => track.bits.to_int()
      Err(_) => return (0, "")
    }
  } else if bytes.length() >= 4 && probe_at(bytes, 0, "OggS") {
    match @format_decode.av_ogg_flac_open(bytes) {
      Ok(track) => track.bits.to_int()
      Err(_) => return (0, "")
    }
  } else {
    return (0, "")
  }
  (bits, probe_flac_sample_fmt(bits))
}

///|
/// WMA v1/v2 in an ASF file: (frame length in samples, the index of the
/// first WMA audio stream among the ASF stream properties, which is the
/// packet index's stream index), `(0, -1)` when there is none. The decoder
/// releases one frame of `frame_len` samples per packet, two packets late
/// (`AV_CODEC_CAP_DELAY`, the MDCT overlap), and one more at the flush.
pub fn probe_wma_format(bytes : Bytes) -> (Int32, Int32) {
  match probe_asf_wma_stream(bytes) {
    Some((frame_len, stream)) => (frame_len, stream)
    None => (0, -1)
  }
}

///|
/// The sample format the Vorbis decoder reports (`fltp`, planar float) and
/// the channel count of the identification header, `(0, "")` when the
/// stream is not an Ogg Vorbis one. The decoder takes the first packet as
/// its headers and releases one frame per further packet of the samples
/// the packet's block holds, which the packet index states as its duration.
pub fn probe_vorbis_format(bytes : Bytes) -> (Int32, String) {
  if !(bytes.length() >= 4 && probe_at(bytes, 0, "OggS")) {
    return (0, "")
  }
  match @format_decode.av_ogg_vorbis_open(bytes) {
    Ok(track) => (track.channels.to_int(), "fltp")
    Err(_) => (0, "")
  }
}

///|
/// The sample format FLAC decodes a sample width to (`flac_decode_frame`):
/// 16 bits or less to s16, wider ones to s32.
pub fn probe_flac_sample_fmt(bits : Int32) -> String {
  if bits <= 16 {
    "s16"
  } else {
    "s32"
  }
}

///|
fn probe_at(bytes : Bytes, offset : Int32, text : String) -> Bool {
  if offset + text.length() > bytes.length() {
    return false
  }
  for i in 0..<text.length() {
    if bytes[offset + i].to_int() != text[i].to_int() {
      return false
    }
  }
  true
}
