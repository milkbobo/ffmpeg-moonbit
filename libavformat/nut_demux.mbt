///|
/// MoonBit port of the FFmpeg 9.0.3 NUT container demuxer
/// (`libavformat/nutdec.c`, `libavformat/nut.c`).
/// Copyright (c) 2004-2007 Michael Niedermayer
/// Copyright (c) 2004-2006 Michael Niedermayer
/// Copyright (c) 2003 Alex Beregszaszi
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
const NUT_MAIN_STARTCODE : UInt64 = 0x4E4D7A561F5F04ADUL

///|
const NUT_STREAM_STARTCODE : UInt64 = 0x4E5311405BF2F9DBUL

///|
const NUT_SYNCPOINT_STARTCODE : UInt64 = 0x4E4BE4ADEECA4569UL

///|
const NUT_INDEX_STARTCODE : UInt64 = 0x4E58DD672F23E64EUL

///|
const NUT_INFO_STARTCODE : UInt64 = 0x4E49AB68B596BA78UL

///|
const NUT_FLAG_KEY : Int32 = 1

///|
const NUT_FLAG_EOR : Int32 = 2

///|
const NUT_FLAG_CODED_PTS : Int32 = 8

///|
const NUT_FLAG_STREAM_ID : Int32 = 16

///|
const NUT_FLAG_SIZE_MSB : Int32 = 32

///|
const NUT_FLAG_CHECKSUM : Int32 = 64

///|
const NUT_FLAG_RESERVED : Int32 = 128

///|
const NUT_FLAG_SM_DATA : Int32 = 256

///|
const NUT_FLAG_HEADER_IDX : Int32 = 1024

///|
const NUT_FLAG_MATCH_TIME : Int32 = 2048

///|
const NUT_FLAG_CODED : Int32 = 4096

///|
const NUT_FLAG_INVALID : Int32 = 8192

///|
const NUT_PIPE : Int32 = 2

///|
const NUT_BROADCAST : Int32 = 1

///|
/// Stream class declared in a NUT stream header.
#derive(Eq)
pub(all) enum NutStreamClass {
  Video
  Audio
  Subtitle
  Data
}

///|
pub extend NutStreamClass with Eq::{not_equal, equal}

///|
/// One stream decoded from a NUT `STREAM_STARTCODE` header.
pub struct NutStream {
  index : Int32
  stream_class : NutStreamClass
  codec : String
  codec_tag : UInt32
  time_base_num : Int32
  time_base_den : Int32
  sample_rate : Int32
  channels : Int32
  width : Int32
  height : Int32
  extradata : Bytes
  tags : Array[(String, String)]
}

///|
/// One demuxed NUT packet. `pos` and `raw_size` point into the container file
/// buffer; `header_idx` indexes `NutDemux::elision_headers` when header elision
/// is active (`packet_data` prepends the elided header automatically).
pub struct NutPacket {
  stream_index : Int32
  pos : Int64
  raw_size : Int32
  size : Int32
  header_idx : Int32
  pts : Int64
  is_keyframe : Bool
  is_eor : Bool
}

///|
/// Opened NUT container (`nutdec.c`).
pub struct NutDemux {
  version : Int32
  minor_version : Int32
  streams : Array[NutStream]
  packets : Array[NutPacket]
  tags : Array[(String, String)]
  elision_headers : Array[Bytes]
  duration_us : Int64
}

///|
/// Extract one packet's complete payload bytes (including any elided header).
pub fn NutDemux::packet_data(
  self : NutDemux,
  data : Bytes,
  packet : NutPacket,
) -> Result[Bytes, String] {
  let start = packet.pos
  let raw_sz = packet.raw_size.to_int64()
  if start < 0L || raw_sz < 0L || start > data.length().to_int64() - raw_sz {
    return Err("nut: packet extends past end of file")
  }
  let hdr = if packet.header_idx > 0 &&
    packet.header_idx < self.elision_headers.length() {
    self.elision_headers[packet.header_idx]
  } else {
    b""
  }
  if hdr.is_empty() {
    return Ok(data[start.to_int():(start + raw_sz).to_int()].to_owned())
  }
  let out : Array[Byte] = []
  for b in hdr {
    out.push(b)
  }
  let s = start.to_int()
  for i in 0..<packet.raw_size {
    out.push(data[s + i])
  }
  Ok(Bytes::from_array(out))
}

