///|
/// Video stream parameters for the ASF muxer. Video is stream 1; when audio is
/// present it is stream 2, matching the common FFmpeg WMV layout.
/// Copyright (c) 2000, 2001 Fabrice Bellard
pub struct AsfVideoStreamConfig {
  codec_tag : UInt32
  codec_name : String
  width : Int32
  height : Int32
  bit_rate : Int32
  bits_per_sample : Int32
  extradata : Bytes
}

///|
pub fn AsfVideoStreamConfig::new(
  codec_tag~ : String,
  codec_name~ : String,
  width~ : Int32,
  height~ : Int32,
  bit_rate~ : Int32 = 0,
  bits_per_sample~ : Int32 = 24,
  extradata~ : Bytes = b"",
) -> AsfVideoStreamConfig {
  let mut tag = 0U
  if codec_tag.length() == 4 {
    for i in 0..<4 {
      tag = tag | (codec_tag[i].to_int().reinterpret_as_uint() << (8 * i))
    }
  }
  { codec_tag: tag, codec_name, width, height, bit_rate, bits_per_sample, extradata }
}

///|
pub(all) struct AsfIndexEntry {
  packet_number : UInt32
  packet_count : UInt16
}

///|
/// ASF (`.wma`/`.wmv`) file muxer from FFmpeg 9.0.3 `asfenc.c`
/// (LGPL-2.1-or-later): header objects, fixed-size data packets and an optional
/// simple index for video keyframes.
pub struct AsfMuxer {
  has_audio : Bool
  video : AsfVideoStreamConfig?
  sample_rate : Int32
  channels : Int32
  bit_rate : Int32
  block_align : Int32
  codec_tag : UInt32
  codec_name : String
  /// The bytes after `cbSize` of the stream's WAVEFORMATEX.
  extradata : Bytes
  /// Metadata with generic keys (`title`, `author`, `artist`, ...).
  tags : Array[(String, String)]
  packet_size : Int32
  mut multi_payloads_present : Bool
  mut packet_size_left : Int32
  /// Send time of the first payload in the packet being filled, in ms.
  mut packet_timestamp_start : Int64
  mut packet_timestamp_end : Int64
  mut packet_nb_payloads : Int32
  /// Payload headers and payload data of the packet being filled.
  packet_buf : Array[Byte]
  mut seq : Int32
  mut video_seq : Int32
  mut index : Array[AsfIndexEntry]
  mut next_start_sec : Int32
  mut next_packet_number : UInt32
  mut next_packet_count : UInt16
  mut maximum_packet : UInt16
  mut end_sec : Int32
  mut nb_packets : UInt64
  /// Presentation end of the last frame, in 100 ns units.
  mut duration : Int64
  output : Array[Byte]
}

///|
/// `PREROLL_TIME` in ms. */
let asf_mux_preroll : Int64 = 3100

///|
/// `PACKET_HEADER_MIN_SIZE`: error correction, length type and property
/// flags, send time and duration. */
let asf_mux_packet_header_min_size : Int32 = 11

///|
/// `PAYLOAD_HEADER_SIZE_SINGLE_PAYLOAD` / `PAYLOAD_HEADER_SIZE_MULTIPLE_PAYLOADS`. */
let asf_mux_payload_header_single : Int32 = 15

///|
let asf_mux_payload_header_multiple : Int32 = 17

///|
/// `DATA_HEADER_SIZE`. */
let asf_mux_data_header_size : Int32 = 50

///|
/// `ASF_PAYLOADS_PER_PACKET`. */
let asf_mux_payloads_per_packet : Int32 = 63

///|
/// `ff_asf_head1_guid`, the header extension object. */
let asf_mux_guid_head1 : Bytes = b"\xB5\x03\xBF\x5F\x2E\xA9\xCF\x11\x8E\xE3\x00\xC0\x0C\x20\x53\x65"

///|
/// `ff_asf_head2_guid`, reserved for the header extension. */
let asf_mux_guid_head2 : Bytes = b"\x11\xD2\xD3\xAB\xBA\xA9\xCF\x11\x8E\xE6\x00\xC0\x0C\x20\x53\x65"

