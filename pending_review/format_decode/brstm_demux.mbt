// Moved to pending_review/format_decode on 2026-12-08.
///|
/// Nintendo BRSTM / BFSTM / BCSTM audio container demuxer ported from
/// FFmpeg 9.0.3 `libavformat/brstm.c`.
/// Copyright (c) 2012 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One demuxed packet from a BRSTM / BFSTM / BCSTM stream.
pub struct BrstmPacket {
  data : Bytes
  pts : Int64
  duration : Int32
}

///|
/// Parsed Nintendo BRSTM / BFSTM / BCSTM container.
pub struct BrstmDemux {
  format_name : String
  codec : String
  sample_rate : Int32
  channels : Int32
  total_samples : Int64
  little_endian : Bool
  block_count : Int32
  block_size : Int32
  samples_per_block : Int32
  metadata : Array[(String, String)]
  packets : Array[BrstmPacket]
}

///|
fn brstm_le16(data : Bytes, off : Int32) -> UInt32 {
  pb_u8(data, off) | (pb_u8(data, off + 1) << 8)
}

///|
fn brstm_u16(data : Bytes, off : Int32, le : Bool) -> UInt32 {
  if le {
    brstm_le16(data, off)
  } else {
    pb_be16(data, off)
  }
}

///|
fn brstm_u32(data : Bytes, off : Int32, le : Bool) -> UInt32 {
  if le {
    pb_le32(data, off)
  } else {
    pb_be32(data, off)
  }
}

///|
fn brstm_put_u32(out : Array[Byte], v : UInt32, le : Bool) -> Unit {
  if le {
    out.push((v & 0xffU).to_byte())
    out.push(((v >> 8) & 0xffU).to_byte())
    out.push(((v >> 16) & 0xffU).to_byte())
    out.push(((v >> 24) & 0xffU).to_byte())
  } else {
    out.push(((v >> 24) & 0xffU).to_byte())
    out.push(((v >> 16) & 0xffU).to_byte())
    out.push(((v >> 8) & 0xffU).to_byte())
    out.push((v & 0xffU).to_byte())
  }
}

///|
/// Probe a Nintendo BRSTM (`RSTM` + BOM) stream (`brstm.c: probe`).
pub fn av_brstm_probe(buf : Bytes) -> Int32 {
  if buf.length() < 6 {
    return 0
  }
  if buf[0] == b'R' && buf[1] == b'S' && buf[2] == b'T' && buf[3] == b'M' {
    let bom = brstm_le16(buf, 4)
    if bom == 0xFFFEU || bom == 0xFEFFU {
      return probe_score_max / 3 * 2
    }
  }
  0
}

///|
/// Probe a Nintendo BFSTM / BCSTM (`FSTM` / `CSTM` + BOM) stream
/// (`brstm.c: probe_bfstm`).
pub fn av_bfstm_probe(buf : Bytes) -> Int32 {
  if buf.length() < 6 {
    return 0
  }
  if (buf[0] == b'F' || buf[0] == b'C') &&
    buf[1] == b'S' &&
    buf[2] == b'T' &&
    buf[3] == b'M' {
    let bom = brstm_le16(buf, 4)
    if bom == 0xFFFEU || bom == 0xFEFFU {
      return probe_score_max / 3 * 2
    }
  }
  0
}

