///|
/// MP3 file muxer from FFmpeg 9.0.3 `mp3enc.c`, `id3v2enc.c` and `id3v1.c`
/// (LGPL-2.1-or-later): an optional ID3v2 tag, a Xing/Info frame carrying the
/// LAME gapless extension, the audio frames and an optional ID3v1 tag.
/// Copyright (c) 2003 Fabrice Bellard
pub struct Mp3Muxer {
  priv output : Array[Byte]
  priv version : Int32
  priv write_id3v1 : Bool
  /// Metadata after FFmpeg's generic-to-native key conversion.
  priv tags : Array[(String, String)]
  /// Offset of the `Xing`/`Info` string in the output; 0 when there is none.
  priv mut xing_offset : Int32
  priv mut xing_frame_offset : Int32
  priv mut xing_frame_size : Int32
  priv mut audio_crc : UInt32
  priv mut audio_size : UInt32
  priv mut frames : Int32
  priv mut size : Int32
  priv mut want : UInt32
  priv mut seen : UInt32
  priv mut pos : UInt32
  priv bag : FixedArray[UInt64]
  priv mut initial_bitrate : Int32
  priv mut has_variable_bitrate : Bool
  priv mut delay : Int32
  priv mut padding : Int32
}

///|
/// `AV_CRC_16_ANSI_LE`, the CRC of the LAME tag and the audio data. */
fn mp3_mux_crc_table() -> FixedArray[UInt32] {
  @libavutil.av_crc_get_table(@libavutil.Crc16AnsiLe).unwrap()
}

///|
/// `XING_NUM_BAGS`. */
let mp3_xing_num_bags : Int32 = 400

///|
/// Size of the Xing/LAME data, starting from the Xing tag. */
let mp3_xing_size : Int32 = 156

///|
/// Create an MP3 file muxer. `bit_rate` is the encoder's nominal bit rate,
/// which selects the dummy header of the Xing frame. `tags` use generic
/// keys (`title`, `artist`, `album`, `track`, `genre`, `date`, ...);
/// `cover` is an attached picture's MIME type and bytes.
pub fn Mp3Muxer::new(
  sample_rate~ : Int32,
  channels~ : Int32,
  bit_rate~ : Int32,
  id3v2_version~ : Int32 = 4,
  write_id3v1~ : Bool = false,
  write_xing~ : Bool = true,
  tags~ : Array[(String, String)] = [],
  cover~ : (String, Bytes)? = None,
  cover_type~ : Int32 = 3,
  encoder~ : String = "Lavf",
) -> Result[Mp3Muxer, String] {
  guard id3v2_version == 0 || id3v2_version == 3 || id3v2_version == 4 else {
    return Err("mp3: ID3v2 version must be 0, 3 or 4")
  }
  guard cover is None || id3v2_version != 0 else {
    return Err("mp3: attached pictures require an ID3v2 header")
  }
  let entries : Array[(String, String)] = []
  for pair in tags {
    let key = id3v2_mux_conv(pair.0, id3v2_mux_conv34)
    if id3v2_version == 3 && key.to_lower() == "date" {
      for split in id3v2_mux_split_date(pair.1) {
        entries.push(split)
      }
    } else if id3v2_version == 4 {
      entries.push((id3v2_mux_conv(key, id3v2_mux_conv4), pair.1))
    } else {
      entries.push((key, pair.1))
    }
  }
  let mux : Mp3Muxer = {
    output: [],
    version: id3v2_version,
    write_id3v1,
    tags: entries,
    xing_offset: 0,
    xing_frame_offset: 0,
    xing_frame_size: 0,
    audio_crc: 0U,
    audio_size: 0U,
    frames: 0,
    size: 0,
    want: 0U,
    seen: 0U,
    pos: 0U,
    bag: FixedArray::makei(mp3_xing_num_bags.to_int(), _ => 0UL),
    initial_bitrate: 0,
    has_variable_bitrate: false,
    delay: 0,
    padding: 0,
  }
  if id3v2_version != 0 {
    mux.mp3_write_id3v2(cover, cover_type)
  }
  if write_xing {
    match mux.mp3_write_xing(sample_rate, channels, bit_rate, encoder) {
      Err(error) => return Err(error)
      Ok(_) => ()
    }
  }
  Ok(mux)
}

