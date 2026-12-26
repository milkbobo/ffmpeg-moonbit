///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/gxf.c` & `gxf.h`:
/// SMPTE 360M GXF (General eXchange Format) broadcast container demuxer.
/// copyright (c) 2006 Reimar Doeffinger
/// Copyright (c) 2006 Reimar Doeffinger
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct GxfStream {
  index : Int32
  track_id : Int32
  track_type : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
  start_time : Int64
  duration : Int64
}

///|
pub struct GxfPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
}

///|
pub struct GxfDemux {
  streams : Array[GxfStream]
  packets : Array[GxfPacket]
  time_base_num : Int32
  time_base_den : Int32
  metadata : Array[(String, String)]
}

///|
fn gxf_be16(data : Bytes, off : Int32) -> Int32 {
  (data[off].to_int() << 8) | data[off + 1].to_int()
}

///|
fn gxf_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn gxf_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn gxf_le64(data : Bytes, off : Int32) -> UInt64 {
  gxf_le32(data, off).to_uint64() | (gxf_le32(data, off + 4).to_uint64() << 32)
}

///|
fn gxf_pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn gxf_format_timecode(timecode : UInt32, fields_per_frame : Int32) -> String? {
  if timecode >> 31 != 0U {
    return None
  }
  let field = (timecode & 0xffU).reinterpret_as_int()
  let frame = if fields_per_frame != 0 {
    field / fields_per_frame
  } else {
    field
  }
  let second = ((timecode >> 8) & 0xffU).reinterpret_as_int()
  let minute = ((timecode >> 16) & 0xffU).reinterpret_as_int()
  let hour = ((timecode >> 24) & 0x1fU).reinterpret_as_int()
  let drop = ((timecode >> 29) & 1U) != 0U
  let sep = if drop { ";" } else { ":" }
  Some(
    gxf_pad2(hour) +
    ":" +
    gxf_pad2(minute) +
    ":" +
    gxf_pad2(second) +
    sep +
    gxf_pad2(frame),
  )
}

///|
fn gxf_fps_tag(fps : Int32) -> (Int32, Int32) {
  match fps {
    1 => (60, 1)
    2 => (60000, 1001)
    3 => (50, 1)
    4 => (30, 1)
    5 => (30000, 1001)
    6 => (25, 1)
    7 => (24, 1)
    8 => (24000, 1001)
    _ => (0, 0)
  }
}

///|
fn gxf_fps_umf(flags : UInt32) -> (Int32, Int32) {
  let mut v = (flags & 0x7c0U) >> 6
  let mut idx = 0
  while v > 1U {
    v = v >> 1
    idx += 1
  }
  match idx {
    0 => (50, 1)
    1 => (60000, 1001)
    2 => (24, 1)
    3 => (25, 1)
    4 => (30000, 1001)
    _ => (0, 0)
  }
}

///|
fn gxf_parse_packet_header(data : Bytes, pos : Int32) -> (Int32, Int32)? {
  if pos < 0 || pos + 16 > data.length() {
    return None
  }
  if gxf_be32(data, pos) != 0U || data[pos + 4].to_int() != 1 {
    return None
  }
  let pkt_type = data[pos + 5].to_int()
  let raw_len = gxf_be32(data, pos + 6)
  if raw_len >> 24 != 0U || raw_len < 16U {
    return None
  }
  if gxf_be32(data, pos + 10) != 0U ||
    data[pos + 14].to_int() != 0xe1 ||
    data[pos + 15].to_int() != 0xe2 {
    return None
  }
  Some((pkt_type, raw_len.reinterpret_as_int() - 16))
}

///|
fn gxf_codec_for_track_type(
  track_type : Int32,
) -> (MediaType, String, Int32, Int32)? {
  match track_type {
    9 => Some((MediaType::Audio, "pcm_s24le", 48000, 1))
    10 => Some((MediaType::Audio, "pcm_s16le", 48000, 1))
    17 => Some((MediaType::Audio, "ac3", 48000, 2))
    3 | 4 => Some((MediaType::Video, "mjpeg", 0, 0))
    11 | 12 | 20 => Some((MediaType::Video, "mpeg2video", 0, 0))
    22 | 23 => Some((MediaType::Video, "mpeg1video", 0, 0))
    26 | 29 => Some((MediaType::Video, "h264", 0, 0))
    13 | 14 | 15 | 16 | 25 => Some((MediaType::Video, "dvvideo", 0, 0))
    30 => Some((MediaType::Video, "dnxhd", 0, 0))
    _ => None
  }
}