///|
/// `nut_probe` in `libavformat/nutdec.c`: search for `MAIN_STARTCODE`.
pub fn av_nut_probe(buf : Bytes) -> Bool {
  let n = buf.length()
  if n <= 8 {
    return false
  }
  let mut i = 0
  while i < n - 8 {
    if buf[i] == b'\x4E' &&
      buf[i + 1] == b'\x4D' &&
      buf[i + 2] == b'\x7A' &&
      buf[i + 3] == b'\x56' &&
      buf[i + 4] == b'\x1F' &&
      buf[i + 5] == b'\x5F' &&
      buf[i + 6] == b'\x04' &&
      buf[i + 7] == b'\xAD' {
      return true
    }
    i = i + 1
  }
  false
}

///|
priv struct NutReader {
  data : Bytes
  mut pos : Int32
}

///|
fn NutReader::eof(self : NutReader) -> Bool {
  self.pos >= self.data.length()
}

///|
fn NutReader::r8(self : NutReader) -> Int32 {
  if self.pos >= self.data.length() {
    return 0
  }
  let v = self.data[self.pos].to_int()
  self.pos = self.pos + 1
  v
}

///|
fn NutReader::rl16(self : NutReader) -> UInt32 {
  let b0 = self.r8().reinterpret_as_uint()
  let b1 = self.r8().reinterpret_as_uint()
  b0 | (b1 << 8)
}