///|
/// `ff_asf_metadata_conv` as (generic, ASF name); the first match wins.
let asf_mux_metadata_conv : Array[(String, String)] = [
  ("album_artist", "WM/AlbumArtist"),
  ("album", "WM/AlbumTitle"),
  ("artist", "Author"),
  ("comment", "Description"),
  ("composer", "WM/Composer"),
  ("encoded_by", "WM/EncodedBy"),
  ("encoder", "WM/EncodingSettings"),
  ("genre", "WM/Genre"),
  ("language", "WM/Language"),
  ("filename", "WM/OriginalFilename"),
  ("disc", "WM/PartOfSet"),
  ("disc_subtitle", "WM/SetSubTitle"),
  ("publisher", "WM/Publisher"),
  ("track", "WM/TrackNumber"),
  ("service_provider", "WM/MediaStationCallSign"),
  ("service_name", "WM/MediaStationName"),
]

///|
fn asf_mux_native_key(key : String) -> String {
  let lower = key.to_lower()
  for pair in asf_mux_metadata_conv {
    if pair.0 == lower {
      return pair.1
    }
  }
  key
}

///|
/// `ff_asf_extended_content_header`. */
let asf_mux_guid_ext_content : Bytes = b"\x40\xA4\xD0\xD2\x07\xE3\xD2\x11\x97\xF0\x00\xA0\xC9\x5E\xA8\x50"

///|
/// `ff_asf_audio_conceal_spread`. */
let asf_mux_guid_conceal_spread : Bytes = b"\x50\xCD\xC3\xBF\x8F\x61\xCF\x11\x8B\xB2\x00\xAA\x00\xB4\xE2\x20"

///|
/// `ff_asf_video_conceal_none`. */
let asf_mux_guid_video_conceal_none : Bytes = b"\x00\x57\xFB\x20\x55\x5B\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|
/// `ff_asf_simple_index_header`. */
let asf_mux_guid_simple_index : Bytes = b"\x90\x08\x00\x33\xB1\xE5\xCF\x11\x89\xF4\x00\xA0\xC9\x03\x49\xCB"

///|
/// `ff_asf_comment_header`, the content description. */
let asf_mux_guid_comment : Bytes = b"\x33\x26\xB2\x75\x8E\x66\xCF\x11\xA6\xD9\x00\xAA\x00\x62\xCE\x6C"

///|
/// `ff_asf_codec_comment_header`, the codec list. */
let asf_mux_guid_codec_list : Bytes = b"\x40\x52\xD1\x86\x1D\x31\xD0\x11\xA3\xA4\x00\xA0\xC9\x03\x48\xF6"

///|
/// `ff_asf_codec_comment1_header`, reserved for the codec list. */
let asf_mux_guid_codec_list1 : Bytes = b"\x41\x52\xD1\x86\x1D\x31\xD0\x11\xA3\xA4\x00\xA0\xC9\x03\x48\xF6"

///|
/// Create an audio or audio+video muxer. `codec_tag` is the WAVEFORMATEX tag
/// (0x0160 for WMA v1, 0x0161 for WMA v2). Video, when present, is stream 1 and
/// audio is stream 2.
pub fn AsfMuxer::new(
  sample_rate~ : Int32,
  channels~ : Int32,
  bit_rate~ : Int32,
  block_align~ : Int32,
  codec_tag~ : UInt32,
  codec_name~ : String,
  extradata~ : Bytes = b"",
  tags~ : Array[(String, String)] = [],
  packet_size~ : Int32 = 3200,
  video~ : AsfVideoStreamConfig? = None,
) -> Result[AsfMuxer, String] {
  guard codec_tag != 0 && codec_tag <= 0xffff else {
    return Err("asf: invalid codec tag")
  }
  match video {
    Some(v) =>
      if v.width <= 0 || v.height <= 0 || v.codec_tag == 0U {
        return Err("asf: invalid video stream parameters")
      }
    None => ()
  }
  asf_mux_init(
    sample_rate, channels, bit_rate, block_align, codec_tag, codec_name,
    extradata, true, video, tags, packet_size,
  )
}

///|
/// Create a video-only ASF/WMV muxer.
pub fn AsfMuxer::new_video(
  video~ : AsfVideoStreamConfig,
  tags~ : Array[(String, String)] = [],
  packet_size~ : Int32 = 3200,
) -> Result[AsfMuxer, String] {
  guard video.width > 0 && video.height > 0 && video.codec_tag != 0U else {
    return Err("asf: invalid video stream parameters")
  }
  asf_mux_init(
    0, 0, 0, 0, 0U, "", b"", false, Some(video), tags, packet_size,
  )
}