///|
/// Append one MPEG audio frame. `skip_samples` and `discard_samples` mirror
/// the packet's skip-samples side data: the encoder delay of the first
/// packet and the trailing padding of the last one become the LAME tag.
pub fn Mp3Muxer::write_packet(
  self : Mp3Muxer,
  packet : Bytes,
  skip_samples~ : Int32 = -1,
  discard_samples~ : Int32 = -1,
) -> Result[Unit, String] {
  if packet.length() >= 4 {
    match @libavcodec.avpriv_mpegaudio_decode_header(rb32(packet, 0)) {
      Ok(mpah) => {
        if self.initial_bitrate == 0 {
          self.initial_bitrate = mpah.bit_rate
        }
        if mpah.bit_rate == 0 || self.initial_bitrate != mpah.bit_rate {
          self.has_variable_bitrate = true
        }
      }
      Err(_) => ()
    }
    if self.xing_offset != 0 {
      self.mp3_xing_add_frame(packet.length())
      self.audio_size += packet.length().reinterpret_as_uint()
      self.audio_crc = @libavutil.av_crc(
        mp3_mux_crc_table(),
        self.audio_crc,
        packet,
      )
      if skip_samples >= 0 || discard_samples >= 0 {
        self.padding = (discard_samples.max(0) + 529).max(0)
        if self.delay == 0 {
          self.delay = (skip_samples.max(0) - 529).max(0)
        }
      } else {
        self.padding = 0
      }
    }
  }
  for byte in packet {
    self.output.push(byte)
  }
  Ok(())
}

///|
/// Finish the file: ID3v1 tag, then the completed Xing/Info frame.
pub fn Mp3Muxer::finish(self : Mp3Muxer) -> Bytes {
  if self.write_id3v1 {
    let tag = mp3_id3v1_create_tag(self.tags)
    if tag.length() != 0 {
      for byte in tag {
        self.output.push(byte)
      }
    }
  }
  if self.xing_offset != 0 {
    self.mp3_update_xing()
  }
  Bytes::from_array(self.output)
}

