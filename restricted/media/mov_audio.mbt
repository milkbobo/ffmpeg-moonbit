///|
/// Minimal ISO BMFF (MP4/MOV) audio demuxer for the restricted package:
/// locates a single `alac` or `ima4` sample entry and resolves the sample
/// table (stsd/stsc/stsz/stco/co64) into file byte ranges.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mov_be16(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 8) | data[off + 1].to_int()
}

///|
fn mov_be32u(data : Bytes, off : Int) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn mov_be32(data : Bytes, off : Int) -> Int {
  mov_be32u(data, off).reinterpret_as_int()
}

///|
fn mov_be64(data : Bytes, off : Int) -> Int64 {
  (mov_be32u(data, off).to_int64() << 32) |
  (mov_be32u(data, off + 4).to_int64() & 0xffffffffL)
}

///|
fn mov_tag(data : Bytes, off : Int) -> String {
  let out = StringBuilder()
  for i in 0..<4 {
    out.write_char(data[off + i].to_int().unsafe_to_char())
  }
  out.to_string()
}

///|
/// Boxes contained in `[start, end)` as `(fourcc, body_start, body_end)`.
fn mov_boxes(
  data : Bytes,
  start : Int,
  end : Int,
) -> Array[(String, Int, Int)] raise {
  guard start >= 0 && end >= start && end <= data.length() else {
    fail("restricted: invalid MP4 box range")
  }
  let out : Array[(String, Int, Int)] = []
  let mut pos = start
  while pos < end {
    guard pos + 8 <= end else { fail("restricted: truncated MP4 box header") }
    let size32 = mov_be32u(data, pos)
    let mut header = 8
    let mut size = 0
    if size32 == 0U {
      size = end - pos
    } else if size32 == 1U {
      guard pos + 16 <= end else {
        fail("restricted: truncated MP4 largesize box")
      }
      let big = mov_be64(data, pos + 8)
      guard big >= 16L && big <= (end - pos).to_int64() else {
        fail("restricted: invalid MP4 box size")
      }
      size = big.to_int()
      header = 16
    } else {
      let s = size32.to_int64()
      guard s >= 8L && s <= (end - pos).to_int64() else {
        fail("restricted: invalid MP4 box size")
      }
      size = s.to_int()
    }
    guard size >= header else { fail("restricted: invalid MP4 box size") }
    out.push((mov_tag(data, pos + 4), pos + header, pos + size))
    pos += size
  }
  guard pos == end else { fail("restricted: trailing bytes in MP4 box") }
  out
}

///|
fn mov_child(
  data : Bytes,
  start : Int,
  end : Int,
  tag : String,
) -> (Int, Int)? raise {
  for (t, s, e) in mov_boxes(data, start, end) {
    if t == tag {
      return Some((s, e))
    }
  }
  None
}

///|
priv struct MovAudioTrack {
  format : String
  channels : Int
  sample_rate : Int
  bits : Int
  codec_id : String
  cookie : Bytes?
  samples : Array[(Int, Int)]
  sample_count : Int
  timescale : Int
  duration : Int64
  sample_delta : Int
  little_endian : Bool
  language : String
  handler_name : String
  vendor_id : String
  total_bytes : Int64
  track_id : Int
}

///|
fn mov_mp4a_object_codec_id(object_type : Int) -> String {
  match object_type {
    0x40 | 0x66 | 0x67 | 0x68 => "aac"
    0x69 | 0x6B => "mp3"
    0xA5 => "ac3"
    0xA6 => "eac3"
    0xA9 => "dts"
    0xDD => "vorbis"
    _ => ""
  }
}

///|
fn mov_asc_channels(config : Int) -> Int {
  match config {
    1 => 1
    2 => 2
    3 => 3
    4 => 4
    5 => 5
    6 => 6
    7 => 8
    11 => 7
    12 => 10
    13 => 11
    14 => 12
    _ => 0
  }
}

///|
/// Find the objectTypeIndication from the first DecoderConfigDescriptor
/// (tag 0x04) in an MP4 `esds` descriptor payload.
fn mov_esds_object_type(
  data : Bytes,
  start : Int,
  end : Int,
) -> Int? raise {
  let mut pos = start
  while pos + 2 <= end {
    let tag = data[pos].to_int()
    let (length, payload) = mov_esds_desc_len(data, pos + 1, end)
    guard length >= 0 && payload + length <= end else {
      fail("restricted: truncated MP4 esds descriptor")
    }
    let p_end = payload + length
    if tag == 0x04 {
      guard payload < p_end else {
        fail("restricted: truncated MP4 decoder config descriptor")
      }
      return Some(data[payload].to_int())
    }
    if tag == 0x03 {
      guard payload + 3 <= p_end else {
        fail("restricted: truncated MP4 ES descriptor")
      }
      let flags = data[payload + 2].to_int()
      let mut p = payload + 3
      if (flags & 0x80) != 0 {
        p += 2
      }
      if (flags & 0x40) != 0 {
        guard p < p_end else {
          fail("restricted: truncated MP4 ES descriptor URL")
        }
        p += 1 + data[p].to_int()
      }
      if (flags & 0x20) != 0 {
        p += 2
      }
      guard p <= p_end else {
        fail("restricted: invalid MP4 ES descriptor flags")
      }
      match mov_esds_object_type(data, p, p_end) {
        Some(v) => return Some(v)
        None => ()
      }
    }
    pos = p_end
  }
  None
}

///|
fn mov_is_isom(data : Bytes) -> Bool {
  guard data.length() >= 12 && mov_tag(data, 4) == "ftyp" else {
    return false
  }
  mov_tag(data, 8) != "qt  "
}

///|
fn mov_vendor_id_string(data : Bytes, at : Int) -> String {
  guard at >= 0 && at + 4 <= data.length() else { return "" }
  let sb = StringBuilder()
  for i in 0..<4 {
    let c = data[at + i].to_int()
    let printable = (c >= '0'.to_int() && c <= '9'.to_int()) ||
      (c >= 'a'.to_int() && c <= 'z'.to_int()) ||
      (c >= 'A'.to_int() && c <= 'Z'.to_int()) ||
      (c != 0 &&
      (c == '.'.to_int() ||
      c == ' '.to_int() ||
      c == '-'.to_int() ||
      c == '_'.to_int()))
    if printable {
      sb.write_char(Char::from_int(c))
    } else {
      sb <+ "[\{c}]"
    }
  }
  sb.to_string()
}