///|
fn asf_mux_init(
  sample_rate : Int32,
  channels : Int32,
  bit_rate : Int32,
  block_align : Int32,
  codec_tag : UInt32,
  codec_name : String,
  extradata : Bytes,
  has_audio : Bool,
  video : AsfVideoStreamConfig?,
  tags : Array[(String, String)],
  packet_size : Int32,
) -> Result[AsfMuxer, String] {
  guard packet_size >= 100 && packet_size <= 65536 else {
    return Err("asf: packet size must be in 100..=65536")
  }
  Ok({
    has_audio,
    video,
    sample_rate,
    channels,
    bit_rate,
    block_align,
    codec_tag,
    codec_name,
    extradata,
    tags: tags.map(fn(pair) { (asf_mux_native_key(pair.0), pair.1) }),
    packet_size,
    multi_payloads_present: false,
    packet_size_left: 0,
    packet_timestamp_start: -1L,
    packet_timestamp_end: -1L,
    packet_nb_payloads: 0,
    packet_buf: [],
    seq: 1,
    video_seq: 1,
    index: [],
    next_start_sec: 0,
    next_packet_number: 0U,
    next_packet_count: 0U.to_uint16(),
    maximum_packet: 0U.to_uint16(),
    end_sec: 0,
    nb_packets: 0UL,
    duration: 0L,
    output: [],
  })
}

///|
/// Add one coded audio frame. Audio is never a key frame. `pts_ms` and
/// `duration_ms` use the muxer's 1/1000 time base.
pub fn AsfMuxer::write_packet(
  self : AsfMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int64,
) -> Result[Unit, String] {
  guard self.has_audio else { return Err("asf: muxer has no audio stream") }
  guard pts_ms >= -asf_mux_preroll else {
    return Err("asf: input pts is invalid")
  }
  let end = pts_ms * 10000L + duration_ms * 10000L
  if end > self.duration { self.duration = end }
  let stream_number = if self.video is Some(_) { 2 } else { 1 }
  self.put_frame(pts_ms, packet, stream_number, self.seq, false, true)
  self.seq += 1
  Ok(())
}

///|
/// Add one coded video frame. Keyframes update the ASF simple index.
pub fn AsfMuxer::write_video_packet(
  self : AsfMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int64,
  keyframe~ : Bool,
) -> Result[Unit, String] {
  guard self.video is Some(_) else { return Err("asf: muxer has no video stream") }
  guard pts_ms >= -asf_mux_preroll else {
    return Err("asf: input pts is invalid")
  }
  let end = pts_ms * 10000L + duration_ms * 10000L
  if end > self.duration { self.duration = end }
  let packet_number = self.nb_packets.to_uint()
  self.put_frame(pts_ms, packet, 1, self.video_seq, keyframe, false)
  self.video_seq += 1
  let start_sec = ((asf_mux_preroll * 10000L + pts_ms * 10000L + 9999999L) /
    10000000L).to_int()
  if keyframe {
    let count = (self.nb_packets - packet_number.to_uint64()).to_uint16()
    self.update_index(start_sec, packet_number, count)
  }
  self.end_sec = start_sec
  Ok(())
}

///|
/// `update_index`: fill one-second index slots up to `start_sec`.
fn AsfMuxer::update_index(
  self : AsfMuxer,
  start_sec : Int32,
  packet_number : UInt32,
  packet_count : UInt16,
) -> Unit {
  if start_sec > self.next_start_sec {
    if self.next_start_sec == 0 {
      self.next_packet_number = packet_number
      self.next_packet_count = packet_count
    }
    if start_sec > self.index.length() {
      let old = self.index
      let empty : AsfIndexEntry = {
        packet_number: 0U, packet_count: 0U.to_uint16(),
      }
      self.index = Array::makei(start_sec, i => {
        if i < old.length() { old[i] } else { empty }
      })
    }
    let mut i = self.next_start_sec
    while i < start_sec {
      self.index[i] = {
        packet_number: self.next_packet_number,
        packet_count: self.next_packet_count,
      }
      i += 1
    }
  }
  if packet_count > self.maximum_packet { self.maximum_packet = packet_count }
  self.next_packet_number = packet_number
  self.next_packet_count = packet_count
  self.next_start_sec = start_sec
}

