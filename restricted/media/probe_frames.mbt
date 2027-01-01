// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): the audio frames `ffprobe
// -show_frames` reports for the codecs whose decoder releases one frame per
// packet: PCM in RIFF WAVE (`ff_pcm_read_packet`, `pcm_decode_frame`: a
// packet of `packet size / block align` samples in the `fmt ` chunk's
// format), FLAC (`ff_flac_decode_frame`: the block size of the frame
// header, the sample format of STREAMINFO's bits per sample) and ALAC
// (Matroska/MP4/MOV: the sample count of the packet's frame element, the
// planar sample format of the magic cookie).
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
/// Bits per sample from a 34-byte FLAC STREAMINFO payload.
fn probe_flac_streaminfo_bits(info : Bytes) -> Int {
  if info.length() < 14 {
    return 0
  }
  (((info[12].to_int() & 1) << 4) | (info[13].to_int() >> 4)) + 1
}

///|
/// FLAC, native, in Ogg, Matroska or MP4/MOV: (bits per sample, the sample
/// format ffprobe names) from STREAMINFO; `(0, "")` for any other input.
/// The frames are one per packet, of the block size the frame header states
/// (`@audio_decode.flac_frame_samples`).
pub fn probe_flac_format(bytes : Bytes) -> (Int32, String) {
  let n = bytes.length()
  let bits = if n >= 4 && probe_at(bytes, 0, "fLaC") {
    match @format_decode.av_flac_open(bytes) {
      Ok(track) => track.bits.to_int()
      Err(_) => return (0, "")
    }
  } else if n >= 4 && probe_at(bytes, 0, "OggS") {
    match @format_decode.av_ogg_flac_open(bytes) {
      Ok(track) => track.bits.to_int()
      Err(_) => return (0, "")
    }
  } else if n >= 4 &&
    bytes[0] == b'\x1a' &&
    bytes[1] == b'\x45' &&
    bytes[2] == b'\xdf' &&
    bytes[3] == b'\xa3' {
    // Matroska: the FLAC track's CodecPrivate holds STREAMINFO
    let (track, _) = mkv_audio_track_and_frames(bytes) catch {
      _ => return (0, "")
    }
    if track.codec_id != "A_FLAC" {
      return (0, "")
    }
    match @format_decode.flac_streaminfo_payload(track.codec_private) {
      Some(info) => probe_flac_streaminfo_bits(info)
      None => return (0, "")
    }
  } else {
    // MP4/MOV: the FLAC sample entry's `dfLa`/`glbl` box holds STREAMINFO
    let track = mov_probe_audio_track(
      bytes,
      format => format == "fLaC" ||
        @format_shared.mov_wav_fallback_codec(format) == "flac",
    ) catch {
      _ => return (0, "")
    }
    match track {
      Some(track) =>
        match track.cookie {
          Some(cookie) =>
            match @format_decode.flac_streaminfo_payload(cookie) {
              Some(info) => {
                let bits = probe_flac_streaminfo_bits(info)
                if bits > 0 {
                  bits
                } else {
                  track.bits.to_int()
                }
              }
              None => track.bits.to_int()
            }
          None => track.bits.to_int()
        }
      None => return (0, "")
    }
  }
  if bits <= 0 {
    return (0, "")
  }
  (bits, probe_flac_sample_fmt(bits))
}

///|
/// The FLAC frames of a file in packet order, in samples: the block size of
/// each frame header. Native FLAC, Ogg FLAC, FLAC in Matroska and FLAC in
/// MP4/MOV are read from the same demuxers as the packet index; `None` when
/// the input is not one of them or a frame header cannot be read.
pub fn probe_flac_frame_samples(bytes : Bytes) -> Array[Int]? {
  let n = bytes.length()
  if n >= 4 && probe_at(bytes, 0, "fLaC") {
    match @format_decode.av_flac_open(bytes) {
      Ok(track) => Some([for frame in track.frames => frame.duration.to_int()])
      Err(_) => None
    }
  } else if n >= 4 && probe_at(bytes, 0, "OggS") {
    match @format_decode.av_ogg_flac_open(bytes) {
      Ok(track) => {
        let out : Array[Int] = []
        for frame in track.frames {
          match @audio_decode.flac_frame_samples(frame.data) {
            Ok(samples) => out.push(samples.to_int())
            Err(_) => return None
          }
        }
        Some(out)
      }
      Err(_) => None
    }
  } else if n >= 4 &&
    bytes[0] == b'\x1a' &&
    bytes[1] == b'\x45' &&
    bytes[2] == b'\xdf' &&
    bytes[3] == b'\xa3' {
    let (track, frames) = mkv_audio_track_and_frames(bytes) catch {
      _ => return None
    }
    if track.codec_id != "A_FLAC" {
      return None
    }
    let out : Array[Int] = []
    for frame in frames {
      match @audio_decode.flac_frame_samples(frame) {
        Ok(samples) => out.push(samples.to_int())
        Err(_) => return None
      }
    }
    Some(out)
  } else {
    let track = mov_audio_track_accept(
      bytes,
      format => format == "fLaC" ||
        @format_shared.mov_wav_fallback_codec(format) == "flac",
      "FLAC",
    ) catch {
      _ => return None
    }
    let out : Array[Int] = []
    for (off, size) in track.samples {
      if off < 0 || size <= 0 || off + size > n {
        return None
      }
      match
        @audio_decode.flac_frame_samples(bytes[off:off + size].to_owned()) {
        Ok(samples) => out.push(samples.to_int())
        Err(_) => return None
      }
    }
    Some(out)
  }
}