///|
fn mov_parse_mdhd_language(
  data : Bytes,
  start : Int,
  end : Int,
) -> String {
  guard start >= 0 && start + 22 <= end else { return "" }
  let version = data[start].to_int()
  let at = if version == 0 {
    start + 20
  } else if version == 1 {
    start + 32
  } else {
    return ""
  }
  guard at + 2 <= end else { return "" }
  let code = mov_be16(data, at)
  if code == 0 || code == 0x7FFF {
    return ""
  }
  let c1 = ((code >> 10) & 0x1F) + 0x60
  let c2 = ((code >> 5) & 0x1F) + 0x60
  let c3 = (code & 0x1F) + 0x60
  let sb = StringBuilder()
  sb.write_char(Char::from_int(c1))
  sb.write_char(Char::from_int(c2))
  sb.write_char(Char::from_int(c3))
  sb.to_string()
}

///|
fn mov_parse_hdlr_name(
  data : Bytes,
  start : Int,
  end : Int,
) -> String {
  guard start + 25 <= end else { return "" }
  let at = start + 24
  let first = data[at].to_int()
  if first > 0 && first <= 31 && at + 1 + first <= end {
    let sb = StringBuilder()
    for i in 0..<first {
      sb.write_char(Char::from_int(data[at + 1 + i].to_int()))
    }
    return sb.to_string()
  }
  let sb = StringBuilder()
  let mut p = at
  while p < end && data[p].to_int() != 0 {
    sb.write_char(Char::from_int(data[p].to_int()))
    p += 1
  }
  sb.to_string()
}

///|
fn mov_parse_tkhd_id(
  data : Bytes,
  start : Int,
  end : Int,
) -> Int {
  guard start + 24 <= end else { return 0 }
  let version = data[start].to_int()
  if version == 0 {
    if start + 16 <= end {
      mov_be32(data, start + 12)
    } else {
      0
    }
  } else if version == 1 {
    if start + 24 <= end {
      mov_be32(data, start + 20)
    } else {
      0
    }
  } else {
    0
  }
}

///|
fn mov_sample_entry_little_endian(
  data : Bytes,
  start : Int,
  end : Int,
) -> Bool raise {
  let has_enda = fn(s : Int, e : Int) -> Bool {
    let boxes : Array[(String, Int, Int)] = mov_boxes(data, s, e) catch { _ => [] }
    for (tag, cs, ce) in boxes {
      if tag == "enda" && cs + 2 <= ce {
        if (mov_be16(data, cs) & 0xFF) == 1 {
          return true
        }
      }
    }
    false
  }
  if has_enda(start, end) {
    return true
  }
  for (tag, s, e) in mov_boxes(data, start, end) {
    if tag == "wave" && has_enda(s, e) {
      return true
    }
  }
  false
}

///|
/// Parse the first sample entry of an audio `stsd` box. Returns
/// `(format, channels, sample_rate, bits, codec_id, alac_cookie,
/// little_endian, vendor_id)`. For `mp4a`, `esds` supplies the object type
/// codec name and, for AAC, the AudioSpecificConfig channel count when it
/// differs from the sample entry.
fn mov_audio_sample_entry(
  data : Bytes,
  stsd_start : Int,
  stsd_end : Int,
) -> (String, Int, Int, Int, String, Bytes?, Bool, String) raise {
  guard stsd_start + 8 <= stsd_end else {
    fail("restricted: truncated MP4 stsd box")
  }
  let count = mov_be32(data, stsd_start + 4)
  guard count > 0 else {
    fail("restricted: MP4 audio track has no sample description")
  }
  let entry = stsd_start + 8
  guard entry + 36 <= stsd_end else {
    fail("restricted: truncated MP4 audio sample entry")
  }
  let entry_size = mov_be32(data, entry)
  guard entry_size >= 36 && entry + entry_size <= stsd_end else {
    fail("restricted: invalid MP4 audio sample entry size")
  }
  let format = mov_tag(data, entry + 4)
  let version = mov_be16(data, entry + 16)
  let mut channels = mov_be16(data, entry + 24)
  let bits = mov_be16(data, entry + 26)
  let sample_rate = (mov_be32u(data, entry + 32) >> 16).reinterpret_as_int()
  let mut child_start = entry + 36
  if version == 1 {
    child_start += 16
  } else if version == 2 {
    child_start += 36
  }
  let mut cookie : Bytes? = None
  if format == "alac" {
    guard child_start <= entry + entry_size else {
      fail("restricted: truncated MP4 ALAC sample entry")
    }
    let mut found = false
    for (tag, s, e) in mov_boxes(data, child_start, entry + entry_size) {
      if !found && tag == "alac" {
        guard s - 8 >= entry && e - s >= 28 else {
          fail("restricted: invalid MP4 alac atom")
        }
        cookie = Some(data[s - 8:s - 8 + 36].to_owned())
        found = true
      } else if !found && tag == "wave" {
        // QuickTime MOV wraps the ALAC magic cookie in a `wave` container.
        for (wtag, ws, we) in mov_boxes(data, s, e) {
          if !found && wtag == "alac" {
            guard ws - 8 >= entry && we - ws >= 28 else {
              fail("restricted: invalid MP4 alac atom")
            }
            cookie = Some(data[ws - 8:ws - 8 + 36].to_owned())
            found = true
          }
        }
      }
    }
    guard found else {
      fail("restricted: MP4 ALAC sample entry has no alac atom")
    }
  }
  if format == "fLaC" || @format_shared.mov_wav_fallback_codec(format) == "flac" {
    guard child_start <= entry + entry_size else {
      fail("restricted: truncated MP4 FLAC sample entry")
    }
    let mut found = false
    for (tag, s, e) in mov_boxes(data, child_start, entry + entry_size) {
      if !found && tag == "glbl" {
        guard e > s else {
          fail("restricted: empty MP4 FLAC glbl atom")
        }
        cookie = Some(data[s:e].to_owned())
        found = true
      } else if !found && tag == "dfLa" {
        guard e - s >= 8 else {
          fail("restricted: truncated MP4 FLAC dfLa atom")
        }
        let block_start = s + 4
        let block_type = data[block_start].to_int() & 0x7f
        let block_len = (data[block_start + 1].to_int() << 16) |
          (data[block_start + 2].to_int() << 8) | data[block_start + 3].to_int()
        guard block_type == 0 && block_len == 34 &&
          block_start + 4 + 34 <= e else {
          fail("restricted: invalid MP4 FLAC dfLa atom")
        }
        cookie = Some(data[block_start + 4:block_start + 4 + 34].to_owned())
        found = true
      }
    }
  }
  let mut codec_id = ""
  if format == "mp4a" && child_start < entry + entry_size {
    let end = entry + entry_size
    let children : Array[(String, Int, Int)] = mov_boxes(
      data, child_start, end,
    ) catch { _ => [] }
    for (tag, s, e) in children {
      if tag == "esds" && s + 4 <= e {
        match mov_esds_object_type(data, s + 4, e) {
          Some(ot) => codec_id = mov_mp4a_object_codec_id(ot)
          None => ()
        }
        if codec_id == "" || codec_id == "aac" {
          match mov_esds_find_dsi(data, s + 4, e) {
            Some(asc) =>
              if asc.length() >= 2 {
                let mapped = mov_asc_channels(
                  (asc[1].to_int() >> 3) & 0x0F,
                )
                if mapped > 0 {
                  channels = mapped
                }
              }
            None => ()
          }
        }
      }
    }
  }
  let little_endian = mov_sample_entry_little_endian(
    data, child_start, entry + entry_size,
  ) catch {
    _ => false
  }
  let vendor_id = if mov_is_isom(data) {
    ""
  } else {
    mov_vendor_id_string(data, entry + 20)
  }
  (format, channels, sample_rate, bits, codec_id, cookie, little_endian, vendor_id)
}

