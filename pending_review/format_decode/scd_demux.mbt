// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/scd.c` (Square Enix SCD container:
/// `SEDBSSCF` v3 multi-track audio with `pcm_s16be` and `mp3` payloads).
/// Copyright (C) 2021 Zane van Iperen (zane@zanevaniperen.com)
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct ScdTrack {
  index : Int32
  codec : String
  sample_rate : Int32
  channels : Int32
  length : Int32
  absolute_offset : Int32
  loop_start : Int32
  loop_end : Int32
  metadata : Array[(String, String)]
}

///|
pub struct ScdPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
}

///|
pub struct ScdDemux {
  version : Int32
  tracks : Array[ScdTrack]
  packets : Array[ScdPacket]
}

///|
fn scd_be16(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 8) | data[off + 1].to_uint()
}

///|
fn scd_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn scd_read_offset_table(
  data : Bytes,
  offset : Int32,
  count : Int32,
) -> Result[Array[Int32], String] {
  let n = data.length()
  if offset < 0 ||
    count < 0 ||
    offset.to_int64() + count.to_int64() * 4L > n.to_int64() {
    return Err("scd: offset table out of bounds")
  }
  let entries : Array[Int32] = Array(capacity=count)
  for i = 0; i < count; i = i + 1 {
    entries.push(scd_be32(data, offset + i * 4).reinterpret_as_int())
  }
  Ok(entries)
}

///|
/// Probe a Square Enix SCD container (`scd.c: scd_probe`).
pub fn av_scd_probe(data : Bytes) -> Int32 {
  if data.length() < 8 {
    return 0
  }
  if data[0] == b'S' &&
    data[1] == b'E' &&
    data[2] == b'D' &&
    data[3] == b'B' &&
    data[4] == b'S' &&
    data[5] == b'S' &&
    data[6] == b'C' &&
    data[7] == b'F' {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Square Enix SCD container (`scd.c`).
pub fn av_scd_open(data : Bytes) -> Result[ScdDemux, String] {
  let n = data.length()
  if n < 20 || av_scd_probe(data) == 0 {
    return Err("scd: invalid SEDBSSCF header")
  }
  let version = scd_be32(data, 8).reinterpret_as_int()
  let header_size = scd_be16(data, 14).reinterpret_as_int()
  if version != 3 {
    return Err("scd: unsupported version")
  }
  if header_size < 20 || header_size + 28 > n {
    return Err("scd: invalid header_size")
  }

  let t0_count = scd_be16(data, header_size).reinterpret_as_int()
  let t1_count = scd_be16(data, header_size + 2).reinterpret_as_int()
  let t2_count = scd_be16(data, header_size + 4).reinterpret_as_int()
  let t0_off = scd_be32(data, header_size + 8).reinterpret_as_int()
  let t1_off = scd_be32(data, header_size + 12).reinterpret_as_int()
  let t2_off = scd_be32(data, header_size + 16).reinterpret_as_int()

  match scd_read_offset_table(data, t0_off, t0_count) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let table1 = match scd_read_offset_table(data, t1_off, t1_count) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match scd_read_offset_table(data, t2_off, t2_count) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  let tracks : Array[ScdTrack] = []
  let track_pkts : Array[Array[ScdPacket]] = []
  for idx = 0; idx < t1_count; idx = idx + 1 {
    let hoff = table1[idx]
    if hoff < 0 || hoff + 32 > n {
      return Err("scd: track header out of bounds")
    }
    let length = scd_be32(data, hoff).reinterpret_as_int()
    let num_channels = scd_be32(data, hoff + 4).reinterpret_as_int()
    let raw_sr = scd_be32(data, hoff + 8).reinterpret_as_int()
    let data_type = scd_be32(data, hoff + 12).reinterpret_as_int()
    let loop_start = scd_be32(data, hoff + 16).reinterpret_as_int()
    let loop_end = scd_be32(data, hoff + 20).reinterpret_as_int()
    let data_offset = scd_be32(data, hoff + 24).reinterpret_as_int()
    if num_channels <= 0 ||
      num_channels > 8 ||
      raw_sr <= 0 ||
      raw_sr >= 192000 ||
      loop_start > loop_end ||
      length < 0 {
      return Err("scd: invalid track header")
    }
    let abs_off = hoff + 32 + data_offset
    if abs_off < 0 || abs_off > n {
      return Err("scd: track data offset out of bounds")
    }
    // scd.c:208 adjusts MP3 sample_rate by +1 (e.g. Drakengard 3 stores 47999).
    let sample_rate = if data_type == 7 { raw_sr + 1 } else { raw_sr }
    let codec = match data_type {
      0 => "pcm_s16be"
      7 => "mp3"
      _ => "unknown"
    }
    let metadata = [
      ("start", abs_off.to_string()),
      ("loop_start", loop_start.to_string()),
      ("loop_end", loop_end.to_string()),
    ]
    tracks.push({
      index: idx,
      codec,
      sample_rate,
      channels: num_channels,
      length,
      absolute_offset: abs_off,
      loop_start,
      loop_end,
      metadata,
    })

    let avail = if abs_off + length <= n { length } else { n - abs_off }
    let pkts : Array[ScdPacket] = []
    if data_type == 0 {
      let frame_bytes = num_channels * 2
      let chunk = 1024 * frame_bytes
      let mut off = 0
      while off + frame_bytes <= avail {
        let rem = avail - off
        let mut sz = if rem < chunk { rem } else { chunk }
        sz = sz / frame_bytes * frame_bytes
        let pts = (off / frame_bytes).to_int64()
        pkts.push({
          stream_index: idx,
          data: Bytes::makei(sz, i => data[abs_off + off + i]),
          pts,
        })
        off += sz
      }
    } else if data_type == 7 && avail > 0 {
      let raw = Bytes::makei(avail, i => data[abs_off + i])
      match av_mp3_open(raw) {
        Ok(mp3) =>
          for f in mp3.frames {
            let start = f.pos.to_int()
            pkts.push({
              stream_index: idx,
              data: Bytes::makei(f.size, i => raw[start + i]),
              pts: f.pts,
            })
          }
        Err(_) => {
          let mut off = 0
          let mut pts = 0L
          while off < avail {
            let sz = if avail - off < 4096 { avail - off } else { 4096 }
            pkts.push({
              stream_index: idx,
              data: Bytes::makei(sz, i => raw[off + i]),
              pts,
            })
            off += sz
            pts += 1L
          }
        }
      }
    }
    track_pkts.push(pkts)
  }

  // Round-robin interleave packets across tracks (matching scd_read_packet).
  let packets : Array[ScdPacket] = []
  let cursors : Array[Int32] = Array::make(t1_count, 0)
  let mut remaining = true
  while remaining {
    remaining = false
    for idx = 0; idx < t1_count; idx = idx + 1 {
      let cur = cursors[idx]
      if cur < track_pkts[idx].length() {
        packets.push(track_pkts[idx][cur])
        cursors[idx] = cur + 1
        remaining = true
      }
    }
  }

  Ok({ version, tracks, packets, })
}
