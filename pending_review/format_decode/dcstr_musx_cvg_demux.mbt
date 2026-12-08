// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 console game audio containers:
/// - `libavformat/dcstr.c`    (Sega Dreamcast STR: `pcm_s16le_planar`, `adpcm_aica`)
/// - `libavformat/musx.c`     (Eurocom MUSX v4/5/6/10/201: `adpcm_psx`, `adpcm_ima_dat4`)
/// - `libavformat/argo_cvg.c` (Argonaut Games CVG demuxer & muxer: `adpcm_psx`)
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct ConsoleAudioPacket {
  data : Bytes
  pts : Int64
}

///|
pub struct ConsoleAudioDemux {
  format_name : String
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  duration : Int64
  metadata : Array[(String, String)]
  packets : Array[ConsoleAudioPacket]
}

///|
fn ca_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn ca_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn ca_push_le32(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xffU).to_byte())
  out.push(((v >> 8) & 0xffU).to_byte())
  out.push(((v >> 16) & 0xffU).to_byte())
  out.push(((v >> 24) & 0xffU).to_byte())
}

///|
fn ca_match(data : Bytes, off : Int32, tag : String) -> Bool {
  let n = tag.length()
  if off < 0 || off + n > data.length() {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if data[off + i].to_int() != tag[i].to_int() {
      return false
    }
  }
  true
}

