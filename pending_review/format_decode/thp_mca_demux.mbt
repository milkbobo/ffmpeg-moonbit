// thp_mca_demux, moved from libavformat on 2026-12-09 (game/console private
// container; pending review per FORMAT_DISTRIBUTION chapter 4).
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// MoonBit port of FFmpeg 9.0.3 Nintendo THP-ADPCM family containers:
/// - `libavformat/thp.c`      (Nintendo GameCube/Wii THP movie: `THP\0`)
/// - `libavformat/mca.c`      (Capcom MCA audio: `MADP`, `adpcm_thp_le`)
/// - `libavformat/redspark.c` (RedSpark encrypted-header audio: `RedSpark`)
/// Copyright (c) 2020 Zixing Liu
/// Copyright (c) 2013 James Almer
/// Copyright (c) 2007 Marco Gerards
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

// ---------------------------------------------------------------------------
// Shared byte helpers
// ---------------------------------------------------------------------------

///|
fn tm_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn tm_le16(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() | (data[off + 1].to_uint() << 8)
}

///|
fn tm_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn tm_rol32(v : UInt32, bits : Int32) -> UInt32 {
  (v << bits) | (v >> (32 - bits))
}

///|
fn tm_rescale_us(samples : Int64, sample_rate : Int32) -> Int64 {
  let sr = sample_rate.to_int64()
  (samples * 1000000L + sr / 2L) / sr
}

// ---------------------------------------------------------------------------
// Nintendo THP (`thp.c`)
// ---------------------------------------------------------------------------

///|
pub struct ThpStream {
  index : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
  width : Int32
  height : Int32
  duration : Int64
}

///|
pub struct ThpPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  duration : Int64
}

///|
pub struct ThpDemux {
  version : Int32
  fps : Double
  streams : Array[ThpStream]
  packets : Array[ThpPacket]
}

///|
/// Probe a Nintendo THP movie container (`thp.c: thp_probe`).
pub fn av_thp_probe(data : Bytes) -> Int32 {
  if data.length() < 20 {
    return 0
  }
  if data[0] != b'T' || data[1] != b'H' || data[2] != b'P' || data[3] != b'\x00' {
    return 0
  }
  let d = Float::reinterpret_from_uint(tm_be32(data, 16)).to_double()
  if d.is_nan() || d < 0.1 || d > 1000.0 {
    probe_score_max / 4
  } else {
    probe_score_max
  }
}