///|
/// `mp3_write_xing`: write an empty XING header and initialize its data.
fn Mp3Muxer::mp3_write_xing(
  self : Mp3Muxer,
  sample_rate : Int32,
  channels : Int32,
  bit_rate : Int32,
  encoder : String,
) -> Result[Unit, String] {
  let out = self.output
  let mut ver = -1
  let mut srate_idx = 0
  for i, base_freq in @libavcodec.ff_mpa_freq_tab {
    if sample_rate == base_freq {
      ver = 0x3 // MPEG 1
    } else if sample_rate == base_freq / 2 {
      ver = 0x2 // MPEG 2
    } else if sample_rate == base_freq / 4 {
      ver = 0x0 // MPEG 2.5
    } else {
      continue
    }
    srate_idx = i
    break
  }
  guard ver >= 0 else {
    return Err("mp3: unsupported sample rate, cannot write a Xing header")
  }
  guard channels == 1 || channels == 2 else {
    return Err("mp3: Xing header requires mono or stereo")
  }
  // Dummy MPEG audio header: sync, version, layer 3, no CRC.
  let mut header : UInt32 = 0xFF000000U |
    (((0x7 << 5) | (ver << 3) | (0x1 << 1) | 0x1) << 16).reinterpret_as_uint() |
    (srate_idx << 2 << 8).reinterpret_as_uint() |
    ((if channels == 1 { 3 } else { 0 }) << 6).reinterpret_as_uint()
  let mut best_bitrate_idx = -1
  let mut best_bitrate_error = 0x7fffffff
  for bitrate_idx = 1; bitrate_idx < 15; bitrate_idx = bitrate_idx + 1 {
    let rate = 1000 *
      @libavcodec.ff_mpa_bitrate_tab[if ver != 3 { 1 } else { 0 }][2][bitrate_idx]
    let error = (rate - bit_rate).abs()
    if error < best_bitrate_error {
      best_bitrate_error = error
      best_bitrate_idx = bitrate_idx
    }
  }
  let mut frame_size = 0
  let mut tag_offset = 0
  for bitrate_idx = best_bitrate_idx
      bitrate_idx < 15
      bitrate_idx = bitrate_idx + 1 {
    let mask = (bitrate_idx << 12).reinterpret_as_uint()
    header = header | mask
    let mpah = match @libavcodec.avpriv_mpegaudio_decode_header(header) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    tag_offset = xing_offset(mpah) + 4
    if tag_offset + mp3_xing_size <= mpah.frame_size {
      frame_size = mpah.frame_size
      break
    }
    header = header & (mask ^ 0xFFFFFFFFU)
  }
  guard frame_size != 0 else {
    return Err("mp3: no bitrate index fits the Xing header")
  }
  mp3_mux_wb32(out, header)
  for _ in 0..<(tag_offset - 4) {
    out.push(0)
  }
  self.xing_offset = out.length()
  for c in "Xing" {
    out.push(c.to_int().to_byte())
  }
  mp3_mux_wb32(out, 0x01 | 0x02 | 0x04 | 0x08) // frames / size / TOC / quality
  self.size = frame_size
  self.want = 1
  self.seen = 0
  self.pos = 0
  mp3_mux_wb32(out, 0) // frames
  mp3_mux_wb32(out, 0) // bytes
  for i in 0..<100 {
    out.push((255 * i / 100).to_byte())
  }
  mp3_mux_wb32(out, 0) // vbr quality
  let enc = utf8_from_string(encoder)
  for i in 0..<9 {
    out.push(if i < enc.length() { enc[i] } else { b'\x00' })
  }
  out.push(0) // tag revision / vbr method
  out.push(0) // lowpass filter
  for _ in 0..<8 {
    out.push(0) // replaygain
  }
  out.push(0) // encoding flags
  out.push(0) // abr / minimal bitrate
  mp3_mux_wb24(out, 0) // encoder delay/padding
  out.push(0) // misc
  out.push(0) // mp3gain
  mp3_mux_wb16(out, 0) // preset
  mp3_mux_wb32(out, 0) // music length
  mp3_mux_wb16(out, 0) // music crc
  mp3_mux_wb16(out, 0) // tag crc
  for _ in 0..<(frame_size - tag_offset - mp3_xing_size) {
    out.push(0)
  }
  self.xing_frame_offset = out.length() - frame_size
  self.xing_frame_size = frame_size
  self.audio_size = frame_size.reinterpret_as_uint()
  Ok(())
}

///|
/// `mp3_xing_add_frame`, following LAME's `VbrTag.c`.
fn Mp3Muxer::mp3_xing_add_frame(self : Mp3Muxer, packet_size : Int32) -> Unit {
  self.frames += 1
  self.seen += 1
  self.size += packet_size
  if self.want == self.seen {
    self.bag[self.pos.reinterpret_as_int()] = self.size
      .to_int64()
      .reinterpret_as_uint64()
    self.pos += 1
    if self.pos == mp3_xing_num_bags.reinterpret_as_uint() {
      // Shrink the table to half size by throwing away each second bag,
      // then double the wanted amount per bag.
      for i = 1; i < mp3_xing_num_bags; i = i + 2 {
        self.bag[i / 2] = self.bag[i]
      }
      self.want *= 2
      self.pos = (mp3_xing_num_bags / 2).reinterpret_as_uint()
    }
    self.seen = 0
  }
}

