///|
/// Minimal ASF (Advanced Systems Format) demuxer,
/// following FFmpeg 9.0.3 `libavformat/asfdec_f.c` / `asf.h`.
///
/// Scope: File Properties, audio Stream Properties (WAVEFORMATEX; WMA v1/v2
/// and WMA Pro codec ids), video Stream Properties (BITMAPINFOHEADER) and
/// Data Object packets with standard error correction.
///
/// Payload fragments are assembled per stream into media objects; WMA
/// bit-reservoir multi-subpayload packets are supported.  Extended stream
/// properties are read for the audio track they embed and for the payload
/// extension systems, whose data is skipped inside replicated data (only
/// the PTS extension `0x2A` is interpreted).  DRM is ignored.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

// ---------------------------------------------------------------------------
// GUIDs
// ---------------------------------------------------------------------------

///|
let asf_guid_header : Bytes = b"\x30\x26\xB2\x75\x8E\x66\xCF\x11\xA6\xD9\x00\xAA\x00\x62\xCE\x6C"

///|
let asf_guid_file_header : Bytes = b"\xA1\xDC\xAB\x8C\x47\xA9\xCF\x11\x8E\xE4\x00\xC0\x0C\x20\x53\x65"

///|
let asf_guid_stream_header : Bytes = b"\x91\x07\xDC\xB7\xB7\xA9\xCF\x11\x8E\xE6\x00\xC0\x0C\x20\x53\x65"

///|
let asf_guid_data_header : Bytes = b"\x36\x26\xB2\x75\x8E\x66\xCF\x11\xA6\xD9\x00\xAA\x00\x62\xCE\x6C"

///|
/// Content Description Object (title/author/copyright/comment/rating).
let asf_guid_comment : Bytes = b"\x33\x26\xB2\x75\x8E\x66\xCF\x11\xA6\xD9\x00\xAA\x00\x62\xCE\x6C"

///|
/// Extended Content Description Object (generic string metadata).
let asf_guid_ext_content : Bytes = b"\x40\xA4\xD0\xD2\x07\xE3\xD2\x11\x97\xF0\x00\xA0\xC9\x5E\xA8\x50"

///|
let asf_guid_audio_stream : Bytes = b"\x40\x9E\x69\xF8\x4D\x5B\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|

///|
let asf_guid_video_stream : Bytes = b"\xC0\xEF\x19\xBC\x4D\x5B\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|
/// JPEG with the JFIF marker (Stream Properties type GUID); the picture
/// data itself is MJPEG.
let asf_guid_jfif_media : Bytes = b"\xB0\x1F\xE1\x00\x54\xB6\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|
/// Extended Stream Properties Object.
let asf_guid_ext_stream_header : Bytes = b"\x40\xA4\xD0\xD2\x07\xE3\xD2\x11\x97\xF0\x00\xA0\xC9\x5E\xA8\x50"

// ---------------------------------------------------------------------------
// data model
// ---------------------------------------------------------------------------

///|
/// One stream from the ASF Stream Properties object.
pub struct AsfTrack {
  /// ASF stream number (low 7 bits of the flags field).
  stream_number : Int32
  /// False for a video stream, whose width/height are set.
  is_audio : Bool
  /// Audio: "wmav1", "wmav2", "wmapro", "wmalossless" or "wmavoice".
  /// Video: the RIFF tag name ("h264", "mjpeg", ...).
  codec : String
  /// Video only: the BMP tag, audio codec format tag otherwise.
  codec_tag : UInt32
  width : Int32
  height : Int32
  sample_rate : Int32
  channels : Int32
  bit_rate : Int32
  block_align : Int32
  bits_per_sample : Int32
  /// WAVEFORMATEX or BITMAPINFOHEADER private bytes.
  extradata : Bytes
}

///|
/// One assembled media object (one codec packet).
pub struct AsfPacket {
  stream_index : Int32
  data : Bytes
  /// Presentation time in milliseconds (packet timestamp - preroll).
  pts : Int64
  is_keyframe : Bool
}

///|
/// Parsed ASF file.
pub struct AsfDemux {
  packet_size : Int32
  preroll : Int32
  /// Play duration in milliseconds (100 ns units minus the preroll), 0 for
  /// a live stream.
  play_duration : Int64
  tracks : Array[AsfTrack]
  packets : Array[AsfPacket]
  /// Content description and extended string metadata.
  tags : Array[(String, String)]
}

