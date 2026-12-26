///|
/// Raw ranges (`start code + NAL`) of an Annex B stream.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mpegps_annexb_ranges(es : Bytes) -> Array[(Int32, Int32)] {
  let ranges : Array[(Int32, Int32)] = []
  let mut start = -1
  let mut i = 0
  while i + 2 < es.length() {
    if es[i] == b'\x00' && es[i + 1] == b'\x00' && es[i + 2] == b'\x01' {
      // Leading zero bytes belong to this start code, not to the previous NAL.
      let mut s = i
      while s > 0 && es[s - 1] == b'\x00' {
        s = s - 1
      }
      if start >= 0 {
        ranges.push((start, s))
      }
      start = s
      i = i + 2
    }
    i = i + 1
  }
  if start >= 0 {
    ranges.push((start, es.length()))
  }
  ranges
}

///|
/// Split an Annex B HEVC stream into `(byte offset, data, keyframe)` access
/// units, taking the grouping from `ff_hevc_split_access_units` and the
/// bytes from the raw NAL ranges.
pub fn mpegps_hevc_units(
  es : Bytes,
) -> Result[Array[(Int64, Bytes, Bool)], String] {
  let aus = match @video_shared.ff_hevc_split_access_units(es, false, 0) {
    Ok(v) => v
    Err(e) => return Err("mpegps: " + e)
  }
  let ranges = mpegps_annexb_ranges(es)
  let out : Array[(Int64, Bytes, Bool)] = []
  for au in aus {
    let last = au.first_nal + au.nal_count - 1
    guard last < ranges.length() else {
      return Err("mpegps: HEVC access unit past end of stream")
    }
    let start = ranges[au.first_nal].0
    out.push(
      (start.to_int64(), es[start:ranges[last].1].to_owned(), au.is_keyframe),
    )
  }
  Ok(out)
}