///|
fn mov_parse_stsz(
  data : Bytes,
  start : Int,
  end : Int,
) -> (Int, Int, Array[Int]) raise {
  guard start + 12 <= end else { fail("restricted: truncated MP4 stsz box") }
  let fixed = mov_be32(data, start + 4)
  let count = mov_be32(data, start + 8)
  guard count >= 0 && count <= 16 * 1024 * 1024 else {
    fail("restricted: invalid MP4 stsz sample count")
  }
  let sizes : Array[Int] = []
  guard fixed >= 0 else { fail("restricted: invalid MP4 fixed sample size") }
  if fixed == 0 {
    guard count <= (end - start - 12) / 4 else {
      fail("restricted: truncated MP4 stsz table")
    }
    for i in 0..<count {
      sizes.push(mov_be32(data, start + 12 + i * 4))
    }
  }
  (count, fixed, sizes)
}

///|
fn mov_parse_stsc(
  data : Bytes,
  start : Int,
  end : Int,
) -> Array[(Int, Int, Int)] raise {
  guard start + 8 <= end else { fail("restricted: truncated MP4 stsc box") }
  let count = mov_be32(data, start + 4)
  guard count >= 0 && count <= 1024 * 1024 &&
    count <= (end - start - 8) / 12 else {
    fail("restricted: invalid MP4 stsc box")
  }
  let out : Array[(Int, Int, Int)] = []
  for i in 0..<count {
    let p = start + 8 + i * 12
    let first_chunk = mov_be32(data, p)
    let samples_per_chunk = mov_be32(data, p + 4)
    let description = mov_be32(data, p + 8)
    guard samples_per_chunk > 0 && description == 1 &&
      (if i == 0 { first_chunk == 1 } else { first_chunk > out[i - 1].0 }) else {
      fail("restricted: invalid or unsupported MP4 sample-to-chunk entry")
    }
    out.push((first_chunk, samples_per_chunk, description))
  }
  out
}

///|
fn mov_parse_stco(
  data : Bytes,
  start : Int,
  end : Int,
  wide : Bool,
) -> Array[Int] raise {
  guard start + 8 <= end else { fail("restricted: truncated MP4 chunk offsets") }
  let count = mov_be32(data, start + 4)
  let width = if wide { 8 } else { 4 }
  guard count >= 0 && count <= 16 * 1024 * 1024 &&
    count <= (end - start - 8) / width else {
    fail("restricted: invalid MP4 chunk offset box")
  }
  let out : Array[Int] = []
  for i in 0..<count {
    let p = start + 8 + i * width
    let value = if wide {
      let v = mov_be64(data, p)
      guard v >= 0L && v <= data.length().to_int64() else {
        fail("restricted: invalid MP4 co64 offset")
      }
      v.to_int()
    } else {
      mov_be32(data, p)
    }
    guard value >= 0 && value <= data.length() else {
      fail("restricted: invalid MP4 chunk offset")
    }
    out.push(value)
  }
  out
}

