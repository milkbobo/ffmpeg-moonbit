// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/aaxdec.c` (CRI AAX container:
/// `@UTF` schema/row table with multi-segment seamless `adpcm_adx` playback).
/// Copyright (c) 2020 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct AaxPacket {
  data : Bytes
  pts : Int64
  new_extradata : Bytes?
}

///|
pub struct AaxDemux {
  sample_rate : Int32
  channels : Int32
  extradata : Bytes
  segment_count : Int32
  packets : Array[AaxPacket]
}

///|
priv struct AaxColumn {
  flag : Int32
  col_type : Int32
  name_off : Int32
  offset : Int32
}

///|
priv struct AaxSegment {
  start : Int32
  end : Int32
}

///|
fn aax_be16(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 8) | data[off + 1].to_uint()
}

///|
fn aax_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn aax_cstr_eq(
  data : Bytes,
  strings_off : Int32,
  strings_size : Int32,
  rel_off : Int32,
  target : String,
) -> Bool {
  if rel_off < 0 || rel_off >= strings_size {
    return false
  }
  let base = strings_off + rel_off
  let max_end = strings_off + strings_size
  let tlen = target.length()
  if base + tlen > max_end {
    return false
  }
  for i = 0; i < tlen; i = i + 1 {
    if data[base + i].to_int() != target[i].to_int() {
      return false
    }
  }
  if base + tlen < max_end {
    data[base + tlen] == b'\x00'
  } else {
    true
  }
}

///|
/// Probe a CRI AAX container (`aaxdec.c: aax_probe`).
pub fn av_aax_probe(data : Bytes) -> Int32 {
  if data.length() < 32 {
    return 0
  }
  if data[0] != b'@' || data[1] != b'U' || data[2] != b'T' || data[3] != b'F' {
    return 0
  }
  if aax_be32(data, 4) == 0U {
    return 0
  }
  if aax_be16(data, 8) > 1U {
    return 0
  }
  if aax_be32(data, 28) < 1U {
    return 0
  }
  probe_score_max
}

