///|
/// Container-level cover art extraction for the restricted package. Parses
/// Matroska `Attachments/AttachedFile` (first `image/*`), MP4/ISO BMFF
/// `moov/udta/meta/ilst/covr/data` (JPEG/PNG data types 13/14) and native
/// FLAC `PICTURE` metadata blocks. Returns the raw image bytes with their
/// declared MIME type.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn cover_be32(data : Bytes, off : Int) -> Int {
  ((data[off].to_int() & 0xFF) << 24) |
  ((data[off + 1].to_int() & 0xFF) << 16) |
  ((data[off + 2].to_int() & 0xFF) << 8) |
  (data[off + 3].to_int() & 0xFF)
}

///|
fn cover_be24(data : Bytes, off : Int) -> Int {
  ((data[off].to_int() & 0xFF) << 16) |
  ((data[off + 1].to_int() & 0xFF) << 8) |
  (data[off + 2].to_int() & 0xFF)
}

///|
fn cover_ascii(data : Bytes, start : Int, end : Int) -> String {
  let out = StringBuilder()
  let mut i = start
  while i < end {
    out.write_char((data[i].to_int() & 0xFF).unsafe_to_char())
    i += 1
  }
  out.to_string()
}

///|
fn cover_mkv_parse_attachment_file(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? raise {
  let mut mime = ""
  let mut payload : Bytes? = None
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    if unknown {
      return None
    }
    let e = ds + size.to_int()
    if id == 0x4660U {
      mime = mkv_read_string(data, ds, e)
    } else if id == 0x465CU {
      payload = Some(data[ds:e].to_owned())
    }
    p = e
  }
  guard mime.has_prefix("image/") else { return None }
  match payload {
    Some(bytes) if bytes.length() > 0 => Some((mime, bytes))
    _ => None
  }
}

///|
fn cover_mkv_parse_attachments(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    if unknown {
      return None
    }
    let e = ds + size.to_int()
    if id == 0x61A7U {
      match cover_mkv_parse_attachment_file(data, ds, e) {
        Some(result) => return Some(result)
        None => ()
      }
    }
    p = e
  }
  None
}

///|
fn cover_mkv_segment(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    if id == 0x1941A469U {
      if unknown {
        return None
      }
      match cover_mkv_parse_attachments(data, ds, ds + size.to_int()) {
        Some(result) => return Some(result)
        None => ()
      }
      p = ds + size.to_int()
    } else if unknown {
      // Unknown-size clusters or other masters cannot be skipped without a
      // block parser; attachments normally precede clusters in Matroska.
      return None
    } else {
      p = ds + size.to_int()
    }
  }
  None
}

///|
fn cover_mkv_extract(data : Bytes) -> (String, Bytes)? raise {
  let mut p = 0
  let mut segment : (String, Bytes)? = None
  while p < data.length() {
    let (id, ds, size, unknown) = mkv_read_header(data, p, data.length())
    if id == 0x18538067U {
      let seg_end = if unknown { data.length() } else { ds + size.to_int() }
      match cover_mkv_segment(data, ds, seg_end) {
        Some(result) => segment = Some(result)
        None => ()
      }
      if segment is Some(_) {
        break
      }
      p = seg_end
    } else {
      if unknown {
        break
      }
      p = ds + size.to_int()
    }
  }
  segment
}

///|
fn cover_fourcc(data : Bytes, off : Int) -> String {
  cover_ascii(data, off, off + 4)
}

///|
fn cover_mp4_box(
  data : Bytes,
  pos : Int,
  end : Int,
) -> (String, Int, Int)? {
  if pos + 8 > end {
    return None
  }
  let size32 = cover_be32(data, pos)
  let name = cover_fourcc(data, pos + 4)
  if size32 == 1 {
    if pos + 16 > end {
      return None
    }
    let size64 = (cover_be32(data, pos + 8).to_int64() << 32) |
      cover_be32(data, pos + 12).to_int64()
    if size64 < 16L || pos.to_int64() + size64 > end.to_int64() {
      return None
    }
    Some((name, pos + 16, pos + size64.to_int()))
  } else {
    let size = if size32 == 0 { end - pos } else { size32 }
    if size < 8 || pos + size > end {
      return None
    }
    Some((name, pos + 8, pos + size))
  }
}