///|
/// The sample format the ALAC decoder reports: 16-bit and narrower streams
/// decode to `s16p`, wider ones to `s32p` (left-justified 32-bit samples).
fn probe_alac_sample_fmt(bits : Int) -> String {
  if bits <= 16 {
    "s16p"
  } else {
    "s32p"
  }
}

///|
/// Whether an input starts with the Matroska/WebM EBML header.
fn probe_is_mkv(bytes : Bytes) -> Bool {
  bytes.length() >= 4 &&
  bytes[0] == b'\x1a' &&
  bytes[1] == b'\x45' &&
  bytes[2] == b'\xdf' &&
  bytes[3] == b'\xa3'
}

///|
/// ALAC in Matroska or MP4/MOV: (bits per sample, the sample format ffprobe
/// names) from the ALAC magic cookie; `(0, "")` for any other input.
pub fn probe_alac_format(bytes : Bytes) -> (Int32, String) {
  let bits = if probe_is_mkv(bytes) {
    let (track, _) = mkv_alac_parts(bytes) catch {
      _ => return (0, "")
    }
    let cookie = mkv_alac_cookie(track.codec_private) catch {
      _ => return (0, "")
    }
    if cookie.length() < 36 {
      return (0, "")
    }
    cookie[17].to_int()
  } else {
    let track = mov_probe_audio_track(bytes, format => format == "alac") catch {
      _ => return (0, "")
    }
    match track {
      Some(track) =>
        match track.cookie {
          Some(cookie) =>
            if cookie.length() >= 36 {
              cookie[17].to_int()
            } else {
              return (0, "")
            }
          None => return (0, "")
        }
      None => return (0, "")
    }
  }
  if bits <= 0 {
    return (0, "")
  }
  (bits, probe_alac_sample_fmt(bits))
}

///|
/// The ALAC frames of a file in packet order, in samples: the frame element's
/// sample count (or the cookie's frame length when the element has no size).
/// ALAC in Matroska and MP4/MOV are read from the same demuxers as the packet
/// index; `None` for any other input or an unreadable packet.
pub fn probe_alac_frame_samples(bytes : Bytes) -> Array[Int]? {
  let n = bytes.length()
  if probe_is_mkv(bytes) {
    let (track, frames) = mkv_alac_parts(bytes) catch {
      _ => return None
    }
    let cookie = mkv_alac_cookie(track.codec_private) catch {
      _ => return None
    }
    if cookie.length() < 36 {
      return None
    }
    let frame_size = mov_be32(cookie, 12)
    if frame_size <= 0 {
      return None
    }
    let out : Array[Int] = []
    for frame in frames {
      match mkv_alac_packet_samples(frame, frame_size) {
        Some(samples) => out.push(samples)
        None => return None
      }
    }
    Some(out)
  } else {
    let track = mov_audio_track_accept(bytes, format => format == "alac", "ALAC") catch {
      _ => return None
    }
    let cookie = match track.cookie {
      Some(cookie) => cookie
      None => return None
    }
    if cookie.length() < 36 {
      return None
    }
    let frame_size = mov_be32(cookie, 12)
    if frame_size <= 0 {
      return None
    }
    let out : Array[Int] = []
    for (off, size) in track.samples {
      if off < 0 || size <= 0 || off + size > n {
        return None
      }
      let frame = bytes[off:off + size].to_owned()
      match mkv_alac_packet_samples(frame, frame_size) {
        Some(samples) => out.push(samples)
        None => return None
      }
    }
    Some(out)
  }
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
