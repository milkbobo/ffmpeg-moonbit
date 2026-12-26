///|
/// Native FLAC container muxer (FFmpeg 9.0.3 `libavformat/flacenc.c`) and
/// `PICTURE` metadata block reader.
/// Copyright (c) 2006-2009 Justin Ruggles
///
/// Writes `fLaC` marker, `STREAMINFO` (with finalization update), optional
/// `SEEKTABLE`, attached `PICTURE` blocks, `VORBIS_COMMENT` metadata (with
/// FFmpeg key normalization and `WAVEFORMATEXTENSIBLE_CHANNEL_MASK` when
/// needed), optional `PADDING`, and raw FLAC audio frames.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One FLAC `PICTURE` metadata block (type 6), matching RFC 9639 / FFmpeg
/// `flac_write_picture`.
pub struct FlacPicture {
  picture_type : Int32
  mime : String
  description : String
  width : Int32
  height : Int32
  depth : Int32
  colors : Int32
  data : Bytes
}

///|
/// Construct a FLAC attached picture block (`picture_type` defaults to 3,
/// Front Cover).
pub fn FlacPicture::new(
  mime : String,
  data : Bytes,
  picture_type~ : Int32 = 3,
  description~ : String = "",
  width~ : Int32 = 0,
  height~ : Int32 = 0,
  depth~ : Int32 = 0,
  colors~ : Int32 = 0,
) -> FlacPicture {
  { picture_type, mime, description, width, height, depth, colors, data, }
}

///|
/// One 18-byte entry in a FLAC `SEEKTABLE` metadata block (type 3).
pub struct FlacSeekPoint {
  sample_number : Int64
  stream_offset : Int64
  frame_samples : Int32
}

///|
/// Stateful native `.flac` container muxer.
pub struct FlacMuxer {
  priv mut streaminfo : Bytes
  priv sample_rate : Int32
  priv channels : Int32
  priv bits : Int32
  priv vendor : String
  priv tags : Array[(String, String)]
  priv pictures : Array[FlacPicture]
  priv mut attached_types : UInt32
  priv write_header : Bool
  priv write_seektable : Bool
  priv padding : Int32
  priv frames : Array[Bytes]
  priv seekpoints : Array[FlacSeekPoint]
  priv mut total_samples : Int64
  priv mut frame_bytes : Int64
}