///|
/// Open and demux a Nintendo THP container (`thp.c`).
pub fn av_thp_open(data : Bytes) -> Result[ThpDemux, String] {
  let n = data.length()
  if n < 48 || av_thp_probe(data) == 0 {
    return Err("thp: invalid THP header")
  }
  let version = tm_be32(data, 4).reinterpret_as_int()
  let fps = Float::reinterpret_from_uint(tm_be32(data, 16)).to_double()
  if fps.is_nan() || fps <= 0.0 || fps > 10000.0 {
    return Err("thp: invalid frame rate")
  }
  let framecnt = tm_be32(data, 20).reinterpret_as_int()
  let first_framesz = tm_be32(data, 24).reinterpret_as_int()
  let compoff = tm_be32(data, 32).reinterpret_as_int()
  let first_frame = tm_be32(data, 40).reinterpret_as_int()
  if compoff < 0 || compoff + 20 > n || framecnt < 0 {
    return Err("thp: invalid component offset or frame count")
  }
  let compcount = tm_be32(data, compoff).reinterpret_as_int()
  if compcount < 0 || compcount > 16 {
    return Err("thp: invalid component count")
  }

  let streams : Array[ThpStream] = []
  let mut video_index = -1
  let mut audio_index = -1
  let mut pos = compoff + 20
  for i = 0; i < compcount; i = i + 1 {
    let comp = data[compoff + 4 + i].to_int()
    if comp == 0 {
      if video_index >= 0 {
        break
      }
      if pos + 8 > n {
        return Err("thp: truncated video component")
      }
      let width = tm_be32(data, pos).reinterpret_as_int()
      let height = tm_be32(data, pos + 4).reinterpret_as_int()
      pos += 8
      if version == 0x11000 {
        if pos + 4 > n {
          return Err("thp: truncated v1.1 video component")
        }
        pos += 4
      }
      video_index = streams.length()
      streams.push({
        index: video_index,
        media_type: Video,
        codec: "thp",
        sample_rate: 0,
        channels: 0,
        width,
        height,
        duration: framecnt.to_int64(),
      })
    } else if comp == 1 {
      if audio_index >= 0 {
        break
      }
      if pos + 12 > n {
        return Err("thp: truncated audio component")
      }
      let channels = tm_be32(data, pos).reinterpret_as_int()
      let sample_rate = tm_be32(data, pos + 4).reinterpret_as_int()
      let duration = tm_be32(data, pos + 8).to_uint64().reinterpret_as_int64()
      pos += 12
      if channels <= 0 || channels > 14 || sample_rate <= 0 {
        return Err("thp: invalid audio parameters")
      }
      audio_index = streams.length()
      streams.push({
        index: audio_index,
        media_type: Audio,
        codec: "adpcm_thp",
        sample_rate,
        channels,
        width: 0,
        height: 0,
        duration,
      })
    }
  }
  if video_index < 0 {
    return Err("thp: missing video component")
  }

  let has_audio = audio_index >= 0
  let packets : Array[ThpPacket] = []
  let mut cur_frame = first_frame
  let mut cur_framesz = first_framesz
  let mut audio_pts = 0L

  for f = 0; f < framecnt; f = f + 1 {
    let hdr_sz = if has_audio { 16 } else { 12 }
    if cur_frame < 0 || cur_frame + hdr_sz > n {
      return Err("thp: truncated frame header")
    }
    let next_framesz = tm_be32(data, cur_frame).reinterpret_as_int()
    let vsize = tm_be32(data, cur_frame + 8).reinterpret_as_int()
    let asize = if has_audio {
      tm_be32(data, cur_frame + 12).reinterpret_as_int()
    } else {
      0
    }
    let voff = cur_frame + hdr_sz
    if vsize < 0 || voff + vsize > n {
      return Err("thp: truncated video frame")
    }
    packets.push({
      stream_index: video_index,
      data: Bytes::makei(vsize, i => data[voff + i]),
      pts: f.to_int64(),
      duration: 1L,
    })
    if has_audio && asize > 0 {
      let aoff = voff + vsize
      if aoff + asize > n {
        return Err("thp: truncated audio frame")
      }
      let adata = Bytes::makei(asize, i => data[aoff + i])
      let adur = if asize >= 8 {
        tm_be32(adata, 4).to_uint64().reinterpret_as_int64()
      } else {
        0L
      }
      packets.push({
        stream_index: audio_index,
        data: adata,
        pts: audio_pts,
        duration: adur,
      })
      audio_pts += adur
    }
    let step = if cur_framesz > 1 { cur_framesz } else { 1 }
    cur_frame += step
    cur_framesz = next_framesz
  }

  Ok({ version, fps, streams, packets, })
}

// ---------------------------------------------------------------------------
// Capcom MCA (`mca.c`) & RedSpark (`redspark.c`)
// ---------------------------------------------------------------------------

///|
pub struct ThpAudioPacket {
  data : Bytes
  pts : Int64
  duration : Int64
}

///|
pub struct ThpAudioDemux {
  format_name : String
  codec : String
  sample_rate : Int32
  channels : Int32
  duration : Int64
  extradata : Bytes
  metadata : Array[(String, String)]
  packets : Array[ThpAudioPacket]
}