///|
fn mov_parse_track_matching(
  data : Bytes,
  trak_start : Int,
  trak_end : Int,
  accept : (String) -> Bool,
) -> MovAudioTrack? raise {
  let mdia = match mov_child(data, trak_start, trak_end, "mdia") {
    Some(v) => v
    None => return None
  }
  let minf = match mov_child(data, mdia.0, mdia.1, "minf") {
    Some(v) => v
    None => return None
  }
  let stbl = match mov_child(data, minf.0, minf.1, "stbl") {
    Some(v) => v
    None => return None
  }
  let stsd = match mov_child(data, stbl.0, stbl.1, "stsd") {
    Some(v) => v
    None => return None
  }
  let (format, channels, sample_rate, bits, codec_id, cookie, little_endian, vendor_id) = mov_audio_sample_entry(
    data, stsd.0, stsd.1,
  )
  if !accept(format) {
    return None
  }
  guard channels > 0 && sample_rate > 0 else {
    fail("restricted: MP4 audio track has invalid parameters")
  }
  let stsz = match mov_child(data, stbl.0, stbl.1, "stsz") {
    Some(v) => v
    None => fail("restricted: MP4 audio track has no stsz box")
  }
  let (sample_count, fixed_size, sizes) = mov_parse_stsz(
    data, stsz.0, stsz.1,
  )
  guard sample_count > 0 else {
    fail("restricted: MP4 audio track has no samples")
  }
  let stsc_box = match mov_child(data, stbl.0, stbl.1, "stsc") {
    Some(v) => v
    None => fail("restricted: MP4 audio track has no stsc box")
  }
  let stsc = mov_parse_stsc(data, stsc_box.0, stsc_box.1)
  guard !stsc.is_empty() else {
    fail("restricted: MP4 audio track has an empty stsc table")
  }
  let chunk_offsets = match mov_child(data, stbl.0, stbl.1, "stco") {
    Some(v) => mov_parse_stco(data, v.0, v.1, false)
    None =>
      match mov_child(data, stbl.0, stbl.1, "co64") {
        Some(v) => mov_parse_stco(data, v.0, v.1, true)
        None => fail("restricted: MP4 audio track has no stco/co64 box")
      }
  }
  guard !chunk_offsets.is_empty() else {
    fail("restricted: MP4 audio track has no chunks")
  }
  let samples : Array[(Int, Int)] = []
  let mut sample_idx = 0
  let mut entry_idx = 0
  for chunk_i in 0..<chunk_offsets.length() {
    let chunk_no = chunk_i + 1
    while entry_idx + 1 < stsc.length() && stsc[entry_idx + 1].0 <= chunk_no {
      entry_idx += 1
    }
    let spc = stsc[entry_idx].1
    guard spc >= 0 && spc <= sample_count else {
      fail("restricted: invalid MP4 samples-per-chunk value")
    }
    let mut off = chunk_offsets[chunk_i]
    for _ in 0..<spc {
      if sample_idx >= sample_count {
        break
      }
      let size = if fixed_size > 0 { fixed_size } else { sizes[sample_idx] }
      guard off >= 0 && off <= data.length() &&
        size >= 0 && size <= data.length() - off else {
        fail("restricted: MP4 sample exceeds file bounds")
      }
      samples.push((off, size))
      off += size
      sample_idx += 1
    }
  }
  guard sample_idx == sample_count else {
    fail("restricted: MP4 sample table does not cover all samples")
  }
  let (timescale, duration) = match mov_child(data, mdia.0, mdia.1, "mdhd") {
    Some(v) => mov_parse_mdhd(data, v.0, v.1)
    None => (0, 0L)
  }
  let sample_delta = match mov_child(data, stbl.0, stbl.1, "stts") {
    Some(v) => mov_parse_stts_delta(data, v.0, v.1)
    None => 0
  }
  let mut total_bytes = 0L
  if fixed_size > 0 {
    total_bytes = (fixed_size * sample_count).to_int64()
  } else {
    for size in sizes {
      total_bytes += size.to_int64()
    }
  }
  let language = match mov_child(data, mdia.0, mdia.1, "mdhd") {
    Some(v) => mov_parse_mdhd_language(data, v.0, v.1)
    None => ""
  }
  let handler_name = match mov_child(data, mdia.0, mdia.1, "hdlr") {
    Some(v) => mov_parse_hdlr_name(data, v.0, v.1)
    None => ""
  }
  let track_id = match mov_child(data, trak_start, trak_end, "tkhd") {
    Some(v) => mov_parse_tkhd_id(data, v.0, v.1)
    None => 0
  }
  Some({
    format,
    channels,
    sample_rate,
    bits,
    codec_id,
    cookie,
    samples,
    sample_count,
    timescale,
    duration,
    sample_delta,
    little_endian,
    language,
    handler_name,
    vendor_id,
    total_bytes,
    track_id,
  })
}

///|
fn mov_parse_track(
  data : Bytes,
  trak_start : Int,
  trak_end : Int,
  wanted : String,
) -> MovAudioTrack? raise {
  mov_parse_track_matching(
    data, trak_start, trak_end, format => format == wanted,
  )
}

///|
/// Lightweight view of an MP4/MOV audio track for probing: sample entry
/// fields, `mdhd` timing, `stts` first delta and `stsz` sample count. Sample
/// payload ranges are not resolved, so chunk layouts whose sample tables are
/// not packet tables (PCM/ADPCM 1-byte `stsz` entries) still probe.
fn mov_probe_track(
  data : Bytes,
  trak_start : Int,
  trak_end : Int,
  accept : (String) -> Bool,
) -> MovAudioTrack? raise {
  let mdia = match mov_child(data, trak_start, trak_end, "mdia") {
    Some(v) => v
    None => return None
  }
  let minf = match mov_child(data, mdia.0, mdia.1, "minf") {
    Some(v) => v
    None => return None
  }
  let stbl = match mov_child(data, minf.0, minf.1, "stbl") {
    Some(v) => v
    None => return None
  }
  let stsd = match mov_child(data, stbl.0, stbl.1, "stsd") {
    Some(v) => v
    None => return None
  }
  let (format, channels, sample_rate, bits, codec_id, cookie, little_endian, vendor_id) = mov_audio_sample_entry(
    data, stsd.0, stsd.1,
  )
  if !accept(format) {
    return None
  }
  guard channels > 0 && sample_rate > 0 else {
    fail("restricted: MP4 audio track has invalid parameters")
  }
  let (timescale, duration) = match mov_child(data, mdia.0, mdia.1, "mdhd") {
    Some(v) => mov_parse_mdhd(data, v.0, v.1)
    None => (0, 0L)
  }
  let sample_delta = match mov_child(data, stbl.0, stbl.1, "stts") {
    Some(v) => mov_parse_stts_delta(data, v.0, v.1) catch { _ => 0 }
    None => 0
  }
  let (sample_count, total_bytes) = match mov_child(data, stbl.0, stbl.1, "stsz") {
    Some(v) => {
      guard v.1 - v.0 >= 12 else {
        fail("restricted: truncated MP4 stsz box")
      }
      let fixed = mov_be32(data, v.0 + 4)
      let count = mov_be32(data, v.0 + 8)
      guard count >= 0 && count <= 16 * 1024 * 1024 else {
        fail("restricted: invalid MP4 stsz sample count")
      }
      let total = if fixed > 0 {
        (fixed * count).to_int64()
      } else {
        guard count <= (v.1 - v.0 - 12) / 4 else {
          fail("restricted: truncated MP4 stsz table")
        }
        let mut sum = 0L
        for i in 0..<count {
          sum += mov_be32(data, v.0 + 12 + i * 4).to_int64()
        }
        sum
      }
      (count, total)
    }
    None => (0, 0L)
  }
  let language = match mov_child(data, mdia.0, mdia.1, "mdhd") {
    Some(v) => mov_parse_mdhd_language(data, v.0, v.1)
    None => ""
  }
  let handler_name = match mov_child(data, mdia.0, mdia.1, "hdlr") {
    Some(v) => mov_parse_hdlr_name(data, v.0, v.1)
    None => ""
  }
  let track_id = match mov_child(data, trak_start, trak_end, "tkhd") {
    Some(v) => mov_parse_tkhd_id(data, v.0, v.1)
    None => 0
  }
  let samples : Array[(Int, Int)] = []
  Some({
    format,
    channels,
    sample_rate,
    bits,
    codec_id,
    cookie,
    samples,
    sample_count,
    timescale,
    duration,
    sample_delta,
    little_endian,
    language,
    handler_name,
    vendor_id,
    total_bytes,
    track_id,
  })
}