///|
fn gxf_find_or_add_stream(
  streams : Array[GxfStream],
  track_id : Int32,
  track_type : Int32,
  start_time : Int64,
  duration : Int64,
) -> Int32? {
  for i = 0; i < streams.length(); i = i + 1 {
    if streams[i].track_id == track_id {
      return Some(i)
    }
  }
  match gxf_codec_for_track_type(track_type) {
    Some((media_type, codec, sample_rate, channels)) => {
      let idx = streams.length()
      streams.push({
        index: idx,
        track_id,
        track_type,
        media_type,
        codec,
        sample_rate,
        channels,
        start_time,
        duration,
      })
      Some(idx)
    }
    None => None
  }
}

///|
/// Probe a GXF stream (`gxf.c: gxf_probe`).
pub fn av_gxf_probe(data : Bytes) -> Int32 {
  if data.length() < 16 {
    return 0
  }
  if data[0] == b'\x00' &&
    data[1] == b'\x00' &&
    data[2] == b'\x00' &&
    data[3] == b'\x00' &&
    data[4] == b'\x01' &&
    data[5] == b'\xbc' &&
    data[10] == b'\x00' &&
    data[11] == b'\x00' &&
    data[12] == b'\x00' &&
    data[13] == b'\x00' &&
    data[14] == b'\xe1' &&
    data[15] == b'\xe2' {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a GXF container (`gxf.c`).
pub fn av_gxf_open(data : Bytes) -> Result[GxfDemux, String] {
  let n = data.length()
  let mut pos = 0
  let (first_type, map_len_init) = match gxf_parse_packet_header(data, pos) {
    Some(v) => v
    None => return Err("gxf: map packet header not found")
  }
  if first_type != 0xbc {
    return Err("gxf: expected PKT_MAP at start of file")
  }
  pos += 16
  let map_end = pos + map_len_init
  if map_end > n || map_len_init < 6 {
    return Err("gxf: truncated map packet")
  }
  if data[pos].to_int() != 0xe0 || data[pos + 1].to_int() != 0xff {
    return Err("gxf: unknown version or invalid map preamble")
  }
  pos += 2
  let mut map_len = map_len_init - 2
  let mat_len = gxf_be16(data, pos)
  pos += 2
  map_len -= 2
  if mat_len > map_len || pos + mat_len > map_end {
    return Err("gxf: material data longer than map data")
  }
  let mut first_field : Int64 = -1L
  let mut last_field : Int64 = -1L
  let mat_end = pos + mat_len
  while pos + 2 <= mat_end {
    let tag = data[pos].to_int()
    let tlen = data[pos + 1].to_int()
    pos += 2
    if pos + tlen > mat_end {
      break
    }
    if tlen == 4 {
      let v = gxf_be32(data, pos).to_uint64().reinterpret_as_int64()
      if tag == 0x41 {
        first_field = v
      } else if tag == 0x42 {
        last_field = v
      }
    }
    pos += tlen
  }
  pos = mat_end
  map_len -= mat_len

  if map_len < 2 || pos + 2 > map_end {
    return Err("gxf: missing track description length")
  }
  let tracks_len = gxf_be16(data, pos)
  pos += 2
  map_len -= 2
  if tracks_len > map_len || pos + tracks_len > map_end {
    return Err("gxf: track description longer than map data")
  }
  let tracks_end = pos + tracks_len
  let streams : Array[GxfStream] = []
  let metadata : Array[(String, String)] = []
  let mut tb_num = 0
  let mut tb_den = 0
  let mut last_fpf = 0

  while pos + 4 <= tracks_end {
    let raw_type = data[pos].to_int()
    let raw_id = data[pos + 1].to_int()
    let tlen = gxf_be16(data, pos + 2)
    pos += 4
    let tend = pos + tlen
    if tend > tracks_end {
      break
    }
    if (raw_type & 0x80) == 0 || (raw_id & 0xc0) != 0xc0 {
      pos = tend
      continue
    }
    let track_type = raw_type & 0x7f
    let track_id = raw_id & 0x3f
    let mut fps_num = 0
    let mut fps_den = 0
    let mut fpf = 0
    let mut aux_data : UInt64 = 0x80000000UL
    while pos + 2 <= tend {
      let tag = data[pos].to_int()
      let sub_len = data[pos + 1].to_int()
      pos += 2
      if pos + sub_len > tend {
        break
      }
      if sub_len == 4 {
        let v = gxf_be32(data, pos).reinterpret_as_int()
        if tag == 0x50 {
          let (fn_, fd_) = gxf_fps_tag(v)
          fps_num = fn_
          fps_den = fd_
        } else if tag == 0x52 && (v == 1 || v == 2) {
          fpf = v
          last_fpf = v
        }
      } else if sub_len == 8 && tag == 0x4d {
        aux_data = gxf_le64(data, pos)
      }
      pos += sub_len
    }
    pos = tend

    if track_type == 7 || track_type == 8 || track_type == 24 {
      let tc = (aux_data & 0xffffffffUL).to_uint()
      match gxf_format_timecode(tc, fpf) {
        Some(s) => metadata.push(("timecode", s))
        None => ()
      }
    }
    let st_dur = if first_field >= 0L &&
      last_field >= 0L &&
      last_field >= first_field {
      last_field - first_field
    } else {
      0L
    }
    let st_start = if first_field >= 0L { first_field } else { 0L }
    if gxf_find_or_add_stream(streams, track_id, track_type, st_start, st_dur)
      is Some(_) {
      if (tb_num == 0 || tb_den == 0) && fps_num > 0 && fps_den > 0 {
        tb_num = fps_den
        tb_den = fps_num * 2
      }
    }
  }

  pos = map_end

  // Optional FLT (0xfc) and UMF (0xfd) packets immediately after PKT_MAP
  let mut pkt_type = 0
  let mut pkt_len = 0
  let mut have_next = false
  match gxf_parse_packet_header(data, pos) {
    Some((pt, pl)) => {
      pkt_type = pt
      pkt_len = pl
      pos += 16
      have_next = true
    }
    None => ()
  }
  if have_next && pkt_type == 0xfc {
    if pos + pkt_len > n {
      return Err("gxf: truncated FLT packet")
    }
    pos += pkt_len
    have_next = false
    match gxf_parse_packet_header(data, pos) {
      Some((pt, pl)) => {
        pkt_type = pt
        pkt_len = pl
        pos += 16
        have_next = true
      }
      None => ()
    }
  }
  if have_next && pkt_type == 0xfd {
    if pos + pkt_len > n {
      return Err("gxf: truncated UMF packet")
    }
    let umf_start = pos
    if pkt_len >= 0x39 {
      let flags = gxf_le32(data, umf_start + 5 + 0x30)
      let (fn_, fd_) = gxf_fps_umf(flags)
      if (tb_num == 0 || tb_den == 0) && fn_ > 0 && fd_ > 0 {
        tb_num = fd_
        tb_den = fn_ * 2
      }
      if pkt_len >= 0x39 + 0x18 {
        let tc_in = gxf_le32(data, umf_start + 0x39 + 0x10)
        let tc_out = gxf_le32(data, umf_start + 0x39 + 0x14)
        match gxf_format_timecode(tc_in, last_fpf) {
          Some(s) => metadata.push(("timecode_at_mark_in", s))
          None => ()
        }
        match gxf_format_timecode(tc_out, last_fpf) {
          Some(s) => metadata.push(("timecode_at_mark_out", s))
          None => ()
        }
      }
    }
    pos += pkt_len
    have_next = false
  }

  if tb_num == 0 || tb_den == 0 {
    tb_num = 1001
    tb_den = 60000
  }

  // Parse remaining packets (PKT_MEDIA, PKT_MAP, PKT_FLT, PKT_UMF, PKT_EOS)
  let packets : Array[GxfPacket] = []
  let mut pending = have_next
  while true {
    let (pt, pl) = if pending {
      pending = false
      (pkt_type, pkt_len)
    } else {
      match gxf_parse_packet_header(data, pos) {
        Some(v) => {
          pos += 16
          v
        }
        None => break
      }
    }
    if pos + pl > n {
      break
    }
    let pkt_end = pos + pl
    if pt == 0xbf && pl >= 16 {
      let track_type = data[pos].to_int()
      let track_id = data[pos + 1].to_int()
      let field_nr = gxf_be32(data, pos + 2).to_uint64().reinterpret_as_int64()
      let field_info = gxf_be32(data, pos + 6)
      let mut pay_start = pos + 16
      let mut pay_len = pl - 16
      match gxf_find_or_add_stream(streams, track_id, track_type, 0L, 0L) {
        Some(sidx) => {
          let st = streams[sidx]
          if st.codec == "pcm_s24le" || st.codec == "pcm_s16le" {
            let bps = if st.codec == "pcm_s24le" { 3 } else { 2 }
            let first = (field_info >> 16).reinterpret_as_int()
            let last = (field_info & 0xffffU).reinterpret_as_int()
            if first <= last && last * bps <= pay_len {
              pay_start += first * bps
              pay_len = (last - first) * bps
            }
          }
          if pay_len > 0 && pay_start + pay_len <= pkt_end {
            let payload = Bytes::makei(pay_len, i => data[pay_start + i])
            packets.push({ stream_index: sidx, data: payload, pts: field_nr, })
          }
        }
        None => ()
      }
    }
    pos = pkt_end
    if pt == 0xfb {
      break
    }
  }

  if streams.is_empty() {
    return Err("gxf: no supported media streams found")
  }
  Ok({
    streams,
    packets,
    time_base_num: tb_num,
    time_base_den: tb_den,
    metadata,
  })
}