///|
/// Probe a Capcom MCA audio container (`mca.c: probe`).
pub fn av_mca_probe(data : Bytes) -> Int32 {
  if data.length() < 6 {
    return 0
  }
  if data[0] == b'M' &&
    data[1] == b'A' &&
    data[2] == b'D' &&
    data[3] == b'P' &&
    tm_le16(data, 4) <= 5U {
    probe_score_max / 3 * 2
  } else {
    0
  }
}

///|
/// Open and demux a Capcom MCA container (`mca.c`).
pub fn av_mca_open(data : Bytes) -> Result[ThpAudioDemux, String] {
  let n = data.length()
  if n < 44 || av_mca_probe(data) == 0 {
    return Err("mca: invalid MADP header")
  }
  let version = tm_le16(data, 4).reinterpret_as_int()
  let channels = data[8].to_int()
  let block_size = tm_le16(data, 10).reinterpret_as_int()
  let nb_samples = tm_le32(data, 12).to_uint64().reinterpret_as_int64()
  let sample_rate = tm_le32(data, 16).reinterpret_as_int()
  let loop_start = tm_le32(data, 20).to_uint64().reinterpret_as_int64()
  let loop_end = tm_le32(data, 24).to_uint64().reinterpret_as_int64()
  let mut header_size = tm_le32(data, 28).to_uint64().reinterpret_as_int64()
  let data_size = tm_le32(data, 32).to_uint64().reinterpret_as_int64()
  let mut nb_metadata = tm_le16(data, 40).reinterpret_as_int()

  let samples_per_block = ((block_size * 14) >> 3).to_int64()
  if samples_per_block < 1L ||
    channels <= 0 ||
    channels > 14 ||
    sample_rate <= 0 ||
    loop_start > loop_end {
    return Err("mca: invalid header parameters")
  }
  let block_count = nb_samples / samples_per_block
  if block_count < 1L {
    return Err("mca: block_count < 1")
  }

  let file_size = n.to_int64()
  let mut data_start = 0L
  if version <= 4 {
    if file_size < data_size {
      return Err("mca: data_size exceeds file size")
    }
    data_start = file_size - data_size
    if version <= 3 {
      nb_metadata = 0
      header_size = data_start
    }
  } else if version == 5 {
    let min_hdr = 0x30L * channels.to_int64() + 4L
    if min_hdr > header_size || header_size > file_size {
      return Err("mca: invalid v5 header_size")
    }
    let data_off_pos = (header_size - min_hdr).to_int()
    data_start = tm_le32(data, data_off_pos).to_uint64().reinterpret_as_int64()
    if data_start + data_size > file_size {
      if header_size + data_size > file_size {
        return Err("mca: corrupted v5 data offset")
      }
      data_start = file_size - data_size
    }
  } else {
    return Err("mca: unsupported version")
  }

  let coef_base = 0x30L * channels.to_int64()
  if coef_base + nb_metadata.to_int64() * 0x14L > header_size {
    return Err("mca: invalid coefficient offset")
  }
  let coef_offset = (header_size - coef_base + nb_metadata.to_int64() * 0x14L).to_int()
  if coef_offset < 0 || coef_offset + channels * 0x30 - 0x10 > n {
    return Err("mca: coefficient table out of bounds")
  }
  let ed : Array[Byte] = Array(capacity=channels * 32)
  for ch = 0; ch < channels; ch = ch + 1 {
    let base = coef_offset + ch * 0x30
    for j = 0; j < 32; j = j + 1 {
      ed.push(data[base + j])
    }
  }
  let extradata = Bytes::from_array(ed)

  let metadata = [
    ("loop_start", tm_rescale_us(loop_start, sample_rate).to_string()),
    ("loop_end", tm_rescale_us(loop_end, sample_rate).to_string()),
  ]

  let pkt_bytes = block_size * channels
  let packets : Array[ThpAudioPacket] = []
  let mut pos = data_start.to_int()
  let mut pts = 0L
  let total_blocks = block_count.to_int()
  for _b = 0; _b < total_blocks; _b = _b + 1 {
    if pos >= n {
      break
    }
    let avail = n - pos
    let sz = if avail < pkt_bytes { avail } else { pkt_bytes }
    packets.push({
      data: Bytes::makei(sz, i => data[pos + i]),
      pts,
      duration: samples_per_block,
    })
    pos += sz
    pts += samples_per_block
  }

  Ok({
    format_name: "mca",
    codec: "adpcm_thp_le",
    sample_rate,
    channels,
    duration: nb_samples,
    extradata,
    metadata,
    packets,
  })
}