///|
/// First MP4/M4A/MOV audio track whose sample entry is accepted by `accept`,
/// used by container probing. Returns None when no such track exists.
fn mov_probe_audio_track(
  data : Bytes,
  accept : (String) -> Bool,
) -> MovAudioTrack? raise {
  let top = mov_boxes(data, 0, data.length())
  let mut moov : (Int, Int)? = None
  for (tag, start, end) in top {
    if tag == "moov" {
      moov = Some((start, end))
      break
    }
  }
  guard moov is Some((ms, me)) else { return None }
  for (tag, start, end) in mov_boxes(data, ms, me) {
    if tag == "trak" {
      let parsed = mov_probe_track(
        data, start, end, accept,
      ) catch { _ => None }
      match parsed {
        Some(track) => return Some(track)
        None => ()
      }
    }
  }
  None
}

///|
fn mov_audio_track_accept(
  data : Bytes,
  accept : (String) -> Bool,
  label : String,
) -> MovAudioTrack raise {
  let top = mov_boxes(data, 0, data.length())
  let mut moov : (Int, Int)? = None
  for (tag, start, end) in top {
    if tag == "moov" {
      moov = Some((start, end))
      break
    }
  }
  guard moov is Some((ms, me)) else {
    fail("restricted: MP4 container has no moov box")
  }
  for (tag, start, end) in mov_boxes(data, ms, me) {
    if tag == "trak" {
      match mov_parse_track_matching(data, start, end, accept) {
        Some(track) => return track
        None => ()
      }
    }
  }
  fail("restricted: MP4 container has no \{label} audio track")
}

///|
fn mov_audio_track(data : Bytes, wanted : String) -> MovAudioTrack raise {
  mov_audio_track_accept(data, format => format == wanted, wanted)
}

///|
/// Decode the ALAC audio track of an MP4/M4A or MOV file to WAV at the coded
/// rate, channels and depth (16-bit streams become 16-bit WAV, wider streams
/// keep FFmpeg's left-justified 32-bit output). The `alac` sample entry's
/// nested `alac` atom supplies the 36-byte magic cookie.
pub fn mp4_alac_to_wav(data : Bytes) -> Bytes raise {
  let track = mov_audio_track(data, "alac")
  let cookie = match track.cookie {
    Some(c) => c
    None => fail("restricted: MP4 ALAC track has no magic cookie")
  }
  let decoder = require(@audio_decode.alac_decoder_new(cookie))
  let samples : Array[Int32] = []
  for (off, size) in track.samples {
    let frame = require(decoder.decode_frame(data[off:off + size].to_owned()))
    samples.append(frame.samples)
  }
  guard !samples.is_empty() else {
    fail("restricted: MP4 ALAC track has no samples")
  }
  let sample_bits = cookie[17].to_int()
  let wav_bits = if sample_bits > 16 { 32 } else { 16 }
  // FFmpeg's MP4 muxer writes 2 in AudioSampleEntry.channelcount for ALAC;
  // the magic cookie carries the authoritative channel count and rate.
  let cookie_channels = cookie[21].to_int()
  let cookie_rate = mov_be32(cookie, 32)
  let channels = if cookie_channels > 0 {
    cookie_channels
  } else {
    track.channels
  }
  let rate = if cookie_rate > 0 {
    cookie_rate
  } else {
    track.sample_rate
  }
  acw_wav_from_samples(samples, wav_bits, rate, channels)
}

///|
/// Decode the Apple IMA4 (`ima4`) audio track of a QuickTime/MOV (or MP4) file
/// to a 16-bit WAV. Each sample in the sample table is one 34-byte-per-channel
/// block of 64 samples; blocks are decoded statefully in chunk order.
pub fn mov_ima4_to_wav(data : Bytes) -> Bytes raise {
  let track = mov_audio_track(data, "ima4")
  let decoder = require(
    @audio_decode.adpcm_ima_qt_decoder_new(track.channels),
  )
  let samples : Array[Int32] = []
  for (off, size) in track.samples {
    let block = data[off:off + size].to_owned()
    samples.append(require(decoder.decode_block(block)))
  }
  guard !samples.is_empty() else {
    fail("restricted: MOV IMA4 track has no samples")
  }
  acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
}

///|
/// Parse an MP4/M4A/MOV ALAC track into its magic cookie, stream parameters,
/// packet payloads and exact valid sample count.
fn mp4_alac_packets(
  data : Bytes,
) -> (Bytes, Int, Int, Array[Bytes], Int64) raise {
  let track = mov_audio_track(data, "alac")
  let cookie = match track.cookie {
    Some(c) => c
    None => fail("restricted: MP4 ALAC track has no magic cookie")
  }
  guard cookie.length() >= 36 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let frame_size = mov_be32(cookie, 12)
  guard frame_size > 0 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let frames : Array[Bytes] = []
  let mut total_samples = 0L
  for (off, size) in track.samples {
    guard size > 0 && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MP4 ALAC sample offset")
    }
    let frame = data[off:off + size].to_owned()
    let n = match mkv_alac_packet_samples(frame, frame_size) {
      Some(value) => value
      None => fail("restricted: invalid ALAC packet size")
    }
    frames.push(frame)
    total_samples += n.to_int64()
  }
  guard !frames.is_empty() else {
    fail("restricted: MP4 ALAC track has no samples")
  }
  let cookie_channels = cookie[21].to_int()
  let cookie_rate = mov_be32(cookie, 32)
  let channels = if cookie_channels > 0 {
    cookie_channels
  } else {
    track.channels
  }
  let rate = if cookie_rate > 0 {
    cookie_rate
  } else {
    track.sample_rate
  }
  guard channels > 0 && rate > 0 else {
    fail("restricted: MP4 ALAC stream parameters are invalid")
  }
  (cookie, channels, rate, frames, total_samples)
}