///|
/// Flush the last packet and prepend the header.
pub fn AsfMuxer::finish(self : AsfMuxer) -> Bytes {
  if self.packet_buf.length() != 0 {
    self.flush_packet()
  }
  let data_size = asf_mux_data_header_size.to_int64() +
    self.output.length().to_int64()
  if self.next_start_sec != 0 {
    self.update_index(self.end_sec + 1, 0U, 0U.to_uint16())
  }
  let index = if self.next_start_sec == 0 {
    b""
  } else {
    self.write_simple_index()
  }
  let header = self.write_header(data_size, index.length())
  let out : Array[Byte] = []
  for byte in header { out.push(byte) }
  for byte in self.output { out.push(byte) }
  for byte in index { out.push(byte) }
  Bytes::from_array(out)
}

///|
/// `asf_write_index`: the simple index follows the Data Object.
fn AsfMuxer::write_simple_index(self : AsfMuxer) -> Bytes {
  let out : Array[Byte] = []
  for byte in asf_mux_guid_simple_index { out.push(byte) }
  asf_mux_u64(
    out,
    (56 + 6 * self.index.length()).to_int64().reinterpret_as_uint64(),
  )
  for _ in 0..<16 { out.push(0) } // file id
  asf_mux_u64(out, 10000000UL)
  asf_mux_u32(out, self.maximum_packet.to_uint())
  asf_mux_u32(out, self.index.length().reinterpret_as_uint())
  for entry in self.index {
    asf_mux_u32(out, entry.packet_number)
    asf_mux_u16(out, entry.packet_count.to_uint())
  }
  Bytes::from_array(out)
}

///|
/// `put_frame`: split a media object into payloads over data packets.
fn AsfMuxer::put_frame(
  self : AsfMuxer,
  timestamp : Int64,
  buf : Bytes,
  stream_number : Int32,
  sequence_number : Int32,
  keyframe : Bool,
  is_audio : Bool,
) -> Unit {
  let m_obj_size = buf.length()
  let multi_payload_headers = asf_mux_packet_header_min_size +
    1 +
    2 * asf_mux_payload_header_multiple
  let mut m_obj_offset = 0
  while m_obj_offset < m_obj_size {
    let mut payload_len = m_obj_size - m_obj_offset
    let mut frag_len1 = 0
    if self.packet_timestamp_start == -1L {
      let multi_payload_constant = self.packet_size - multi_payload_headers
      self.multi_payloads_present = payload_len < multi_payload_constant
      self.packet_size_left = self.packet_size
      frag_len1 = if self.multi_payloads_present {
        multi_payload_constant - 1
      } else {
        self.packet_size -
        (asf_mux_packet_header_min_size + asf_mux_payload_header_single)
      }
      self.packet_timestamp_start = timestamp
    } else {
      frag_len1 = self.packet_size_left -
        asf_mux_payload_header_multiple -
        asf_mux_packet_header_min_size -
        1
      // Audio payloads never span two packets when they fit into one; video
      // may continue the same media object in the next packet.
      if (is_audio && frag_len1 < payload_len) ||
        timestamp > self.packet_timestamp_start + 0xffffL {
        self.flush_packet()
        continue
      }
    }
    if frag_len1 > 0 {
      if payload_len > frag_len1 {
        payload_len = frag_len1
      } else if payload_len == frag_len1 - 1 {
        // One more byte is needed for the padding length.
        payload_len = frag_len1 - 2
      }
      self.put_payload_header(
        stream_number,
        sequence_number,
        keyframe,
        timestamp + asf_mux_preroll,
        m_obj_size,
        m_obj_offset,
        payload_len,
      )
      for i in m_obj_offset..<(m_obj_offset + payload_len) {
        self.packet_buf.push(buf[i])
      }
      self.packet_size_left -= payload_len +
        (if self.multi_payloads_present {
          asf_mux_payload_header_multiple
        } else {
          asf_mux_payload_header_single
        })
      self.packet_timestamp_end = timestamp
      self.packet_nb_payloads += 1
    } else {
      payload_len = 0
    }
    m_obj_offset += payload_len
    if !self.multi_payloads_present {
      self.flush_packet()
    } else if self.packet_size_left <=
      asf_mux_payload_header_multiple + asf_mux_packet_header_min_size + 1 ||
      self.packet_nb_payloads == asf_mux_payloads_per_packet {
      self.flush_packet()
    }
  }
}

