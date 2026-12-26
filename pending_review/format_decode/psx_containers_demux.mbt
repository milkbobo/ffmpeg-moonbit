// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 PlayStation audio container demuxers:
/// - `libavformat/ads.c`  (Sony PS2 ADS/SS2: SShd/SSbd)
/// - `libavformat/vpk.c`  (Sony PS2 VPK: `VPK `)
/// - `libavformat/svag.c` (Konami PS2 SVAG: `Svag`)
/// - `libavformat/xvag.c` (Sony PS3 XVAG: `XVAG`/`fmat`, PSX ADPCM & MP3)
/// Copyright (c) 2015 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct PsxContainerPacket {
  data : Bytes
  pts : Int64
}

///|
pub struct PsxContainerDemux {
  format_name : String
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  duration : Int64
  packets : Array[PsxContainerPacket]
}

///|
fn psxc_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn psxc_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn psxc_match4(
  data : Bytes,
  off : Int32,
  a : Byte,
  b : Byte,
  c : Byte,
  d : Byte,
) -> Bool {
  off >= 0 &&
  off + 4 <= data.length() &&
  data[off] == a &&
  data[off + 1] == b &&
  data[off + 2] == c &&
  data[off + 3] == d
}

///|
fn psxc_slice_packets(
  data : Bytes,
  start : Int32,
  block_align : Int32,
  channels : Int32,
  is_pcm16 : Bool,
) -> Array[PsxContainerPacket] {
  let n = data.length()
  let packets : Array[PsxContainerPacket] = []
  let mut pos = start
  let mut pts : Int64 = 0L
  while pos < n {
    let avail = n - pos
    let sz = if avail < block_align { avail } else { block_align }
    let payload = Bytes::makei(sz, i => data[pos + i])
    packets.push({ data: payload, pts, })
    let step : Int64 = if is_pcm16 {
      (sz / (2 * channels)).to_int64()
    } else {
      (sz / (16 * channels) * 28).to_int64()
    }
    pts += step
    pos += sz
  }
  packets
}

// ---------------------------------------------------------------------------
// Sony PS2 ADS / SS2 (`ads.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Sony PS2 ADS/SS2 container (`ads.c: ads_probe`).
pub fn av_ads_probe(data : Bytes) -> Int32 {
  if data.length() < 36 {
    return 0
  }
  if psxc_match4(data, 0, b'S', b'S', b'h', b'd') &&
    psxc_match4(data, 32, b'S', b'S', b'b', b'd') {
    probe_score_max / 3 * 2
  } else {
    0
  }
}

///|
/// Open and demux a Sony PS2 ADS/SS2 container (`ads.c`).
pub fn av_ads_open(data : Bytes) -> Result[PsxContainerDemux, String] {
  if data.length() < 40 || av_ads_probe(data) == 0 {
    return Err("ads: invalid SShd/SSbd header")
  }
  let codec_code = psxc_le32(data, 8).reinterpret_as_int()
  let sample_rate = psxc_le32(data, 12).reinterpret_as_int()
  let channels = psxc_le32(data, 16).reinterpret_as_int()
  let align = psxc_le32(data, 20).reinterpret_as_int()
  if sample_rate <= 0 || channels <= 0 || align <= 0 {
    return Err("ads: invalid header parameters")
  }
  if align > 0x7fffffff / channels {
    return Err("ads: block_align overflow")
  }
  let block_align = channels * align
  let is_pcm = codec_code == 1
  let codec = if is_pcm { "pcm_s16le_planar" } else { "adpcm_psx" }
  let size = psxc_le32(data, 36).to_uint64().reinterpret_as_int64()
  let duration = if !is_pcm && size >= 0x40L {
    (size - 0x40L) / 16L / channels.to_int64() * 28L
  } else {
    0L
  }
  let packets = psxc_slice_packets(data, 40, block_align, channels, is_pcm)
  Ok({
    format_name: "ads",
    codec,
    sample_rate,
    channels,
    block_align,
    duration,
    packets,
  })
}

