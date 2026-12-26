// In-memory Ogg/Opus writer, moved from libavformat (ogg_mux.mbt) on
// 2026-12-09: OpusHead and OpusTags on the first data pages, then one Ogg
// page per Opus packet with granule positions in sample units. The output
// is the same framing consumed by `av_ogg_opus_open`. Ogg itself is
// patent-free; this file sits with Opus (pending review), and the page
// writer is shared from `restricted/format_encode`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.
// Ported from FFmpeg n9.0.3: libavformat/oggenc.c.
// Copyright (c) 2007 Baptiste Coudurier <baptiste dot coudurier at free dot fr>

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @restricted_format_encode {ogg_write_page, ogg_write_u16, ogg_write_u32}

///|
using @format_shared {vorbis_comment_body}

///|
pub struct OggOpusMuxer {
  serial : Int32
  channels : Int32
  pre_skip : Int32
  input_sample_rate : Int32
  tags : Array[(String, String)]
  packets : Array[Bytes]
  durations : Array[Int32]
}

///|
pub fn ogg_opus_muxer_new(
  channels~ : Int32 = 2,
  pre_skip~ : Int32 = 0,
  input_sample_rate~ : Int32 = 48000,
  serial~ : Int32 = 0x12345678,
  tags~ : Array[(String, String)] = [],
) -> Result[OggOpusMuxer, String] {
  if channels < 1 ||
    channels > 2 ||
    pre_skip < 0 ||
    pre_skip > 65535 ||
    input_sample_rate <= 0 {
    return Err("EINVAL: invalid Ogg/Opus stream parameters")
  }
  Ok({
    serial,
    channels,
    pre_skip,
    input_sample_rate,
    tags,
    packets: [],
    durations: [],
  })
}

///|
fn OggOpusMuxer::opus_head(self : OggOpusMuxer) -> Bytes {
  let head : Array[Byte] = []
  for b in b"OpusHead" {
    head.push(b)
  }
  head.push(b'\x01')
  head.push(self.channels.to_byte())
  ogg_write_u16(head, self.pre_skip)
  ogg_write_u32(head, self.input_sample_rate.reinterpret_as_uint())
  ogg_write_u16(head, 0) // output gain
  head.push(b'\x00') // mapping family 0
  Bytes::from_array(head)
}

///|
/// One OpusTags header page body (magic plus the shared Vorbis comment).
pub fn ogg_opus_tags(comments : Array[(String, String)]) -> Bytes {
  let tags : Array[Byte] = []
  for b in b"OpusTags" {
    tags.push(b)
  }
  for b in vorbis_comment_body("moonbit", comments) {
    tags.push(b)
  }
  Bytes::from_array(tags)
}

///|
/// Append one valid Opus packet. Its duration is parsed from the TOC so the
/// Ogg granule positions stay consistent.
pub fn OggOpusMuxer::write_packet(
  self : OggOpusMuxer,
  packet : Bytes,
) -> Result[Unit, String] {
  if packet.length() < 1 || packet.length() > 65024 {
    return Err("EINVAL: Opus packet size out of Ogg range")
  }
  let parsed = match @opus_shared.opus_parse_packet(packet) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.packets.push(packet)
  self.durations.push(parsed.total_samples())
  Ok(())
}

///|
/// Serialize the stream. Header pages are emitted first, then one page per
/// packet; the final data page carries the EOS flag.
pub fn OggOpusMuxer::finish(self : OggOpusMuxer) -> Bytes {
  self.serialize(self.packets.length(), None)
}

///|
/// Finish using the exact presentation length, in samples per channel at
/// 48 kHz. Omit packets after the end and use the EOS granule to trim padding.
pub fn OggOpusMuxer::finish_trimmed(
  self : OggOpusMuxer,
  valid_samples : Int64,
) -> Result[Bytes, String] {
  let skip = self.pre_skip.to_int64()
  guard valid_samples > 0L && valid_samples <= 0x7fffffffffffffffL - skip else {
    return Err("ogg: invalid Opus presentation length")
  }
  let end = valid_samples + skip
  let mut granule = 0L
  for i, duration in self.durations {
    granule += duration.to_int64()
    if granule >= end {
      return Ok(self.serialize(i + 1, Some(end)))
    }
  }
  Err("ogg: insufficient Opus samples for presentation")
}

///|
fn OggOpusMuxer::serialize(
  self : OggOpusMuxer,
  count : Int32,
  end : Int64?,
) -> Bytes {
  let out : Array[Byte] = []
  let mut seq = 0
  let head = self.opus_head()
  ogg_write_page(out, self.serial, seq, 2, 0L, head)
  seq = seq + 1
  let tags = ogg_opus_tags(self.tags)
  ogg_write_page(out, self.serial, seq, 0, 0L, tags)
  seq = seq + 1
  let mut granule = 0L
  for i in 0..<count {
    granule = granule + self.durations[i].to_int64()
    let last = i + 1 == count
    ogg_write_page(
      out,
      self.serial,
      seq,
      if last {
        4
      } else {
        0
      },
      if last {
        end.unwrap_or(granule)
      } else {
        granule
      },
      self.packets[i],
    )
    seq = seq + 1
  }
  Bytes::from_array(out)
}