// ---------------------------------------------------------------------------
// little-endian helpers
// ---------------------------------------------------------------------------

///|
fn asf_u16(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn asf_u32(data : Bytes, off : Int32) -> Int64 {
  asf_u16(data, off).to_int64() | (asf_u16(data, off + 2).to_int64() << 16)
}

///|
fn asf_u64(data : Bytes, off : Int32) -> Int64 {
  asf_u32(data, off) | (asf_u32(data, off + 4) << 32)
}

///|
fn asf_guid_at(data : Bytes, off : Int32) -> Bytes {
  data[off:off + 16].to_owned()
}

///|
fn asf_guid_is(data : Bytes, off : Int32, guid : Bytes) -> Bool {
  let mut same = true
  for i = 0; i < 16; i = i + 1 {
    if data[off + i] != guid[i] {
      same = false
    }
  }
  same
}

// ---------------------------------------------------------------------------
// stream properties
// ---------------------------------------------------------------------------

///|
/// `ff_codec_bmp_tags` lookups keep their tag as codec name, in lower
/// case as the FFmpeg codec id.
fn asf_video_codec_name(tag : UInt32) -> String {
  let name = avi_video_codec_name(tag)
  if name == avi_fourcc_str(tag) {
    name.to_lower()
  } else {
    name
  }
}

///|
/// `asf_read_stream_properties`: the video part, else the audio part
/// (`ff_get_wav_header`).
fn asf_parse_stream_properties(
  data : Bytes,
  body : Int32,
  size : Int32,
) -> AsfTrack? {
  if size < 16 + 16 + 8 + 8 + 2 + 4 {
    return None
  }
  let type_specific_size = asf_u32(data, body + 16 + 16 + 8).to_int()
  let flags = asf_u16(data, body + 16 + 16 + 8 + 8)
  let stream_number = flags & 0x7F
  let wav = body + 16 + 16 + 8 + 8 + 2 + 4
  let jfif = asf_guid_is(data, body, asf_guid_jfif_media)
  let video = jfif || asf_guid_is(data, body, asf_guid_video_stream)
  if !video && !asf_guid_is(data, body, asf_guid_audio_stream) {
    return None
  }
  if video && size >= 54 + 51 {
    if wav + 51 > body + size {
      return None
    }
    // BITMAPINFOHEADER preceded by width, height and a size field.
    let size_x = asf_u32(data, wav + 11).to_int()
    let tag = asf_u32(data, wav + 27).to_int().reinterpret_as_uint()
    let extra = if size_x > 40 &&
      body.to_int64() + size.to_int64() >=
      wav.to_int64() + 51 + size_x.to_int64() - 40 {
      data[wav + 51:wav + 51 + size_x - 40].to_owned()
    } else {
      b""
    }
    return Some({
      stream_number,
      is_audio: false,
      codec: if jfif {
        "mjpeg"
      } else {
        asf_video_codec_name(tag)
      },
      codec_tag: tag,
      width: asf_u32(data, wav + 15).to_int(),
      height: asf_u32(data, wav + 19).to_int(),
      sample_rate: 0,
      channels: 0,
      bit_rate: 0,
      block_align: 0,
      bits_per_sample: 0,
      extradata: extra,
    })
  }
  if !asf_guid_is(data, body, asf_guid_audio_stream) {
    return None
  }
  if type_specific_size < 16 || wav + type_specific_size > body + size {
    return None
  }
  let format_tag = asf_u16(data, wav)
  let codec = match format_tag {
    0x160 => "wmav1"
    0x161 => "wmav2"
    0x162 => "wmapro"
    0x163 => "wmalossless"
    0xA => "wmavoice"
    _ => return None
  }
  let channels = asf_u16(data, wav + 2)
  let sample_rate = asf_u32(data, wav + 4).to_int()
  let avg_bytes = asf_u32(data, wav + 8).to_int()
  let block_align = asf_u16(data, wav + 12)
  let bits_per_sample = asf_u16(data, wav + 14)
  let mut extra_start = wav + 16
  if type_specific_size >= 18 {
    let cb_size = asf_u16(data, wav + 16)
    extra_start = wav + 18
    if cb_size + 18 > type_specific_size {
      extra_start = wav + 16
    }
  }
  let extra_end = if extra_start < wav + type_specific_size {
    wav + type_specific_size
  } else {
    extra_start
  }
  Some({
    stream_number,
    is_audio: true,
    codec,
    codec_tag: format_tag.reinterpret_as_uint(),
    width: 0,
    height: 0,
    sample_rate,
    channels,
    bit_rate: avg_bytes * 8,
    block_align,
    bits_per_sample,
    extradata: data[extra_start:extra_end].to_owned(),
  })
}

///|
/// The audio track embedded in an Extended Stream Properties Object, if any
/// (`asf_read_ext_stream_properties`): start/end time, bitrate, 28 unused
/// bytes, stream number and language, time per frame, the stream names and
/// the payload extension systems, then an optional nested object.
fn asf_parse_ext_stream_properties(
  data : Bytes,
  body : Int32,
  size : Int32,
  payload_exts : Array[Array[(Int32, Int32)]],
) -> AsfTrack? {
  if size < 8 + 8 + 4 + 28 + 2 + 2 + 8 + 2 + 2 {
    return None
  }
  let mut pos = body + 8 + 8 + 4 + 28 + 2 + 2 + 8
  let stream_number = asf_u16(data, body + 8 + 8 + 4 + 28) & 0x7F
  let names = asf_u16(data, pos)
  let extensions = asf_u16(data, pos + 2)
  pos += 4
  for _i in 0..<names {
    if pos + 4 > body + size {
      return None
    }
    let len = asf_u16(data, pos + 2)
    pos += 4 + len
  }
  for ext_i in 0..<extensions {
    if pos + 22 > body + size {
      return None
    }
    let len = asf_u32(data, pos + 18).to_int()
    if ext_i < 8 && stream_number < payload_exts.length() {
      payload_exts[stream_number].push(
        (data[pos].to_int(), asf_u16(data, pos + 16)),
      )
    }
    pos += 22 + len
  }
  if pos + 24 > body + size || asf_guid_at(data, pos) != asf_guid_stream_header {
    return None
  }
  let nested_size = asf_u64(data, pos + 16)
  if nested_size < 24 ||
    pos.to_int64() + nested_size > body.to_int64() + size.to_int64() {
    return None
  }
  asf_parse_stream_properties(data, pos + 24, nested_size.to_int() - 24)
}

// ---------------------------------------------------------------------------
// packet parsing
// ---------------------------------------------------------------------------

///|
/// `DO_2BITS`: size code 0 keeps `value`, else 1/2/4 little-endian bytes.
fn asf_read_field(
  data : Bytes,
  pos : Ref[Int32],
  code : Int32,
  value : Int32,
) -> Int32 {
  let p = pos.val
  match code & 3 {
    1 => {
      pos.val = p + 1
      data[p].to_int()
    }
    2 => {
      pos.val = p + 2
      asf_u16(data, p)
    }
    3 => {
      pos.val = p + 4
      asf_u32(data, p).to_int()
    }
    _ => value
  }
}

///|
fn asf_read_field_checked(
  data : Bytes,
  pos : Ref[Int32],
  code : Int32,
  value : Int32,
  limit : Int32,
) -> Result[Int32, String] {
  let width = match code & 3 {
    1 => 1
    2 => 2
    3 => 4
    _ => 0
  }
  if pos.val + width > limit {
    return Err("asf: truncated variable-width field")
  }
  Ok(asf_read_field(data, pos, code, value))
}

///|
/// `asf_parse_packet` for one fixed-size ASF packet.  Appends complete media
/// objects to `packets` and returns the number of bytes consumed.
fn asf_parse_one_packet(
  data : Bytes,
  start : Int32,
  packet_size : Int32,
  data_end : Int32,
  preroll : Int32,
  tracks : Array[AsfTrack],
  packets : Array[AsfPacket],
  pending : Array[Array[Byte]?],
  pending_size : Array[Int32],
  pending_off : Array[Int32],
  pending_pts : Array[Int64],
  pending_key : Array[Bool],
  pending_filled : Array[Array[Bool]],
  payload_exts : Array[Array[(Int32, Int32)]],
) -> Result[Unit, String] {
  let limit = (start + packet_size).min(data_end).min(data.length())
  let pos : Ref[Int32] = { val: start, }
  if pos.val + 8 > limit {
    return Err("asf: truncated packet")
  }
  // Error correction data.
  let c = data[pos.val].to_int()
  pos.val = pos.val + 1
  let mut packet_flags = 0
  let mut packet_property = 0
  if (c & 0x80) != 0 {
    if c == 0x82 {
      // Standard ECC: two zero bytes.
      if pos.val + 2 > limit {
        return Err("asf: truncated ECC")
      }
      if data[pos.val].to_int() != 0 || data[pos.val + 1].to_int() != 0 {
        return Err("asf: unsupported ECC")
      }
      pos.val = pos.val + 2
    } else {
      return Err("asf: unsupported ECC")
    }
    packet_flags = data[pos.val].to_int()
    packet_property = data[pos.val + 1].to_int()
    pos.val = pos.val + 2
  } else {
    packet_flags = c
    packet_property = data[pos.val].to_int()
    pos.val = pos.val + 1
  }
  let length_type = (packet_flags >> 5) & 3
  let seq_type = (packet_flags >> 1) & 3
  let pad_type = (packet_flags >> 3) & 3
  let packet_length = match
    asf_read_field_checked(data, pos, length_type, packet_size, limit) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let _ = match asf_read_field_checked(data, pos, seq_type, 0, limit) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let padding = match asf_read_field_checked(data, pos, pad_type, 0, limit) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  if packet_length <= 0 ||
    packet_length > packet_size ||
    padding >= packet_length {
    return Err("asf: invalid packet length")
  }
  if pos.val + 6 > limit {
    return Err("asf: truncated packet header")
  }
  let packet_timestamp = asf_u32(data, pos.val).to_int()
  pos.val = pos.val + 6 // timestamp + duration
  let mut segments = 1
  let mut segsizetype = 0x80
  if (packet_flags & 0x01) != 0 {
    if pos.val >= limit {
      return Err("asf: truncated segment header")
    }
    segsizetype = data[pos.val].to_int()
    pos.val = pos.val + 1
    segments = segsizetype & 0x3F
  }
  let header_end = pos.val
  let packet_end = (start + packet_length - padding).min(limit)
  let mut left = packet_end - header_end
  if left < 0 {
    return Err("asf: invalid packet header size")
  }
  // Per-stream fragment assembly.
  let multi_size : Ref[Int32] = { val: 0, }
  let multi_time_start : Ref[Int32] = { val: 0, }
  let multi_time_delta : Ref[Int32] = { val: 0, }
  let multi_active : Ref[Bool] = { val: false, }
  while segments > 0 && left >= 3 && pos.val < limit {
    segments = segments - 1
    if pos.val + 2 > packet_end {
      break
    }
    let stream_byte = data[pos.val].to_int()
    pos.val = pos.val + 1
    let stream_number = stream_byte & 0x7F
    let key_frame = (stream_byte & 0x80) != 0
    let _ = match
      asf_read_field_checked(
        data,
        pos,
        (packet_property >> 4) & 3,
        0,
        packet_end,
      ) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let frag_offset = match
      asf_read_field_checked(
        data,
        pos,
        (packet_property >> 2) & 3,
        0,
        packet_end,
      ) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let replic_size = match
      asf_read_field_checked(data, pos, packet_property & 3, 0, packet_end) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let mut obj_size = 0
    let mut obj_ts = packet_timestamp
    if replic_size >= 8 {
      if pos.val + 8 > packet_end {
        return Err("asf: truncated replicated data")
      }
      obj_size = asf_u32(data, pos.val).to_int()
      obj_ts = asf_u32(data, pos.val + 4).to_int()
      // Payload extension systems follow the media object length and
      // timestamp; only the PTS extension (`asf_read_frame_header`) is read.
      let rep_end = pos.val + replic_size
      let exts = if stream_number < payload_exts.length() {
        payload_exts[stream_number]
      } else {
        []
      }
      pos.val = pos.val + 8
      for i = 0; i < exts.length(); i = i + 1 {
        let (ext_type, fixed_size) = exts[i]
        let mut ext_size = fixed_size
        if fixed_size == 0xFFFF {
          if pos.val + 2 > rep_end {
            break
          }
          ext_size = asf_u16(data, pos.val)
          pos.val = pos.val + 2
        }
        let pay_end = pos.val + ext_size
        if pay_end > rep_end {
          break
        }
        if ext_type == 0x2A && ext_size >= 24 {
          let ts0 = asf_u64(data, pos.val + 8)
          if ts0 != -1L {
            obj_ts = (ts0 / 10000L).to_int()
          }
        }
        pos.val = pay_end
      }
      pos.val = rep_end
    } else if replic_size == 1 {
      if pos.val >= packet_end {
        return Err("asf: truncated multi-payload header")
      }
      multi_time_start.val = frag_offset
      multi_time_delta.val = data[pos.val].to_int()
      pos.val = pos.val + 1
      multi_active.val = true
    } else if replic_size != 0 {
      return Err("asf: unsupported replicated data size")
    }
    if pos.val > packet_end {
      return Err("asf: payload header overflow")
    }
    let mut frag_size = left - (pos.val - header_end)
    if (packet_flags & 0x01) != 0 {
      frag_size = match
        asf_read_field_checked(data, pos, segsizetype >> 6, 0, packet_end) {
        Ok(value) => value
        Err(error) => return Err(error)
      }
    }
    if replic_size == 1 {
      multi_size.val = frag_size
      if pos.val >= packet_end {
        break
      }
      // Multi-subpayload: each subpayload starts with its length byte.
      let mut multi_left = multi_size.val
      while multi_left > 0 && pos.val < packet_end {
        let sub_len = data[pos.val].to_int()
        pos.val = pos.val + 1
        multi_left = multi_left - 1
        if sub_len > multi_left || pos.val + sub_len > packet_end {
          pos.val = pos.val + multi_left
          break
        }
        let sub = data[pos.val:pos.val + sub_len].to_owned()
        pos.val = pos.val + sub_len
        multi_left = multi_left - sub_len
        let mut stream_index = -1
        for t = 0; t < tracks.length(); t = t + 1 {
          if tracks[t].stream_number == stream_number {
            stream_index = t
          }
        }
        if stream_index >= 0 {
          packets.push({
            stream_index,
            data: sub,
            pts: (multi_time_start.val - preroll).to_int64(),
            is_keyframe: true,
          })
        }
        multi_time_start.val = multi_time_start.val + multi_time_delta.val
      }
      left = packet_end - pos.val
      continue
    }
    if obj_size <= 0 || obj_size > 1 << 24 {
      return Err("asf: invalid media object size")
    }
    if frag_offset < 0 || frag_size < 0 || frag_offset + frag_size > obj_size {
      return Err("asf: invalid fragment position")
    }
    if pos.val + frag_size > packet_end {
      return Err("asf: fragment exceeds packet")
    }
    let mut stream_index = -1
    for t = 0; t < tracks.length(); t = t + 1 {
      if tracks[t].stream_number == stream_number {
        stream_index = t
      }
    }
    if stream_index >= 0 && !multi_active.val {
      let current = pending[stream_index]
      let need_new = match current {
        None => true
        Some(buf) => buf.length() != obj_size
      }
      let target = if need_new {
        let buf : Array[Byte] = Array::make(obj_size, b'\x00')
        pending[stream_index] = Some(buf)
        pending_size[stream_index] = obj_size
        pending_filled[stream_index] = Array::make(obj_size, false)
        pending_off[stream_index] = 0
        pending_pts[stream_index] = (obj_ts - preroll).to_int64()
        pending_key[stream_index] = key_frame
        buf
      } else {
        match pending[stream_index] {
          Some(buf) => buf
          None => return Err("asf: missing fragment buffer")
        }
      }
      if frag_offset > pending_off[stream_index] {
        let filled = pending_filled[stream_index]
        for gap in pending_off[stream_index]..<frag_offset {
          if !filled[gap] {
            target[gap] = b'\x00'
            filled[gap] = true
          }
        }
      }
      let filled = pending_filled[stream_index]
      for i = 0; i < frag_size; i = i + 1 {
        target[frag_offset + i] = data[pos.val + i]
        filled[frag_offset + i] = true
      }
      pos.val = pos.val + frag_size
      pending_off[stream_index] = frag_offset + frag_size
      if pending_off[stream_index] == obj_size {
        packets.push({
          stream_index,
          data: Bytes::from_array(target),
          pts: pending_pts[stream_index],
          is_keyframe: pending_key[stream_index] ||
          tracks[stream_index].is_audio,
        })
        pending[stream_index] = None
        pending_filled[stream_index] = []
        pending_off[stream_index] = 0
      } else if start + packet_size > data_end && pending_off[stream_index] > 0 {
        packets.push({
          stream_index,
          data: Bytes::from_array(target[:pending_off[stream_index]]),
          pts: pending_pts[stream_index],
          is_keyframe: pending_key[stream_index] ||
          tracks[stream_index].is_audio,
        })
        pending[stream_index] = None
        pending_filled[stream_index] = []
        pending_off[stream_index] = 0
      }
    } else {
      pos.val = pos.val + frag_size
    }
    left = packet_end - pos.val
  }
  Ok(())
}

// ---------------------------------------------------------------------------
// file parse
// ---------------------------------------------------------------------------

///|
fn asf_tag_set(tags : Array[(String, String)], key : String, value : String) -> Unit {
  let lower = key.to_lower()
  for i, pair in tags {
    if pair.0.to_lower() == lower {
      tags[i] = (pair.0, value)
      return
    }
  }
  tags.push((key, value))
}

///|
/// Decode a NUL-terminated UTF-16LE byte string.
fn asf_str16le(data : Bytes, start : Int32, size : Int32) -> String {
  let chars : Array[Char] = []
  let mut i = 0
  while i + 1 < size {
    let mut unit = asf_u16(data, start + i)
    i += 2
    if unit == 0 { break }
    if unit >= 0xD800 && unit <= 0xDBFF && i + 1 < size {
      let low = asf_u16(data, start + i)
      if low >= 0xDC00 && low <= 0xDFFF {
        unit = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00)
        i += 2
      }
    }
    chars.push(unit.unsafe_to_char())
  }
  String::from_array(chars)
}