///|
/// `mp3_update_xing`: fill in the counts, TOC, delay/padding and CRCs.
fn Mp3Muxer::mp3_update_xing(self : Mp3Muxer) -> Unit {
  let out = self.output
  let frame = self.xing_frame_offset
  let xing = self.xing_offset
  // Replace "Xing" with "Info" for CBR files.
  if !self.has_variable_bitrate {
    out[xing] = b'I'
    out[xing + 1] = b'n'
    out[xing + 2] = b'f'
    out[xing + 3] = b'o'
  }
  mp3_mux_put_be32(out, xing + 8, self.frames.reinterpret_as_uint())
  mp3_mux_put_be32(out, xing + 12, self.size.reinterpret_as_uint())
  let toc = xing + 16
  out[toc] = 0
  for i in 1..<100 {
    let j = (i.reinterpret_as_uint() * self.pos / 100U).reinterpret_as_int()
    let seek_point = 256UL *
      self.bag[j] /
      self.size.to_int64().reinterpret_as_uint64()
    out[toc + i] = (if seek_point > 255UL { 255UL } else { seek_point }).to_byte()
  }
  let delay = self.delay.min(0xfff)
  let padding = self.padding.min(0xfff)
  let pads = ((delay << 12) + padding).reinterpret_as_uint()
  out[xing + 141] = (pads >> 16).to_byte()
  mp3_mux_put_be16(out, xing + 142, pads)
  mp3_mux_put_be32(out, xing + 148, self.audio_size)
  mp3_mux_put_be16(out, xing + 152, self.audio_crc & 0xffffU)
  let table = mp3_mux_crc_table()
  // FFmpeg checksums the first 190 bytes of the frame buffer.
  let probed : Array[Byte] = []
  for i in 0..<190 {
    probed.push(if i < self.xing_frame_size { out[frame + i] } else { b'\x00' })
  }
  let tag_crc = @libavutil.av_crc(table, 0U, Bytes::from_array(probed))
  mp3_mux_put_be16(out, xing + 154, tag_crc)
}

///|
/// `ff_id3v2_start`, `write_metadata`, `ff_id3v2_write_apic` and
/// `ff_id3v2_finish` for a file built in memory.
fn Mp3Muxer::mp3_write_id3v2(
  self : Mp3Muxer,
  cover : (String, Bytes)?,
  cover_type : Int32,
) -> Unit {
  let out = self.output
  for c in "ID3" {
    out.push(c.to_int().to_byte())
  }
  out.push(self.version.to_byte())
  out.push(0) // revision
  out.push(0) // flags
  let size_pos = out.length()
  mp3_mux_wb32(out, 0)
  let enc = if self.version == 3 { 1 } else { 3 }
  let version_tags = if self.version == 3 {
    id3v2_mux_tags3
  } else {
    id3v2_mux_tags4
  }
  let mut len = 0
  for pair in self.tags {
    let key = pair.0
    let known = key.length() == 4 &&
      key[0] == 'T' &&
      (id3v2_mux_tags.contains(key) || version_tags.contains(key))
    len += if known {
      id3v2_mux_ttag(out, self.version, [pair.1], key, enc)
    } else {
      id3v2_mux_ttag(out, self.version, [key, pair.1], "TXXX", enc)
    }
  }
  match cover {
    Some(
      (
        mime,
        // An empty description is ASCII, so ID3v2.3 uses ISO-8859-1 for it.
        data,
      ),
    ) => {
      let body : Array[Byte] = [
        if self.version == 3 {
          b'\x00'
        } else {
          b'\x03'
        },
      ]
      for byte in utf8_from_string(mime) {
        body.push(byte)
      }
      body.push(0)
      body.push(cover_type.to_byte())
      body.push(0)
      for byte in data {
        body.push(byte)
      }
      len += id3v2_mux_frame(out, self.version, "APIC", body)
    }
    None => ()
  }
  // The minimum padding of 10 is an arbitrary amount that fixes cover art
  // display with some software.
  for _ in 0..<10 {
    out.push(0)
  }
  len += 10
  mp3_mux_syncsafe(out, size_pos, len)
}

///|
/// `ff_id3v2_tags`: frames valid in every ID3v2.3/2.4 version. */
let id3v2_mux_tags : Array[String] = [
  "TALB", "TBPM", "TCOM", "TCON", "TCOP", "TDLY", "TENC", "TEXT", "TFLT", "TIT1",
  "TIT2", "TIT3", "TKEY", "TLAN", "TLEN", "TMED", "TOAL", "TOFN", "TOLY", "TOPE",
  "TOWN", "TPE1", "TPE2", "TPE3", "TPE4", "TPOS", "TPUB", "TRCK", "TRSN", "TRSO",
  "TSRC", "TSSE",
]

///|
/// `ff_id3v2_4_tags`. */
let id3v2_mux_tags4 : Array[String] = [
  "TDEN", "TDOR", "TDRC", "TDRL", "TDTG", "TIPL", "TMCL", "TMOO", "TPRO", "TSOA",
  "TSOP", "TSOT", "TSST",
]

