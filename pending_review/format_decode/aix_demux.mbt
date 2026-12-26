// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/aixdec.c`:
/// CRI AIX multi-stream ADX audio container demuxer.
/// Copyright (c) 2016 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct AixStream {
  index : Int32
  sample_rate : Int32
  channels : Int32
  extradata : Bytes
}

///|
pub struct AixPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  duration : Int64
}

///|
pub struct AixDemux {
  streams : Array[AixStream]
  packets : Array[AixPacket]
}

///|
fn aix_be16(data : Bytes, off : Int32) -> Int32 {
  (data[off].to_int() << 8) | data[off + 1].to_int()
}

///|
fn aix_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn aix_match4(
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
/// Probe a CRI AIX container (`aixdec.c: aix_probe`).
pub fn av_aix_probe(data : Bytes) -> Int32 {
  if data.length() < 16 {
    return 0
  }
  if aix_match4(data, 0, b'A', b'I', b'X', b'F') &&
    aix_be32(data, 8) == 0x01000014U &&
    aix_be32(data, 12) == 0x00000800U {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a CRI AIX container (`aixdec.c`).
pub fn av_aix_open(data : Bytes) -> Result[AixDemux, String] {
  let n = data.length()
  if n < 0x30 || !aix_match4(data, 0, b'A', b'I', b'X', b'F') {
    return Err("aix: invalid AIXF header")
  }
  let first_offset_u = aix_be32(data, 4).to_uint64() + 8UL
  if first_offset_u > n.to_uint64() {
    return Err("aix: first_offset beyond EOF")
  }
  let first_offset = first_offset_u.to_int()
  let nb_segments = aix_be16(data, 24)
  if nb_segments <= 0 {
    return Err("aix: zero segments")
  }
  let stream_list_offset = 0x20 + 0x10 * nb_segments + 0x10
  if stream_list_offset >= first_offset || stream_list_offset + 8 > n {
    return Err("aix: invalid stream list offset")
  }
  let nb_streams = data[stream_list_offset].to_int()
  if nb_streams <= 0 {
    return Err("aix: zero streams")
  }
  let list_base = stream_list_offset + 8
  if list_base + nb_streams * 8 > first_offset {
    return Err("aix: truncated stream list")
  }
  let rates : Array[Int32] = []
  let chs : Array[Int32] = []
  for i = 0; i < nb_streams; i = i + 1 {
    let off = list_base + i * 8
    rates.push(aix_be32(data, off).reinterpret_as_int())
    chs.push(data[off + 4].to_int())
  }

  let streams : Array[AixStream] = []
  let mut pos = first_offset
  for i = 0; i < nb_streams; i = i + 1 {
    if pos + 16 > n || !aix_match4(data, pos, b'A', b'I', b'X', b'P') {
      return Err("aix: missing initial AIXP extradata chunk")
    }
    let size_u = aix_be32(data, pos + 4)
    if size_u <= 8U ||
      pos.to_uint64() + 8UL + size_u.to_uint64() > n.to_uint64() {
      return Err("aix: invalid extradata chunk size")
    }
    let ed_len = (size_u - 8U).reinterpret_as_int()
    let ed_start = pos + 16
    let ed = Bytes::makei(ed_len, j => data[ed_start + j])
    streams.push({
      index: i,
      sample_rate: rates[i],
      channels: chs[i],
      extradata: ed,
    })
    pos = ed_start + ed_len
  }

  let packets : Array[AixPacket] = []
  let stream_pts : Array[Int64] = Array::make(nb_streams, 0L)

  while pos + 8 <= n {
    let mut is_aixp = aix_match4(data, pos, b'A', b'I', b'X', b'P')
    let is_aixe = aix_match4(data, pos, b'A', b'I', b'X', b'E')
    let mut size_u = aix_be32(data, pos + 4)
    pos += 8
    if is_aixe {
      let skip_u = size_u.to_uint64()
      if pos.to_uint64() + skip_u > n.to_uint64() {
        break
      }
      pos += skip_u.to_int()
      let mut eof = false
      for _i = 0; _i < nb_streams; _i = _i + 1 {
        if pos + 8 > n {
          eof = true
          break
        }
        let s_u = aix_be32(data, pos + 4).to_uint64()
        pos += 8
        if pos.to_uint64() + s_u > n.to_uint64() {
          eof = true
          break
        }
        pos += s_u.to_int()
      }
      if eof || pos + 8 > n {
        break
      }
      is_aixp = aix_match4(data, pos, b'A', b'I', b'X', b'P')
      size_u = aix_be32(data, pos + 4)
      pos += 8
    }
    if !is_aixp {
      return Err("aix: unexpected chunk magic")
    }
    if size_u <= 8U || pos.to_uint64() + size_u.to_uint64() > n.to_uint64() {
      return Err("aix: invalid AIXP payload size")
    }
    let idx = data[pos].to_int()
    let total_st = data[pos + 1].to_int()
    if total_st != nb_streams || idx >= nb_streams {
      return Err("aix: invalid AIXP stream index")
    }
    let dur = aix_be16(data, pos + 2).to_int64()
    let seq = aix_be32(data, pos + 4).reinterpret_as_int()
    let pay_len = (size_u - 8U).reinterpret_as_int()
    let pay_start = pos + 8
    pos = pay_start + pay_len
    if seq < 0 {
      continue
    }
    let payload = Bytes::makei(pay_len, j => data[pay_start + j])
    let pts = stream_pts[idx]
    packets.push({ stream_index: idx, data: payload, pts, duration: dur, })
    stream_pts[idx] = pts + dur
  }

  Ok({ streams, packets, })
}