///|
/// `asf_read_content_desc`: five byte lengths followed by UTF-16LE strings.
fn asf_read_content_desc(
  data : Bytes,
  body : Int32,
  size : Int32,
  tags : Array[(String, String)],
) -> Unit {
  if size < 10 { return }
  let keys = ["title", "author", "copyright", "comment", "rating"]
  let mut pos = body
  for key in keys {
    if pos + 2 > body + size { return }
    let len = asf_u16(data, pos)
    pos += 2
    if pos.to_int64() + len.to_int64() > body.to_int64() + size.to_int64() {
      return
    }
    if len >= 2 {
      let value = asf_str16le(data, pos, len.to_int())
      if value != "" { asf_tag_set(tags, key, value) }
    }
    pos += len.to_int()
  }
}

///|
/// `asf_read_ext_content_desc`: name/value pairs; Unicode strings (type 0)
/// are retained, binary values are skipped.
fn asf_read_ext_content_desc(
  data : Bytes,
  body : Int32,
  size : Int32,
  tags : Array[(String, String)],
) -> Unit {
  if size < 2 { return }
  let count = asf_u16(data, body)
  let mut pos = body + 2
  for _ in 0..<count {
    if pos + 2 > body + size { return }
    let name_len = asf_u16(data, pos)
    pos += 2
    if pos.to_int64() + name_len.to_int64() > body.to_int64() + size.to_int64() {
      return
    }
    let name = asf_str16le(data, pos, name_len.to_int())
    pos += name_len.to_int()
    if pos + 4 > body + size { return }
    let value_type = asf_u16(data, pos)
    let value_len = asf_u16(data, pos + 2)
    pos += 4
    if pos.to_int64() + value_len.to_int64() > body.to_int64() + size.to_int64() {
      return
    }
    if value_type == 0 && value_len >= 2 {
      let value = asf_str16le(data, pos, value_len.to_int())
      if name != "" { asf_tag_set(tags, name, value) }
    }
    pos += value_len.to_int()
  }
}