///|
/// `put_payload_header`.
fn AsfMuxer::put_payload_header(
  self : AsfMuxer,
  stream_number : Int32,
  sequence_number : Int32,
  keyframe : Bool,
  presentation_time : Int64,
  m_obj_size : Int32,
  m_obj_offset : Int32,
  payload_len : Int32,
) -> Unit {
  let buf = self.packet_buf
  asf_mux_u8(buf, stream_number | (if keyframe { 0x80 } else { 0 }))
  asf_mux_u8(buf, sequence_number & 0xff) // media object number
  asf_mux_u32(buf, m_obj_offset.reinterpret_as_uint())
  asf_mux_u8(buf, 0x08) // replicated data length
  asf_mux_u32(buf, m_obj_size.reinterpret_as_uint())
  asf_mux_u32_i64(buf, presentation_time)
  if self.multi_payloads_present {
    asf_mux_u16(buf, payload_len.reinterpret_as_uint())
  }
}

///|
/// `flush_packet`: prepend the payload parsing information and pad the
/// packet to the fixed size.
fn AsfMuxer::flush_packet(self : AsfMuxer) -> Unit {
  let hdr : Array[Byte] = []
  let mut padsize = self.packet_size_left - asf_mux_packet_header_min_size
  if self.multi_payloads_present {
    padsize -= 1
  }
  // Error correction flags and the two reserved bytes that follow them.
  asf_mux_u8(hdr, 0x82)
  asf_mux_u16(hdr, 0)
  let mut length_type_flags = 0
  if self.multi_payloads_present {
    length_type_flags = length_type_flags | 0x01
  }
  if padsize > 0 {
    length_type_flags = length_type_flags |
      (if padsize < 256 { 0x08 } else { 0x10 })
  }
  asf_mux_u8(hdr, length_type_flags)
  // Replicated data length, media object offset, media object number and
  // stream number all have a fixed width.
  asf_mux_u8(hdr, 0x5D)
  if (length_type_flags & 0x10) != 0 {
    asf_mux_u16(hdr, (padsize - 2).reinterpret_as_uint())
  }
  if (length_type_flags & 0x08) != 0 {
    asf_mux_u8(hdr, padsize - 1)
  }
  asf_mux_u32_i64(hdr, self.packet_timestamp_start)
  asf_mux_u16(
    hdr,
    ((self.packet_timestamp_end - self.packet_timestamp_start) & 0xffffL)
    .to_int()
    .reinterpret_as_uint(),
  )
  if self.multi_payloads_present {
    asf_mux_u8(hdr, self.packet_nb_payloads | 0x80)
  }
  for byte in hdr {
    self.output.push(byte)
  }
  for byte in self.packet_buf {
    self.output.push(byte)
  }
  for _ in 0..<(self.packet_size_left - hdr.length()) {
    self.output.push(0)
  }
  self.nb_packets += 1UL
  self.packet_buf.clear()
  self.packet_nb_payloads = 0
  self.packet_timestamp_start = -1L
  self.packet_timestamp_end = -1L
}