///|
/// `ff_id3v2_3_tags`. */
let id3v2_mux_tags3 : Array[String] = [
  "TDAT", "TIME", "TORY", "TRDA", "TSIZ", "TYER",
]

///|
/// `ff_id3v2_34_metadata_conv` as (generic, native). */
let id3v2_mux_conv34 : Array[(String, String)] = [
  ("album", "TALB"),
  ("composer", "TCOM"),
  ("genre", "TCON"),
  ("copyright", "TCOP"),
  ("encoded_by", "TENC"),
  ("title", "TIT2"),
  ("language", "TLAN"),
  ("artist", "TPE1"),
  ("album_artist", "TPE2"),
  ("performer", "TPE3"),
  ("disc", "TPOS"),
  ("publisher", "TPUB"),
  ("track", "TRCK"),
  ("encoder", "TSSE"),
  ("lyrics", "USLT"),
]

///|
/// `ff_id3v2_4_metadata_conv` as (generic, native). */
let id3v2_mux_conv4 : Array[(String, String)] = [
  ("compilation", "TCMP"),
  ("date", "TDRC"),
  ("date", "TDRL"),
  ("creation_time", "TDEN"),
  ("album-sort", "TSOA"),
  ("artist-sort", "TSOP"),
  ("title-sort", "TSOT"),
  ("disc_subtitle", "TSST"),
  ("grouping", "TIT1"),
]

///|
/// `id3v2_put_ttag`: one text frame holding one or two strings.
fn id3v2_mux_ttag(
  out : Array[Byte],
  version : Int32,
  text : Array[String],
  id : String,
  enc : Int32,
) -> Int32 {
  let mut enc = enc
  // Use UTF-16 only for strings that are not ASCII-only.
  if enc == 1 {
    let mut ascii = true
    for s in text {
      if !id3v2_mux_is_ascii(s) {
        ascii = false
      }
    }
    if ascii {
      enc = 0
    }
  }
  let body : Array[Byte] = [enc.to_byte()]
  for s in text {
    id3v2_mux_string(body, s, enc)
  }
  id3v2_mux_frame(out, version, id, body)
}

///|
fn id3v2_mux_is_ascii(text : String) -> Bool {
  for byte in utf8_from_string(text) {
    if byte == b'\x00' {
      return true
    }
    if byte.to_int() >= 128 {
      return false
    }
  }
  true
}

///|
/// `id3v2_encode_string`: a NUL-terminated string, UTF-16LE with BOM or
/// single-byte (ISO-8859-1 / UTF-8).
fn id3v2_mux_string(out : Array[Byte], text : String, enc : Int32) -> Unit {
  if enc == 1 {
    out.push(0xFF)
    out.push(0xFE)
    for c in text {
      let mut v = c.to_int()
      if v >= 0x10000 {
        v -= 0x10000
        let high = 0xD800 | (v >> 10)
        out.push((high & 0xFF).to_byte())
        out.push((high >> 8).to_byte())
        v = 0xDC00 | (v & 0x3FF)
      }
      out.push((v & 0xFF).to_byte())
      out.push((v >> 8).to_byte())
    }
    out.push(0)
    out.push(0)
  } else {
    for byte in utf8_from_string(text) {
      out.push(byte)
    }
    out.push(0)
  }
}

///|
/// One ID3v2 frame: id, size, empty flags, payload. Returns the frame length.
fn id3v2_mux_frame(
  out : Array[Byte],
  version : Int32,
  id : String,
  body : Array[Byte],
) -> Int32 {
  for c in id {
    out.push(c.to_int().to_byte())
  }
  // ID3v2.3 frame sizes are not sync-safe.
  if version == 3 {
    mp3_mux_wb32(out, body.length().reinterpret_as_uint())
  } else {
    mp3_mux_push_syncsafe(out, body.length().reinterpret_as_uint())
  }
  out.push(0)
  out.push(0)
  for byte in body {
    out.push(byte)
  }
  body.length() + 10
}

///|
/// `ff_metadata_conv` for one key: the matching generic key becomes native.
fn id3v2_mux_conv(key : String, table : Array[(String, String)]) -> String {
  let lower = key.to_lower()
  for pair in table {
    if pair.0 == lower {
      return pair.1
    }
  }
  key
}

