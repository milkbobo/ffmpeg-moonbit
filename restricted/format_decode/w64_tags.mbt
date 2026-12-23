// Wave64 summarylist reading split from the complete facade on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/w64.c and wavdec.c.
// Copyright (c) 2001, 2002 Fabrice Bellard and (c) 2009 Daniel Verkamp.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {w64_align8, w64_guid_riff, w64_summary_guid, wav_info_key}

///|
fn w64_tags_decode_utf16le(data : BytesView) -> String {
  let mut i = 0
  while i + 1 < data.length() {
    if data[i] == 0 && data[i + 1] == 0 {
      break
    }
    i = i + 2
  }
  @utf16.decode_lossy(data[:i], ignore_bom=true, endianness=Little)
}

///|
/// Visit complete Wave64 chunks following the 40-byte RIFF/WAVE prefix.
pub fn w64_visit_chunks(
  file : Bytes,
  visit : (BytesView, Int32, Int32) -> Result[Unit, String],
) -> Result[Unit, String] {
  let mut pos = 40
  while pos <= file.length() - 24 {
    let size = wav_u64(file, pos + 16)
    let remaining = (file.length() - pos).to_int64()
    if size <= 24L || size > remaining {
      break
    }
    if visit(file[pos:pos + 16], pos + 24, size.to_int() - 24) is Err(error) {
      return Err(error)
    }
    let span = w64_align8(size)
    if span > remaining {
      break
    }
    pos += span.to_int()
  }
  Ok(())
}

///|
/// Read the `summarylist` tags of a Wave64 file as (generic key, UTF-8 value)
/// pairs.
pub fn w64_read_tags(file : Bytes) -> Result[Array[(String, String)], String] {
  let out : Array[(String, String)] = []
  if file.length() < 40 || file[0:16] != w64_guid_riff {
    return Err("EINVAL: missing Wave64 riff GUID")
  }
  let summary = w64_summary_guid()
  w64_visit_chunks(file, (guid, body, payload) => {
    if guid == summary {
      let end = body + payload
      if payload < 4 {
        return Err("EINVAL: truncated Wave64 summary list")
      }
      let count = wav_u32(file, body, false).to_int()
      let mut p = body + 4
      for _i = 0; _i < count; _i = _i + 1 {
        if end - p < 8 {
          break
        }
        let key = wav_fourcc(file, p)
        let len = wav_u32(file, p + 4, false).to_int()
        p = p + 8
        if len < 0 || len > end - p {
          return Err("EINVAL: truncated Wave64 summary entry")
        }
        let value = w64_tags_decode_utf16le(file[p:p + len])
        p = p + len
        out.push((wav_info_key(key), value))
      }
    }
    Ok(())
  }).map(_ => out)
}