///|
fn brstm_open_internal(
  data : Bytes,
  bfstm : Bool,
) -> Result[BrstmDemux, String] {
  let len = data.length()
  if len < 16 {
    return Err("brstm: truncated file header")
  }
  let bom = pb_be16(data, 4)
  if bom != 0xFEFFU && bom != 0xFFFEU {
    return Err("brstm: invalid byte order mark")
  }
  let le = bom == 0xFFFEU
  let mut cur = 6
  let mut start = 0L
  let mut pos = 0L

  if !bfstm {
    if !pb_match(data, 0, "RSTM") {
      return Err("brstm: missing RSTM magic")
    }
    // major (1), minor (1), file_size (4), header_size (2)
    cur = 12
    let hdr_size = brstm_u16(data, cur, le).reinterpret_as_int()
    if hdr_size < 14 || hdr_size + 4 > len {
      return Err("brstm: invalid header size")
    }
    cur = hdr_size
    pos = cur.to_int64()
    if !pb_match(data, cur, "HEAD") {
      return Err("brstm: missing HEAD chunk")
    }
    cur += 4
  } else {
    if !pb_match(data, 0, "FSTM") && !pb_match(data, 0, "CSTM") {
      return Err("bfstm: missing FSTM/CSTM magic")
    }
    if len < 20 {
      return Err("bfstm: truncated header")
    }
    let hdr_size = brstm_u16(data, cur, le).reinterpret_as_int()
    cur += 2
    // unknown constant (4) + file size (4)
    cur += 8
    let section_count = brstm_u16(data, cur, le).reinterpret_as_int()
    cur += 4 // section_count (2) + padding (2)
    let mut info_offset = 0L
    let mut i = 0
    while cur + 4 <= len &&
          cur < hdr_size &&
          !(start != 0L && info_offset != 0L) &&
          i < section_count {
      let flag = brstm_u16(data, cur, le)
      cur += 4 // flag (2) + padding (2)
      match flag {
        0x4000U => {
          if cur + 8 > len {
            return Err("bfstm: truncated section directory")
          }
          info_offset = brstm_u32(data, cur, le).to_int64()
          cur += 8
        }
        0x4001U => {
          if cur + 8 > len {
            return Err("bfstm: truncated section directory")
          }
          cur += 8
        }
        0x4002U => {
          if cur + 8 > len {
            return Err("bfstm: truncated section directory")
          }
          start = brstm_u32(data, cur, le).to_int64() + 8L
          cur += 8
        }
        0x4003U => {
          if cur + 8 > len {
            return Err("bfstm: truncated section directory")
          }
          cur += 8
        }
        _ => ()
      }
      i += 1
    }
    if info_offset <= 0L || start <= 0L || info_offset + 4L > len.to_int64() {
      return Err("bfstm: missing INFO or DATA section")
    }
    cur = info_offset.to_int()
    pos = info_offset
    if !pb_match(data, cur, "INFO") {
      return Err("bfstm: missing INFO chunk")
    }
    cur += 4
  }

  if cur + 28 > len {
    return Err("brstm: truncated HEAD/INFO header")
  }
  let chunk_size = brstm_u32(data, cur, le).to_int64()
  cur += 4
  if chunk_size < 40L || pos + chunk_size > len.to_int64() {
    return Err("brstm: invalid HEAD/INFO size")
  }
  cur += 4 // unknown
  let h1offset = brstm_u32(data, cur, le).to_int64()
  cur += 4
  if h1offset > chunk_size {
    return Err("brstm: h1offset out of range")
  }
  cur += 12
  let mut toffset = brstm_u32(data, cur, le).to_int64() + 16L
  if toffset > chunk_size {
    return Err("brstm: toffset out of range")
  }

  let h1_pos = pos + h1offset + 8L
  if h1_pos < 0L || h1_pos + 48L > len.to_int64() {
    return Err("brstm: truncated stream info")
  }
  cur = h1_pos.to_int()
  let codec_code = data[cur].to_int()
  cur += 1
  let codec = match codec_code {
    0 => "pcm_s8_planar"
    1 => if le { "pcm_s16le_planar" } else { "pcm_s16be_planar" }
    2 => if le { "adpcm_thp_le" } else { "adpcm_thp" }
    _ => return Err("brstm: unsupported codec")
  }
  let loop_flag = data[cur].to_int()
  cur += 1
  let channels = data[cur].to_int()
  cur += 1
  if channels <= 0 || channels > 14 {
    return Err("brstm: invalid channel count")
  }
  cur += 1 // padding
  let sample_rate = if bfstm {
    let r = brstm_u32(data, cur, le)
    cur += 4
    r.reinterpret_as_int()
  } else {
    let r = brstm_u16(data, cur, le)
    cur += 4 // u16 sample_rate + 2 bytes padding
    r.reinterpret_as_int()
  }
  if sample_rate <= 0 {
    return Err("brstm: invalid sample rate")
  }
  let metadata : Array[(String, String)] = []
  let loop_raw = brstm_u32(data, cur, le).to_int64()
  cur += 4
  if loop_flag != 0 {
    // av_rescale(loop_raw, AV_TIME_BASE, sample_rate)
    let loop_us = (loop_raw * 1000000L + (sample_rate / 2).to_int64()) /
      sample_rate.to_int64()
    metadata.push(("loop_start", loop_us.to_string()))
  }
  let duration = brstm_u32(data, cur, le).to_int64()
  cur += 4
  if !bfstm {
    start = brstm_u32(data, cur, le).to_int64()
    cur += 4
  }
  let block_count_u = brstm_u32(data, cur, le)
  cur += 4
  if block_count_u > 65535U {
    return Err("brstm: too many blocks")
  }
  let block_count = block_count_u.reinterpret_as_int()
  let block_size_u = brstm_u32(data, cur, le)
  cur += 4
  if block_size_u.to_int64() > 0xFFFFFFFFL / channels.to_int64() {
    return Err("brstm: block size overflow")
  }
  let block_size = block_size_u.reinterpret_as_int()
  let samples_per_block = brstm_u32(data, cur, le).reinterpret_as_int()
  cur += 4
  let last_block_used_bytes = brstm_u32(data, cur, le).reinterpret_as_int()
  cur += 4
  let last_block_samples = brstm_u32(data, cur, le).reinterpret_as_int()
  cur += 4
  let last_block_size = brstm_u32(data, cur, le).reinterpret_as_int()
  cur += 4
  if last_block_size < 0 ||
    last_block_size.to_int64() > 0xFFFFFFFFL / channels.to_int64() ||
    last_block_used_bytes < 0 ||
    last_block_used_bytes > last_block_size {
    return Err("brstm: invalid last block dimensions")
  }

  let is_thp = codec == "adpcm_thp" || codec == "adpcm_thp_le"
  let table = Array::make(channels * 32, (0 : Byte))
  if is_thp {
    let tpos = (pos + toffset).to_int()
    if tpos < 0 || tpos + 4 > len {
      return Err("brstm: truncated coefficient offset")
    }
    let t_val = brstm_u32(data, tpos, le).to_int64()
    toffset = if !bfstm {
      t_val + 16L
    } else {
      toffset + t_val + (channels * 8 - 8).to_int64()
    }
    if toffset > chunk_size {
      return Err("brstm: coefficient table offset out of range")
    }
    if !bfstm {
      let off_list_pos = pos + toffset - 8L * (channels + 1).to_int64()
      if off_list_pos < 0L ||
        off_list_pos + (channels * 8).to_int64() > len.to_int64() {
        return Err("brstm: truncated channel offset table")
      }
      let offsets : Array[(Int32, Int64)] = []
      let mut o_cur = off_list_pos.to_int()
      for ch = 0; ch < channels; ch = ch + 1 {
        let co = brstm_u32(data, o_cur + 4, le).to_int64()
        offsets.push((ch, co))
        o_cur += 8
      }
      // Insertion sort by offset ascending (matches qsort in brstm.c)
      for a = 1; a < offsets.length(); a = a + 1 {
        let key = offsets[a]
        let mut b = a - 1
        while b >= 0 && offsets[b].1 > key.1 {
          offsets[b + 1] = offsets[b]
          b -= 1
        }
        offsets[b + 1] = key
      }
      for ch = 0; ch < channels; ch = ch + 1 {
        let cpos = (pos + 16L + offsets[ch].1).to_int()
        if cpos < 0 || cpos + 32 > len {
          return Err("brstm: truncated THP coefficient table")
        }
        for j = 0; j < 32; j = j + 1 {
          table[ch * 32 + j] = data[cpos + j]
        }
      }
    } else {
      let mut cpos = (pos + toffset).to_int()
      for ch = 0; ch < channels; ch = ch + 1 {
        if cpos < 0 || cpos + 32 > len {
          return Err("bfstm: truncated THP coefficient table")
        }
        for j = 0; j < 32; j = j + 1 {
          table[ch * 32 + j] = data[cpos + j]
        }
        cpos += 46 // 32 bytes coeffs + 14 bytes skipped
      }
    }
  }

  // Scan top-level chunks after HEAD/INFO for ADPC/SEEK and DATA
  let mut scan = (pos + chunk_size).to_int()
  let mut adpc : Array[Byte]? = None
  let mut data_start = -1
  while scan + 8 <= len {
    let tag = pb_le32(data, scan)
    let csz = brstm_u32(data, scan + 4, le).to_int64()
    scan += 8
    if csz < 8L {
      return Err("brstm: invalid chunk size")
    }
    let body_sz = csz - 8L
    if tag == 0x4B454553U || tag == 0x43504441U {
      // "SEEK" or "ADPC"
      if !is_thp || adpc is Some(_) {
        scan += body_sz.to_int()
      } else {
        let asize = block_count * channels * 4
        if body_sz < asize.to_int64() || scan + asize > len {
          return Err("brstm: truncated ADPC/SEEK chunk")
        }
        let buf = Array::make(asize, (0 : Byte))
        if bfstm && codec != "adpcm_thp_le" {
          // Big-endian BFSTMs store little-endian SEEK entries.
          let mut j = 0
          while j + 1 < asize {
            buf[j + 1] = data[scan + j]
            buf[j] = data[scan + j + 1]
            j += 2
          }
        } else {
          for j = 0; j < asize; j = j + 1 {
            buf[j] = data[scan + j]
          }
        }
        adpc = Some(buf)
        scan += body_sz.to_int()
      }
    } else if tag == 0x41544144U {
      // "DATA"
      if start < scan.to_int64() || (is_thp && adpc is None) {
        return Err("brstm: invalid DATA offset or missing ADPC")
      }
      let mut ds = start.to_int()
      if bfstm && is_thp {
        ds += 24
      }
      if ds > len {
        return Err("brstm: DATA starts past EOF")
      }
      data_start = ds
      break
    } else {
      if scan.to_int64() + body_sz > len.to_int64() {
        break
      }
      scan += body_sz.to_int()
    }
  }

  if data_start < 0 {
    return Err("brstm: missing DATA chunk")
  }

  // Demux all blocks into packets matching FFmpeg brstm.c read_packet
  let packets : Array[BrstmPacket] = []
  let mut dpos = data_start
  let mut pts = 0L
  for blk = 0; blk < block_count; blk = blk + 1 {
    if dpos >= len {
      break
    }
    let is_last = blk == block_count - 1
    let mut size = if is_last { last_block_used_bytes } else { block_size }
    let samples = if is_last { last_block_samples } else { samples_per_block }
    let mut skip = if is_last {
      last_block_size - last_block_used_bytes
    } else {
      0
    }
    if is_last && is_thp && samples.to_int64() < size.to_int64() * 14L / 8L {
      let mut adj = samples / 14 * 8
      if samples % 14 != 0 {
        adj += (samples % 14 + 1) / 2 + 1
      }
      skip += size - adj
      size = adj
    }
    if is_thp {
      let adpc_buf = adpc.unwrap()
      let out : Array[Byte] = Array(capacity=8 + (32 + 4 + size) * channels)
      let pkt_le = codec == "adpcm_thp_le"
      brstm_put_u32(out, (size * channels).reinterpret_as_uint(), pkt_le)
      brstm_put_u32(out, samples.reinterpret_as_uint(), pkt_le)
      for j = 0; j < 32 * channels; j = j + 1 {
        out.push(table[j])
      }
      let adpc_base = blk * 4 * channels
      for j = 0; j < 4 * channels; j = j + 1 {
        out.push(adpc_buf[adpc_base + j])
      }
      for _ch = 0; _ch < channels; _ch = _ch + 1 {
        if dpos + size > len {
          return Err("brstm: truncated THP audio block")
        }
        for j = 0; j < size; j = j + 1 {
          out.push(data[dpos + j])
        }
        dpos += size + skip
      }
      packets.push({ data: Bytes::from_array(out), pts, duration: samples, })
    } else {
      // Planar PCM block: channels * size contiguous bytes, skipping per-channel
      // padding if last_block_used_bytes < last_block_size.
      let total = size * channels
      if skip == 0 {
        if dpos + total > len {
          return Err("brstm: truncated PCM audio block")
        }
        packets.push({
          data: data[dpos:dpos + total].to_owned(),
          pts,
          duration: samples,
        })
        dpos += total
      } else {
        let out : Array[Byte] = Array(capacity=total)
        for _ch = 0; _ch < channels; _ch = _ch + 1 {
          if dpos + size > len {
            return Err("brstm: truncated PCM last block")
          }
          for j = 0; j < size; j = j + 1 {
            out.push(data[dpos + j])
          }
          dpos += size + skip
        }
        packets.push({ data: Bytes::from_array(out), pts, duration: samples, })
      }
    }
    pts += samples.to_int64()
  }

  Ok({
    format_name: if bfstm {
      "bfstm"
    } else {
      "brstm"
    },
    codec,
    sample_rate,
    channels,
    total_samples: duration,
    little_endian: le,
    block_count,
    block_size,
    samples_per_block,
    metadata,
    packets,
  })
}

///|
/// Open and demux a Nintendo BRSTM (`.brstm`) container.
pub fn av_brstm_open(data : Bytes) -> Result[BrstmDemux, String] {
  brstm_open_internal(data, false)
}

///|
/// Open and demux a Nintendo BFSTM / BCSTM (`.bfstm` / `.bcstm`) container.
pub fn av_bfstm_open(data : Bytes) -> Result[BrstmDemux, String] {
  brstm_open_internal(data, true)
}