///|
/// `asf_write_header1` for the final header, followed by the data object.
fn AsfMuxer::write_header(self : AsfMuxer, data_size : Int64, index_size : Int32) -> Bytes {
  let out : Array[Byte] = []
  for byte in asf_guid_header {
    out.push(byte)
  }
  let header_size_pos = out.length()
  asf_mux_u64(out, 0) // patched below
  let description = ["title", "author", "copyright", "comment", "rating"].map(fn(
    key,
  ) {
    asf_mux_find(self.tags, key)
  })
  let mut has_title = false
  for value in description {
    if value is Some(_) {
      has_title = true
    }
  }
  let stream_count = (if self.has_audio { 1 } else { 0 }) +
    (if self.video is Some(_) { 1 } else { 0 })
  let chunks = 3 +
    (if has_title { 1 } else { 0 }) +
    (if self.tags.length() != 0 { 1 } else { 0 }) +
    stream_count
  asf_mux_u32(out, chunks.reinterpret_as_uint())
  asf_mux_u8(out, 1)
  asf_mux_u8(out, 2)

  // File_Properties_Object.
  let hpos = asf_mux_begin_object(out, asf_guid_file_header)
  for _ in 0..<16 {
    out.push(0) // file id
  }
  let file_size_pos = out.length()
  asf_mux_u64(out, 0) // file size, patched below
  // FFmpeg's epoch (1970) as a Windows file time.
  asf_mux_u64(out, 0x019DB1DED53E8000UL)
  asf_mux_u64(out, self.nb_packets)
  asf_mux_u64(
    out,
    (self.duration + asf_mux_preroll * 10000L).reinterpret_as_uint64(),
  )
  asf_mux_u64(out, self.duration.reinterpret_as_uint64())
  asf_mux_u64(out, asf_mux_preroll.reinterpret_as_uint64())
  asf_mux_u32(out, 2) // seekable, not broadcast
  asf_mux_u32(out, self.packet_size.reinterpret_as_uint())
  asf_mux_u32(out, self.packet_size.reinterpret_as_uint())
  let total_bit_rate = self.bit_rate + (match self.video {
    Some(video) => video.bit_rate
    None => 0
  })
  asf_mux_u32(
    out,
    if total_bit_rate != 0 {
      total_bit_rate.reinterpret_as_uint()
    } else {
      0xFFFFFFFFU
    },
  )
  asf_mux_end_object(out, hpos)

  // Header_Extension_Object, without children (no language list).
  let hpos = asf_mux_begin_object(out, asf_mux_guid_head1)
  for byte in asf_mux_guid_head2 {
    out.push(byte)
  }
  asf_mux_u16(out, 6)
  asf_mux_u32(out, 0) // children data length
  asf_mux_end_object(out, hpos)

  if has_title {
    let hpos = asf_mux_begin_object(out, asf_mux_guid_comment)
    let strings : Array[Array[Byte]] = []
    for value in description {
      let text = match value {
        Some(text) => text
        None => ""
      }
      let bytes : Array[Byte] = []
      asf_mux_str16le(bytes, text)
      strings.push(if value is Some(_) { bytes } else { [] })
      asf_mux_u16(
        out,
        (if value is Some(_) { bytes.length() } else { 0 })
        .to_int()
        .reinterpret_as_uint(),
      )
    }
    for bytes in strings {
      for byte in bytes {
        out.push(byte)
      }
    }
    asf_mux_end_object(out, hpos)
  }
  if self.tags.length() != 0 {
    // Extended_Content_Description_Object.
    let hpos = asf_mux_begin_object(out, asf_mux_guid_ext_content)
    asf_mux_u16(out, self.tags.length().to_int().reinterpret_as_uint())
    for pair in self.tags {
      asf_mux_str16le_len(out, pair.0)
      asf_mux_u16(out, 0) // value type: string
      asf_mux_str16le_len(out, pair.1)
    }
    asf_mux_end_object(out, hpos)
  }

  // Stream_Properties_Objects, video first then audio.
  if self.video is Some(video) {
    let hpos = asf_mux_begin_object(out, asf_guid_stream_header)
    for byte in asf_guid_video_stream { out.push(byte) }
    for byte in asf_mux_guid_video_conceal_none { out.push(byte) }
    asf_mux_u64(out, 0)
    asf_mux_u32(out, (0x33 + video.extradata.length()).reinterpret_as_uint())
    asf_mux_u32(out, 0)
    asf_mux_u16(out, 1)
    asf_mux_u32(out, 0)
    asf_mux_u32(out, video.width.reinterpret_as_uint())
    asf_mux_u32(out, video.height.reinterpret_as_uint())
    asf_mux_u8(out, 2)
    asf_mux_u16(out, (40 + video.extradata.length()).reinterpret_as_uint())
    asf_mux_u32(out, (40 + video.extradata.length()).reinterpret_as_uint())
    asf_mux_u32(out, video.width.reinterpret_as_uint())
    asf_mux_u32(out, video.height.reinterpret_as_uint())
    asf_mux_u16(out, 1)
    asf_mux_u16(out, video.bits_per_sample.reinterpret_as_uint())
    asf_mux_u32(out, video.codec_tag)
    asf_mux_u32(
      out,
      (video.width * video.height * video.bits_per_sample / 8).reinterpret_as_uint(),
    )
    asf_mux_u32(out, 0)
    asf_mux_u32(out, 0)
    asf_mux_u32(out, 0)
    asf_mux_u32(out, 0)
    for byte in video.extradata { out.push(byte) }
    asf_mux_end_object(out, hpos)
  }
  if self.has_audio {
    let hpos = asf_mux_begin_object(out, asf_guid_stream_header)
    for byte in asf_guid_audio_stream { out.push(byte) }
    for byte in asf_mux_guid_conceal_spread { out.push(byte) }
    asf_mux_u64(out, 0)
    asf_mux_u32(out, (18 + self.extradata.length()).reinterpret_as_uint())
    asf_mux_u32(out, 8)
    asf_mux_u16(out, if self.video is Some(_) { 2 } else { 1 })
    asf_mux_u32(out, 0)
    asf_mux_u16(out, self.codec_tag & 0xffffU)
    asf_mux_u16(out, self.channels.reinterpret_as_uint() & 0xffffU)
    asf_mux_u32(out, self.sample_rate.reinterpret_as_uint())
    asf_mux_u32(out, (self.bit_rate / 8).reinterpret_as_uint())
    asf_mux_u16(out, self.block_align.reinterpret_as_uint() & 0xffffU)
    asf_mux_u16(out, 16)
    asf_mux_u16(out, self.extradata.length().reinterpret_as_uint())
    for byte in self.extradata { out.push(byte) }
    asf_mux_u8(out, 0x01)
    asf_mux_u16(out, self.block_align.reinterpret_as_uint() & 0xffffU)
    asf_mux_u16(out, self.block_align.reinterpret_as_uint() & 0xffffU)
    asf_mux_u16(out, 0x0001)
    asf_mux_u8(out, 0)
    asf_mux_end_object(out, hpos)
  }

  // Codec_List_Object.
  let hpos = asf_mux_begin_object(out, asf_mux_guid_codec_list)
  for byte in asf_mux_guid_codec_list1 { out.push(byte) }
  asf_mux_u32(out, stream_count.reinterpret_as_uint())
  if self.video is Some(video) {
    asf_mux_u16(out, 1)
    let name : Array[Byte] = []
    asf_mux_str16le(name, video.codec_name)
    asf_mux_u16(out, (name.length() / 2).reinterpret_as_uint())
    for byte in name { out.push(byte) }
    asf_mux_u16(out, 0)
    asf_mux_u16(out, 4)
    asf_mux_u32(out, video.codec_tag)
  }
  if self.has_audio {
    asf_mux_u16(out, 2)
    let name : Array[Byte] = []
    asf_mux_str16le(name, self.codec_name)
    asf_mux_u16(out, (name.length() / 2).reinterpret_as_uint())
    for byte in name { out.push(byte) }
    asf_mux_u16(out, 0)
    asf_mux_u16(out, 2)
    asf_mux_u16(out, self.codec_tag & 0xffffU)
  }
  asf_mux_end_object(out, hpos)

  let file_size = out.length().to_int64() + data_size + index_size.to_int64()
  asf_mux_put_u64(
    out,
    header_size_pos,
    out.length().to_int64().reinterpret_as_uint64(),
  )
  asf_mux_put_u64(out, file_size_pos, file_size.reinterpret_as_uint64())

  // Data_Object.
  for byte in asf_guid_data_header {
    out.push(byte)
  }
  asf_mux_u64(out, data_size.reinterpret_as_uint64())
  for _ in 0..<16 {
    out.push(0) // file id
  }
  asf_mux_u64(out, self.nb_packets)
  asf_mux_u8(out, 1)
  asf_mux_u8(out, 1)
  Bytes::from_array(out)
}