///|
fn NutReader::rl32(self : NutReader) -> UInt32 {
  let b0 = self.r8().reinterpret_as_uint()
  let b1 = self.r8().reinterpret_as_uint()
  let b2 = self.r8().reinterpret_as_uint()
  let b3 = self.r8().reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn NutReader::rb32(self : NutReader) -> UInt32 {
  let b0 = self.r8().reinterpret_as_uint()
  let b1 = self.r8().reinterpret_as_uint()
  let b2 = self.r8().reinterpret_as_uint()
  let b3 = self.r8().reinterpret_as_uint()
  (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

///|
fn NutReader::rb64(self : NutReader) -> UInt64 {
  let hi = self.rb32().to_uint64()
  let lo = self.rb32().to_uint64()
  (hi << 32) | lo
}

///|
fn NutReader::read_varlen(self : NutReader) -> UInt64 {
  let mut val = 0UL
  let mut count = 0
  while !self.eof() && count < 10 {
    let tmp = self.r8()
    val = (val << 7) | (tmp & 0x7F).to_int64().reinterpret_as_uint64()
    count = count + 1
    if (tmp & 0x80) == 0 {
      break
    }
  }
  val
}

///|
fn NutReader::read_s(self : NutReader) -> Int64 {
  let v = self.read_varlen().reinterpret_as_int64() + 1L
  if (v & 1L) != 0L {
    -(v >> 1)
  } else {
    v >> 1
  }
}

///|
fn nut_utf8_string(data : Bytes, start : Int32, len : Int32) -> String {
  let sb = StringBuilder()
  let mut i = 0
  while i < len {
    let b0 = data[start + i].to_int()
    if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < len {
      let b1 = data[start + i + 1].to_int()
      if (b1 & 0xC0) == 0x80 {
        sb.write_char((((b0 & 0x1F) << 6) | (b1 & 0x3F)).unsafe_to_char())
        i = i + 2
      } else {
        sb.write_char(b0.unsafe_to_char())
        i = i + 1
      }
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < len {
      let b1 = data[start + i + 1].to_int()
      let b2 = data[start + i + 2].to_int()
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
        sb.write_char(cp.unsafe_to_char())
        i = i + 3
      } else {
        sb.write_char(b0.unsafe_to_char())
        i = i + 1
      }
    } else {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn NutReader::read_str(self : NutReader) -> Result[String, String] {
  let len = self.read_varlen().to_int()
  if len < 0 || self.pos + len > self.data.length() {
    return Err("nut: truncated string")
  }
  let s = nut_utf8_string(self.data, self.pos, len)
  self.pos = self.pos + len
  Ok(s)
}

///|
fn NutReader::read_fourcc(self : NutReader) -> Result[UInt32, String] {
  let len = self.read_varlen().to_int()
  if len == 2 {
    if self.pos + 2 > self.data.length() {
      return Err("nut: truncated 2-byte codec tag")
    }
    Ok(self.rl16())
  } else if len == 4 {
    if self.pos + 4 > self.data.length() {
      return Err("nut: truncated 4-byte codec tag")
    }
    Ok(self.rl32())
  } else {
    Err("nut: unsupported fourcc length")
  }
}

///|
fn nut_find_any_startcode(data : Bytes, start : Int32) -> (UInt64, Int32) {
  let n = data.length()
  let mut pos = if start < 0 { 0 } else { start }
  let mut state = 0UL
  while pos < n {
    state = (state << 8) | data[pos].to_int().to_int64().reinterpret_as_uint64()
    pos = pos + 1
    if state >> 56 != 0x4EUL {
      continue
    }
    if state == NUT_MAIN_STARTCODE ||
      state == NUT_STREAM_STARTCODE ||
      state == NUT_SYNCPOINT_STARTCODE ||
      state == NUT_INFO_STARTCODE ||
      state == NUT_INDEX_STARTCODE {
      return (state, pos)
    }
  }
  (0UL, n)
}

///|
fn nut_find_startcode(data : Bytes, target : UInt64, start : Int32) -> Int32 {
  let mut cur = start
  while cur < data.length() {
    let (sc, after) = nut_find_any_startcode(data, cur)
    if sc == 0UL {
      return -1
    }
    if sc == target {
      return after - 8
    }
    cur = after
  }
  -1
}

///|
fn nut_u64_be_bytes(v : UInt64) -> Bytes {
  Bytes::from_array([
    ((v >> 56) & 0xFFUL).to_byte(),
    ((v >> 48) & 0xFFUL).to_byte(),
    ((v >> 40) & 0xFFUL).to_byte(),
    ((v >> 32) & 0xFFUL).to_byte(),
    ((v >> 24) & 0xFFUL).to_byte(),
    ((v >> 16) & 0xFFUL).to_byte(),
    ((v >> 8) & 0xFFUL).to_byte(),
    (v & 0xFFUL).to_byte(),
  ])
}

///|
/// Parse NUT packet header (`forward_ptr` + optional `header_checksum`).
/// Returns `(body_start, body_end)` where `body_end` includes the 4-byte
/// packet trailer checksum.
fn nut_get_packet_header(
  r : NutReader,
  startcode : UInt64,
  verify_body_crc : Bool,
) -> Result[(Int32, Int32), String] {
  let fp_start = r.pos
  let size = r.read_varlen().to_int()
  if size < 4 {
    return Err("nut: invalid packet header size")
  }
  if size > 4096 {
    if r.pos + 4 > r.data.length() {
      return Err("nut: truncated header checksum")
    }
    r.pos = r.pos + 4
    let mut crc = ff_crc04C11DB7_update(0U, nut_u64_be_bytes(startcode))
    crc = ff_crc04C11DB7_update(crc, r.data[fp_start:r.pos].to_owned())
    if crc != 0U {
      return Err("nut: packet header checksum mismatch")
    }
  }
  let body_start = r.pos
  let body_end = body_start + size
  if body_end > r.data.length() {
    return Err("nut: packet extends past EOF")
  }
  if verify_body_crc {
    let crc = ff_crc04C11DB7_update(0U, r.data[body_start:body_end].to_owned())
    if crc != 0U {
      return Err("nut: packet body checksum mismatch")
    }
  }
  Ok((body_start, body_end))
}

///|
fn nut_mktag(a : Int32, b : Int32, c : Int32, d : Int32) -> UInt32 {
  (a & 0xFF).reinterpret_as_uint() |
  ((b & 0xFF).reinterpret_as_uint() << 8) |
  ((c & 0xFF).reinterpret_as_uint() << 16) |
  ((d & 0xFF).reinterpret_as_uint() << 24)
}

///|
/// Video fourcc → codec name: `ff_nut_video_tags` first, then the RIFF
/// bitmap tags (`avi_video_codec_name`), as `ff_codec_get_id` is applied to
/// them in `nut.c`.
fn nut_video_codec_from_tag(tag : UInt32) -> String {
  if tag == nut_mktag(72, 69, 86, 67) {
    return "hevc"
  }
  if tag == nut_mktag(86, 80, 57, 48) {
    return "vp9"
  }
  avi_video_codec_name(tag)
}

///|
fn nut_audio_codec_from_tag(tag : UInt32) -> String {
  // 1. ff_nut_audio_tags
  if tag == nut_mktag(32, 68, 70, 80) {
    return "pcm_f32be"
  }
  if tag == nut_mktag(80, 70, 68, 32) {
    return "pcm_f32le"
  }
  if tag == nut_mktag(64, 68, 70, 80) {
    return "pcm_f64be"
  }
  if tag == nut_mktag(80, 70, 68, 64) {
    return "pcm_f64le"
  }
  if tag == nut_mktag(16, 68, 83, 80) {
    return "pcm_s16be"
  }
  if tag == nut_mktag(80, 83, 68, 16) {
    return "pcm_s16le"
  }
  if tag == nut_mktag(24, 68, 83, 80) {
    return "pcm_s24be"
  }
  if tag == nut_mktag(80, 83, 68, 24) {
    return "pcm_s24le"
  }
  if tag == nut_mktag(32, 68, 83, 80) {
    return "pcm_s32be"
  }
  if tag == nut_mktag(80, 83, 68, 32) {
    return "pcm_s32le"
  }
  if tag == nut_mktag(80, 83, 68, 8) {
    return "pcm_s8"
  }
  if tag == nut_mktag(16, 68, 85, 80) {
    return "pcm_u16be"
  }
  if tag == nut_mktag(80, 85, 68, 16) {
    return "pcm_u16le"
  }
  if tag == nut_mktag(24, 68, 85, 80) {
    return "pcm_u24be"
  }
  if tag == nut_mktag(80, 85, 68, 24) {
    return "pcm_u24le"
  }
  if tag == nut_mktag(32, 68, 85, 80) {
    return "pcm_u32be"
  }
  if tag == nut_mktag(80, 85, 68, 32) {
    return "pcm_u32le"
  }
  if tag == nut_mktag(80, 85, 68, 8) {
    return "pcm_u8"
  }
  // 2. ff_nut_audio_extra_tags
  if tag == nut_mktag(65, 76, 65, 87) {
    return "pcm_alaw"
  }
  if tag == nut_mktag(85, 76, 65, 87) {
    return "pcm_mulaw"
  }
  if tag == nut_mktag(77, 80, 51, 32) {
    return "mp3"
  }
  if tag == nut_mktag(79, 112, 117, 115) {
    return "opus"
  }
  if tag == nut_mktag(119, 118, 112, 107) {
    return "wavpack"
  }
  // 3. ff_codec_wav_tags (2-byte tags + common 4-byte audio tags)
  match tag {
    0x0001U => "pcm_s16le"
    0x0002U => "adpcm_ms"
    0x0003U => "pcm_f32le"
    0x0006U => "pcm_alaw"
    0x0007U => "pcm_mulaw"
    0x000AU => "wmavoice"
    0x0011U => "adpcm_ima_wav"
    0x0031U => "gsm_ms"
    0x0045U => "adpcm_g726"
    0x0050U => "mp2"
    0x0055U => "mp3"
    0x00FFU | 0x706DU | 0x1600U | 0x1610U => "aac"
    0x0160U => "wmav1"
    0x0161U => "wmav2"
    0x0162U => "wmapro"
    0x0163U => "wmalossless"
    0x2000U => "ac3"
    0x2001U => "dts"
    0x566FU | 0x674FU | 0x6771U => "vorbis"
    0xA109U => "speex"
    0xF1ACU => "flac"
    _ =>
      if tag == nut_mktag(97, 108, 97, 99) {
        "alac"
      } else if tag == nut_mktag(102, 76, 97, 67) ||
        tag == nut_mktag(70, 76, 65, 67) {
        "flac"
      } else if tag == nut_mktag(115, 112, 120, 32) {
        "speex"
      } else if tag == nut_mktag(109, 112, 52, 97) {
        "aac"
      } else {
        "unknown"
      }
  }
}

///|
fn nut_metadata_key(name : String) -> String {
  match name {
    "Author" => "artist"
    "X-CreationTime" | "CreationTime" => "date"
    "SourceFilename" => "filename"
    "X-Language" => "language"
    "X-Disposition" => "disposition"
    "X-Replaces" => "replaces"
    "X-Depends" => "depends"
    "X-Uses" => "uses"
    "X-UsesFont" => "usesfont"
    _ => name
  }
}

///|
priv struct NutFrameCode {
  mut flags : Int32
  mut stream_id : Int32
  mut size_mul : Int32
  mut size_lsb : Int32
  mut pts_delta : Int32
  mut reserved_count : Int32
  mut header_idx : Int32
}

///|
priv struct NutStreamRuntime {
  mut initialized : Bool
  mut stream_class : NutStreamClass
  mut codec : String
  mut codec_tag : UInt32
  mut time_base_num : Int32
  mut time_base_den : Int32
  mut msb_pts_shift : Int32
  mut last_pts : Int64
  mut sample_rate : Int32
  mut channels : Int32
  mut width : Int32
  mut height : Int32
  mut extradata : Bytes
  tags : Array[(String, String)]
}

///|
fn nut_gcd(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
fn nut_rescale_down(val : Int64, num : Int64, den : Int64) -> Int64 {
  @libavutil.av_rescale_rnd(val, num, den, @libavutil.av_round_down)
}

///|
fn nut_lsb2full(last_pts : Int64, msb_pts_shift : Int32, lsb : Int64) -> Int64 {
  let mask = (1L << msb_pts_shift) - 1L
  let delta = last_pts - mask / 2L
  ((lsb - delta) & mask) + delta
}

///|
fn nut_skip_sm_data(r : NutReader, maxpos : Int32) -> Result[Unit, String] {
  let count = r.read_varlen().to_int()
  for _ in 0..<count {
    if r.pos >= maxpos {
      return Err("nut: sm_data overflow")
    }
    match r.read_str() {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    let val = r.read_s()
    if val == -1L {
      match r.read_str() {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if val == -2L {
      match r.read_str() {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let vlen = r.read_varlen().to_int()
      if vlen < 0 || r.pos + vlen > maxpos {
        return Err("nut: sm_data binary field overflow")
      }
      r.pos = r.pos + vlen
    } else if val == -3L {
      ignore(r.read_s())
    } else if val == -4L {
      ignore(r.read_varlen())
    } else if val < -4L {
      ignore(r.read_s())
    }
  }
  if r.pos > maxpos {
    return Err("nut: sm_data exceeds frame")
  }
  Ok(())
}

///|
fn nut_decode_info(
  r : NutReader,
  streams : Array[NutStreamRuntime],
  file_tags : Array[(String, String)],
) -> Result[Unit, String] {
  let (_, body_end) = match nut_get_packet_header(r, NUT_INFO_STARTCODE, true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let payload_end = body_end - 4
  let stream_id_plus1 = r.read_varlen().to_int()
  let chapter_id = r.read_s()
  ignore(r.read_varlen()) // chapter_start
  ignore(r.read_varlen()) // chapter_len
  let count = r.read_varlen().to_int()
  for _ in 0..<count {
    if r.pos >= payload_end {
      break
    }
    let name = match r.read_str() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let value = r.read_s()
    let mut is_utf8 = false
    let mut str_val = ""
    if value == -1L {
      is_utf8 = true
      str_val = match r.read_str() {
        Ok(s) => s
        Err(e) => return Err(e)
      }
    } else if value == -2L {
      let type_str = match r.read_str() {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      let v = match r.read_str() {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      if type_str == "UTF-8" {
        is_utf8 = true
        str_val = v
      }
    } else if value == -3L {
      ignore(r.read_s())
    } else if value == -4L {
      ignore(r.read_varlen())
    } else if value < -4L {
      ignore(r.read_s())
    }
    if is_utf8 &&
      chapter_id == 0L &&
      stream_id_plus1 <= streams.length() &&
      name != "Disposition" &&
      name != "r_frame_rate" {
      let lower = name.to_lower()
      if lower != "uses" && lower != "depends" && lower != "replaces" {
        let mapped = nut_metadata_key(name)
        if stream_id_plus1 > 0 {
          streams[stream_id_plus1 - 1].tags.push((mapped, str_val))
        } else {
          file_tags.push((mapped, str_val))
        }
      }
    }
  }
  r.pos = body_end
  Ok(())
}

///|
/// Open and demux a NUT container (`nut_read_header` + `nut_read_packet` in
/// `nutdec.c`).
pub fn av_nut_open(data : Bytes) -> Result[NutDemux, String] {
  // 1. Main header
  let main_pos = nut_find_startcode(data, NUT_MAIN_STARTCODE, 0)
  if main_pos < 0 {
    return Err("nut: no main startcode found")
  }
  let r : NutReader = { data, pos: main_pos + 8, }
  let (_, main_end) = match nut_get_packet_header(r, NUT_MAIN_STARTCODE, true) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let main_payload_end = main_end - 4
  let version = r.read_varlen().to_int()
  if version < 2 || version > 4 {
    return Err("nut: unsupported version")
  }
  let minor_version = if version > 3 { r.read_varlen().to_int() } else { 0 }
  let stream_count = r.read_varlen().to_int()
  if stream_count <= 0 || stream_count > 1000 {
    return Err("nut: invalid stream count")
  }
  let mut max_distance = r.read_varlen().to_int()
  if max_distance > 65536 {
    max_distance = 65536
  }
  let tb_count = r.read_varlen().to_int()
  if tb_count <= 0 || tb_count > 1024 {
    return Err("nut: invalid timebase count")
  }
  let tb_num : Array[Int32] = []
  let tb_den : Array[Int32] = []
  for _ in 0..<tb_count {
    let n = r.read_varlen().to_int()
    let d = r.read_varlen().to_int()
    if n <= 0 || d <= 0 || nut_gcd(n.to_int64(), d.to_int64()) != 1L {
      return Err("nut: invalid timebase")
    }
    tb_num.push(n)
    tb_den.push(d)
  }

  // Decode 256-entry frame_code table
  let frame_code : Array[NutFrameCode] = Array::makei(256, _ => {
    flags: NUT_FLAG_INVALID,
    stream_id: 0,
    size_mul: 1,
    size_lsb: 0,
    pts_delta: 0,
    reserved_count: 0,
    header_idx: 0,
  })
  let mut tmp_pts = 0
  let mut tmp_mul = 1
  let mut tmp_stream = 0
  let mut tmp_head_idx = 0
  let mut i = 0
  while i < 256 {
    let tmp_flags = r.read_varlen().to_int()
    let tmp_fields = r.read_varlen().to_int()
    if tmp_fields < 0 {
      return Err("nut: invalid frame_code fields")
    }
    if tmp_fields > 0 {
      tmp_pts = r.read_s().to_int()
    }
    if tmp_fields > 1 {
      tmp_mul = r.read_varlen().to_int()
    }
    if tmp_fields > 2 {
      tmp_stream = r.read_varlen().to_int()
    }
    let tmp_size = if tmp_fields > 3 { r.read_varlen().to_int() } else { 0 }
    let tmp_res = if tmp_fields > 4 { r.read_varlen().to_int() } else { 0 }
    let count = if tmp_fields > 5 {
      r.read_varlen().to_int()
    } else {
      tmp_mul - tmp_size
    }
    if tmp_fields > 6 {
      ignore(r.read_s())
    }
    if tmp_fields > 7 {
      tmp_head_idx = r.read_varlen().to_int()
    }
    let mut extra = tmp_fields
    while extra > 8 {
      if r.eof() {
        return Err("nut: EOF while decoding frame_code table")
      }
      ignore(r.read_varlen())
      extra = extra - 1
    }
    let max_count = 256 - (if i <= 78 { 1 } else { 0 }) - i
    if count <= 0 || count > max_count || tmp_stream >= stream_count {
      return Err("nut: illegal frame_code table entry")
    }
    let mut j = 0
    while j < count {
      if i == 78 {
        frame_code[i].flags = NUT_FLAG_INVALID
        i = i + 1
        continue
      }
      frame_code[i].flags = tmp_flags
      frame_code[i].pts_delta = tmp_pts
      frame_code[i].stream_id = tmp_stream
      frame_code[i].size_mul = tmp_mul
      frame_code[i].size_lsb = tmp_size + j
      frame_code[i].reserved_count = tmp_res
      frame_code[i].header_idx = tmp_head_idx
      j = j + 1
      i = i + 1
    }
  }

  // Optional header elision table
  let elision_headers : Array[Bytes] = [b""]
  if main_payload_end > r.pos {
    let hcount = r.read_varlen().to_int()
    if hcount < 0 || hcount >= 128 {
      return Err("nut: invalid elision header count")
    }
    for _ in 0..<hcount {
      let hlen = r.read_varlen().to_int()
      if hlen <= 0 || hlen >= 256 || r.pos + hlen > main_payload_end {
        return Err("nut: invalid elision header length")
      }
      elision_headers.push(data[r.pos:r.pos + hlen].to_owned())
      r.pos = r.pos + hlen
    }
  }
  let nut_flags = if version > 3 && main_payload_end > r.pos {
    r.read_varlen().to_int()
  } else {
    0
  }
  r.pos = main_end

  // 2. Stream headers
  let streams : Array[NutStreamRuntime] = Array::makei(stream_count, _ => {
    initialized: false,
    stream_class: Data,
    codec: "unknown",
    codec_tag: 0U,
    time_base_num: 1,
    time_base_den: 1,
    msb_pts_shift: 0,
    last_pts: 0L,
    sample_rate: 0,
    channels: 0,
    width: 0,
    height: 0,
    extradata: b"",
    tags: [],
  })
  let mut scan = 0
  let mut init_streams = 0
  while init_streams < stream_count {
    let spos = nut_find_startcode(data, NUT_STREAM_STARTCODE, scan)
    if spos < 0 {
      return Err("nut: missing stream header")
    }
    scan = spos + 1
    r.pos = spos + 8
    let (_, send) = match nut_get_packet_header(r, NUT_STREAM_STARTCODE, true) {
      Ok(v) => v
      Err(_) => continue
    }
    let sid = r.read_varlen().to_int()
    if sid < 0 || sid >= stream_count || streams[sid].initialized {
      continue
    }
    let st = streams[sid]
    let sclass = r.read_varlen().to_int()
    let tag = match r.read_fourcc() {
      Ok(t) => t
      Err(e) => return Err(e)
    }
    st.codec_tag = tag
    if sclass == 0 {
      st.stream_class = Video
      st.codec = nut_video_codec_from_tag(tag)
    } else if sclass == 1 {
      st.stream_class = Audio
      st.codec = nut_audio_codec_from_tag(tag)
    } else if sclass == 2 {
      st.stream_class = Subtitle
      st.codec = "subtitle"
    } else if sclass == 3 {
      st.stream_class = Data
      st.codec = "data"
    } else {
      return Err("nut: unknown stream class")
    }
    let tbid = r.read_varlen().to_int()
    if tbid < 0 || tbid >= tb_count {
      return Err("nut: invalid stream time_base_id")
    }
    st.time_base_num = tb_num[tbid]
    st.time_base_den = tb_den[tbid]
    st.msb_pts_shift = r.read_varlen().to_int()
    if st.msb_pts_shift < 0 || st.msb_pts_shift >= 16 {
      return Err("nut: invalid msb_pts_shift")
    }
    ignore(r.read_varlen()) // max_pts_distance
    ignore(r.read_varlen()) // decode_delay
    ignore(r.read_varlen()) // stream flags
    let extra_sz = r.read_varlen().to_int()
    if extra_sz < 0 || r.pos + extra_sz > send - 4 {
      return Err("nut: invalid extradata size")
    }
    if extra_sz > 0 {
      st.extradata = data[r.pos:r.pos + extra_sz].to_owned()
      r.pos = r.pos + extra_sz
    }
    if sclass == 0 {
      st.width = r.read_varlen().to_int()
      st.height = r.read_varlen().to_int()
      ignore(r.read_varlen()) // sar_num
      ignore(r.read_varlen()) // sar_den
      ignore(r.read_varlen()) // csp
    } else if sclass == 1 {
      st.sample_rate = r.read_varlen().to_int()
      ignore(r.read_varlen()) // samplerate_den
      st.channels = r.read_varlen().to_int()
      if st.sample_rate <= 0 || st.channels <= 0 {
        return Err("nut: invalid audio stream parameters")
      }
    }
    st.initialized = true
    init_streams = init_streams + 1
  }

  // 3. Initial info headers until first SYNCPOINT
  let file_tags : Array[(String, String)] = []
  let mut info_scan = 0
  let mut first_sp_after = -1
  while true {
    let (sc, after) = nut_find_any_startcode(data, info_scan)
    info_scan = after
    if sc == 0UL {
      return Err("nut: EOF before first syncpoint")
    }
    if sc == NUT_SYNCPOINT_STARTCODE {
      first_sp_after = after
      break
    }
    if sc == NUT_INFO_STARTCODE {
      r.pos = after
      ignore(nut_decode_info(r, streams, file_tags))
    }
  }

  // 4. Optional index at end of file for duration
  let mut duration_us = -1L
  if data.length() >= 20 {
    r.pos = data.length() - 12
    let idx_ptr = r.rb64().reinterpret_as_int64()
    if idx_ptr > 12L && idx_ptr <= data.length().to_int64() {
      r.pos = (data.length().to_int64() - idx_ptr).to_int()
      if r.rb64() == NUT_INDEX_STARTCODE {
        match nut_get_packet_header(r, NUT_INDEX_STARTCODE, true) {
          Ok(_) => {
            let max_pts = r.read_varlen().reinterpret_as_int64()
            let tbi = (max_pts % tb_count.to_int64()).to_int()
            let pts_val = max_pts / tb_count.to_int64()
            duration_us = nut_rescale_down(
              pts_val,
              tb_num[tbi].to_int64() * 1000000L,
              tb_den[tbi].to_int64(),
            )
          }
          Err(_) => ()
        }
      }
    }
  }

  // 5. Demux packets starting from the first syncpoint (`nut_read_packet`)
  let packets : Array[NutPacket] = []
  r.pos = first_sp_after
  let mut next_sc = NUT_SYNCPOINT_STARTCODE
  let mut last_sp_pos = first_sp_after - 8
  while true {
    let mut fc = 0
    let mut sc = next_sc
    next_sc = 0UL
    if sc == 0UL {
      if r.eof() {
        break
      }
      fc = r.r8()
      if fc == 78 {
        if r.pos + 7 > data.length() {
          break
        }
        sc = 0x4EUL
        for _ in 0..<7 {
          sc = (sc << 8) | r.r8().to_int64().reinterpret_as_uint64()
        }
      }
    }
    if sc == NUT_MAIN_STARTCODE ||
      sc == NUT_STREAM_STARTCODE ||
      sc == NUT_INDEX_STARTCODE {
      match nut_get_packet_header(r, sc, false) {
        Ok((_, bend)) => r.pos = bend
        Err(_) => break
      }
      continue
    }
    if sc == NUT_INFO_STARTCODE {
      match nut_decode_info(r, streams, file_tags) {
        Ok(_) => ()
        Err(_) => break
      }
      continue
    }
    if sc == NUT_SYNCPOINT_STARTCODE {
      last_sp_pos = r.pos - 8
      let (_, sp_end) = match
        nut_get_packet_header(r, NUT_SYNCPOINT_STARTCODE, true) {
        Ok(v) => v
        Err(_) => break
      }
      let gpts = r.read_varlen().reinterpret_as_int64()
      ignore(r.read_varlen()) // back_ptr_div16
      let tbi = (gpts % tb_count.to_int64()).to_int()
      let sp_val = gpts / tb_count.to_int64()
      let sp_num = tb_num[tbi].to_int64()
      let sp_den = tb_den[tbi].to_int64()
      for st in streams {
        st.last_pts = nut_rescale_down(
          sp_val,
          sp_num * st.time_base_den.to_int64(),
          sp_den * st.time_base_num.to_int64(),
        )
      }
      if (nut_flags & NUT_BROADCAST) != 0 {
        ignore(r.read_varlen())
      }
      r.pos = sp_end
      if r.eof() {
        break
      }
      fc = r.r8()
      if fc == 78 {
        r.pos = r.pos - 1
        continue
      }
    } else if sc != 0UL {
      // Unknown startcode: try resync to next valid startcode
      let (resc, after) = nut_find_any_startcode(data, last_sp_pos + 1)
      if resc == 0UL {
        break
      }
      r.pos = after
      next_sc = resc
      continue
    }

    // Decode frame header + payload (`decode_frame_header` + `decode_frame`)
    let entry = frame_code[fc]
    let mut flags = entry.flags
    if (flags & NUT_FLAG_INVALID) != 0 {
      break
    }
    if (flags & NUT_FLAG_CODED) != 0 {
      flags = flags ^ r.read_varlen().to_int()
    }
    let sid = if (flags & NUT_FLAG_STREAM_ID) != 0 {
      r.read_varlen().to_int()
    } else {
      entry.stream_id
    }
    if sid < 0 || sid >= stream_count {
      return Err("nut: invalid frame stream_id")
    }
    let st = streams[sid]
    let pts = if (flags & NUT_FLAG_CODED_PTS) != 0 {
      let coded_pts = r.read_varlen().reinterpret_as_int64()
      let shift_lim = 1L << st.msb_pts_shift
      if coded_pts < shift_lim {
        nut_lsb2full(st.last_pts, st.msb_pts_shift, coded_pts)
      } else {
        coded_pts - shift_lim
      }
    } else {
      st.last_pts + entry.pts_delta.to_int64()
    }
    let mut size = entry.size_lsb
    if (flags & NUT_FLAG_SIZE_MSB) != 0 {
      size = size + entry.size_mul * r.read_varlen().to_int()
    }
    if (flags & NUT_FLAG_MATCH_TIME) != 0 {
      ignore(r.read_s())
    }
    let mut hidx = if (flags & NUT_FLAG_HEADER_IDX) != 0 {
      r.read_varlen().to_int()
    } else {
      entry.header_idx
    }
    let res_cnt = if (flags & NUT_FLAG_RESERVED) != 0 {
      r.read_varlen().to_int()
    } else {
      entry.reserved_count
    }
    for _ in 0..<res_cnt {
      ignore(r.read_varlen())
    }
    if hidx < 0 || hidx >= elision_headers.length() {
      return Err("nut: invalid header_idx")
    }
    if size > 4096 {
      hidx = 0
    }
    let hdr_len = elision_headers[hidx].length()
    size = size - hdr_len
    if size < 0 {
      return Err("nut: negative payload size")
    }
    if (flags & NUT_FLAG_CHECKSUM) != 0 {
      ignore(r.rb32())
    }
    let _ = nut_flags & NUT_PIPE
    let _ = max_distance
    st.last_pts = pts

    let payload_start = r.pos
    if payload_start + size > data.length() {
      size = data.length() - payload_start
    }
    let frame_end = payload_start + size
    if (flags & NUT_FLAG_SM_DATA) != 0 {
      match nut_skip_sm_data(r, frame_end) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      match nut_skip_sm_data(r, frame_end) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    let data_pos = r.pos
    let raw_size = frame_end - data_pos
    r.pos = frame_end
    packets.push({
      stream_index: sid,
      pos: data_pos.to_int64(),
      raw_size,
      size: raw_size + hdr_len,
      header_idx: hidx,
      pts,
      is_keyframe: (flags & NUT_FLAG_KEY) != 0,
      is_eor: (flags & NUT_FLAG_EOR) != 0,
    })
  }

  let out_streams : Array[NutStream] = Array::makei(stream_count, idx => {
    let st = streams[idx]
    {
      index: idx,
      stream_class: st.stream_class,
      codec: st.codec,
      codec_tag: st.codec_tag,
      time_base_num: st.time_base_num,
      time_base_den: st.time_base_den,
      sample_rate: st.sample_rate,
      channels: st.channels,
      width: st.width,
      height: st.height,
      extradata: st.extradata,
      tags: st.tags,
    }
  })

  Ok({
    version,
    minor_version,
    streams: out_streams,
    packets,
    tags: file_tags,
    elision_headers,
    duration_us,
  })
}
