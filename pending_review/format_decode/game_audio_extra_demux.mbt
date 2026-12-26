// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 audio container demuxers:
/// - `libavformat/svs.c`    (Square Enix SVS: `SVS\0`, `adpcm_psx`)
/// - `libavformat/boadec.c` (Black Ops Audio: `adpcm_ms`)
/// - `libavformat/sdxdec.c` (Sample Dump eXchange: `SDX:`, unsigned LE PCM)
/// Copyright (c) 2013 Michael Niedermayer
/// Copyright (c) 2017 Paul B Mahol
/// Copyright (c) 2020 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct SimpleAudioPacket {
  data : Bytes
  pts : Int64
}

///|
pub struct SimpleAudioDemux {
  format_name : String
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  duration : Int64
  packets : Array[SimpleAudioPacket]
}

///|
fn sa_le16(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() | (data[off + 1].to_uint() << 8)
}

///|
fn sa_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

// ---------------------------------------------------------------------------
// Square Enix SVS (`svs.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Square Enix SVS container (`svs.c: svs_probe`).
pub fn av_svs_probe(data : Bytes) -> Int32 {
  if data.length() < 32 {
    return 0
  }
  if data[0] != b'S' || data[1] != b'V' || data[2] != b'S' || data[3] != b'\x00' {
    return 0
  }
  if sa_le32(data, 16) == 0U {
    return 0
  }
  probe_score_max / 3
}

///|
/// Open and demux a Square Enix SVS container (`svs.c`).
pub fn av_svs_open(data : Bytes) -> Result[SimpleAudioDemux, String] {
  let n = data.length()
  if n < 32 || av_svs_probe(data) == 0 {
    return Err("svs: invalid SVS header")
  }
  let pitch = sa_le32(data, 16).to_uint64().reinterpret_as_int64()
  // av_rescale_rnd(pitch, 48000, 4096, AV_ROUND_INF)
  let sr64 = (pitch * 48000L + 4095L) / 4096L
  if sr64 <= 0L || sr64 > 0x7fffffffL {
    return Err("svs: invalid sample rate")
  }
  let sample_rate = sr64.to_int()
  let duration = ((n - 32) / 32).to_int64() * 28L
  let packets : Array[SimpleAudioPacket] = []
  let chunk = 32 * 256
  let mut pos = 32
  let mut pts = 0L
  while pos < n {
    let avail = n - pos
    let sz = if avail < chunk { avail } else { chunk }
    packets.push({ data: Bytes::makei(sz, i => data[pos + i]), pts, })
    pts += (sz / 32 * 28).to_int64()
    pos += sz
  }
  Ok({
    format_name: "svs",
    codec: "adpcm_psx",
    sample_rate,
    channels: 2,
    block_align: 32,
    duration,
    packets,
  })
}

// ---------------------------------------------------------------------------
// Black Ops Audio (`boadec.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Black Ops Audio container (`boadec.c: probe`).
pub fn av_boa_probe(data : Bytes) -> Int32 {
  if data.length() < 2096 {
    return 0
  }
  let align = sa_le32(data, 21)
  if sa_le32(data, 0) != 1U ||
    sa_le32(data, 8) > 100000U ||
    sa_le32(data, 12) > 8U ||
    sa_le32(data, 16) != 2096U ||
    align == 0U ||
    sa_le16(data, 25) != 2096U ||
    sa_le32(data, 48) % align != 0U {
    return 0
  }
  probe_score_extension
}

///|
/// Open and demux a Black Ops Audio container (`boadec.c`).
pub fn av_boa_open(data : Bytes) -> Result[SimpleAudioDemux, String] {
  let n = data.length()
  if n < 2096 || av_boa_probe(data) == 0 {
    return Err("boa: invalid header")
  }
  let sample_rate = sa_le32(data, 8).reinterpret_as_int()
  let channels = sa_le32(data, 12).reinterpret_as_int()
  let data_offset = sa_le32(data, 16).reinterpret_as_int()
  let per_ch_align = sa_le32(data, 21).reinterpret_as_int()
  if sample_rate <= 0 ||
    channels <= 0 ||
    channels > 64 ||
    per_ch_align <= 0 ||
    per_ch_align > 0x7fffffff / 64 ||
    data_offset < 0 ||
    data_offset > n {
    return Err("boa: invalid header parameters")
  }
  let block_align = per_ch_align * channels
  let samples_per_block = if block_align >= 7 * channels {
    ((block_align - 7 * channels) * 2 / channels + 2).to_int64()
  } else {
    0L
  }
  let packets : Array[SimpleAudioPacket] = []
  let mut pos = data_offset
  let mut pts = 0L
  while pos < n {
    let avail = n - pos
    let sz = if avail < block_align { avail } else { block_align }
    packets.push({ data: Bytes::makei(sz, i => data[pos + i]), pts, })
    pts += samples_per_block
    pos += sz
  }
  Ok({
    format_name: "boa",
    codec: "adpcm_ms",
    sample_rate,
    channels,
    block_align,
    duration: pts,
    packets,
  })
}

// ---------------------------------------------------------------------------
// Sample Dump eXchange (`sdxdec.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Sample Dump eXchange container (`sdxdec.c: sdx_probe`).
pub fn av_sdx_probe(data : Bytes) -> Int32 {
  if data.length() >= 4 &&
    data[0] == b'S' &&
    data[1] == b'D' &&
    data[2] == b'X' &&
    data[3] == b':' {
    probe_score_extension
  } else {
    0
  }
}

///|
/// Open and demux a Sample Dump eXchange container (`sdxdec.c`).
pub fn av_sdx_open(data : Bytes) -> Result[SimpleAudioDemux, String] {
  let n = data.length()
  if n < 32 || av_sdx_probe(data) == 0 {
    return Err("sdx: invalid SDX header")
  }
  let mut pos = 4
  let mut found_sep = false
  while pos < n {
    let b = data[pos]
    pos += 1
    if b == b'\x1a' {
      found_sep = true
      break
    }
  }
  if !found_sep || pos + 2 > n || data[pos] != b'\x01' {
    return Err("sdx: invalid separator or version")
  }
  let name_len = data[pos + 1].to_int()
  pos += 2 + name_len + 4
  if pos + 21 > n {
    return Err("sdx: truncated sample descriptor")
  }
  let depth = data[pos].to_int()
  let sample_rate = sa_le32(data, pos + 1).reinterpret_as_int()
  pos += 5 + 16
  if sample_rate <= 0 {
    return Err("sdx: invalid sample rate")
  }
  let (codec, block_align) = match depth {
    8 => ("pcm_u8", 1)
    16 => ("pcm_u16le", 2)
    24 => ("pcm_u24le", 3)
    32 => ("pcm_u32le", 4)
    _ => return Err("sdx: unsupported bit depth")
  }
  let chunk = 4096 / block_align * block_align
  let packets : Array[SimpleAudioPacket] = []
  let mut pts = 0L
  while pos + block_align <= n {
    let rem = n - pos
    let mut sz = if rem < chunk { rem } else { chunk }
    sz = sz / block_align * block_align
    packets.push({ data: Bytes::makei(sz, i => data[pos + i]), pts, })
    pts += (sz / block_align).to_int64()
    pos += sz
  }
  Ok({
    format_name: "sdx",
    codec,
    sample_rate,
    channels: 1,
    block_align,
    duration: pts,
    packets,
  })
}
