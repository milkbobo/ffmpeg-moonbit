// Ported from FFmpeg libavformat/rmenc.c:
// Copyright (c) 2000, 2001 Fabrice Bellard
// RealMedia (`.rm`) audio container writing, moved from libavformat
// (rm_mux.mbt) on 2026-12-09. The container writer is generic over the
// codec tag; codec-specific remux entry points stay out of this package.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// RealMedia (`.rm`) audio container muxer, ported from FFmpeg 9.0.3
/// `libavformat/rmenc.c`.
///
/// Writes `.RMF`, `PROP`, `CONT` (title/author/copyright/comment), `MDPR`
/// (`audio/x-pn-realaudio` with the 73-byte `.ra4` codec info block), `DATA`
/// packet stream and the 8-byte
/// trailer.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Stateful RealMedia (`.rm`) single-track audio container muxer.
pub struct RmAudioMuxer {
  priv prepare_packet : (Bytes) -> Bytes
  priv codec_tag : Bytes
  priv sample_rate : Int32
  priv channels : Int32
  priv bit_rate : Int32
  priv frame_size : Int32
  priv title : String
  priv author : String
  priv copyright : String
  priv comment : String
  priv mut nb_packets : Int32
  priv mut packet_total_size : Int32
  priv mut packet_max_size : Int32
  priv mut nb_frames : Int32
  priv data_packets : Array[Byte]
}