///|
fn flac_mux_put_be24(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn flac_mux_put_be32(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 24) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn flac_mux_put_be64(out : Array[Byte], v : Int64) -> Unit {
  out.push(((v >> 56) & 0xFFL).to_int().to_byte())
  out.push(((v >> 48) & 0xFFL).to_int().to_byte())
  out.push(((v >> 40) & 0xFFL).to_int().to_byte())
  out.push(((v >> 32) & 0xFFL).to_int().to_byte())
  out.push(((v >> 24) & 0xFFL).to_int().to_byte())
  out.push(((v >> 16) & 0xFFL).to_int().to_byte())
  out.push(((v >> 8) & 0xFFL).to_int().to_byte())
  out.push((v & 0xFFL).to_int().to_byte())
}

///|
fn flac_mux_put_be16(out : Array[Byte], v : Int32) -> Unit {
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn flac_mux_ascii_upper(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    let c = ch.to_int()
    if c >= 0x61 && c <= 0x7A {
      sb.write_char((c - 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Reverse of `ff_vorbiscomment_metadata_conv` (generic key -> native Vorbis
/// comment key) used when muxing FLAC metadata.
fn flac_mux_conv_key(key : String) -> String {
  let up = flac_mux_ascii_upper(key)
  if up == "ALBUM_ARTIST" {
    "ALBUMARTIST"
  } else if up == "TRACK" {
    "TRACKNUMBER"
  } else if up == "DISC" {
    "DISCNUMBER"
  } else if up == "COMMENT" {
    "DESCRIPTION"
  } else {
    key
  }
}

///|
fn flac_mux_hex_u32(v : UInt32) -> String {
  let digits = "0123456789abcdef"
  if v == 0U {
    return "0x0"
  }
  let nibs : Array[Char] = []
  let mut x = v
  while x != 0U {
    let idx = (x & 0xFU).reinterpret_as_int()
    nibs.push(digits[idx].to_int().unsafe_to_char())
    x = x >> 4
  }
  let sb = StringBuilder()
  sb.write_string("0x")
  for i = nibs.length() - 1; i >= 0; i = i - 1 {
    sb.write_char(nibs[i])
  }
  sb.to_string()
}

///|
fn flac_mux_parse_streaminfo(
  streaminfo : Bytes,
) -> Result[(Bytes, Int32, Int32, Int32), String] {
  let si = match flac_streaminfo_payload(streaminfo) {
    Some(v) => v
    None => return Err("flac_mux: invalid 34-byte STREAMINFO")
  }
  let max_blocksize = pb_be16(si, 2).reinterpret_as_int()
  let sample_rate = (pb_be24(si, 10) >> 4).reinterpret_as_int()
  let channels = ((si[12].to_int() >> 1) & 7) + 1
  let bits = (((si[12].to_int() & 1) << 4) | (si[13].to_int() >> 4)) + 1
  if sample_rate <= 0 || sample_rate > 655350 || bits < 4 || max_blocksize < 16 {
    return Err("flac_mux: invalid STREAMINFO parameters")
  }
  Ok((si, sample_rate, channels, bits))
}

///|
/// Create a native `.flac` container muxer from a 34-byte `STREAMINFO` (or a
/// `fLaC` header prefix).
pub fn flac_muxer_new(
  streaminfo : Bytes,
  tags~ : Array[(String, String)] = [],
  vendor~ : String = "ffmpeg",
  write_header~ : Bool = true,
  write_seektable~ : Bool = false,
  padding~ : Int32 = 0,
  channel_mask~ : UInt32 = 0U,
) -> Result[FlacMuxer, String] {
  let (si, sample_rate, channels, bits) = match
    flac_mux_parse_streaminfo(streaminfo) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let conv_tags : Array[(String, String)] = []
  let mut has_chmask = false
  for pair in tags {
    if pair.0 == "" || pair.0.contains("=") || pair.0.contains("\u{0}") {
      return Err("flac_mux: invalid Vorbis comment key")
    }
    let mapped = flac_mux_conv_key(pair.0)
    if flac_mux_ascii_upper(mapped) == "WAVEFORMATEXTENSIBLE_CHANNEL_MASK" {
      has_chmask = true
    }
    conv_tags.push((mapped, pair.1))
  }
  if !has_chmask &&
    channel_mask != 0U &&
    (channel_mask & 0x3FFFFU) == channel_mask &&
    channel_mask != flac_default_channel_mask(channels) {
    conv_tags.push(
      ("WAVEFORMATEXTENSIBLE_CHANNEL_MASK", flac_mux_hex_u32(channel_mask)),
    )
  }
  let clamped_padding = if padding < 0 {
    0
  } else if padding > 0xFFFFFF {
    0xFFFFFF
  } else {
    padding
  }
  Ok({
    streaminfo: si,
    sample_rate,
    channels,
    bits,
    vendor,
    tags: conv_tags,
    pictures: [],
    attached_types: 0U,
    write_header,
    write_seektable,
    padding: clamped_padding,
    frames: [],
    seekpoints: [],
    total_samples: 0L,
    frame_bytes: 0L,
  })
}

///|
/// Attach a `PICTURE` metadata block (cover art), enforcing FFmpeg `flacenc.c`
/// checks (non-empty data, no GIF, unique icon types 1/2, 32x32 PNG for type 1,
/// block size < 2^24).
pub fn FlacMuxer::add_picture(
  self : FlacMuxer,
  pic : FlacPicture,
) -> Result[Unit, String] {
  if !self.write_header {
    return Err("flac_mux: cannot write attached pictures without a header")
  }
  if pic.data.length() == 0 {
    return Err("flac_mux: empty picture payload")
  }
  if pic.mime == "" || pic.mime == "image/gif" {
    return Err("flac_mux: unsupported picture MIME type")
  }
  if pic.picture_type < 0 || pic.picture_type > 20 {
    return Err("flac_mux: invalid picture type")
  }
  let bit = 1U << pic.picture_type
  if (self.attached_types & bit & 6U) != 0U {
    return Err("flac_mux: duplicate file icon picture attachment")
  }
  if pic.picture_type == 1 &&
    (pic.mime != "image/png" || pic.width != 32 || pic.height != 32) {
    return Err("flac_mux: file icon attachment must be a 32x32 PNG")
  }
  let mime_len = utf8_from_string(pic.mime).length()
  let desc_len = utf8_from_string(pic.description).length()
  let block_len = 32 + mime_len + desc_len + pic.data.length()
  if block_len >= 1 << 24 {
    return Err("flac_mux: picture block exceeds 24-bit metadata limit")
  }
  self.attached_types = self.attached_types | bit
  self.pictures.push(pic)
  Ok(())
}

///|
/// Supply an updated 34-byte `STREAMINFO` (mirrors FFmpeg
/// `AV_PKT_DATA_NEW_EXTRADATA` rewritten in `flac_write_trailer`).
pub fn FlacMuxer::update_streaminfo(
  self : FlacMuxer,
  streaminfo : Bytes,
) -> Result[Unit, String] {
  let (si, _, _, _) = match flac_mux_parse_streaminfo(streaminfo) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.streaminfo = si
  Ok(())
}

///|
/// Append one encoded FLAC audio frame packet.
pub fn FlacMuxer::write_packet(
  self : FlacMuxer,
  packet : Bytes,
) -> Result[Unit, String] {
  if packet.length() == 0 {
    return Ok(())
  }
  if self.write_seektable {
    let mut pos = 0
    while pos < packet.length() {
      let (size, duration) = match
        @libavcodec.flac_frame_extent(
          packet,
          pos,
          self.sample_rate,
          self.channels,
          self.bits,
        ) {
        Ok(v) => v
        Err(e) => return Err("flac_mux: " + e)
      }
      if size <= 0 || pos + size > packet.length() {
        return Err("flac_mux: truncated FLAC frame")
      }
      self.seekpoints.push({
        sample_number: self.total_samples,
        stream_offset: self.frame_bytes + pos.to_int64(),
        frame_samples: duration,
      })
      self.total_samples += duration.to_int64()
      pos += size
    }
  }
  self.frames.push(packet)
  self.frame_bytes += packet.length().to_int64()
  Ok(())
}

///|
fn flac_mux_picture_body(pic : FlacPicture) -> Bytes {
  let mime_bytes = utf8_from_string(pic.mime)
  let desc_bytes = utf8_from_string(pic.description)
  let out : Array[Byte] = []
  flac_mux_put_be32(out, pic.picture_type)
  flac_mux_put_be32(out, mime_bytes.length())
  for b in mime_bytes {
    out.push(b)
  }
  flac_mux_put_be32(out, desc_bytes.length())
  for b in desc_bytes {
    out.push(b)
  }
  flac_mux_put_be32(out, pic.width)
  flac_mux_put_be32(out, pic.height)
  flac_mux_put_be32(out, pic.depth)
  flac_mux_put_be32(out, pic.colors)
  flac_mux_put_be32(out, pic.data.length())
  for b in pic.data {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
fn flac_mux_seektable_body(points : Array[FlacSeekPoint]) -> Bytes {
  let out : Array[Byte] = []
  for pt in points {
    flac_mux_put_be64(out, pt.sample_number)
    flac_mux_put_be64(out, pt.stream_offset)
    flac_mux_put_be16(out, pt.frame_samples)
  }
  Bytes::from_array(out)
}

///|
/// Finalize and return the complete native `.flac` stream (or raw frames when
/// `write_header=false`).
pub fn FlacMuxer::finish(self : FlacMuxer) -> Bytes {
  let out : Array[Byte] = []
  if !self.write_header {
    for frame in self.frames {
      for b in frame {
        out.push(b)
      }
    }
    return Bytes::from_array(out)
  }
  for b in b"fLaC" {
    out.push(b)
  }
  let blocks : Array[(Int32, Bytes)] = []
  blocks.push((0, self.streaminfo))
  if self.write_seektable && self.seekpoints.length() > 0 {
    blocks.push((3, flac_mux_seektable_body(self.seekpoints)))
  }
  for pic in self.pictures {
    blocks.push((6, flac_mux_picture_body(pic)))
  }
  let comment_body = Bytes::from_array(
    vorbis_comment_body(self.vendor, self.tags),
  )
  blocks.push((4, comment_body))
  if self.padding > 0 {
    blocks.push((1, Bytes::make(self.padding, b'\x00')))
  }
  for i = 0; i < blocks.length(); i = i + 1 {
    let (kind, body) = blocks[i]
    let hdr = if i + 1 == blocks.length() { kind | 0x80 } else { kind }
    out.push(hdr.to_byte())
    flac_mux_put_be24(out, body.length())
    for b in body {
      out.push(b)
    }
  }
  for frame in self.frames {
    for b in frame {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
/// Read all `PICTURE` metadata blocks (type 6) from a native `.flac` file.
pub fn av_flac_read_pictures(
  file : Bytes,
) -> Result[Array[FlacPicture], String] {
  let mut pos = 0
  while probe_id3v2_match_at(file, pos) {
    let size = probe_id3v2_tag_len_at(file, pos)
    if size > file.length() - pos {
      return Err("flac: truncated ID3v2 tag")
    }
    pos += size
  }
  if !pb_match(file, pos, "fLaC") {
    return Err("flac: missing fLaC marker")
  }
  pos += 4
  let pics : Array[FlacPicture] = []
  while pos + 4 <= file.length() {
    let hdr = file[pos].to_int()
    let last = (hdr & 0x80) != 0
    let kind = hdr & 0x7F
    let size = pb_be24(file, pos + 1).reinterpret_as_int()
    let body_start = pos + 4
    let body_end = body_start + size
    if body_end > file.length() {
      return Err("flac: truncated metadata block")
    }
    if kind == 6 {
      if size < 32 {
        return Err("flac: truncated PICTURE block")
      }
      let mut p = body_start
      let picture_type = pb_be32(file, p).reinterpret_as_int()
      p += 4
      let mime_len = pb_be32(file, p).reinterpret_as_int()
      p += 4
      if mime_len < 0 || p + mime_len + 4 > body_end {
        return Err("flac: truncated PICTURE MIME")
      }
      let mime = utf8_to_string(file[p:p + mime_len].to_array())
      p += mime_len
      let desc_len = pb_be32(file, p).reinterpret_as_int()
      p += 4
      if desc_len < 0 || p + desc_len + 20 > body_end {
        return Err("flac: truncated PICTURE description")
      }
      let description = utf8_to_string(file[p:p + desc_len].to_array())
      p += desc_len
      let width = pb_be32(file, p).reinterpret_as_int()
      let height = pb_be32(file, p + 4).reinterpret_as_int()
      let depth = pb_be32(file, p + 8).reinterpret_as_int()
      let colors = pb_be32(file, p + 12).reinterpret_as_int()
      let data_len = pb_be32(file, p + 16).reinterpret_as_int()
      p += 20
      if data_len < 0 || p + data_len > body_end {
        return Err("flac: truncated PICTURE data")
      }
      let data = file[p:p + data_len].to_owned()
      pics.push({
        picture_type,
        mime,
        description,
        width,
        height,
        depth,
        colors,
        data,
      })
    }
    pos = body_end
    if last {
      break
    }
  }
  Ok(pics)
}

///|
/// Encode PCM as a native `.flac` container file (16- or 24-bit), with
/// optional Vorbis comments, attached cover pictures, seektable, and padding.
pub fn DecodedAudio::to_flac(
  self : DecodedAudio,
  bits~ : Int32 = 16,
  tags~ : Array[(String, String)] = [],
  pictures~ : Array[FlacPicture] = [],
  write_seektable~ : Bool = false,
  padding~ : Int32 = 0,
) -> Bytes raise MediaError {
  let encoded = self.encode_flac_pcm(bits)
  let mux = match
    flac_muxer_new(
      encoded.streaminfo,
      tags~,
      write_seektable~,
      padding~,
      channel_mask=self.channel_mask,
    ) {
    Ok(v) => v
    Err(e) => raise DecodeError(e)
  }
  for pic in pictures {
    if mux.add_picture(pic) is Err(e) {
      raise DecodeError(e)
    }
  }
  for packet in encoded.frames {
    if mux.write_packet(packet) is Err(e) {
      raise DecodeError(e)
    }
  }
  mux.finish()
}