///|
fn asf_mux_find(tags : Array[(String, String)], key : String) -> String? {
  for pair in tags {
    if pair.0.to_lower() == key {
      return Some(pair.1)
    }
  }
  None
}

///|
/// `put_header`: write the GUID and reserve the 64-bit size. Returns the
/// position of the size field.
fn asf_mux_begin_object(out : Array[Byte], guid : Bytes) -> Int32 {
  for byte in guid {
    out.push(byte)
  }
  let pos = out.length()
  asf_mux_u64(out, 24)
  pos
}

///|
/// `end_header`: the object size includes the 24-byte header.
fn asf_mux_end_object(out : Array[Byte], size_pos : Int32) -> Unit {
  asf_mux_put_u64(
    out,
    size_pos,
    (out.length() - (size_pos - 16)).to_int64().reinterpret_as_uint64(),
  )
}

///|
/// `avio_put_str16le`: UTF-16LE text with a terminating NUL.
fn asf_mux_str16le(out : Array[Byte], text : String) -> Unit {
  for c in text {
    let mut v = c.to_int()
    if v >= 0x10000 {
      v -= 0x10000
      let high = 0xD800 | (v >> 10)
      asf_mux_u16(out, high.reinterpret_as_uint())
      v = 0xDC00 | (v & 0x3FF)
    }
    asf_mux_u16(out, v.reinterpret_as_uint())
  }
  asf_mux_u16(out, 0)
}

