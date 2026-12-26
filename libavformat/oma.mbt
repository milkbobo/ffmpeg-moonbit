///|
/// MoonBit port of the FFmpeg 9.0.3 Sony OpenMG Audio (OMA) demuxer and muxer
/// (`libavformat/omadec.c`, `libavformat/omaenc.c`, `libavformat/oma.c`).
/// Copyright (c) 2008, 2013 Maxim Poliakovski
/// Copyright (c) 2011 Michael Karcher
///
/// Supports `ea3` (ID3v2.3/v2.4 magic variant) metadata headers, unencrypted
/// 96-byte `EA3` headers, and ATRAC3 / ATRAC3+ / AAC / MP3 / LPCM / ATRAC3AL /
/// ATRAC3PAL streams.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
const OMA_EA3_HEADER_SIZE : Int32 = 96

///|
pub const OMA_CODECID_ATRAC3 : Int32 = 0

///|
pub const OMA_CODECID_ATRAC3P : Int32 = 1

///|
pub const OMA_CODECID_AAC : Int32 = 2

///|
pub const OMA_CODECID_MP3 : Int32 = 3

///|
pub const OMA_CODECID_LPCM : Int32 = 4

///|
pub const OMA_CODECID_ATRAC3PAL : Int32 = 33

///|
pub const OMA_CODECID_ATRAC3AL : Int32 = 34

///|
/// One packet demuxed from an OMA container.
pub struct OmaPacket {
  pos : Int64
  size : Int32
  pts : Int64
  duration : Int64
}

///|
/// Opened Sony OpenMG Audio container (`omadec.c`).
pub struct OmaDemux {
  codec : String
  codec_tag : Int32
  sample_rate : Int32
  channels : Int32
  bit_rate : Int32
  block_align : Int32
  extradata : Bytes
  content_start : Int64
  tags : Array[(String, String)]
  packets : Array[OmaPacket]
}

///|
/// Extract one packet's payload bytes from the OMA file buffer.
pub fn OmaDemux::packet_data(
  _self : OmaDemux,
  data : Bytes,
  pkt : OmaPacket,
) -> Result[Bytes, String] {
  let start = pkt.pos
  let sz = pkt.size.to_int64()
  if start < 0L || sz < 0L || start > data.length().to_int64() - sz {
    return Err("oma: packet extends past end of file")
  }
  Ok(data[start.to_int():(start + sz).to_int()].to_owned())
}

///|
fn oma_srate_from_index(idx : Int32) -> Int32 {
  match idx {
    0 => 32000
    1 => 44100
    2 => 48000
    3 => 88200
    4 => 96000
    _ => 0
  }
}

///|
fn oma_srate_to_index(sample_rate : Int32) -> Int32 {
  match sample_rate {
    32000 => 0
    44100 => 1
    48000 => 2
    88200 => 3
    96000 => 4
    _ => -1
  }
}

///|
fn oma_atrac3p_channels(channel_id : Int32) -> Int32 {
  match channel_id {
    1 => 1
    2 => 2
    3 => 3
    4 => 4
    5 => 6
    6 => 7
    7 => 8
    _ => 0
  }
}

///|
fn oma_atrac3p_channel_id(channels : Int32) -> Int32 {
  match channels {
    1 => 1
    2 => 2
    3 => 3
    4 => 4
    6 => 5
    7 => 6
    8 => 7
    _ => 0
  }
}

///|
fn oma_ea3_id3_match(buf : Bytes) -> Bool {
  buf.length() >= 10 &&
  buf[0] == b'e' &&
  buf[1] == b'a' &&
  buf[2] == b'3' &&
  buf[3] != b'\xFF' &&
  buf[4] != b'\xFF' &&
  (buf[6].to_int() & 0x80) == 0 &&
  (buf[7].to_int() & 0x80) == 0 &&
  (buf[8].to_int() & 0x80) == 0 &&
  (buf[9].to_int() & 0x80) == 0
}

///|
fn oma_ea3_id3_len(buf : Bytes) -> Int32 {
  let body = ((buf[6].to_int() & 0x7F) << 21) |
    ((buf[7].to_int() & 0x7F) << 14) |
    ((buf[8].to_int() & 0x7F) << 7) |
    (buf[9].to_int() & 0x7F)
  let footer = if (buf[5].to_int() & 0x10) != 0 { 10 } else { 0 }
  10 + body + footer
}

