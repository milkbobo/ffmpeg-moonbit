// Moved from the libavformat facade (CRI ADX, Nintendo AST, Loki SMJPEG) and
// from pending_review/format_decode (Argonaut CVG) on 2026-12-09: these are
// game/console private container writers, so they belong to the pending write
// package. The facade keeps the `DecodedAudio::to_*` methods and calls in.
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
// Distributed WITHOUT ANY WARRANTY.
// Ported from FFmpeg n9.0.3: libavformat/rawenc.c, libavformat/astenc.c, libavformat/smjpegenc.c, libavformat/argo_cvg.c.
// Copyright (c) 2001 Fabrice Bellard
// Copyright (c) 2005 Alex Beregszaszi
// Copyright (c) 2012 James Almer
// Copyright (c) 2012 Paul B Mahol
// Copyright (C) 2021 Zane van Iperen (zane@zanevaniperen.com)

///|
/// Assemble a CRI ADX v3 file around an already encoded payload: the 54-byte
/// header (the block count is derived from the file size the way FFmpeg's raw
/// muxer does, including the terminal block) and the terminal block itself.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn adx_write_container(
  payload : Bytes,
  sample_rate : Int32,
  channels : Int32,
) -> Result[Bytes, String] {
  if channels != 1 && channels != 2 {
    return Err("ADX export requires mono or stereo")
  }
  let counted_blocks = (payload.length() + 18) / (channels * 18)
  let out : Array[Byte] = Array(capacity=54 + payload.length())
  aiff_mux_u16be(out, 0x8000)
  aiff_mux_u16be(out, 32)
  out.push(3)
  out.push(18)
  out.push(4)
  out.push(channels.to_byte())
  aiff_mux_u32be(out, sample_rate.reinterpret_as_uint())
  aiff_mux_u32be(out, counted_blocks.reinterpret_as_uint() * 32U)
  aiff_mux_u16be(out, 500)
  out.push(3)
  for _ in 0..<11 {
    out.push(0)
  }
  aiff_mux_tag(out, "(c)CRI")
  for byte in payload {
    out.push(byte)
  }
  aiff_mux_u16be(out, 0x8001)
  aiff_mux_u16be(out, 14)
  for _ in 0..<14 {
    out.push(0)
  }
  Ok(Bytes::from_array(out))
}

///|
/// Quantize one normalized sample with round-to-nearest-even, matching the
/// facade's PCM export so the AST bytes stay identical to the previous writer.
fn ast_pcm_quantize(sample : Double, bits : Int32) -> Int32 {
  let scale = (1L << (bits - 1)).to_double()
  let scaled = (sample * scale).clamp(min=-scale, max=scale - 1.0)
  let lower = scaled.floor().to_int()
  let remainder = scaled - lower.to_double()
  if remainder > 0.5 || (remainder == 0.5 && (lower & 1) != 0) {
    lower + 1
  } else {
    lower
  }
}

///|
/// Write Nintendo AST with signed 16-bit big-endian planar PCM and no loop.
pub fn ast_write_container(
  samples : Array[Array[Double]],
  sample_rate : Int32,
) -> Result[Bytes, String] {
  let channels = samples.length()
  if channels < 1 || channels > 256 || sample_rate <= 0 {
    return Err("ast: invalid sample rate or channel count")
  }
  let frames = samples[0].length()
  if frames == 0 {
    return Err("ast: no audio samples")
  }
  let packet_frames = 1024
  let packets = (frames - 1) / packet_frames + 1
  let size = frames.to_int64() * channels.to_int64() * 2L +
    packets.to_int64() * 32L
  if size > 0x7fffffffL - 64L {
    return Err("ast: PCM exceeds output buffer limit")
  }
  let out : Array[Byte] = Array(capacity=64 + size.to_int())
  wav_mux_tag(out, "STRM")
  aiff_mux_u32be(out, size.to_int().reinterpret_as_uint())
  aiff_mux_u16be(out, 1)
  aiff_mux_u16be(out, 16)
  aiff_mux_u16be(out, channels)
  aiff_mux_u16be(out, 0)
  aiff_mux_u32be(out, sample_rate.reinterpret_as_uint())
  aiff_mux_u32be(out, frames.reinterpret_as_uint())
  aiff_mux_u32be(out, 0U)
  aiff_mux_u32be(out, frames.reinterpret_as_uint())
  aiff_mux_u32be(out, (frames.min(packet_frames) * 2).reinterpret_as_uint())
  aiff_mux_u32be(out, 0U)
  wav_mux_u32(out, 0x7fU)
  for _ in 44..<64 {
    out.push(0)
  }
  for start = 0; start < frames; {
    let count = (frames - start).min(packet_frames)
    wav_mux_tag(out, "BLCK")
    aiff_mux_u32be(out, (count * 2).reinterpret_as_uint())
    for _ in 0..<24 {
      out.push(0)
    }
    for plane in samples {
      for frame in start..<(start + count) {
        aiff_mux_u16be(out, ast_pcm_quantize(plane[frame], 16))
      }
    }
    continue start + count
  }
  Ok(Bytes::from_array(out))
}