// ---------------------------------------------------------------------------
// Sony PS2 VPK (`vpk.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Sony PS2 VPK container (`vpk.c: vpk_probe`).
pub fn av_vpk_probe(data : Bytes) -> Int32 {
  if data.length() < 4 {
    return 0
  }
  // AV_RL32(p->buf) == MKBETAG('V','P','K',' ') => bytes ' ', 'K', 'P', 'V'
  if psxc_match4(data, 0, b' ', b'K', b'P', b'V') {
    probe_score_max / 3 * 2
  } else {
    0
  }
}

///|
/// Open and demux a Sony PS2 VPK container (`vpk.c`).
pub fn av_vpk_open(data : Bytes) -> Result[PsxContainerDemux, String] {
  let n = data.length()
  if n < 24 || av_vpk_probe(data) == 0 {
    return Err("vpk: invalid header")
  }
  let duration = psxc_le32(data, 4).to_uint64().reinterpret_as_int64() *
    28L /
    16L
  let offset = psxc_le32(data, 8).reinterpret_as_int()
  let block_align = psxc_le32(data, 12).reinterpret_as_int()
  let sample_rate = psxc_le32(data, 16).reinterpret_as_int()
  let channels = psxc_le32(data, 20).reinterpret_as_int()
  if sample_rate <= 0 || block_align <= 0 || channels <= 0 {
    return Err("vpk: invalid header parameters")
  }
  if offset < 24 || offset > n {
    return Err("vpk: invalid data offset")
  }
  let samples_per_block = (block_align / channels).to_int64() * 28L / 16L
  if samples_per_block <= 0L {
    return Err("vpk: invalid samples_per_block")
  }
  let block_count = (duration + samples_per_block - 1L) / samples_per_block
  let last_block_size = ((duration - (block_count - 1L) * samples_per_block) *
  16L /
  28L *
  channels.to_int64()).to_int()
  if last_block_size < 0 || last_block_size > block_align {
    return Err("vpk: invalid last_block_size")
  }

  let packets : Array[PsxContainerPacket] = []
  let mut pos = offset
  let mut pts : Int64 = 0L
  let total_blocks = block_count.to_int()
  for blk = 1; blk <= total_blocks; blk = blk + 1 {
    if pos >= n {
      break
    }
    if blk < total_blocks {
      let avail = n - pos
      let sz = if avail < block_align { avail } else { block_align }
      let payload = Bytes::makei(sz, i => data[pos + i])
      packets.push({ data: payload, pts, })
      pts += (sz / (16 * channels) * 28).to_int64()
      pos += sz
    } else if last_block_size > 0 {
      let per_ch_size = last_block_size / channels
      let per_ch_skip = (block_align - last_block_size) / channels
      let out : Array[Byte] = Array(capacity=last_block_size)
      let mut truncated = false
      for _ch = 0; _ch < channels; _ch = _ch + 1 {
        if pos + per_ch_size > n {
          truncated = true
          break
        }
        for j = 0; j < per_ch_size; j = j + 1 {
          out.push(data[pos + j])
        }
        pos += per_ch_size + per_ch_skip
      }
      if !truncated && !out.is_empty() {
        packets.push({ data: Bytes::from_array(out), pts, })
      }
    }
  }

  Ok({
    format_name: "vpk",
    codec: "adpcm_psx",
    sample_rate,
    channels,
    block_align,
    duration,
    packets,
  })
}