///|
/// `id3v2_3_metadata_split_date`: "YYYY-MM-DD" becomes TYER plus TDAT (DDMM).
fn id3v2_mux_split_date(value : String) -> Array[(String, String)] {
  let chars = value.to_array()
  let at = fn(i : Int32) -> Char {
    if i < chars.length() {
      chars[i]
    } else {
      '\u{0}'
    }
  }
  let digit = fn(c : Char) -> Bool { c >= '0' && c <= '9' }
  let mut i = 0
  while i < chars.length() && digit(chars[i]) {
    i += 1
  }
  let out : Array[(String, String)] = []
  if at(i) != '\u{0}' && at(i) != '-' {
    out.push(("date", value))
    return out
  }
  out.push(("TYER", String::from_array(chars[:chars.length().min(4)])))
  if at(i) == '-' &&
    digit(at(i + 1)) &&
    at(i + 1) <= '1' &&
    digit(at(i + 2)) &&
    at(i + 3) == '-' &&
    digit(at(i + 4)) &&
    at(i + 4) <= '3' &&
    digit(at(i + 5)) &&
    (at(i + 6) == '\u{0}' || at(i + 6) == ' ') {
    out.push(
      ("TDAT", String::from_array([at(i + 4), at(i + 5), at(i + 1), at(i + 2)])),
    )
  }
  out
}

///|
/// `id3v2_put_size`, appended. */
fn mp3_mux_push_syncsafe(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 21) & 0x7F).to_byte())
  out.push(((v >> 14) & 0x7F).to_byte())
  out.push(((v >> 7) & 0x7F).to_byte())
  out.push((v & 0x7F).to_byte())
}

///|
/// `id3v2_put_size` at an existing position. */
fn mp3_mux_syncsafe(out : Array[Byte], pos : Int32, v : Int32) -> Unit {
  out[pos] = ((v >> 21) & 0x7F).to_byte()
  out[pos + 1] = ((v >> 14) & 0x7F).to_byte()
  out[pos + 2] = ((v >> 7) & 0x7F).to_byte()
  out[pos + 3] = (v & 0x7F).to_byte()
}

///|
fn mp3_mux_wb16(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v >> 8).to_byte())
  out.push(v.to_byte())
}

///|
fn mp3_mux_wb24(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v >> 16).to_byte())
  mp3_mux_wb16(out, v)
}

///|
fn mp3_mux_wb32(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v >> 24).to_byte())
  mp3_mux_wb24(out, v)
}

///|
fn mp3_mux_put_be16(out : Array[Byte], pos : Int32, v : UInt32) -> Unit {
  out[pos] = (v >> 8).to_byte()
  out[pos + 1] = v.to_byte()
}

///|
fn mp3_mux_put_be32(out : Array[Byte], pos : Int32, v : UInt32) -> Unit {
  out[pos] = (v >> 24).to_byte()
  out[pos + 1] = (v >> 16).to_byte()
  mp3_mux_put_be16(out, pos + 2, v)
}

///|
/// `id3v1_create_tag`: the 128-byte tag, or empty when no field is set.
fn mp3_id3v1_create_tag(tags : Array[(String, String)]) -> Array[Byte] {
  let buf = FixedArray::makei(128, _ => b'\x00')
  buf[0] = b'T'
  buf[1] = b'A'
  buf[2] = b'G'
  let mut count = mp3_id3v1_set(tags, "TIT2", buf, 3)
  count += mp3_id3v1_set(tags, "TPE1", buf, 33)
  count += mp3_id3v1_set(tags, "TALB", buf, 63)
  for key in ["TYER", "TDRC", "TDAT"] {
    if mp3_id3v1_find(tags, key) is Some(value) {
      let bytes = utf8_from_string(value)
      for i in 0..<bytes.length().min(4) {
        buf[93 + i] = bytes[i]
      }
      count += 1
      break
    }
  } nobreak {
    ()
  }
  count += mp3_id3v1_set(tags, "comment", buf, 97)
  match mp3_id3v1_find(tags, "TRCK") {
    Some(value) => {
      let mut track = 0
      for c in value {
        if c >= '0' && c <= '9' {
          track = track * 10 + (c.to_int() - '0'.to_int())
        } else {
          break
        }
      }
      buf[125] = b'\x00'
      buf[126] = (track & 0xFF).to_byte()
      count += 1
    }
    None => ()
  }
  buf[127] = 0xFF // default to unknown genre
  match mp3_id3v1_find(tags, "TCON") {
    Some(value) => {
      let lower = value.to_lower()
      for i, genre in ff_id3v1_genre_str {
        if lower == genre {
          buf[127] = i.to_byte()
          count += 1
          break
        }
      }
    }
    None => ()
  }
  if count == 0 {
    return []
  }
  Array::makei(128, i => buf[i])
}