///|
/// Probe a RedSpark encrypted-header audio container (`redspark.c: redspark_probe`).
pub fn av_redspark_probe(data : Bytes) -> Int32 {
  if data.length() < 8 {
    return 0
  }
  let d0 = tm_be32(data, 0)
  let mut key = d0 ^ 0x52656453U
  key = tm_rol32(key, 11)
  key = key + tm_rol32(key, 3)
  let d1 = tm_be32(data, 4) ^ key
  // 'p','a','r','k' = 0x7061726b
  if d1 == 0x7061726bU {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a RedSpark container (`redspark.c`).
pub fn av_redspark_open(data : Bytes) -> Result[ThpAudioDemux, String] {
  let n = data.length()
  if n < 4096 || av_redspark_probe(data) == 0 {
    return Err("redspark: invalid or truncated header")
  }
  let hdr : FixedArray[Byte] = FixedArray::make(4096, b'\x00')
  let d0 = tm_be32(data, 0)
  let mut key = d0 ^ 0x52656453U
  hdr[0] = b'R'
  hdr[1] = b'e'
  hdr[2] = b'd'
  hdr[3] = b'S'
  key = tm_rol32(key, 11)
  for i = 4; i < 4096; i = i + 4 {
    key = key + tm_rol32(key, 3)
    let w = tm_be32(data, i) ^ key
    hdr[i] = ((w >> 24) & 0xffU).to_byte()
    hdr[i + 1] = ((w >> 16) & 0xffU).to_byte()
    hdr[i + 2] = ((w >> 8) & 0xffU).to_byte()
    hdr[i + 3] = (w & 0xffU).to_byte()
  }
  let header = Bytes::from_array(hdr)
  let sample_rate = tm_be32(header, 0x3c).reinterpret_as_int()
  if sample_rate <= 0 || sample_rate > 96000 {
    return Err("redspark: invalid sample_rate")
  }
  let duration = tm_be32(header, 0x40).to_uint64().reinterpret_as_int64() * 14L
  let channels = header[0x4e].to_int()
  if channels <= 0 || channels > 14 {
    return Err("redspark: invalid channel count")
  }
  let loop_flag = header[0x4f].to_int()
  let mut coef_off = 0x54 + channels * 8
  if loop_flag != 0 {
    coef_off += 16
  }
  if coef_off + channels * 46 > 4096 {
    return Err("redspark: coefficient table out of bounds")
  }
  let ed : Array[Byte] = Array(capacity=channels * 32)
  for ch = 0; ch < channels; ch = ch + 1 {
    let base = coef_off + ch * 46
    for j = 0; j < 32; j = j + 1 {
      ed.push(header[base + j])
    }
  }
  let extradata = Bytes::from_array(ed)

  let pkt_size = 8 * channels
  let packets : Array[ThpAudioPacket] = []
  let mut pos = 4096
  let mut samples_count = 0L
  while pos + pkt_size <= n && samples_count < duration {
    packets.push({
      data: Bytes::makei(pkt_size, i => data[pos + i]),
      pts: samples_count,
      duration: 14L,
    })
    pos += pkt_size
    samples_count += 14L
  }

  Ok({
    format_name: "redspark",
    codec: "adpcm_thp",
    sample_rate,
    channels,
    duration,
    extradata,
    metadata: [],
    packets,
  })
}