///|
/// Extract the ALAC audio track of an MP4/M4A or MOV file as a Core Audio
/// Format file without re-encoding. The `alac` sample entry's cookie and the
/// sample table payloads are written into desc/kuki/data/pakt, with pakt
/// valid frames parsed from each packet's ALAC header.
pub fn mp4_alac_to_caf(data : Bytes) -> Bytes raise {
  let (cookie, channels, rate, frames, _) = mp4_alac_packets(data)
  caf_alac_from_packets(cookie, rate, channels, frames)
}

///|
/// Extract the ALAC audio track of an MP4/M4A or MOV file as an audio-only
/// Matroska document (`A_ALAC`) without re-encoding: the 24-byte
/// ALACSpecificConfig from the `alac` magic cookie becomes CodecPrivate and
/// every sample-table payload is copied verbatim with its sample count read
/// from the ALAC element header.
pub fn mp4_alac_to_mkv(data : Bytes) -> Bytes raise {
  let (cookie, channels, rate, frames, _) = mp4_alac_packets(data)
  mkv_alac_from_packets(cookie, channels, rate, frames)
}

///|
/// Extract the Apple IMA4 (`ima4`) audio track of a QuickTime/MOV (or MP4)
/// file as a Core Audio Format file without re-encoding: each sample-table
/// entry is one 34-byte-per-channel block, written verbatim into data.
pub fn mov_ima4_to_caf(data : Bytes) -> Bytes raise {
  let track = mov_audio_track(data, "ima4")
  guard track.channels == 1 || track.channels == 2 else {
    fail("restricted: MOV IMA4 supports mono or stereo")
  }
  guard track.sample_rate > 0 else {
    fail("restricted: invalid MOV IMA4 sample rate")
  }
  let expected = 34 * track.channels
  let payload : Array[Byte] = []
  for (off, size) in track.samples {
    guard size == expected && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV IMA4 sample")
    }
    for b in data[off:off + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: MOV IMA4 track has no samples")
  }
  caf_ima4_from_packets(track.channels, track.sample_rate, Bytes::from_array(payload))
}
///|
/// Extract the ALAC audio track of an MP4/M4A or MOV file as a standalone
/// MP4/M4A file without re-encoding: the `alac` magic cookie and sample table
/// payloads are copied into a fresh M4A with exact valid frames summed from
/// the ALAC packet headers.
pub fn mp4_alac_to_m4a(data : Bytes) -> Bytes raise {
  let (cookie, channels, rate, frames, total_samples) = mp4_alac_packets(data)
  let frame_size = mov_be32(cookie, 12)
  @format_encode.mp4_alac_document(
    cookie,
    channels,
    cookie[17].to_int(),
    rate,
    frame_size,
    total_samples,
    frames,
  )
}
///|
fn mov_pcm_format(format : String) -> Bool {
  match format {
    "sowt" | "twos" | "raw " | "alaw" | "ulaw" | "in24" | "in32" | "fl32" |
    "fl64" => true
    _ => false
  }
}

///|
fn mov_pcm_codec(format : String, bits : Int) -> String raise {
  match format {
    "sowt" => if bits <= 8 { "pcm_s8" } else { "pcm_s16le" }
    "twos" => if bits <= 8 { "pcm_s8" } else { "pcm_s16be" }
    "raw " => "pcm_u8"
    "alaw" => "pcm_alaw"
    "ulaw" => "pcm_mulaw"
    "in24" => "pcm_s24be"
    "in32" => "pcm_s32be"
    _ => fail("restricted: unsupported MOV PCM sample entry \{format}")
  }
}

///|
/// Decode the PCM audio track of an MP4/M4A/MOV file to WAV: QuickTime PCM
/// sample entries `sowt`/`twos` (8/16-bit), `raw ` (8-bit unsigned),
/// `in24`/`in32`, `fl32`/`fl64` and G.711 `alaw`/`ulaw`. Integer and float
/// streams keep their native sample depth in the WAV output.
pub fn mov_pcm_to_wav(data : Bytes) -> Bytes raise {
  let track = mov_audio_track_accept(data, mov_pcm_format, "PCM")
  guard track.channels > 0 && track.sample_rate > 0 else {
    fail("restricted: MOV PCM track has invalid parameters")
  }
  let payload : Array[Byte] = []
  for (off, size) in track.samples {
    guard size > 0 && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV PCM sample offset")
    }
    for b in data[off:off + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: MOV PCM track has no samples")
  }
  let payload = Bytes::from_array(payload)
  let rate = track.sample_rate
  let channels = track.channels
  if track.format == "fl32" {
    guard payload.length() % (channels * 4) == 0 else {
      fail("restricted: MOV PCM float32 payload is incomplete")
    }
    acw_float_wav_from_bits(payload, true, rate, channels)
  } else if track.format == "fl64" {
    guard payload.length() % (channels * 8) == 0 else {
      fail("restricted: MOV PCM float64 payload is incomplete")
    }
    acw_float64_wav_from_bits(payload, true, rate, channels)
  } else {
    let codec = mov_pcm_codec(track.format, track.bits)
    let sample_bytes = match codec {
      "pcm_s16le" | "pcm_s16be" => 2
      "pcm_s24be" => 3
      "pcm_s32be" => 4
      _ => 1
    }
    guard payload.length() % (channels * sample_bytes) == 0 else {
      fail("restricted: MOV PCM payload is incomplete")
    }
    let (samples, wav_bits) = acw_decode_int_samples(payload, codec)
    acw_wav_from_samples(samples, wav_bits, rate, channels)
  }
}
///|
/// Collect the MP3 sample-table payloads of an MP4/M4A or MOV file into one
/// MPEG audio elementary stream.
fn mov_mp3_payload(data : Bytes) -> Bytes raise {
  let track = mov_audio_track_accept(
    data, format => format == ".mp3" || format == "mp3 ", "MP3",
  )
  guard track.sample_rate > 0 && track.channels > 0 else {
    fail("restricted: MOV MP3 track has invalid parameters")
  }
  let payload : Array[Byte] = []
  for (off, size) in track.samples {
    guard size > 0 && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV MP3 sample offset")
    }
    for b in data[off:off + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: MOV MP3 track has no samples")
  }
  Bytes::from_array(payload)
}