///|
fn mp3_id3v1_find(tags : Array[(String, String)], key : String) -> String? {
  let lower = key.to_lower()
  for pair in tags {
    if pair.0.to_lower() == lower {
      return Some(pair.1)
    }
  }
  None
}

///|
/// `id3v1_set_string`: copy a tag into a fixed-width, NUL-padded field.
fn mp3_id3v1_set(
  tags : Array[(String, String)],
  key : String,
  buf : FixedArray[Byte],
  offset : Int32,
) -> Int32 {
  match mp3_id3v1_find(tags, key) {
    Some(value) => {
      let bytes = utf8_from_string(value)
      for i in 0..<bytes.length().min(30) {
        buf[offset + i] = bytes[i]
      }
      1
    }
    None => 0
  }
}

///|
/// `ff_id3v1_genre_str` (lowercase for case-insensitive matching). */
let ff_id3v1_genre_str : Array[String] = [
  "blues", "classic rock", "country", "dance", "disco", "funk", "grunge", "hip-hop",
  "jazz", "metal", "new age", "oldies", "other", "pop", "r&b", "rap", "reggae", "rock",
  "techno", "industrial", "alternative", "ska", "death metal", "pranks", "soundtrack",
  "euro-techno", "ambient", "trip-hop", "vocal", "jazz+funk", "fusion", "trance",
  "classical", "instrumental", "acid", "house", "game", "sound clip", "gospel", "noise",
  "alternrock", "bass", "soul", "punk", "space", "meditative", "instrumental pop",
  "instrumental rock", "ethnic", "gothic", "darkwave", "techno-industrial", "electronic",
  "pop-folk", "eurodance", "dream", "southern rock", "comedy", "cult", "gangsta",
  "top 40", "christian rap", "pop/funk", "jungle", "native american", "cabaret",
  "new wave", "psychedelic", "rave", "showtunes", "trailer", "lo-fi", "tribal", "acid punk",
  "acid jazz", "polka", "retro", "musical", "rock & roll", "hard rock", "folk", "folk-rock",
  "national folk", "swing", "fast fusion", "bebop", "latin", "revival", "celtic",
  "bluegrass", "avantgarde", "gothic rock", "progressive rock", "psychedelic rock",
  "symphonic rock", "slow rock", "big band", "chorus", "easy listening", "acoustic",
  "humour", "speech", "chanson", "opera", "chamber music", "sonata", "symphony",
  "booty bass", "primus", "porn groove", "satire", "slow jam", "club", "tango", "samba",
  "folklore", "ballad", "power ballad", "rhythmic soul", "freestyle", "duet", "punk rock",
  "drum solo", "a cappella", "euro-house", "dance hall", "goa", "drum & bass", "club-house",
  "hardcore techno", "terror", "indie", "britpop", "negerpunk", "polsk punk", "beat",
  "christian gangsta rap", "heavy metal", "black metal", "crossover", "contemporary christian",
  "christian rock", "merengue", "salsa", "thrash metal", "anime", "jpop", "synthpop",
  "abstract", "art rock", "baroque", "bhangra", "big beat", "breakbeat", "chillout",
  "downtempo", "dub", "ebm", "eclectic", "electro", "electroclash", "emo", "experimental",
  "garage", "global", "idm", "illbient", "industro-goth", "jam band", "krautrock",
  "leftfield", "lounge", "math rock", "new romantic", "nu-breakz", "post-punk", "post-rock",
  "psytrance", "shoegaze", "space rock", "trop rock", "world music", "neoclassical",
  "audiobook", "audio theatre", "neue deutsche welle", "podcast", "indie rock", "g-funk",
  "dubstep", "garage rock", "psybient",
]