///|
/// `oma_read_probe` in `libavformat/omadec.c`: returns the FFmpeg probe score
/// (`probe_score_max` on an intact `EA3\x00\x00\x60` header, `25` when an `ea3`
/// ID3v2 tag extends past the probe buffer, or `0`).
pub fn av_oma_probe(buf : Bytes) -> Int32 {
  let n = buf.length()
  let tag_len = if oma_ea3_id3_match(buf) { oma_ea3_id3_len(buf) } else { 0 }
  if n < tag_len + 6 {
    return if tag_len > 0 { probe_score_extension / 2 } else { 0 }
  }
  if buf[tag_len] == b'E' &&
    buf[tag_len + 1] == b'A' &&
    buf[tag_len + 2] == b'3' &&
    buf[tag_len + 4] == b'\x00' &&
    buf[tag_len + 5].to_int() == OMA_EA3_HEADER_SIZE {
    probe_score_max
  } else {
    0
  }
}

///|
fn oma_read_ea3_tags(data : Bytes, tag_len : Int32) -> Array[(String, String)] {
  if tag_len < 10 || tag_len > data.length() {
    return []
  }
  let patched : Array[Byte] = Array::make(tag_len, b'\x00')
  patched[0] = b'I'
  patched[1] = b'D'
  patched[2] = b'3'
  for i in 3..<tag_len {
    patched[i] = data[i]
  }
  match id3v2_read_tags(Bytes::from_array(patched)) {
    Ok(tags) => tags
    Err(_) => []
  }
}

///|
fn oma_be16(buf : Bytes, off : Int32) -> Int32 {
  (buf[off].to_int() << 8) | buf[off + 1].to_int()
}

///|
fn oma_be24(buf : Bytes, off : Int32) -> Int32 {
  (buf[off].to_int() << 16) |
  (buf[off + 1].to_int() << 8) |
  buf[off + 2].to_int()
}

///|
fn oma_be32(buf : Bytes, off : Int32) -> UInt32 {
  (buf[off].to_int().reinterpret_as_uint() << 24) |
  (buf[off + 1].to_int().reinterpret_as_uint() << 16) |
  (buf[off + 2].to_int().reinterpret_as_uint() << 8) |
  buf[off + 3].to_int().reinterpret_as_uint()
}