// ---------------------------------------------------------------------------
// Sega Dreamcast STR (`dcstr.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Sega Dreamcast STR container (`dcstr.c: dcstr_probe`).
pub fn av_dcstr_probe(data : Bytes) -> Int32 {
  if data.length() >= 224 && ca_match(data, 213, "Sega Stream") {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Sega Dreamcast STR container (`dcstr.c`).
pub fn av_dcstr_open(data : Bytes) -> Result[ConsoleAudioDemux, String] {
  let n = data.length()
  if n < 0x800 || av_dcstr_probe(data) == 0 {
    return Err("dcstr: invalid Sega Stream header")
  }
  let base_ch = ca_le32(data, 0).reinterpret_as_int()
  let sample_rate = ca_le32(data, 4).reinterpret_as_int()
  let codec_id = ca_le32(data, 8)
  let align = ca_le32(data, 12).reinterpret_as_int()
  let duration = ca_le32(data, 20).to_uint64().reinterpret_as_int64()
  let mult = ca_le32(data, 24).reinterpret_as_int()
  if sample_rate <= 0 ||
    base_ch <= 0 ||
    mult <= 0 ||
    mult > 0x7fffffff / base_ch {
    return Err("dcstr: invalid header parameters")
  }
  let channels = base_ch * mult
  if align <= 0 || align > 0x7fffffff / channels {
    return Err("dcstr: invalid block_align")
  }
  let block_align = align * channels
  let codec = match codec_id {
    4U => "adpcm_aica"
    16U => "pcm_s16le_planar"
    _ => return Err("dcstr: unsupported codec")
  }

  let packets : Array[ConsoleAudioPacket] = []
  let mut pos = 0x800
  let mut pts = 0L
  while pos < n {
    let avail = n - pos
    let sz = if avail < block_align { avail } else { block_align }
    packets.push({ data: Bytes::makei(sz, i => data[pos + i]), pts, })
    if codec_id == 16U {
      pts += (sz / (2 * channels)).to_int64()
    } else {
      pts += (sz * 2 / channels).to_int64()
    }
    pos += sz
  }

  Ok({
    format_name: "dcstr",
    codec,
    sample_rate,
    channels,
    block_align,
    duration,
    metadata: [],
    packets,
  })
}

// ---------------------------------------------------------------------------
// Eurocom MUSX (`musx.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Eurocom MUSX container (`musx.c: musx_probe`).
pub fn av_musx_probe(data : Bytes) -> Int32 {
  if data.length() < 12 || !ca_match(data, 0, "MUSX") {
    return 0
  }
  let version = ca_le32(data, 8)
  if version == 10U ||
    version == 6U ||
    version == 5U ||
    version == 4U ||
    version == 201U {
    probe_score_max / 5 * 2
  } else {
    0
  }
}

///|
/// Open and demux a Eurocom MUSX container (`musx.c`).
pub fn av_musx_open(data : Bytes) -> Result[ConsoleAudioDemux, String] {
  let n = data.length()
  if n < 44 || av_musx_probe(data) == 0 {
    return Err("musx: invalid MUSX header")
  }
  let version = ca_le32(data, 8)
  let mut codec = ""
  let mut channels = 2
  let mut sample_rate = 32000
  let mut block_align = 0
  let mut offset = 0

  if version == 201U {
    offset = ca_le32(data, 24).reinterpret_as_int()
    codec = "adpcm_psx"
    channels = 2
    sample_rate = 32000
    block_align = 0x80 * channels
  } else if version == 10U {
    offset = 0x800
    if ca_match(data, 16, "PS3_") {
      channels = 2
      sample_rate = 44100
      if n >= 80 && (ca_match(data, 64, "DAT4") || ca_match(data, 64, "DAT8")) {
        channels = ca_le32(data, 72).reinterpret_as_int()
        sample_rate = ca_le32(data, 76).reinterpret_as_int()
      }
      codec = "adpcm_ima_dat4"
      block_align = 0x20 * channels
    } else if ca_match(data, 16, "WII_") {
      if n < 80 || (!ca_match(data, 64, "DAT4") && !ca_match(data, 64, "DAT8")) {
        return Err("musx: unsupported WII_ coding")
      }
      channels = ca_le32(data, 72).reinterpret_as_int()
      sample_rate = ca_le32(data, 76).reinterpret_as_int()
      codec = "adpcm_ima_dat4"
      block_align = 0x20 * channels
    } else if ca_match(data, 16, "XE__") {
      codec = "adpcm_ima_dat4"
      channels = 2
      sample_rate = 32000
      block_align = 0x20 * channels
    } else if ca_match(data, 16, "PSP_") {
      codec = "adpcm_psx"
      channels = 2
      sample_rate = 32768
      block_align = 0x80 * channels
    } else if ca_match(data, 16, "PS2_") {
      codec = "adpcm_psx"
      channels = 2
      sample_rate = 32000
      block_align = 0x80 * channels
    } else {
      return Err("musx: unsupported v10 platform tag")
    }
    // version 4, 5, 6
  } else if ca_match(data, 16, "GC__") {
    codec = "adpcm_ima_dat4"
    channels = 2
    block_align = 0x20 * channels
    sample_rate = 32000
    offset = ca_be32(data, 40).reinterpret_as_int()
  } else if ca_match(data, 16, "PS2_") {
    codec = "adpcm_psx"
    channels = 2
    block_align = 0x80 * channels
    sample_rate = 32000
    offset = ca_le32(data, 40).reinterpret_as_int()
  } else if ca_match(data, 16, "XB__") {
    codec = "adpcm_ima_dat4"
    channels = 2
    block_align = 0x20 * channels
    sample_rate = 44100
    offset = ca_le32(data, 40).reinterpret_as_int()
  } else {
    return Err("musx: unsupported legacy platform tag")
  }

  if channels <= 0 ||
    channels > 64 ||
    sample_rate <= 0 ||
    block_align <= 0 ||
    offset < 0 ||
    offset > n {
    return Err("musx: invalid header parameters or offset")
  }

  let packets : Array[ConsoleAudioPacket] = []
  let mut pos = offset
  let mut pts = 0L
  while pos < n {
    let avail = n - pos
    let sz = if avail < block_align { avail } else { block_align }
    packets.push({ data: Bytes::makei(sz, i => data[pos + i]), pts, })
    if codec == "adpcm_psx" {
      pts += (sz / (16 * channels) * 28).to_int64()
    } else {
      pts += (sz * 2 / channels).to_int64()
    }
    pos += sz
  }

  Ok({
    format_name: "musx",
    codec,
    sample_rate,
    channels,
    block_align,
    duration: pts,
    metadata: [],
    packets,
  })
}

// ---------------------------------------------------------------------------
// Argonaut Games CVG demuxer & muxer (`argo_cvg.c`)
// ---------------------------------------------------------------------------

///|
/// Probe an Argonaut Games CVG container (`argo_cvg.c: argo_cvg_probe`).
pub fn av_argo_cvg_probe(data : Bytes, filename : String) -> Int32 {
  if !probe_match_ext(filename, "cvg") || data.length() < 12 {
    return 0
  }
  let size = ca_le32(data, 0)
  let loop_flag = ca_le32(data, 4)
  let reverb = ca_le32(data, 8)
  if size < 8U || loop_flag > 1U || reverb > 1U {
    return 0
  }
  probe_score_max / 4 + 1
}

///|
/// Open and demux an Argonaut Games CVG container (`argo_cvg.c`).
pub fn av_argo_cvg_open(data : Bytes) -> Result[ConsoleAudioDemux, String] {
  let n = data.length()
  if n < 16 {
    return Err("argo_cvg: truncated header")
  }
  let size = ca_le32(data, 0).to_uint64().reinterpret_as_int64()
  let loop_flag = ca_le32(data, 4)
  let reverb = ca_le32(data, 8)
  if size < 8L || loop_flag > 1U || reverb > 1U {
    return Err("argo_cvg: invalid header fields")
  }
  let csum_pos = (size + 4L).to_int()
  if csum_pos < 12 || csum_pos + 4 > n {
    return Err("argo_cvg: missing trailing checksum")
  }
  let checksum = ca_le32(data, csum_pos)
  let num_blocks = ((size - 8L) / 16L).to_int()
  let metadata = [
    ("loop", loop_flag.to_string()),
    ("reverb", reverb.to_string()),
    ("checksum", checksum.to_string()),
  ]

  let packets : Array[ConsoleAudioPacket] = []
  let mut pos = 12
  let mut blocks_read = 0
  while blocks_read < num_blocks {
    let rem = num_blocks - blocks_read
    let take = if rem < 32 { rem } else { 32 }
    let sz = take * 16
    if pos + sz > n {
      return Err("argo_cvg: truncated ADPCM payload")
    }
    packets.push({
      data: Bytes::makei(sz, i => data[pos + i]),
      pts: (blocks_read * 28).to_int64(),
    })
    pos += sz
    blocks_read += take
  }

  Ok({
    format_name: "argo_cvg",
    codec: "adpcm_psx",
    sample_rate: 22050,
    channels: 1,
    block_align: 16,
    duration: (num_blocks * 28).to_int64(),
    metadata,
    packets,
  })
}

///|
/// Mux mono `adpcm_psx` blocks (multiples of 16 bytes) into an Argonaut Games
/// CVG container with exact byte-sum checksum (`argo_cvg.c: ff_argo_cvg_muxer`).
pub fn av_argo_cvg_mux(
  adpcm_psx_blocks : Bytes,
  loop_flag~ : Bool = false,
  reverb~ : Bool = true,
) -> Result[Bytes, String] {
  let len = adpcm_psx_blocks.length()
  if len % 16 != 0 {
    return Err("argo_cvg: payload size must be a multiple of 16")
  }
  let lp : UInt32 = if loop_flag { 1U } else { 0U }
  let rv : UInt32 = if reverb { 1U } else { 0U }
  let size : UInt32 = (len + 8).reinterpret_as_uint()
  let mut checksum : UInt32 = lp + rv
  for i = 0; i < len; i = i + 1 {
    checksum = checksum + adpcm_psx_blocks[i].to_uint()
  }
  checksum = checksum +
    (size & 0xffU) +
    ((size >> 8) & 0xffU) +
    ((size >> 16) & 0xffU) +
    ((size >> 24) & 0xffU)

  let out : Array[Byte] = Array(capacity=12 + len + 4)
  ca_push_le32(out, size)
  ca_push_le32(out, lp)
  ca_push_le32(out, rv)
  for i = 0; i < len; i = i + 1 {
    out.push(adpcm_psx_blocks[i])
  }
  ca_push_le32(out, checksum)
  Ok(Bytes::from_array(out))
}