///|
/// Encode mono or stereo PCM as an MP3 file at the source sample rate. The
/// Xing/Info frame records the encoder delay and trailing padding, so
/// players remove them.
pub fn DecodedAudio::to_mp3(
  self : DecodedAudio,
  tags~ : Array[(String, String)] = [],
  cover~ : (String, Bytes)? = None,
  write_id3v1~ : Bool = false,
) -> Bytes raise MediaError {
  let channels = self.channels
  guard channels == 1 || channels == 2 else {
    raise UnsupportedCodec("MP3 export requires mono or stereo")
  }
  // Shine's MPEG-2.5 table ends at 64 kbit/s.
  let bit_rate = if self.sample_rate < 16000 { 64000 } else { 64000 * channels }
  let encoder = match
    @libavcodec.mp3_encoder_new(
      @libavcodec.mp3_encode_config(self.sample_rate, channels, bit_rate),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  // Combined Shine analysis and Layer III synthesis delay, in PCM samples.
  let priming = 1057
  let block = encoder.samples_per_pass()
  let stream = self.encode_mpeg_stream(
    block,
    priming,
    pcm => encoder.encode_frame(pcm),
    () => encoder.flush(),
  )
  let track = match av_mp3_open(stream) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let mux = match
    Mp3Muxer::new(
      sample_rate=self.sample_rate,
      channels~,
      bit_rate~,
      tags~,
      cover~,
      write_id3v1~,
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let count = self.samples[0].length().to_int64()
  let last = track.frames.length() - 1
  for i, frame in track.frames {
    let start = frame.pos.to_int()
    let packet = stream[start:start + frame.size].to_owned()
    let written = mux.write_packet(
      packet,
      skip_samples=if i == 0 { priming } else { -1 },
      discard_samples=if i == last {
        (track.total_samples - priming.to_int64() - count).to_int()
      } else {
        -1
      },
    )
    if written is Err(error) {
      raise DecodeError(error)
    }
  }
  mux.finish()
}

///|
/// Encode mono or stereo PCM as a raw Layer II stream. FFmpeg's MP2 muxer
/// writes the frames without any header or trailer.
pub fn DecodedAudio::to_mp2(self : DecodedAudio) -> Bytes raise MediaError {
  let channels = self.channels
  guard channels == 1 || channels == 2 else {
    raise UnsupportedCodec("MP2 export requires mono or stereo")
  }
  let encoder = match
    @libavcodec.mpa_encoder_new(
      @libavcodec.mpa_encode_config(
        self.sample_rate,
        channels,
        64000 * channels,
      ),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  self.encode_mpeg_stream(1152, 481, pcm => encoder.encode_frame(pcm), () => b"")
}

///|
/// Encode mono or stereo PCM as MPEG audio frames. Each pass consumes `block`
/// samples; the first `priming` output samples are encoder delay, so the
/// input is zero-padded for another `priming` samples to drain it.
fn DecodedAudio::encode_mpeg_stream(
  self : DecodedAudio,
  block : Int32,
  priming : Int32,
  encode : (Array[Int32]) -> Result[Bytes, String],
  flush : () -> Bytes,
) -> Bytes raise MediaError {
  let channels = self.channels
  let count = self.samples[0].length()
  guard count > 0 else { raise DecodeError("mpeg audio: no input samples") }
  let end = count.to_int64() + priming.to_int64()
  let raw : Array[Byte] = []
  for start = 0L; start < end; start = start + block.to_int64() {
    let remaining = (count.to_int64() - start).max(0L).to_int()
    let pcm = Array::makei(block * channels, i => {
      let frame = i / channels
      if frame < remaining {
        playback_pcm_quantize(
          self.samples[i % channels][start.to_int() + frame],
          16,
        )
      } else {
        0
      }
    })
    match encode(pcm) {
      Ok(packet) =>
        for byte in packet {
          raw.push(byte)
        }
      Err(error) => raise DecodeError(error)
    }
  }
  for byte in flush() {
    raw.push(byte)
  }
  Bytes::from_array(raw)
}