// ---------------------------------------------------------------------------
// Konami PS2 SVAG (`svag.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Konami PS2 SVAG container (`svag.c: svag_probe`).
pub fn av_svag_probe(data : Bytes) -> Int32 {
  if psxc_match4(data, 0, b'S', b'v', b'a', b'g') {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Konami PS2 SVAG container (`svag.c`).
pub fn av_svag_open(data : Bytes) -> Result[PsxContainerDemux, String] {
  if data.length() < 0x800 || av_svag_probe(data) == 0 {
    return Err("svag: invalid or truncated header")
  }
  let size = psxc_le32(data, 4).to_uint64().reinterpret_as_int64()
  let sample_rate = psxc_le32(data, 8).reinterpret_as_int()
  let channels = psxc_le32(data, 12).reinterpret_as_int()
  let align = psxc_le32(data, 16).reinterpret_as_int()
  if sample_rate <= 0 || channels <= 0 || channels > 8 || align <= 0 {
    return Err("svag: invalid header parameters")
  }
  if align > 0x7fffffff / channels {
    return Err("svag: block_align overflow")
  }
  let block_align = align * channels
  let duration = size / (16 * channels).to_int64() * 28L
  let packets = psxc_slice_packets(data, 0x800, block_align, channels, false)
  Ok({
    format_name: "svag",
    codec: "adpcm_psx",
    sample_rate,
    channels,
    block_align,
    duration,
    packets,
  })
}

// ---------------------------------------------------------------------------
// Sony PS3 XVAG (`xvag.c`)
// ---------------------------------------------------------------------------

///|
/// Probe a Sony PS3 XVAG container (`xvag.c: xvag_probe`).
pub fn av_xvag_probe(data : Bytes) -> Int32 {
  if data.length() < 36 {
    return 0
  }
  if psxc_match4(data, 0, b'X', b'V', b'A', b'G') &&
    psxc_match4(data, 32, b'f', b'm', b'a', b't') {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Sony PS3 XVAG container (`xvag.c`).
pub fn av_xvag_open(data : Bytes) -> Result[PsxContainerDemux, String] {
  let n = data.length()
  if n < 64 || av_xvag_probe(data) == 0 {
    return Err("xvag: invalid XVAG/fmat header")
  }
  let off_le = psxc_le32(data, 4)
  let off_be = psxc_be32(data, 4)
  let big_endian = off_le > off_be
  let offset_u = if big_endian { off_be } else { off_le }
  let codec_code = if big_endian {
    psxc_be32(data, 36)
  } else {
    psxc_le32(data, 36)
  }
  let channels = (if big_endian {
    psxc_be32(data, 40)
  } else {
    psxc_le32(data, 40)
  }).reinterpret_as_int()
  let duration = (if big_endian {
      psxc_be32(data, 48)
    } else {
      psxc_le32(data, 48)
    })
    .to_uint64()
    .reinterpret_as_int64()
  let sample_rate = (if big_endian {
    psxc_be32(data, 60)
  } else {
    psxc_le32(data, 60)
  }).reinterpret_as_int()

  if sample_rate <= 0 || channels <= 0 || channels > 64 {
    return Err("xvag: invalid sample_rate or channels")
  }
  if codec_code != 0x1cU {
    return Err("xvag: unsupported codec")
  }
  if offset_u > n.reinterpret_as_uint() || offset_u < 64U {
    return Err("xvag: invalid data offset")
  }
  let offset = offset_u.reinterpret_as_int()

  if offset + 2 <= n && data[offset] == b'\xff' && data[offset + 1] == b'\xfb' {
    let raw = Bytes::makei(n - offset, i => data[offset + i])
    let packets : Array[PsxContainerPacket] = []
    match av_mp3_open(raw) {
      Ok(track) =>
        for f in track.frames {
          let start = f.pos.to_int()
          let pkt_bytes = Bytes::makei(f.size, i => raw[start + i])
          packets.push({ data: pkt_bytes, pts: f.pts, })
        }
      Err(_) => {
        let mut pos = 0
        let mut pts = 0L
        while pos < raw.length() {
          let sz = if raw.length() - pos < 0x1000 {
            raw.length() - pos
          } else {
            0x1000
          }
          packets.push({ data: Bytes::makei(sz, i => raw[pos + i]), pts, })
          pts += 1L
          pos += sz
        }
      }
    }
    Ok({
      format_name: "xvag",
      codec: "mp3",
      sample_rate,
      channels,
      block_align: 0x1000,
      duration,
      packets,
    })
  } else {
    let block_align = 16 * channels
    let packets = psxc_slice_packets(data, offset, block_align, channels, false)
    Ok({
      format_name: "xvag",
      codec: "adpcm_psx",
      sample_rate,
      channels,
      block_align,
      duration,
      packets,
    })
  }
}
