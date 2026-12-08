// Moved to the restricted format_decode package on 2026-12-08.
///|
/// MoonBit port of the FFmpeg 9.0.3 WavPack demuxer (`libavformat/wv.c`,
/// `libavformat/wvdec.c`) and APEv2 tag reader (`libavformat/apetag.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub const WV_HEADER_SIZE : Int32 = 32

///|
pub const WV_FLAG_INITIAL_BLOCK : UInt32 = 1U << 11

///|
pub const WV_FLAG_FINAL_BLOCK : UInt32 = 1U << 12

///|
pub const WV_BLOCK_LIMIT : UInt32 = 1048576U

///|
const WV_FLAG_MONO : UInt32 = 0x00000004U

///|
const WV_FLAG_HYBRID : UInt32 = 0x00000008U

///|
const WV_FLAG_FLOAT : UInt32 = 0x00000080U

///|
const WV_FLAG_DSD : UInt32 = 0x80000000U

///|
fn wv_rate_by_index(idx : Int32) -> Int32 {
  match idx {
    0 => 6000
    1 => 8000
    2 => 9600
    3 => 11025
    4 => 12000
    5 => 16000
    6 => 22050
    7 => 24000
    8 => 32000
    9 => 44100
    10 => 48000
    11 => 64000
    12 => 88200
    13 => 96000
    14 => 192000
    _ => -1
  }
}

///|
/// Parsed 32-byte WavPack block header (`WvHeader` in `wv.h`).
pub(all) struct WvHeader {
  blocksize : UInt32
  version : Int32
  total_samples : UInt32
  block_idx : UInt32
  samples : UInt32
  flags : UInt32
  crc : UInt32
  initial : Bool
  final_block : Bool
}

///|
/// One demuxed WavPack packet. Multi-channel streams concatenate blocks from
/// the initial block through the matching final block, mirroring
/// `wv_read_packet`.
pub(all) struct WvPacket {
  pos : Int64
  size : Int32
  pts : Int64
  duration : Int32
  block_count : Int32
}

///|
/// Opened WavPack container (`wvdec.c`).
pub(all) struct WvDemux {
  version : Int32
  sample_rate : Int32
  channels : Int32
  channel_mask : UInt32
  bits_per_sample : Int32
  total_samples : Int64
  is_dsd : Bool
  is_float : Bool
  is_hybrid : Bool
  apetag_start : Int64
  extradata : Bytes
  tags : Array[(String, String)]
  packets : Array[WvPacket]
}

///|
fn wv_u8(data : Bytes, pos : Int32) -> UInt32 {
  data[pos].to_int().reinterpret_as_uint()
}

///|
fn wv_le16(data : Bytes, pos : Int32) -> UInt32 {
  wv_u8(data, pos) | (wv_u8(data, pos + 1) << 8)
}

///|
fn wv_le24(data : Bytes, pos : Int32) -> UInt32 {
  wv_u8(data, pos) | (wv_u8(data, pos + 1) << 8) | (wv_u8(data, pos + 2) << 16)
}

///|
fn wv_le32(data : Bytes, pos : Int32) -> UInt32 {
  wv_u8(data, pos) |
  (wv_u8(data, pos + 1) << 8) |
  (wv_u8(data, pos + 2) << 16) |
  (wv_u8(data, pos + 3) << 24)
}