///|
/// Decode the MP3 (`mp3`) audio track of an MP4/M4A or MOV file to signed
/// 16-bit WAV. Sample entries `.mp3` and `mp3 ` are accepted: their sample
/// table payloads are concatenated into one MPEG audio elementary stream and
/// decoded with the raw MPEG audio decoder.
pub fn mov_mp3_to_wav(data : Bytes) -> Bytes raise {
  mpeg_audio_to_wav(mov_mp3_payload(data))
}

///|
/// Extract the MP3 (`mp3`) audio track of an MP4/M4A or MOV file as a raw
/// MPEG audio elementary stream without re-encoding.
pub fn mov_mp3_to_raw(data : Bytes) -> Bytes raise {
  mov_mp3_payload(data)
}
///|
/// Build a native FLAC stream from the FLAC (`fLaC`/WAV-tag FLAC) audio
/// track of an MP4/M4A or MOV file: the track's `glbl`/`dfLa` STREAMINFO is
/// wrapped into a native `fLaC` header followed by the sample-table frames.
fn mov_flac_stream(data : Bytes) -> Bytes raise {
  let track = mov_audio_track_accept(
    data,
    format => format == "fLaC" || @format_shared.mov_wav_fallback_codec(format) == "flac",
    "FLAC",
  )
  guard track.sample_rate > 0 && track.channels > 0 else {
    fail("restricted: MOV FLAC track has invalid parameters")
  }
  guard !track.samples.is_empty() else {
    fail("restricted: MOV FLAC track has no samples")
  }
  let extradata = match track.cookie {
    Some(v) => v
    None => fail("restricted: MOV FLAC track has no STREAMINFO")
  }
  let joined : Array[Byte] = []
  if extradata.has_prefix(b"fLaC") {
    joined.append(extradata.to_array())
  } else if extradata.length() >= 34 {
    for b in b"fLaC" {
      joined.push(b)
    }
    joined.push(b'\x80')
    joined.push(b'\x00')
    joined.push(b'\x00')
    joined.push(b'\x22')
    for i in 0..<34 {
      joined.push(extradata[i])
    }
  } else {
    fail("restricted: MOV FLAC STREAMINFO is invalid")
  }
  for (off, size) in track.samples {
    guard size > 0 && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV FLAC sample offset")
    }
    for b in data[off:off + size] {
      joined.push(b)
    }
  }
  Bytes::from_array(joined)
}

///|
/// Decode the FLAC (`fLaC`/WAV-tag FLAC) audio track of an MP4/M4A or MOV
/// file to WAV through the native FLAC decoder.
pub fn mov_flac_to_wav(data : Bytes) -> Bytes raise {
  flac_to_wav(mov_flac_stream(data))
}

///|
/// Extract the FLAC audio track of an MP4/M4A or MOV file as a native `fLaC`
/// file without re-encoding: the STREAMINFO header is followed by every
/// sample-table frame verbatim.
pub fn mov_flac_to_flac(data : Bytes) -> Bytes raise {
  mov_flac_stream(data)
}

///|
/// Extract the FLAC audio track (`glbl`/`dfLa` STREAMINFO) of an MP4/M4A
/// or MOV file as an audio-only Matroska document (`A_FLAC`) without
/// re-encoding: the native FLAC stream rebuilt from the sample table is
/// wrapped into Matroska with `fLaC` + STREAMINFO as CodecPrivate.
pub fn mov_flac_to_mkv(data : Bytes) -> Bytes raise {
  flac_to_mkv(mov_flac_to_flac(data))
}

///|
/// Extract the FLAC audio track (`glbl`/`dfLa` STREAMINFO) of an MP4/M4A
/// or MOV file as an Ogg FLAC stream without re-encoding: the native FLAC
/// stream rebuilt from the sample table is wrapped into Ogg FLAC pages.
pub fn mov_flac_to_ogg_flac(data : Bytes) -> Bytes raise {
  flac_to_ogg_flac(mov_flac_to_flac(data))
}

///|
/// Extract the FLAC track of an Ogg FLAC file as a complete QuickTime MOV
/// file with one FLAC audio track without re-encoding: the native FLAC
/// stream is wrapped using FFmpeg's MOV FLAC layout.
pub fn ogg_flac_to_mov(data : Bytes) -> Bytes raise {
  flac_to_mov(ogg_flac_to_flac(data))
}

///|
/// Wrap a native FLAC stream in a complete QuickTime MOV file with one FLAC
/// audio track without re-encoding using FFmpeg's MOV FLAC layout (`ms` WAV-tag
/// sample entry + `glbl` STREAMINFO, one FLAC frame per sample). Variable
/// block sizes are rejected.
pub fn flac_to_mov(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_flac_open(data))
  guard !track.frames.is_empty() else {
    fail("restricted: FLAC stream has no frames")
  }
  guard track.sample_rate > 0 && track.channels > 0 && track.bits > 0 else {
    fail("restricted: FLAC stream parameters are invalid")
  }
  let frames : Array[Bytes] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    guard start >= 0 && frame.size > 0 && start + frame.size <= data.length() else {
      fail("restricted: invalid FLAC frame offset")
    }
    frames.push(data[start:start + frame.size].to_owned())
  }
  let frame_size = track.frames[0].duration
  guard frame_size > 0 else {
    fail("restricted: invalid FLAC frame duration")
  }
  for i, frame in track.frames {
    if i + 1 < track.frames.length() {
      guard frame.duration == frame_size else {
        fail("restricted: variable FLAC block size is not supported")
      }
    } else {
      guard frame.duration > 0 && frame.duration <= frame_size else {
        fail("restricted: invalid FLAC frame duration")
      }
    }
  }
  guard track.total_samples > 0L else {
    fail("restricted: FLAC stream has no sample count")
  }
  @format_encode.mp4_flac_document(
    track.streaminfo,
    track.channels,
    track.bits,
    track.sample_rate,
    frame_size,
    track.total_samples,
    frames,
  )
}