///|
/// A UTF-16LE string preceded by its 16-bit byte length, as the extended
/// content description stores names and values.
fn asf_mux_str16le_len(out : Array[Byte], text : String) -> Unit {
  asf_mux_u16(out, 0)
  let start = out.length()
  asf_mux_str16le(out, text)
  asf_mux_put_u16(
    out,
    start - 2,
    (out.length() - start).to_int().reinterpret_as_uint(),
  )
}

///|
fn asf_mux_u8(out : Array[Byte], v : Int32) -> Unit {
  out.push(v.to_byte())
}

///|
fn asf_mux_u16(out : Array[Byte], v : UInt32) -> Unit {
  out.push(v.to_byte())
  out.push((v >> 8).to_byte())
}

///|
fn asf_mux_u32(out : Array[Byte], v : UInt32) -> Unit {
  asf_mux_u16(out, v)
  asf_mux_u16(out, v >> 16)
}

///|
fn asf_mux_u64(out : Array[Byte], v : UInt64) -> Unit {
  asf_mux_u32(out, v.to_uint())
  asf_mux_u32(out, (v >> 32).to_uint())
}

///|
/// The low 32 bits of a timestamp, little-endian.
fn asf_mux_u32_i64(out : Array[Byte], v : Int64) -> Unit {
  asf_mux_u16(out, (v & 0xffffL).to_int().reinterpret_as_uint())
  asf_mux_u16(out, ((v >> 16) & 0xffffL).to_int().reinterpret_as_uint())
}

///|
fn asf_mux_put_u16(out : Array[Byte], pos : Int32, v : UInt32) -> Unit {
  out[pos] = v.to_byte()
  out[pos + 1] = (v >> 8).to_byte()
}

///|
fn asf_mux_put_u64(out : Array[Byte], pos : Int32, v : UInt64) -> Unit {
  for i in 0..<8 {
    out[pos + i] = ((v >> (8 * i.to_int())) & 0xFFUL).to_byte()
  }
}

///|
/// Encode mono or stereo PCM as a WMA v1 or v2 (version 1 or 2) file. The
/// packets carry the encoder's one-frame delay shifted away, like FFmpeg's
/// command line writes them.
pub fn DecodedAudio::to_wma(
  self : DecodedAudio,
  version~ : Int32 = 2,
  bit_rate~ : Int32 = 128000,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  let channels = self.channels
  guard channels == 1 || channels == 2 else {
    raise UnsupportedCodec("WMA export requires mono or stereo")
  }
  let encoder = match
    @libavcodec.wma_encoder_new(version, self.sample_rate, channels, bit_rate) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let extradata = encoder.extradata()
  let mux = match
    AsfMuxer::new(
      sample_rate=self.sample_rate,
      channels~,
      bit_rate~,
      block_align=encoder.block_align(),
      codec_tag=if version == 1 { 0x0160U } else { 0x0161U },
      codec_name=if version == 2 { "Windows Media Audio V8" } else { "wmav1" },
      extradata~,
      tags~,
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let frame_size = encoder.frame_size()
  let count = self.samples[0].length()
  guard count > 0 else { raise DecodeError("asf: no PCM samples") }
  // ff_samples_to_time_base in the 1/1000 time base of the muxer; the
  // first packet is one frame early and shifts every timestamp.
  let frame_ms = @libavutil.av_rescale(
    frame_size.to_int64(),
    1000L,
    self.sample_rate.to_int64(),
  )
  let packets = (count + frame_size - 1) / frame_size
  for packet_index in 0..<packets {
    let block : Array[Double] = []
    for i in 0..<(frame_size * channels) {
      let frame = i / channels
      let sample = packet_index * frame_size + frame
      block.push(
        if sample < count {
          self.samples[i % channels][sample]
        } else {
          0.0
        },
      )
    }
    let coded = match encoder.encode_frame(block) {
      Ok(value) => value
      Err(error) => raise DecodeError(error)
    }
    let pts = @libavutil.av_rescale(
        (packet_index.to_int64() - 1L) * frame_size.to_int64(),
        1000L,
        self.sample_rate.to_int64(),
      ) +
      frame_ms
    if mux.write_packet(coded, pts, frame_ms) is Err(error) {
      raise DecodeError(error)
    }
  }
  mux.finish()
}
