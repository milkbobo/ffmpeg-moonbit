// Leitch/Harris LXF container writer, moved from restricted/media
// (pcm_containers.mbt) on 2026-12-25. Input splitting and codec adaptation
// stay in restricted/media; this package owns the LXF packet bytes.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn lxf_put_u32(out : Array[Byte], value : UInt32) -> Unit {
  out.push(value.to_byte())
  out.push((value >> 8).to_byte())
  out.push((value >> 16).to_byte())
  out.push((value >> 24).to_byte())
}

///|
fn lxf_packet_header(out : Array[Byte], packet_type : UInt32) -> Int32 {
  let start = out.length()
  for char in "LEITCH" {
    out.push(char.to_int().to_byte())
  }
  out.push(0)
  out.push(0)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 60U)
  lxf_put_u32(out, packet_type)
  while out.length() - start < 32 {
    out.push(0)
  }
  start
}

///|
fn lxf_finish_packet_header(out : Array[Byte], start : Int32) -> Unit {
  let words = (out.length() - start) / 4
  let mut sum = 0U
  for i in 0..<words {
    let at = start + i * 4
    let word = out[at].to_uint() |
      (out[at + 1].to_uint() << 8) |
      (out[at + 2].to_uint() << 16) |
      (out[at + 3].to_uint() << 24)
    sum = sum + word
  }
  lxf_put_u32(out, 0U - sum)
}

///|
fn lxf_store_u32(out : Array[Byte], offset : Int32, value : UInt32) -> Unit {
  out[offset] = value.to_byte()
  out[offset + 1] = (value >> 8).to_byte()
  out[offset + 2] = (value >> 16).to_byte()
  out[offset + 3] = (value >> 24).to_byte()
}

///|
/// Append the 60-byte LXF metadata header plus its 120-byte body.
/// `channels` selects the audio layout code (2, 4, 8 or 16 channels);
/// `video_tag` defaults to 2 to keep FFmpeg's header layout for audio-only
/// files.
pub fn lxf_write_metadata(
  out : Array[Byte],
  duration_frames : Int32,
  channels : Int32,
  video_tag~ : UInt32 = 2U,
  bit_rate_mbps~ : UInt32 = 0U,
) -> Unit raise {
  let start = lxf_packet_header(out, 2U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 120U)
  while out.length() - start < 56 {
    out.push(0)
  }
  lxf_finish_packet_header(out, start)
  let data = out.length()
  while out.length() - data < 120 {
    out.push(0)
  }
  lxf_store_u32(out, data + 32, duration_frames.reinterpret_as_uint())
  // The default video codec tag 2 keeps FFmpeg's LXF header layout for an audio-only file.
  lxf_store_u32(out, data + 40, video_tag | (bit_rate_mbps << 14))
  let channels_code = match channels {
    2 => 0
    4 => 1
    8 => 2
    16 => 3
    _ => fail("restricted: LXF audio supports 2, 4, 8 or 16 channels")
  }
  lxf_store_u32(out, data + 116, (channels_code << 4).reinterpret_as_uint())
}

///|
/// Append one LXF audio packet holding `frames` planar little-endian PCM
/// samples starting at sample frame `first_frame`.
pub fn lxf_write_audio_packet(
  out : Array[Byte],
  channels : Int32,
  bits : Int32,
  samples : Array[Int32],
  first_frame : Int32,
  frames : Int32,
) -> Unit {
  let start = lxf_packet_header(out, 1U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  let format = bits.reinterpret_as_uint() | (bits.reinterpret_as_uint() << 6)
  lxf_put_u32(out, format)
  lxf_put_u32(out, (1U << channels) - 1U)
  let width = bits / 8
  lxf_put_u32(out, (frames * width).reinterpret_as_uint())
  while out.length() - start < 56 {
    out.push(0)
  }
  lxf_finish_packet_header(out, start)
  for ch in 0..<channels {
    for i in 0..<frames {
      let value = samples[(first_frame + i) * channels + ch].reinterpret_as_uint()
      for byte in 0..<width {
        out.push((value >> (8 * byte)).to_byte())
      }
    }
  }
}

///|
/// Append one LXF video packet carrying one encoded picture.
pub fn lxf_write_video_packet(
  out : Array[Byte],
  frame : Bytes,
  video_tag : UInt32,
) -> Unit {
  let start = lxf_packet_header(out, 0U)
  lxf_put_u32(out, video_tag)
  lxf_put_u32(out, frame.length().reinterpret_as_uint())
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  lxf_put_u32(out, 0U)
  lxf_finish_packet_header(out, start)
  for byte in frame {
    out.push(byte)
  }
}