///|
/// Encode an integer PCM WAV as FLAC and wrap it in a complete QuickTime
/// MOV file with one FLAC audio track.
pub fn wav_to_mov_flac(data : Bytes) -> Bytes raise {
  flac_to_mov(wav_to_flac(data))
}
///|
/// Collect the GSM 06.10 (`agsm`) sample-table payloads of an MP4/M4A or MOV
/// file into one native 33-byte-frame GSM stream, returning the sample rate
/// and payload.
fn mov_gsm_payload(data : Bytes) -> (Int, Bytes) raise {
  let track = mov_audio_track_accept(data, format => format == "agsm", "GSM")
  guard track.channels == 1 else {
    fail("restricted: MOV GSM must be mono")
  }
  guard track.sample_rate > 0 else {
    fail("restricted: MOV GSM track has an invalid sample rate")
  }
  let payload : Array[Byte] = []
  for (off, size) in track.samples {
    guard size > 0 && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV GSM sample offset")
    }
    for b in data[off:off + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: MOV GSM track has no samples")
  }
  (track.sample_rate, Bytes::from_array(payload))
}

///|
/// Decode the GSM 06.10 (`agsm`) audio track of an MP4/M4A or MOV file to
/// mono signed 16-bit WAV.
pub fn mov_gsm_to_wav(data : Bytes) -> Bytes raise {
  let (rate, payload) = mov_gsm_payload(data)
  gsm_to_wav(payload, rate, false)
}

///|
/// Extract the GSM 06.10 (`agsm`) audio track of an MP4/M4A or MOV file as a
/// raw native 33-byte-frame GSM stream without re-encoding.
pub fn mov_gsm_to_raw(data : Bytes) -> Bytes raise {
  let (_, payload) = mov_gsm_payload(data)
  payload
}
///|
/// Extract the Apple IMA4 (`ima4`) track of a QuickTime/MOV (or MP4) file as
/// an AIFF-C `ima4` file without re-encoding: each 34-bytes-per-channel
/// sample-table entry becomes one AIFF-C IMA4 block and the packet count sets
/// the COMM frame count.
pub fn mov_ima4_to_aiff(data : Bytes) -> Bytes raise {
  let track = mov_audio_track(data, "ima4")
  guard track.channels == 1 || track.channels == 2 else {
    fail("restricted: MOV IMA4 supports mono or stereo")
  }
  guard track.sample_rate > 0 else {
    fail("restricted: invalid MOV IMA4 sample rate")
  }
  let packet_bytes = 34 * track.channels
  let payload : Array[Byte] = []
  for (off, size) in track.samples {
    guard size == packet_bytes && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV IMA4 sample")
    }
    for b in data[off:off + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: MOV IMA4 track has no samples")
  }
  @format_encode.aifc_mux_compressed(
    Bytes::from_array(payload),
    track.sample_rate,
    track.channels,
    "ima4",
    4,
    packet_bytes,
  )
}
///|
/// Extract the PCM audio track of an MP4/M4A/MOV file as a Core Audio Format
/// LPCM file without re-encoding: `raw ` becomes signed 8-bit LPCM, `sowt`/
/// `twos` 16-bit little/big-endian LPCM, `in24`/`in32` big-endian integer
/// LPCM and `fl32`/`fl64` big-endian IEEE-float LPCM.
pub fn mov_pcm_to_caf(data : Bytes) -> Bytes raise {
  let track = mov_audio_track_accept(data, mov_pcm_format, "PCM")
  guard track.sample_rate > 0 && track.channels >= 1 && track.channels <= 8 else {
    fail("restricted: MOV PCM track has invalid parameters")
  }
  let payload : Array[Byte] = []
  for (off, size) in track.samples {
    guard size > 0 && off >= 0 && off + size <= data.length() else {
      fail("restricted: invalid MOV PCM sample offset")
    }
    for b in data[off:off + size] {
      payload.push(b)
    }
  }
  guard !payload.is_empty() else {
    fail("restricted: MOV PCM track has no samples")
  }
  let payload = Bytes::from_array(payload)
  let (bits, flags, converted) = match track.format {
    "raw " => {
      let out : Array[Byte] = Array(capacity=payload.length())
      for b in payload {
        out.push((b.to_int() ^ 0x80).to_byte())
      }
      (8, 2, Bytes::from_array(out))
    }
    "sowt" => (16, 2, payload)
    "twos" => (16, 0, payload)
    "in24" => (24, 0, payload)
    "in32" => (32, 0, payload)
    "fl32" => (32, 1, payload)
    "fl64" => (64, 1, payload)
    _ => fail("restricted: unsupported MOV PCM sample entry \{track.format}")
  }
  let frame_bytes = track.channels * (bits / 8)
  guard converted.length() % frame_bytes == 0 else {
    fail("restricted: MOV PCM payload is incomplete")
  }
  caf_lpcm_document(track.sample_rate, track.channels, bits, flags, converted)
}

///|
/// Convert the PCM audio track of an MP4/M4A/MOV file to an AIFF file
/// (8/16/24/32-bit integer PCM) or AIFF-C `fl32`/`fl64` for IEEE float
/// tracks. Integer and float sample values are preserved without loss;
/// G.711 `alaw`/`ulaw` tracks decode to 16-bit signed PCM.
pub fn mov_pcm_to_aiff(data : Bytes) -> Bytes raise {
  wav_to_aiff(mov_pcm_to_wav(data))
}

///|
/// Encode the PCM audio track of an MP4/M4A/MOV file as an audio-only
/// Matroska PCM document (`A_PCM/INT/LIT` for integer tracks,
/// `A_PCM/FLOAT/IEEE` for float tracks), preserving sample values; G.711
/// `alaw`/`ulaw` tracks decode to 16-bit signed PCM.
pub fn mov_pcm_to_mkv(data : Bytes) -> Bytes raise {
  wav_to_mkv_pcm(mov_pcm_to_wav(data))
}