///|
/// Open and demux a CRI AAX container (`aaxdec.c`).
pub fn av_aax_open(data : Bytes) -> Result[AaxDemux, String] {
  let n = data.length()
  if n < 32 || av_aax_probe(data) == 0 {
    return Err("aax: invalid @UTF header")
  }
  let table_size = aax_be32(data, 4).to_uint64().reinterpret_as_int64() + 8L
  let _version = aax_be16(data, 8)
  let rows_offset = aax_be16(data, 10).to_uint64().reinterpret_as_int64() + 8L
  let strings_offset = aax_be32(data, 12).to_uint64().reinterpret_as_int64() +
    8L
  let data_offset = aax_be32(data, 16).to_uint64().reinterpret_as_int64() + 8L
  let name_offset = aax_be32(data, 20).to_uint64().reinterpret_as_int64()
  let columns = aax_be16(data, 24).reinterpret_as_int()
  let row_width = aax_be16(data, 26).reinterpret_as_int()
  let nb_segments_u = aax_be32(data, 28)
  if nb_segments_u == 0U || nb_segments_u > 4096U {
    return Err("aax: invalid segment count")
  }
  let nb_segments = nb_segments_u.reinterpret_as_int()
  let strings_size = data_offset - strings_offset
  if rows_offset > table_size ||
    strings_offset > table_size ||
    data_offset > table_size ||
    table_size > n.to_int64() {
    return Err("aax: table offsets out of bounds")
  }
  if strings_size <= 0L ||
    name_offset >= strings_size ||
    strings_size > 65535L ||
    columns <= 0 {
    return Err("aax: invalid string table or column count")
  }

  let schema_offset = 0x20
  let mut pos = schema_offset
  let mut col_row_off = 0
  let xcols : Array[AaxColumn] = []
  for _c = 0; _c < columns; _c = _c + 1 {
    if pos + 5 > n {
      return Err("aax: truncated column schema")
    }
    let info = data[pos].to_int()
    let str_off = aax_be32(data, pos + 1).to_uint64().reinterpret_as_int64()
    pos += 5
    if str_off >= strings_size {
      return Err("aax: column name offset out of range")
    }
    let flag = info >> 4
    let col_type = info & 0x0f
    let value_size = match col_type {
      0 | 1 => 1
      2 | 3 => 2
      4 | 5 | 8 | 10 => 4
      11 => 8
      12 => 16
      _ => return Err("aax: unsupported column type")
    }
    let mut offset = 0
    if (flag & 0x2) != 0 {
      offset = pos - schema_offset
      pos += value_size
      if pos > n {
        return Err("aax: truncated default column value")
      }
    }
    if (flag & 0x4) != 0 {
      offset = col_row_off
      col_row_off += value_size
    }
    xcols.push({ flag, col_type, name_off: str_off.to_int(), offset, })
  }

  let strings_off_i = strings_offset.to_int()
  let strings_size_i = strings_size.to_int()
  if !aax_cstr_eq(
      data,
      strings_off_i,
      strings_size_i,
      name_offset.to_int(),
      "AAX",
    ) {
    return Err("aax: unsupported @UTF table codec (expected AAX)")
  }

  let segments : Array[AaxSegment] = Array::makei(nb_segments, _ => {
    start: 0,
    end: 0,
  })
  let mut found_data = false
  for col in xcols {
    if (col.flag & 0x1) == 0 ||
      !aax_cstr_eq(data, strings_off_i, strings_size_i, col.name_off, "data") {
      continue
    }
    if col.col_type != 11 {
      return Err("aax: data column must be VLDATA")
    }
    for r = 0; r < nb_segments; r = r + 1 {
      let entry_off = if (col.flag & 0x2) != 0 {
        schema_offset + col.offset
      } else if (col.flag & 0x4) != 0 {
        rows_offset.to_int() + r * row_width + col.offset
      } else {
        return Err("aax: invalid data column flag")
      }
      if entry_off < 0 || entry_off + 8 > n {
        return Err("aax: data entry out of bounds")
      }
      let rel_start = aax_be32(data, entry_off)
        .to_uint64()
        .reinterpret_as_int64()
      let seg_size = aax_be32(data, entry_off + 4)
        .to_uint64()
        .reinterpret_as_int64()
      if seg_size <= 0L {
        return Err("aax: empty segment")
      }
      let seg_start = data_offset + rel_start
      let seg_end = seg_start + seg_size
      if seg_start < 0L || seg_end > n.to_int64() {
        return Err("aax: segment range out of bounds")
      }
      if r > 0 &&
        seg_start < segments[r - 1].end.to_int64() &&
        seg_end > segments[r - 1].start.to_int64() {
        return Err("aax: overlapping segments")
      }
      segments[r] = { start: seg_start.to_int(), end: seg_end.to_int(), }
    }
    found_data = true
  }
  if !found_data || segments[0].end == 0 {
    return Err("aax: missing data segments")
  }

  let s0 = segments[0].start
  if s0 + 4 > segments[0].end || aax_be16(data, s0) != 0x8000U {
    return Err("aax: invalid ADX segment 0 header")
  }
  let ed_size = aax_be16(data, s0 + 2).reinterpret_as_int() + 4
  if ed_size < 12 || s0 + ed_size > segments[0].end {
    return Err("aax: invalid ADX extradata size")
  }
  let extradata = Bytes::makei(ed_size, i => data[s0 + i])
  let channels = extradata[7].to_int()
  let sample_rate = aax_be32(extradata, 8).reinterpret_as_int()
  if channels <= 0 || channels > 64 || sample_rate <= 0 {
    return Err("aax: invalid ADX channel count or sample rate")
  }

  let pkt_size = 18 * channels
  let packets : Array[AaxPacket] = []
  let mut cur_seg = 0
  let mut cur_pos = s0 + ed_size

  while cur_seg < nb_segments {
    let seg = segments[cur_seg]
    let skip = seg.end - seg.start - (seg.end - seg.start) / pkt_size * pkt_size
    let mut new_ed : Bytes? = None
    if cur_pos >= seg.end - skip {
      if cur_seg + 1 == nb_segments {
        break
      }
      cur_seg += 1
      let next_seg = segments[cur_seg]
      cur_pos = next_seg.start
      if cur_pos + 4 > next_seg.end || aax_be16(data, cur_pos) != 0x8000U {
        return Err("aax: invalid ADX header at segment boundary")
      }
      let next_ed_size = aax_be16(data, cur_pos + 2).reinterpret_as_int() + 4
      if next_ed_size < 12 || cur_pos + next_ed_size > next_seg.end {
        return Err("aax: invalid ADX extradata at segment boundary")
      }
      new_ed = Some(Bytes::makei(next_ed_size, i => data[cur_pos + i]))
      cur_pos += next_ed_size
    }
    if cur_pos + pkt_size > n {
      break
    }
    // Compute PTS matching aaxdec.c:get_pts (in 32-sample ADX frame units)
    let mut pts = 0L
    for s = 0; s < cur_seg; s = s + 1 {
      pts += ((segments[s].end - segments[s].start) / pkt_size).to_int64()
    }
    pts += ((cur_pos - segments[cur_seg].start) / pkt_size).to_int64()
    let payload = Bytes::makei(pkt_size, i => data[cur_pos + i])
    packets.push({ data: payload, pts, new_extradata: new_ed, })
    cur_pos += pkt_size
  }

  Ok({ sample_rate, channels, extradata, segment_count: nb_segments, packets, })
}