///|
fn wv_bytes_to_ascii(data : Bytes, start : Int32, len : Int32) -> String {
  let sb = StringBuilder()
  for i in 0..<len {
    sb.write_char(data[start + i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn wv_bytes_to_utf8(data : Bytes, start : Int32, len : Int32) -> String {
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
        let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
        sb.write_char(cp.unsafe_to_char())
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
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < len {
      let b1 = data[start + i + 1].to_int()
      let b2 = data[start + i + 2].to_int()
      let b3 = data[start + i + 3].to_int()
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x07) << 18) |
          ((b1 & 0x3F) << 12) |
          ((b2 & 0x3F) << 6) |
          (b3 & 0x3F)
        sb.write_char(cp.unsafe_to_char())
        i = i + 4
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
/// Parse a 32-byte WavPack block header (`ff_wv_parse_header` in `wv.c`).
pub fn av_wv_parse_header(
  data : Bytes,
  offset~ : Int32 = 0,
) -> Result[WvHeader, String] {
  let off = offset
  if off < 0 || off + WV_HEADER_SIZE > data.length() {
    return Err("wv: truncated block header")
  }
  if data[off] != b'w' ||
    data[off + 1] != b'v' ||
    data[off + 2] != b'p' ||
    data[off + 3] != b'k' {
    return Err("wv: invalid block sync")
  }
  let raw_size = wv_le32(data, off + 4)
  if raw_size < 24U || raw_size > WV_BLOCK_LIMIT {
    return Err("wv: invalid block size")
  }
  let flags = wv_le32(data, off + 24)
  Ok({
    blocksize: raw_size - 24U,
    version: wv_le16(data, off + 8).reinterpret_as_int(),
    total_samples: wv_le32(data, off + 12),
    block_idx: wv_le32(data, off + 16),
    samples: wv_le32(data, off + 20),
    flags,
    crc: wv_le32(data, off + 28),
    initial: (flags & WV_FLAG_INITIAL_BLOCK) != 0U,
    final_block: (flags & WV_FLAG_FINAL_BLOCK) != 0U,
  })
}

///|
/// `wv_probe` in `libavformat/wvdec.c`.
pub fn av_wv_probe(buf : Bytes) -> Bool {
  if buf.length() <= 32 {
    return false
  }
  if buf[0] != b'w' || buf[1] != b'v' || buf[2] != b'p' || buf[3] != b'k' {
    return false
  }
  let size = wv_le32(buf, 4)
  let version = wv_le16(buf, 8)
  size >= 24U &&
  size <= WV_BLOCK_LIMIT &&
  version >= 0x402U &&
  version <= 0x410U
}

///|
/// Parse an APEv2 tag at the end of `data` (`ff_ape_parse_tag` in `apetag.c`).
/// Returns `(tag_start, tags)`; `tag_start == 0` means no APEv2 tag was found.
pub fn av_ape_parse_tag(data : Bytes) -> (Int64, Array[(String, String)]) {
  let file_size = data.length()
  let footer_bytes = 32
  let header_bytes = 32
  let tags : Array[(String, String)] = []
  if file_size < footer_bytes {
    return (0L, tags)
  }
  let fpos = file_size - footer_bytes
  if data[fpos] != b'A' ||
    data[fpos + 1] != b'P' ||
    data[fpos + 2] != b'E' ||
    data[fpos + 3] != b'T' ||
    data[fpos + 4] != b'A' ||
    data[fpos + 5] != b'G' ||
    data[fpos + 6] != b'E' ||
    data[fpos + 7] != b'X' {
    return (0L, tags)
  }
  let version = wv_le32(data, fpos + 8)
  if version > 2000U {
    return (0L, tags)
  }
  let tag_bytes = wv_le32(data, fpos + 12)
  if tag_bytes < footer_bytes.reinterpret_as_uint() {
    return (0L, tags)
  }
  if tag_bytes - footer_bytes.reinterpret_as_uint() > 16777216U {
    return (0L, tags)
  }
  if tag_bytes.to_int64() > (file_size - footer_bytes).to_int64() {
    return (0L, tags)
  }
  let fields = wv_le32(data, fpos + 16)
  if fields > 65536U {
    return (0L, tags)
  }
  let flags = wv_le32(data, fpos + 20)
  if (flags & (1U << 29)) != 0U {
    return (0L, tags)
  }
  let mut pos = file_size - tag_bytes.reinterpret_as_int()
  let end_fields = fpos
  let mut total_bytes = tag_bytes.to_int64()
  if (flags & (1U << 31)) != 0U {
    total_bytes = total_bytes + header_bytes.to_int64()
  }
  let tag_start = file_size.to_int64() - total_bytes
  let mut i = 0U
  while i < fields {
    if pos + 8 > end_fields {
      break
    }
    let fsize = wv_le32(data, pos)
    let fflags = wv_le32(data, pos + 4)
    pos = pos + 8
    let key_start = pos
    let mut key_len = 0
    let mut nul_found = false
    while pos < end_fields && key_len < 1023 {
      let c = data[pos].to_int()
      pos = pos + 1
      if c == 0 {
        nul_found = true
        break
      }
      if c < 0x20 || c > 0x7E {
        break
      }
      key_len = key_len + 1
    }
    if !nul_found {
      break
    }
    if fsize.to_int64() > (end_fields - pos).to_int64() {
      break
    }
    let flen = fsize.reinterpret_as_int()
    if (fflags & 2U) == 0U {
      let key = wv_bytes_to_ascii(data, key_start, key_len)
      let val = wv_bytes_to_utf8(data, pos, flen)
      tags.push((key, val))
    }
    pos = pos + flen
    i = i + 1U
  }
  (tag_start, tags)
}

///|
priv struct WvSubblockParams {
  rate : Int32
  rate_x : UInt32
  chan : Int32
  chmask : UInt32
}

///|
fn wv_scan_subblocks(
  data : Bytes,
  start : Int32,
  blocksize : Int32,
  init_rate : Int32,
  init_rate_x : UInt32,
  init_chan : Int32,
  init_chmask : UInt32,
) -> Result[WvSubblockParams, String] {
  let block_end = start + blocksize
  if block_end > data.length() {
    return Err("wv: truncated block payload")
  }
  let mut pos = start
  let mut rate = init_rate
  let mut rate_x = init_rate_x
  let mut chan = init_chan
  let mut chmask = init_chmask
  while pos < block_end {
    let id = data[pos].to_int()
    pos = pos + 1
    let raw_sz = if (id & 0x80) != 0 {
      if pos + 3 > block_end {
        return Err("wv: truncated large subblock header")
      }
      let v = wv_le24(data, pos).reinterpret_as_int()
      pos = pos + 3
      v
    } else {
      if pos >= block_end {
        return Err("wv: truncated subblock header")
      }
      let v = data[pos].to_int()
      pos = pos + 1
      v
    }
    let mut size = raw_sz << 1
    if (id & 0x40) != 0 {
      size = size - 1
    }
    if size < 0 || pos + size > block_end {
      return Err("wv: subblock extends past block")
    }
    let kind = id & 0x3F
    if kind == 0x0D {
      if size <= 1 {
        return Err("wv: insufficient channel information")
      }
      chan = data[pos].to_int()
      let rem = size - 2
      if rem == 0 {
        chmask = wv_u8(data, pos + 1)
      } else if rem == 1 {
        chmask = wv_le16(data, pos + 1)
      } else if rem == 2 {
        chmask = wv_le24(data, pos + 1)
      } else if rem == 3 {
        chmask = wv_le32(data, pos + 1)
      } else if rem == 4 {
        chan = (chan | ((data[pos + 2].to_int() & 0x0F) << 8)) + 1
        chmask = wv_le24(data, pos + 3)
      } else if rem == 5 {
        chan = (chan | ((data[pos + 2].to_int() & 0x0F) << 8)) + 1
        chmask = wv_le32(data, pos + 3)
      } else {
        return Err("wv: invalid channel info size")
      }
    } else if kind == 0x0E {
      if size <= 1 {
        return Err("wv: invalid DSD block")
      }
      rate_x = 1U << (data[pos].to_int() & 0x1F)
    } else if kind == 0x27 {
      if size < 3 {
        return Err("wv: invalid custom sample rate subblock")
      }
      rate = wv_le24(data, pos).reinterpret_as_int()
    }
    pos = pos + size
    if (id & 0x40) != 0 && pos < block_end {
      pos = pos + 1
    }
  }
  if rate == -1 || rate.to_int64() * rate_x.to_int64() >= 2147483647L {
    return Err("wv: cannot determine custom sampling rate")
  }
  Ok({ rate, rate_x, chan, chmask, })
}

///|
/// Open a WavPack container (`wv_read_header` + `wv_read_packet` in `wvdec.c`).
pub fn av_wv_open(data : Bytes) -> Result[WvDemux, String] {
  let file_len = data.length()
  let (apetag_start, tags) = av_ape_parse_tag(data)
  let limit = if apetag_start > 0L && apetag_start <= file_len.to_int64() {
    apetag_start.to_int()
  } else {
    file_len
  }
  let mut pos = 0
  let mut rate = 0
  let mut chan = 0
  let mut bpp = 0
  let mut chmask = 0U
  let mut version = 0
  let mut total_samples = -1L
  let mut is_dsd = false
  let mut is_float = false
  let mut is_hybrid = false
  let mut first_block_pos = -1
  let mut first_header : WvHeader? = None

  while pos < limit {
    let hdr = match av_wv_parse_header(data, offset=pos) {
      Ok(h) => h
      Err(e) => return Err(e)
    }
    if hdr.version < 0x402 || hdr.version > 0x410 {
      return Err("wv: unsupported version")
    }
    let bsize = hdr.blocksize.reinterpret_as_int()
    if pos + WV_HEADER_SIZE + bsize > limit {
      return Err("wv: truncated block")
    }
    if hdr.samples == 0U {
      pos = pos + WV_HEADER_SIZE + bsize
      continue
    }
    let flags = hdr.flags
    let mut rate_x = if (flags & WV_FLAG_DSD) != 0U { 4U } else { 1U }
    let block_bpp = if (flags & WV_FLAG_DSD) != 0U {
      0
    } else {
      ((flags & 3U).reinterpret_as_int() + 1) << 3
    }
    let mut block_chan = 1 + (if (flags & WV_FLAG_MONO) == 0U { 1 } else { 0 })
    let mut block_chmask = if (flags & WV_FLAG_MONO) != 0U { 4U } else { 3U }
    let mut block_rate = wv_rate_by_index(
      ((flags >> 23) & 0x0FU).reinterpret_as_int(),
    )
    let multichannel = !(hdr.initial && hdr.final_block)
    if multichannel {
      block_chan = 0
      block_chmask = 0U
    }
    if block_rate == -1 || block_chan == 0 || (flags & WV_FLAG_DSD) != 0U {
      let sub = match
        wv_scan_subblocks(
          data,
          pos + WV_HEADER_SIZE,
          bsize,
          block_rate,
          rate_x,
          block_chan,
          block_chmask,
        ) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      block_rate = sub.rate
      rate_x = sub.rate_x
      block_chan = sub.chan
      block_chmask = sub.chmask
    }
    bpp = block_bpp
    chan = block_chan
    chmask = block_chmask
    rate = (block_rate.to_int64() * rate_x.to_int64()).to_int()
    version = hdr.version
    if hdr.total_samples != 0xFFFFFFFFU {
      total_samples = hdr.total_samples.to_int64()
    }
    is_dsd = (flags & WV_FLAG_DSD) != 0U
    is_float = (flags & WV_FLAG_FLOAT) != 0U
    is_hybrid = (flags & WV_FLAG_HYBRID) != 0U
    first_block_pos = pos
    first_header = Some(hdr)
    break
  }

  let first_hdr = match first_header {
    Some(h) => h
    None => return Err("wv: no audio blocks found")
  }
  if rate <= 0 || chan <= 0 {
    return Err("wv: invalid stream parameters")
  }

  let packets : Array[WvPacket] = []
  let mut cur = first_block_pos
  let mut pending_hdr : WvHeader? = Some(first_hdr)
  while cur < limit {
    let hdr = match pending_hdr {
      Some(h) => {
        pending_hdr = None
        h
      }
      None => {
        if cur + WV_HEADER_SIZE > limit {
          break
        }
        // Stop cleanly at an ID3v1 trailer if present.
        if cur + 128 == limit &&
          data[cur] == b'T' &&
          data[cur + 1] == b'A' &&
          data[cur + 2] == b'G' {
          break
        }
        match av_wv_parse_header(data, offset=cur) {
          Ok(h) => h
          Err(e) => return Err(e)
        }
      }
    }
    if hdr.version < 0x402 || hdr.version > 0x410 {
      return Err("wv: unsupported version")
    }
    let pkt_start = cur
    let first_bsize = hdr.blocksize.reinterpret_as_int()
    if cur + WV_HEADER_SIZE + first_bsize > limit {
      return Err("wv: truncated packet block")
    }
    cur = cur + WV_HEADER_SIZE + first_bsize
    let mut last_hdr = hdr
    let mut block_count = 1
    while !last_hdr.final_block {
      if cur + WV_HEADER_SIZE > limit {
        return Err("wv: truncated multichannel packet")
      }
      let next_hdr = match av_wv_parse_header(data, offset=cur) {
        Ok(h) => h
        Err(e) => return Err(e)
      }
      let nbsize = next_hdr.blocksize.reinterpret_as_int()
      if cur + WV_HEADER_SIZE + nbsize > limit {
        return Err("wv: truncated multichannel block")
      }
      cur = cur + WV_HEADER_SIZE + nbsize
      last_hdr = next_hdr
      block_count = block_count + 1
    }
    let duration = if last_hdr.samples <= 0x7FFFFFFFU {
      last_hdr.samples.reinterpret_as_int()
    } else {
      0
    }
    packets.push({
      pos: pkt_start.to_int64(),
      size: cur - pkt_start,
      pts: last_hdr.block_idx.to_int64(),
      duration,
      block_count,
    })
  }

  let extradata = Bytes::from_array([
    (version & 0xFF).to_byte(),
    ((version >> 8) & 0xFF).to_byte(),
  ])
  Ok({
    version,
    sample_rate: rate,
    channels: chan,
    channel_mask: chmask,
    bits_per_sample: bpp,
    total_samples,
    is_dsd,
    is_float,
    is_hybrid,
    apetag_start,
    extradata,
    tags,
    packets,
  })
}

///|
/// Extract a packet's raw WavPack block bytes from the container buffer.
pub fn WvDemux::packet_data(
  self : WvDemux,
  data : Bytes,
  packet : WvPacket,
) -> Result[Bytes, String] {
  ignore(self)
  let start = packet.pos
  let size = packet.size.to_int64()
  if start < 0L || size < 0L || start > data.length().to_int64() - size {
    return Err("wv: packet extends past end of file")
  }
  Ok(data[start.to_int():(start + size).to_int()].to_owned())
}