///|
fn oma_le16_push(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn oma_le32_push(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn oma_be32_push(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 24) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push((v & 0xFFU).to_byte())
}

///|
/// Open and demux a Sony OpenMG Audio (`.oma` / `.aa3`) file (`oma_read_header`
/// + `read_packet` / `aal_read_packet` in `libavformat/omadec.c`).
pub fn av_oma_open(data : Bytes) -> Result[OmaDemux, String] {
  let n = data.length()
  let mut pos = 0
  let mut tags : Array[(String, String)] = []
  if oma_ea3_id3_match(data) {
    let tag_len = oma_ea3_id3_len(data)
    if tag_len > n {
      return Err("oma: truncated ea3 ID3v2 header")
    }
    tags = oma_read_ea3_tags(data, tag_len)
    pos = tag_len
  }
  if pos + OMA_EA3_HEADER_SIZE > n {
    return Err("oma: truncated EA3 header")
  }
  if data[pos] != b'E' ||
    data[pos + 1] != b'A' ||
    data[pos + 2] != b'3' ||
    data[pos + 4] != b'\x00' ||
    data[pos + 5].to_int() != OMA_EA3_HEADER_SIZE {
    return Err("oma: couldn't find EA3 header")
  }
  // Check encryption ID (`AV_RB16(&buf[6])` interpreted as signed int16)
  let eid_u = oma_be16(data, pos + 6)
  if eid_u != 0xFFFF && eid_u != 0xFF80 {
    return Err("oma: encrypted OpenMG files are not supported")
  }

  let codec_tag = data[pos + 32].to_int()
  let codec_params = oma_be24(data, pos + 33)
  let content_start = pos + OMA_EA3_HEADER_SIZE

  let mut codec = ""
  let mut sample_rate = 0
  let mut channels = 0
  let mut bit_rate = 0
  let mut block_align = 0
  let mut extradata : Bytes = b""
  let packets : Array[OmaPacket] = []

  match codec_tag {
    0 => {
      // OMA_CODECID_ATRAC3
      codec = "atrac3"
      sample_rate = oma_srate_from_index((codec_params >> 13) & 7)
      if sample_rate == 0 {
        return Err("oma: unsupported ATRAC3 sample rate")
      }
      block_align = (codec_params & 0x3FF) * 8
      if block_align <= 0 {
        return Err("oma: invalid ATRAC3 frame size")
      }
      let jsflag = (codec_params >> 17) & 1
      channels = 2
      bit_rate = (sample_rate.to_int64() * block_align.to_int64() / 128L).to_int()
      // 14-byte WAV-style ATRAC3 extradata (omadec.c lines 482-491)
      let ed : Array[Byte] = []
      oma_le16_push(ed, 1)
      oma_le32_push(ed, sample_rate)
      oma_le16_push(ed, jsflag)
      oma_le16_push(ed, jsflag)
      oma_le16_push(ed, 1)
      oma_le16_push(ed, 0)
      extradata = Bytes::from_array(ed)
      let mut cur = content_start
      let mut pts = 0L
      while cur < n {
        let sz = if n - cur < block_align { n - cur } else { block_align }
        packets.push({ pos: cur.to_int64(), size: sz, pts, duration: 1024L, })
        cur = cur + sz
        pts = pts + 1024L
      }
    }
    1 => {
      // OMA_CODECID_ATRAC3P
      codec = "atrac3p"
      let ch_id = (codec_params >> 10) & 7
      channels = oma_atrac3p_channels(ch_id)
      if channels == 0 {
        return Err("oma: invalid ATRAC3+ channel id")
      }
      sample_rate = oma_srate_from_index((codec_params >> 13) & 7)
      if sample_rate == 0 {
        return Err("oma: unsupported ATRAC3+ sample rate")
      }
      block_align = (codec_params & 0x3FF) * 8 + 8
      bit_rate = (sample_rate.to_int64() * block_align.to_int64() / 256L).to_int()
      let mut cur = content_start
      let mut pts = 0L
      while cur < n {
        let sz = if n - cur < block_align { n - cur } else { block_align }
        packets.push({ pos: cur.to_int64(), size: sz, pts, duration: 2048L, })
        cur = cur + sz
        pts = pts + 2048L
      }
    }
    2 => {
      // OMA_CODECID_AAC (ADTS payload)
      codec = "aac"
      block_align = 1024
      let payload = data[content_start:n].to_owned()
      match av_adts_open(payload) {
        Ok(adts) => {
          sample_rate = adts.sample_rate
          channels = adts.channels
          let mut pts = 0L
          for f in adts.frames {
            packets.push({
              pos: content_start.to_int64() + f.pos,
              size: f.size,
              pts,
              duration: 1024L,
            })
            pts = pts + 1024L
          }
        }
        Err(_) => {
          let mut cur = content_start
          while cur < n {
            let sz = if n - cur < block_align { n - cur } else { block_align }
            packets.push({
              pos: cur.to_int64(),
              size: sz,
              pts: 0L,
              duration: 0L,
            })
            cur = cur + sz
          }
        }
      }
    }
    3 => {
      // OMA_CODECID_MP3 (MPEG audio payload)
      codec = "mp3"
      block_align = 1024
      let payload = data[content_start:n].to_owned()
      match av_mp3_open(payload) {
        Ok(mpa) => {
          sample_rate = mpa.sample_rate
          channels = mpa.channels
          bit_rate = mpa.bit_rate
          let mut pts = 0L
          for f in mpa.frames {
            let dur = f.duration.to_int64()
            packets.push({
              pos: content_start.to_int64() + f.pos,
              size: f.size,
              pts,
              duration: dur,
            })
            pts = pts + dur
          }
        }
        Err(_) => {
          let mut cur = content_start
          while cur < n {
            let sz = if n - cur < block_align { n - cur } else { block_align }
            packets.push({
              pos: cur.to_int64(),
              size: sz,
              pts: 0L,
              duration: 0L,
            })
            cur = cur + sz
          }
        }
      }
    }
    4 => {
      // OMA_CODECID_LPCM: PCM 44.1 kHz 16-bit stereo big-endian
      codec = "pcm_s16be"
      sample_rate = 44100
      channels = 2
      block_align = 1024
      bit_rate = 44100 * 32
      let mut cur = content_start
      let mut pts = 0L
      while cur < n {
        let sz = if n - cur < block_align { n - cur } else { block_align }
        let dur = (sz / 4).to_int64()
        packets.push({ pos: cur.to_int64(), size: sz, pts, duration: dur, })
        cur = cur + sz
        pts = pts + dur
      }
    }
    33 | 34 => {
      // OMA_CODECID_ATRAC3PAL (33) / OMA_CODECID_ATRAC3AL (34)
      codec = if codec_tag == 34 { "atrac3al" } else { "atrac3pal" }
      sample_rate = 44100
      channels = 2
      block_align = 4096
      let step : Int64 = if codec_tag == 34 { 1024L } else { 2048L }
      let mut cur = content_start
      while cur + 24 <= n {
        let tag24 = oma_be24(data, cur)
        if tag24 == 0 {
          break
        }
        // 0x424C4B = 'B' 'L' 'K'
        if tag24 != 0x424C4B {
          return Err("oma: invalid ATRAC lossless block marker")
        }
        let pkt_sz = oma_be16(data, cur + 4)
        let pts_idx = oma_be32(data, cur + 8).reinterpret_as_int().to_int64()
        let payload_pos = cur + 24
        if payload_pos + pkt_sz > n {
          break
        }
        packets.push({
          pos: payload_pos.to_int64(),
          size: pkt_sz,
          pts: pts_idx * step,
          duration: step,
        })
        cur = payload_pos + pkt_sz
      }
    }
    _ => return Err("oma: unsupported codec tag")
  }

  Ok({
    codec,
    codec_tag,
    sample_rate,
    channels,
    bit_rate,
    block_align,
    extradata,
    content_start: content_start.to_int64(),
    tags,
    packets,
  })
}

///|
fn oma_write_ea3_id3v23(
  out : Array[Byte],
  tags : Array[(String, String)],
) -> Unit {
  let frames : Array[Byte] = []
  for kv in tags {
    let (k, v) = kv
    if k == "" {
      continue
    }
    let fid = id3v2_frame_id(k)
    let id = if fid != "" { fid } else { "TXXX" }
    let body : Array[Byte] = []
    if fid != "" {
      // ISO-8859-1 (encoding 0x00) for ASCII text, UTF-16LE with BOM (0x01) otherwise
      let mut ascii = true
      for ch in v {
        if ch.to_int() > 0x7F {
          ascii = false
          break
        }
      }
      if ascii {
        body.push(b'\x00')
        for ch in v {
          body.push(ch.to_int().to_byte())
        }
      } else {
        body.push(b'\x01')
        body.push(b'\xFF')
        body.push(b'\xFE')
        for ch in v {
          let cp = ch.to_int()
          body.push((cp & 0xFF).to_byte())
          body.push(((cp >> 8) & 0xFF).to_byte())
        }
      }
    } else {
      body.push(b'\x00')
      for ch in k {
        body.push((ch.to_int() & 0x7F).to_byte())
      }
      body.push(b'\x00')
      for ch in v {
        body.push((ch.to_int() & 0x7F).to_byte())
      }
    }
    for ch in id {
      frames.push(ch.to_int().to_byte())
    }
    // ID3v2.3 uses plain big-endian 32-bit frame sizes
    oma_be32_push(frames, body.length().reinterpret_as_uint())
    frames.push(b'\x00')
    frames.push(b'\x00')
    for b in body {
      frames.push(b)
    }
  }
  out.push(b'e')
  out.push(b'a')
  out.push(b'3')
  out.push(b'\x03') // ID3v2.3 (OpenMG does not support ID3v2.4)
  out.push(b'\x00')
  out.push(b'\x00')
  id3v2_syncsafe_bytes(out, frames.length())
  for b in frames {
    out.push(b)
  }
}

///|
/// Mux audio payload into a Sony OpenMG Audio (`.oma`) file (`omaenc.c` +
/// unencrypted MP3/AAC/LPCM support matching `omadec.c`).
///
/// Supported `codec` values:
/// - `"atrac3"` (2ch, `block_align` multiple of 8, optional 14B/10B `extradata`)
/// - `"atrac3p"` (1..8ch, `block_align >= 8` multiple of 8)
/// - `"aac"` (ADTS stream)
/// - `"mp3"` (MPEG Layer III stream)
/// - `"pcm_s16be"` (LPCM: strictly 44100 Hz, 2ch, signed 16-bit big-endian)
pub fn av_oma_mux(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  payload : Bytes,
  block_align~ : Int32 = 0,
  extradata~ : Bytes = b"",
  tags~ : Array[(String, String)] = [],
) -> Result[Bytes, String] {
  let codec_word : UInt32 = match codec {
    "atrac3" => {
      let srate_idx = oma_srate_to_index(sample_rate)
      if srate_idx < 0 {
        return Err("oma_mux: unsupported sample rate for ATRAC3")
      }
      if channels != 2 {
        return Err("oma_mux: ATRAC3 requires 2 channels")
      }
      if block_align <= 0 || block_align % 8 != 0 || block_align / 8 > 0x3FF {
        return Err("oma_mux: invalid ATRAC3 block_align")
      }
      let jsflag = if extradata.length() == 14 {
        if extradata[6] != b'\x00' {
          1
        } else {
          0
        }
      } else if extradata.length() == 10 {
        if extradata[8] == b'\x12' {
          1
        } else {
          0
        }
      } else if extradata.is_empty() {
        0
      } else {
        return Err("oma_mux: unsupported ATRAC3 extradata size")
      }
      ((OMA_CODECID_ATRAC3 << 24) |
      (jsflag << 17) |
      (srate_idx << 13) |
      (block_align / 8)).reinterpret_as_uint()
    }
    "atrac3p" => {
      let srate_idx = oma_srate_to_index(sample_rate)
      if srate_idx < 0 {
        return Err("oma_mux: unsupported sample rate for ATRAC3+")
      }
      let ch_id = oma_atrac3p_channel_id(channels)
      if ch_id == 0 {
        return Err("oma_mux: unsupported channel count for ATRAC3+")
      }
      if block_align < 8 || block_align % 8 != 0 || block_align / 8 - 1 > 0x3FF {
        return Err("oma_mux: invalid ATRAC3+ block_align")
      }
      ((OMA_CODECID_ATRAC3P << 24) |
      (srate_idx << 13) |
      (ch_id << 10) |
      (block_align / 8 - 1)).reinterpret_as_uint()
    }
    "aac" => (OMA_CODECID_AAC << 24).reinterpret_as_uint()
    "mp3" => (OMA_CODECID_MP3 << 24).reinterpret_as_uint()
    "pcm_s16be" => {
      if sample_rate != 44100 || channels != 2 {
        return Err("oma_mux: LPCM requires 44100 Hz stereo")
      }
      (OMA_CODECID_LPCM << 24).reinterpret_as_uint()
    }
    _ => return Err("oma_mux: unsupported codec '" + codec + "'")
  }

  let out : Array[Byte] = []
  // 1. ea3 ID3v2.3 metadata header
  oma_write_ea3_id3v23(out, tags)
  // 2. 96-byte EA3 audio header (omaenc.c lines 54-90)
  out.push(b'E')
  out.push(b'A')
  out.push(b'3')
  out.push(b'\x00')
  out.push(((OMA_EA3_HEADER_SIZE >> 7) & 0x7F).to_byte())
  out.push((OMA_EA3_HEADER_SIZE & 0x7F).to_byte())
  out.push(b'\xFF') // not encrypted
  out.push(b'\xFF')
  for _ in 0..<24 {
    out.push(b'\x00')
  }
  oma_be32_push(out, codec_word)
  for _ in 0..<(OMA_EA3_HEADER_SIZE - 36) {
    out.push(b'\x00')
  }
  // 3. Payload
  for b in payload {
    out.push(b)
  }
  Ok(Bytes::from_array(out))
}

///|
/// Export 44.1 kHz stereo `DecodedAudio` as an unencrypted Sony OMA LPCM file
/// (`OMA_CODECID_LPCM`, signed 16-bit big-endian).
pub fn DecodedAudio::to_oma_lpcm(
  self : DecodedAudio,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  if self.sample_rate != 44100 || self.channels != 2 {
    raise MediaError::DemuxError(
      "to_oma_lpcm: OMA LPCM requires 44100 Hz stereo",
    )
  }
  let n = if self.samples.is_empty() { 0 } else { self.samples[0].length() }
  let pcm : Array[Byte] = []
  for i in 0..<n {
    for c in 0..<2 {
      let s = self.samples[c][i]
      let clamped = if s > 1.0 { 1.0 } else if s < -1.0 { -1.0 } else { s }
      let v = (clamped * 32767.0).round().to_int()
      let q = if v > 32767 { 32767 } else if v < -32768 { -32768 } else { v }
      pcm.push(((q >> 8) & 0xFF).to_byte())
      pcm.push((q & 0xFF).to_byte())
    }
  }
  match av_oma_mux("pcm_s16be", 44100, 2, Bytes::from_array(pcm), tags~) {
    Ok(b) => b
    Err(e) => raise MediaError::DemuxError(e)
  }
}