///|
/// Parse an ASF/WMA file: header objects (File/Stream Properties) and the
/// Data Object packets.
pub fn av_asf_open(data : Bytes) -> Result[AsfDemux, String] {
  if data.length() < 30 || asf_guid_at(data, 0) != asf_guid_header {
    return Err("asf: not an ASF file")
  }
  let header_size = asf_u64(data, 16)
  if header_size < 30 || header_size > data.length().to_int64() {
    return Err("asf: invalid header size")
  }
  let num_objects = asf_u32(data, 24).to_int()
  let mut packet_size = 0
  let mut preroll = 0
  let mut play_duration = 0L
  let tracks : Array[AsfTrack] = []
  let packets : Array[AsfPacket] = []
  let tags : Array[(String, String)] = []
  // Payload extension systems by ASF stream number (`ASFContext.streams`).
  let payload_exts : Array[Array[(Int32, Int32)]] = Array::makei(128, _ => [])
  let mut data_start = -1
  let mut data_size : Int64 = 0
  let mut pos = 30
  for _i = 0; _i < num_objects; _i = _i + 1 {
    if pos.to_int64() + 24L > header_size {
      break
    }
    let guid = asf_guid_at(data, pos)
    let size = asf_u64(data, pos + 16)
    if size < 24 || pos.to_int64() + size > data.length().to_int64() {
      break
    }
    let body = pos + 24
    let body_size = size.to_int() - 24
    if guid == asf_guid_file_header {
      if body_size >= 64 {
        preroll = asf_u32(data, body + 56).to_int()
        let min_pkt = asf_u32(data, body + 68).to_int()
        let max_pkt = asf_u32(data, body + 72).to_int()
        packet_size = if max_pkt > 0 { max_pkt } else { min_pkt }
        // Play duration in 100 ns units, unless the broadcast flag is set.
        if (asf_u32(data, body + 64) & 1L) == 0L {
          play_duration = asf_u64(data, body + 40) / 10000L - preroll.to_int64()
        }
      }
    } else if guid == asf_guid_comment {
      asf_read_content_desc(data, body, body_size, tags)
    } else if guid == asf_guid_ext_content {
      asf_read_ext_content_desc(data, body, body_size, tags)
    } else if guid == asf_guid_stream_header {
      match asf_parse_stream_properties(data, body, body_size) {
        Some(track) => tracks.push(track)
        None => ()
      }
    } else if guid == asf_guid_ext_stream_header {
      // `asf_read_ext_stream_properties`: the stream properties object of
      // an extended stream follows the names and payload extensions.
      match
        asf_parse_ext_stream_properties(data, body, body_size, payload_exts) {
        Some(track) => tracks.push(track)
        None => ()
      }
    }
    pos = pos + size.to_int()
  }
  // The Data Object is a sibling of the Header Object, not a child.
  let mut obj = header_size.to_int()
  while obj + 24 <= data.length() {
    let guid = asf_guid_at(data, obj)
    let size = asf_u64(data, obj + 16)
    if size < 24 {
      break
    }
    if guid == asf_guid_data_header {
      data_start = obj
      // A cut file declares more than it has; the C reads up to EOF
      // (`packets_end` below takes the smaller of the two).
      data_size = size
      break
    }
    if obj.to_int64() + size > data.length().to_int64() {
      break
    }
    obj = obj + size.to_int()
  }
  if data_start < 0 || packet_size <= 0 {
    return Err("asf: missing data object or packet size")
  }
  if tracks.length() == 0 {
    return Err("asf: no supported stream")
  }
  let packets_start = data_start + 50
  let packets_end = if data_start.to_int64() + data_size >
    data.length().to_int64() {
    data.length()
  } else {
    (data_start.to_int64() + data_size).to_int()
  }
  let mut pos = packets_start
  let pending : Array[Array[Byte]?] = Array::makei(tracks.length(), _ => None)
  let pending_size = Array::make(tracks.length(), 0)
  let pending_off = Array::make(tracks.length(), 0)
  let pending_pts = Array::make(tracks.length(), 0L)
  let pending_key = Array::make(tracks.length(), false)
  let pending_filled : Array[Array[Bool]] = Array::makei(tracks.length(), _ => {
    []
  })
  while pos < packets_end {
    match
      asf_parse_one_packet(
        data, pos, packet_size, packets_end, preroll, tracks, packets, pending, pending_size,
        pending_off, pending_pts, pending_key, pending_filled, payload_exts,
      ) {
      Ok(_) => ()
      Err(_) => ()
    }
    pos = pos + packet_size
  }
  Ok({ packet_size, preroll, play_duration, tracks, packets, tags, })
}