///|
fn cover_mp4_covr_data(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? {
  let mut p = start
  while p + 8 <= end {
    guard cover_mp4_box(data, p, end) is Some((name, ds, de)) else {
      return None
    }
    if name == "data" && de >= ds + 8 {
      let dtype = cover_be32(data, ds) & 0xFFFFFF
      if dtype == 13 || dtype == 14 {
        let mime = if dtype == 13 { "image/jpeg" } else { "image/png" }
        if de > ds + 8 {
          return Some((mime, data[ds + 8:de].to_owned()))
        }
      }
    }
    p = de
  }
  None
}

///|
fn cover_mp4_ilst(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? {
  let mut p = start
  while p + 8 <= end {
    guard cover_mp4_box(data, p, end) is Some((name, ds, de)) else {
      return None
    }
    if name == "covr" {
      match cover_mp4_covr_data(data, ds, de) {
        Some(result) => return Some(result)
        None => ()
      }
    }
    p = de
  }
  None
}

///|
fn cover_mp4_walk(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? {
  let mut p = start
  while p + 8 <= end {
    guard cover_mp4_box(data, p, end) is Some((name, ds, de)) else {
      return None
    }
    if name == "moov" || name == "udta" {
      match cover_mp4_walk(data, ds, de) {
        Some(result) => return Some(result)
        None => ()
      }
    } else if name == "meta" {
      let body_start = if de >= ds + 4 { ds + 4 } else { ds }
      match cover_mp4_walk(data, body_start, de) {
        Some(result) => return Some(result)
        None => ()
      }
    } else if name == "ilst" {
      match cover_mp4_ilst(data, ds, de) {
        Some(result) => return Some(result)
        None => ()
      }
    }
    p = de
  }
  None
}

///|
fn cover_flac_skip_id3v2(data : Bytes) -> Int {
  if data.length() >= 10 &&
    data[0].to_int().to_byte() == b'I' &&
    data[1].to_int().to_byte() == b'D' &&
    data[2].to_int().to_byte() == b'3' {
    let size = ((data[6].to_int() & 0x7F) << 21) |
      ((data[7].to_int() & 0x7F) << 14) |
      ((data[8].to_int() & 0x7F) << 7) |
      (data[9].to_int() & 0x7F)
    let total = 10 + size
    if total <= data.length() {
      return total
    }
  }
  0
}

///|
fn cover_flac_picture(
  data : Bytes,
  start : Int,
  end : Int,
) -> (String, Bytes)? {
  if end - start < 32 {
    return None
  }
  let mut p = start + 4
  let mime_len = cover_be32(data, p)
  p += 4
  if mime_len < 0 || mime_len > end - p - 4 {
    return None
  }
  let mime = cover_ascii(data, p, p + mime_len)
  p += mime_len
  let desc_len = cover_be32(data, p)
  p += 4
  if desc_len < 0 || desc_len > end - p - 20 {
    return None
  }
  p += desc_len + 16
  let data_len = cover_be32(data, p)
  p += 4
  if data_len < 0 || data_len > end - p {
    return None
  }
  if data_len == 0 {
    return None
  }
  Some((mime, data[p:p + data_len].to_owned()))
}

///|
fn cover_flac_extract(data : Bytes) -> (String, Bytes)? {
  let start = cover_flac_skip_id3v2(data)
  if start + 4 > data.length() ||
    cover_ascii(data, start, start + 4) != "fLaC" {
    return None
  }
  let mut p = start + 4
  while p + 4 <= data.length() {
    let hdr = data[p].to_int() & 0xFF
    let last = (hdr & 0x80) != 0
    let kind = hdr & 0x7F
    let size = cover_be24(data, p + 1)
    let body_start = p + 4
    let body_end = body_start + size
    if body_end > data.length() {
      return None
    }
    if kind == 6 {
      match cover_flac_picture(data, body_start, body_end) {
        Some(result) => return Some(result)
        None => ()
      }
    }
    if last {
      break
    }
    p = body_end
  }
  None
}

///|
/// Extract the first embedded cover image from a Matroska, MP4/MOV or native
/// FLAC file. Returns metadata (`format`, `mime`, `bytes`) and the raw image
/// bytes.
pub fn extract_cover(data : Bytes) -> (Json, Bytes) raise {
  let found : (String, String, Bytes)? = if data.length() >= 4 &&
    data.has_prefix(b"\x1a\x45\xdf\xa3") {
    match cover_mkv_extract(data) {
      Some((mime, image)) => Some(("matroska", mime, image))
      None => None
    }
  } else {
    match cover_flac_extract(data) {
      Some((mime, image)) => Some(("flac", mime, image))
      None =>
        match cover_mp4_walk(data, 0, data.length()) {
          Some((mime, image)) => Some(("mp4", mime, image))
          None => None
        }
    }
  }
  guard found is Some((format, mime, image)) else {
    fail("restricted: no embedded cover art found")
  }
  let info : Json = {
    "format": format,
    "mime": mime,
    "bytes": image.length(),
  }
  (info, image)
}