///|
fn rm_mux_put_be16(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn rm_mux_put_be32(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 24) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn rm_mux_put_fourcc(out : Array[Byte], s : Bytes) -> Unit {
  for i = 0; i < 4; i = i + 1 {
    out.push(s[i])
  }
}

///|
fn rm_mux_put_str16(out : Array[Byte], s : Bytes) -> Unit {
  rm_mux_put_be16(out, s.length())
  for b in s {
    out.push(b)
  }
}

///|
fn rm_mux_put_str8(out : Array[Byte], s : Bytes) -> Unit {
  out.push((s.length() & 0xFF).to_byte())
  for b in s {
    out.push(b)
  }
}

///|
fn rm_mux_find_tag(tags : Array[(String, String)], key : String) -> String {
  for kv in tags {
    if kv.0 == key {
      return kv.1
    }
  }
  ""
}

///|
fn rm_mux_fscode(sample_rate : Int32) -> Int32 {
  match sample_rate {
    48000 | 24000 | 12000 => 1
    32000 | 16000 | 8000 => 3
    _ => 2
  }
}

///|
/// Create a RealMedia audio muxer from an opaque FourCC and packet adapter.
pub fn rm_audio_muxer_new_tag(
  codec_tag : Bytes,
  sample_rate : Int32,
  channels : Int32,
  bit_rate : Int32,
  frame_size : Int32,
  tags~ : Array[(String, String)] = [],
  prepare_packet~ : (Bytes) -> Bytes = packet => packet,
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
  if codec_tag.length() != 4 {
    return Err("rm_mux: codec tag must contain four bytes")
  }
  if frame_size <= 0 {
    return Err("rm_mux: frame_size must be positive")
  }
  let author = {
    let a = rm_mux_find_tag(tags, "author")
    if a != "" {
      a
    } else {
      rm_mux_find_tag(tags, "artist")
    }
  }
  Ok({
    prepare_packet,
    codec_tag,
    sample_rate,
    channels,
    bit_rate,
    frame_size,
    title: rm_mux_find_tag(tags, "title"),
    author,
    copyright: rm_mux_find_tag(tags, "copyright"),
    comment: rm_mux_find_tag(tags, "comment"),
    nb_packets: 0,
    packet_total_size: 0,
    packet_max_size: 1024,
    nb_frames: 0,
    data_packets: [],
  })
}

///|
/// Write one encoded audio packet into the `DATA` chunk.
pub fn RmAudioMuxer::write_packet(
  self : RmAudioMuxer,
  payload : Bytes,
  is_keyframe~ : Bool = true,
) -> Result[Unit, String] {
  let payload = (self.prepare_packet)(payload)
  let len = payload.length()
  if len + 12 > 65535 {
    return Err("rm_mux: packet exceeds 16-bit RealMedia chunk limit")
  }
  self.nb_packets += 1
  self.packet_total_size += len
  if len > self.packet_max_size {
    self.packet_max_size = len
  }
  let ts_ms = (self.nb_frames.to_int64() *
  1000L *
  self.frame_size.to_int64() /
  self.sample_rate.to_int64()).to_int()
  rm_mux_put_be16(self.data_packets, 0) // version
  rm_mux_put_be16(self.data_packets, len + 12)
  rm_mux_put_be16(self.data_packets, 0) // stream number
  rm_mux_put_be32(self.data_packets, ts_ms)
  self.data_packets.push(b'\x00') // reserved
  self.data_packets.push(if is_keyframe { b'\x02' } else { b'\x00' })
  for byte in payload {
    self.data_packets.push(byte)
  }
  self.nb_frames += 1
  Ok(())
}

///|
/// Finalize the RealMedia container, patching `PROP` (duration, packet stats,
/// `data_offset`), `MDPR`, `DATA` header and 8-byte trailer.
pub fn RmAudioMuxer::finish(self : RmAudioMuxer) -> Bytes {
  let out : Array[Byte] = []
  let title_b = utf8_from_string(self.title)
  let author_b = utf8_from_string(self.author)
  let copy_b = utf8_from_string(self.copyright)
  let comm_b = utf8_from_string(self.comment)

  let duration_ms = if self.nb_frames > 0 {
    (self.nb_frames.to_int64() *
    1000L *
    self.frame_size.to_int64() /
    self.sample_rate.to_int64()).to_int()
  } else {
    0
  }
  let avg_pkt = if self.nb_packets > 0 {
    self.packet_total_size / self.nb_packets
  } else {
    0
  }

  // .RMF header (18 bytes)
  rm_mux_put_fourcc(out, b".RMF")
  rm_mux_put_be32(out, 18)
  rm_mux_put_be16(out, 0)
  rm_mux_put_be32(out, 0)
  rm_mux_put_be32(out, 5) // 4 + 1 stream

  // PROP header (50 bytes)
  rm_mux_put_fourcc(out, b"PROP")
  rm_mux_put_be32(out, 50)
  rm_mux_put_be16(out, 0)
  rm_mux_put_be32(out, self.bit_rate)
  rm_mux_put_be32(out, self.bit_rate)
  rm_mux_put_be32(out, self.packet_max_size)
  rm_mux_put_be32(out, avg_pkt)
  rm_mux_put_be32(out, self.nb_packets)
  rm_mux_put_be32(out, duration_ms)
  rm_mux_put_be32(out, 0) // preroll
  rm_mux_put_be32(out, 0) // index_pos
  let data_offset_pos = out.length()
  rm_mux_put_be32(out, 0) // data_offset (patched below)
  rm_mux_put_be16(out, 1) // num_streams
  rm_mux_put_be16(out, 3) // save allowed | perfect play

  // CONT chunk
  let cont_size = 10 +
    8 +
    title_b.length() +
    author_b.length() +
    copy_b.length() +
    comm_b.length()
  rm_mux_put_fourcc(out, b"CONT")
  rm_mux_put_be32(out, cont_size)
  rm_mux_put_be16(out, 0)
  rm_mux_put_str16(out, title_b)
  rm_mux_put_str16(out, author_b)
  rm_mux_put_str16(out, copy_b)
  rm_mux_put_str16(out, comm_b)

  // MDPR chunk (single audio stream with 73-byte .ra4 codec data)
  let desc = b"The Audio Stream"
  let mime = b"audio/x-pn-realaudio"
  let codec_data_size = 73
  let mdpr_size = 10 + 36 + desc.length() + mime.length() + codec_data_size
  rm_mux_put_fourcc(out, b"MDPR")
  rm_mux_put_be32(out, mdpr_size)
  rm_mux_put_be16(out, 0)
  rm_mux_put_be16(out, 0) // stream number
  rm_mux_put_be32(out, self.bit_rate)
  rm_mux_put_be32(out, self.bit_rate)
  rm_mux_put_be32(out, self.packet_max_size)
  rm_mux_put_be32(out, avg_pkt)
  rm_mux_put_be32(out, 0) // start time
  rm_mux_put_be32(out, 0) // preroll
  rm_mux_put_be32(
    out,
    if self.nb_frames > 0 {
      duration_ms
    } else {
      3600 * 1000
    },
  )
  rm_mux_put_str8(out, desc)
  rm_mux_put_str8(out, mime)
  rm_mux_put_be32(out, codec_data_size)

  // 73-byte .ra4 header (`rmenc.c:185-244`)
  let mut coded_frame_size = (self.bit_rate.to_int64() *
  self.frame_size.to_int64() /
  (8L * self.sample_rate.to_int64())).to_int()
  if coded_frame_size == 557 {
    coded_frame_size -= 1
  }
  out.push(b'.')
  out.push(b'r')
  out.push(b'a')
  out.push(b'\xFD')
  rm_mux_put_be32(out, 0x00040000)
  rm_mux_put_fourcc(out, b".ra4")
  rm_mux_put_be32(out, 0x01B53530)
  rm_mux_put_be16(out, 4)
  rm_mux_put_be32(out, 0x39)
  rm_mux_put_be16(out, rm_mux_fscode(self.sample_rate))
  rm_mux_put_be32(out, coded_frame_size)
  rm_mux_put_be32(out, 0x51540)
  let bpm = self.bit_rate / 8 * 60
  rm_mux_put_be32(out, bpm)
  rm_mux_put_be32(out, bpm)
  rm_mux_put_be16(out, 1)
  rm_mux_put_be16(out, coded_frame_size)
  rm_mux_put_be32(out, 0)
  rm_mux_put_be16(out, self.sample_rate)
  rm_mux_put_be32(out, 0x10)
  rm_mux_put_be16(out, self.channels)
  rm_mux_put_str8(out, b"Int0")
  out.push(b'\x04')
  rm_mux_put_fourcc(out, self.codec_tag)
  rm_mux_put_be16(out, 0) // title len
  rm_mux_put_be16(out, 0) // author len
  rm_mux_put_be16(out, 0) // copyright len
  out.push(b'\x00') // end of header

  // Patch PROP.data_offset to point at DATA chunk
  let data_pos = out.length()
  out[data_offset_pos] = ((data_pos >> 24) & 0xFF).to_byte()
  out[data_offset_pos + 1] = ((data_pos >> 16) & 0xFF).to_byte()
  out[data_offset_pos + 2] = ((data_pos >> 8) & 0xFF).to_byte()
  out[data_offset_pos + 3] = (data_pos & 0xFF).to_byte()

  // DATA header (18 bytes) + packets + 8-byte trailer
  let data_chunk_size = 18 + self.data_packets.length()
  rm_mux_put_fourcc(out, b"DATA")
  rm_mux_put_be32(out, data_chunk_size + 18) // matches FFmpeg rmenc.c:285/448
  rm_mux_put_be16(out, 0)
  rm_mux_put_be32(out, self.nb_packets)
  rm_mux_put_be32(out, 0) // next_data_header
  for b in self.data_packets {
    out.push(b)
  }
  rm_mux_put_be32(out, 0)
  rm_mux_put_be32(out, 0)
  Bytes::from_array(out)
}

///|
/// Map an FFmpeg RealMedia audio codec name to its four-character codec tag
/// and frame size (`rmenc.c`), used by the codec-name entry point. Packets
/// for `ac3`/`dnet` still need the `dnet` bitstream reordering adapter from
/// the AC-3 module; the plain container writer stays codec-agnostic.
pub fn rm_mux_codec_tag_and_frame(
  codec : String,
  frame_size : Int32,
) -> Result[(Bytes, Int32), String] {
  match codec {
    "ac3" | "dnet" =>
      Ok((b"dnet", if frame_size > 0 { frame_size } else { 1536 }))
    "ra_144" => Ok((b"14_4", if frame_size > 0 { frame_size } else { 160 }))
    "ra_288" => Ok((b"28_8", if frame_size > 0 { frame_size } else { 320 }))
    "cook" => Ok((b"cook", if frame_size > 0 { frame_size } else { 1024 }))
    "sipr" => Ok((b"sipr", if frame_size > 0 { frame_size } else { 160 }))
    "atrac3" => Ok((b"atrc", if frame_size > 0 { frame_size } else { 1024 }))
    _ => Err("rm_mux: unsupported audio codec: " + codec)
  }
}