///|
/// Write an audio-only Loki SMJPEG file from interleaved signed 16-bit samples.
pub fn smjpeg_pcm_write(
  samples : Array[Int32],
  sample_rate : Int32,
  channels : Int32,
) -> Result[Bytes, String] {
  let frames = samples.length() / channels
  if frames <= 0 {
    return Err("SMJPEG PCM: no audio samples")
  }
  let rate = sample_rate.to_int64()
  let packet_frames = 1024
  let last_start = (frames - 1) / packet_frames * packet_frames
  let duration = (last_start.to_int64() * 1000L + rate / 2L) / rate +
    ((frames - last_start).to_int64() * 1000L + rate / 2L) / rate
  if duration > 0xffffffffL {
    return Err("SMJPEG PCM duration exceeds header range")
  }
  let out = @pending_shared.smjpeg_magic.to_array()
  aiff_mux_u32be(out, 0U)
  aiff_mux_u32be(out, duration.to_int().reinterpret_as_uint())
  wav_mux_tag(out, "_SND")
  aiff_mux_u32be(out, 8U)
  aiff_mux_u16be(out, sample_rate)
  out.push(16)
  out.push(channels.to_byte())
  wav_mux_tag(out, "NONE")
  wav_mux_tag(out, "HEND")
  for start = 0; start < frames; {
    let count = (frames - start).min(packet_frames)
    let pts = (start.to_int64() * 1000L + rate / 2L) / rate
    wav_mux_tag(out, "sndD")
    aiff_mux_u32be(out, pts.to_int().reinterpret_as_uint())
    aiff_mux_u32be(out, (count * channels * 2).reinterpret_as_uint())
    for i in (start * channels)..<((start + count) * channels) {
      wav_mux_u16(out, samples[i])
    }
    continue start + count
  }
  wav_mux_tag(out, "DONE")
  Ok(Bytes::from_array(out))
}

///|
fn gc_push_le32(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xffU).to_byte())
  out.push(((v >> 8) & 0xffU).to_byte())
  out.push(((v >> 16) & 0xffU).to_byte())
  out.push(((v >> 24) & 0xffU).to_byte())
}

///|
/// Mux mono `adpcm_psx` blocks (multiples of 16 bytes) into an Argonaut Games
/// CVG container with exact byte-sum checksum (`argo_cvg.c: ff_argo_cvg_muxer`).
pub fn av_argo_cvg_mux(
  adpcm_psx_blocks : Bytes,
  loop_flag~ : Bool = false,
  reverb~ : Bool = true,
) -> Result[Bytes, String] {
  let len = adpcm_psx_blocks.length()
  if len % 16 != 0 {
    return Err("argo_cvg: payload size must be a multiple of 16")
  }
  let lp : UInt32 = if loop_flag { 1U } else { 0U }
  let rv : UInt32 = if reverb { 1U } else { 0U }
  let size : UInt32 = (len + 8).reinterpret_as_uint()
  let mut checksum : UInt32 = lp + rv
  for i = 0; i < len; i = i + 1 {
    checksum = checksum + adpcm_psx_blocks[i].to_uint()
  }
  checksum = checksum +
    (size & 0xffU) +
    ((size >> 8) & 0xffU) +
    ((size >> 16) & 0xffU) +
    ((size >> 24) & 0xffU)

  let out : Array[Byte] = Array(capacity=12 + len + 4)
  gc_push_le32(out, size)
  gc_push_le32(out, lp)
  gc_push_le32(out, rv)
  for i = 0; i < len; i = i + 1 {
    out.push(adpcm_psx_blocks[i])
  }
  gc_push_le32(out, checksum)
  Ok(Bytes::from_array(out))
}
