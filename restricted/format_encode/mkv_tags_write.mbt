// Matroska Tags writer, moved from libavformat/mkv_tags_mux.mbt on 2026-12-21.
// Copyright (c) 2007 David Conrad
// Based on FFmpeg 9.0.3 libavformat/matroskaenc.c mkv_write_tags.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Matroska `Tags` writer (FFmpeg 9.0.3 `matroskaenc.c` `mkv_write_tags`):
/// tag names are uppercased with spaces turned into underscores, and the
/// element is appended to an existing Segment for `mkv_add_tags`.

///|
/// `mkv_write_tag`'s key mangling: ASCII uppercase and `' '` -> `'_'` on the
/// UTF-8 bytes (non-ASCII bytes pass through).
fn mkv_tag_name(name : String) -> Array[Byte] {
  let out : Array[Byte] = []
  for b in utf8_from_string(name) {
    let v = b.to_int()
    if v >= 0x61 && v <= 0x7A {
      out.push((v - 0x20).to_byte())
    } else if v == 0x20 {
      out.push(b'_')
    } else {
      out.push(b)
    }
  }
  out
}

///|
/// A `Tags` element with one `Tag` of container-level `SimpleTag`s (empty
/// `Targets`), matching what `mkv_write_tags` produces.
pub fn mkv_tags_element(tags : Array[(String, String)]) -> Array[Byte] {
  let tag_body : Array[Byte] = []
  webm_elem(tag_body, 0x63C0, 2, []) // empty Targets
  for pair in tags {
    let simple : Array[Byte] = []
    webm_elem(simple, 0x45A3, 2, mkv_tag_name(pair.0)) // TagName
    webm_elem(simple, 0x4487, 2, utf8_from_string(pair.1).to_array()) // TagString
    webm_elem(tag_body, 0x67C8, 2, simple) // SimpleTag
  }
  // The demuxer's level-end pop removes a nested master together with any
  // parent ending at the same offset; leaf Void children keep the Tag and Tags
  // boundaries unambiguous for the streaming parse (a Tag ending exactly at
  // the Tags end otherwise makes the walk run past the element).
  webm_elem(tag_body, 0xEC, 1, []) // Void inside Tag
  let tags_body : Array[Byte] = []
  webm_elem(tags_body, 0x7373, 2, tag_body) // Tag
  webm_elem(tags_body, 0xEC, 1, []) // Void inside Tags
  let out : Array[Byte] = []
  webm_elem(out, 0x1254C367, 4, tags_body)
  out
}

///|
/// EBML size VINT at `pos`: `(length, value)`; `(0, -1)` when malformed.
fn mkv_read_vint(data : Bytes, pos : Int32) -> (Int32, Int64) {
  if pos < 0 || pos >= data.length() {
    return (0, -1L)
  }
  let b = data[pos].to_int()
  let mut len = 1
  while len <= 8 && (b & (0x80 >> (len - 1))) == 0 {
    len = len + 1
  }
  if len > 8 || pos + len > data.length() {
    return (0, -1L)
  }
  let mut value = (b & (0xFF >> len)).to_int64()
  for i = 1; i < len; i = i + 1 {
    value = (value << 8) | data[pos + i].to_int().to_int64()
  }
  (len, value)
}

///|
/// Decode an EBML uint payload (big-endian, any width).
fn mkv_uint_value(body : Bytes) -> Int64 {
  let mut v = 0L
  for b in body {
    v = (v << 8) | b.to_int().to_int64()
  }
  v
}

///|
/// Encode an EBML uint with the given width (leading zero bytes allowed).
fn mkv_uint_bytes(value : Int64, width : Int32) -> Array[Byte] {
  let out : Array[Byte] = []
  for i = 0; i < width; i = i + 1 {
    out.push(((value >> (8 * (width - 1 - i))) & 0xFFL).to_int().to_byte())
  }
  out
}

///|
/// Full element bytes for `id` + `body` (minimal size VINT).
fn mkv_elem_bytes(id : UInt32, body : Array[Byte]) -> Array[Byte] {
  let mut len = 1
  if id >= 0x100U {
    len = 2
  }
  if id >= 0x10000U {
    len = 3
  }
  if id >= 0x1000000U {
    len = 4
  }
  let out : Array[Byte] = []
  webm_id(out, id, len)
  webm_size(out, body.length())
  out.append(body)
  out
}

///|
fn mkv_id_in(ids : Array[UInt32], id : UInt32) -> Bool {
  let mut hit = false
  for candidate in ids {
    if candidate == id {
      hit = true
    }
  }
  hit
}

///|
/// Rewrite every `targets` uint element inside the `containers` hierarchy:
/// values at or past `threshold` grow by `delta`. Value widths start at the
/// original width and widen only when needed; `growth[0]` accumulates the
/// element-size change so the caller can iterate to a stable `delta`.
fn mkv_rewrite_uints(
  data : Bytes,
  targets : Array[UInt32],
  containers : Array[UInt32],
  delta : Int64,
  threshold : Int64,
  growth : Array[Int64],
) -> Array[Byte] {
  let out : Array[Byte] = []
  let mut pos = 0
  while pos + 2 <= data.length() {
    let (id_len, id) = mkv_read_id(data, pos)
    if id_len == 0 {
      return out
    }
    let (size_len, size) = mkv_read_vint(data, pos + id_len)
    if size_len == 0 || size < 0L {
      return out
    }
    let body_start = pos + id_len + size_len
    let body_end = body_start + size.to_int()
    if body_end > data.length() {
      return out
    }
    let old_len = id_len + size_len + size.to_int()
    let body = data[body_start:body_end].to_owned()
    if mkv_id_in(targets, id) {
      let value = mkv_uint_value(body)
      let shifted = if value >= threshold { value + delta } else { value }
      let mut width = if size.to_int() < 1 { 1 } else { size.to_int() }
      while width < 8 && shifted >= 1L << (8 * width) {
        width = width + 1
      }
      let bytes = mkv_uint_bytes(shifted, width)
      let elem = mkv_elem_bytes(id, bytes)
      growth[0] = growth[0] + elem.length().to_int64() - old_len.to_int64()
      for b in elem {
        out.push(b)
      }
    } else if mkv_id_in(containers, id) {
      let inner : Array[Int64] = [0L]
      let rewritten = mkv_rewrite_uints(
        body, targets, containers, delta, threshold, inner,
      )
      let elem = mkv_elem_bytes(id, rewritten)
      growth[0] = growth[0] + elem.length().to_int64() - old_len.to_int64()
      for b in elem {
        out.push(b)
      }
    } else {
      for i = pos; i < body_end; i = i + 1 {
        out.push(data[i])
      }
    }
    pos = body_end
  }
  out
}

///|
/// `SeekPosition` (0x53AC) inside `SeekHead` (0x114D9B74) / `SeekEntry`
/// (0x4DBB).
fn mkv_rewrite_seekhead(
  body : Bytes,
  delta : Int64,
  threshold : Int64,
  growth : Array[Int64],
) -> Array[Byte] {
  mkv_rewrite_uints(body, [0x53AC], [0x4DBB], delta, threshold, growth)
}

///|
/// `CueClusterPosition` (0xF1) inside `Cues` (0x1C53BB6B) / `CuePoint` (0xBB) /
/// `CueTrackPositions` (0xB7).
fn mkv_rewrite_cues(
  body : Bytes,
  delta : Int64,
  threshold : Int64,
  growth : Array[Int64],
) -> Array[Byte] {
  mkv_rewrite_uints(body, [0xF1], [0xBB, 0xB7], delta, threshold, growth)
}

///|
/// Insert an EBML level-1 element before the first Cluster of a finished
/// Matroska/WebM file (where FFmpeg's demuxer reads metadata), rewriting the
/// `SeekHead`/`Cues` positions that refer to the shifted clusters. With a
/// non-zero `replace_id` an existing element of that id (before the first
/// Cluster) is replaced in place instead of adding a duplicate.
fn mkv_write_level1(
  file : Bytes,
  elem : Array[Byte],
  replace_id : UInt32,
  insert_if_missing~ : Bool = true,
) -> Result[Bytes, String] {
  if file.length() < 12 {
    return Err("EINVAL: truncated Matroska")
  }
  if !(file[0].to_int() == 0x1A &&
    file[1].to_int() == 0x45 &&
    file[2].to_int() == 0xDF &&
    file[3].to_int() == 0xA3) {
    return Err("EINVAL: not an EBML file")
  }
  let (header_len, header_size) = mkv_read_vint(file, 4)
  if header_len == 0 || header_size < 0L {
    return Err("EINVAL: invalid EBML header")
  }
  let segment_pos = 4 + header_len + header_size.to_int()
  let (seg_id_len, seg_id) = mkv_read_id(file, segment_pos)
  if seg_id_len != 4 || seg_id != 0x18538067U {
    return Err("EINVAL: missing Matroska Segment")
  }
  let size_pos = segment_pos + 4
  let (size_len, size) = mkv_read_vint(file, size_pos)
  if size_len == 0 || size < 0L || size == (1L << (7 * size_len)) - 1L {
    return Err("EINVAL: unknown Segment size")
  }
  let body_start = size_pos + size_len
  if body_start + size.to_int() != file.length() {
    return Err("EINVAL: Segment is not the last element")
  }
  let body = file[body_start:file.length()].to_owned()
  // Locate the first Cluster, the index elements and all existing elements
  // with `replace_id` (which must all precede the first Cluster).
  let cluster_pos : Array[Int32] = [body.length()]
  let has_cluster : Array[Bool] = [false]
  let seekheads : Array[(Int32, Int32)] = []
  let cues : Array[(Int32, Int32)] = []
  let old_pos : Array[Int32] = [-1]
  let old_total : Array[Int32] = [0]
  let old_after_cluster : Array[Bool] = [false]
  let mut pos = 0
  while pos + 2 <= body.length() {
    let (id_len, id) = mkv_read_id(body, pos)
    if id_len == 0 {
      break
    }
    let (len_len, len) = mkv_read_vint(body, pos + id_len)
    if len_len == 0 || len < 0L {
      break
    }
    let b_start = pos + id_len + len_len
    let b_end = b_start + len.to_int()
    if b_end > body.length() {
      break
    }
    if id == 0x1F43B675U && !has_cluster[0] {
      has_cluster[0] = true
      cluster_pos[0] = pos
    }
    if id == 0x114D9B74U {
      seekheads.push((b_start, b_end))
    }
    if id == 0x1C53BB6BU {
      cues.push((b_start, b_end))
    }
    if id == replace_id && replace_id != 0U {
      if old_pos[0] < 0 {
        old_pos[0] = pos
      }
      if has_cluster[0] {
        old_after_cluster[0] = true
      }
      old_total[0] = old_total[0] + (b_end - pos)
    }
    pos = b_end
  }
  if replace_id != 0U && old_after_cluster[0] {
    return Err("EINVAL: Tags after the Clusters cannot be replaced")
  }
  let has_old = old_pos[0] >= 0 && old_total[0] > 0
  if !insert_if_missing && !has_old {
    return Ok(file)
  }
  // Positions that move start after the first replaced element (its own
  // SeekHead entry stays valid) or at the first Cluster.
  let threshold = if has_old { old_pos[0] + 1 } else { cluster_pos[0] }
  let base = elem.length().to_int64() - old_total[0].to_int64()
  let mut delta = base
  let mut rounds = 0
  while rounds < 4 {
    let growth : Array[Int64] = [0L]
    for span in seekheads {
      let _ = mkv_rewrite_seekhead(
        body[span.0:span.1].to_owned(),
        delta,
        threshold.to_int64(),
        growth,
      )
    }
    for span in cues {
      if span.0 < cluster_pos[0] {
        let _ = mkv_rewrite_cues(
          body[span.0:span.1].to_owned(),
          delta,
          threshold.to_int64(),
          growth,
        )
      }
    }
    if delta == base + growth[0] {
      break
    }
    delta = base + growth[0]
    rounds = rounds + 1
  }
  // Assemble: children in order, index bodies and the replaced element
  // rewritten, the new element before the first Cluster when nothing was
  // replaced.
  let out_body : Array[Byte] = []
  let inserted : Array[Bool] = [false]
  pos = 0
  while pos + 2 <= body.length() {
    let (id_len, id) = mkv_read_id(body, pos)
    if id_len == 0 {
      break
    }
    let (len_len, len) = mkv_read_vint(body, pos + id_len)
    if len_len == 0 || len < 0L {
      break
    }
    let b_start = pos + id_len + len_len
    let b_end = b_start + len.to_int()
    if b_end > body.length() {
      break
    }
    if id == 0x1F43B675U && !inserted[0] && !has_old {
      for b in elem {
        out_body.push(b)
      }
      inserted[0] = true
    }
    if id == 0x114D9B74U {
      let growth : Array[Int64] = [0L]
      let inner = mkv_rewrite_seekhead(
        body[b_start:b_end].to_owned(),
        delta,
        threshold.to_int64(),
        growth,
      )
      for b in mkv_elem_bytes(id, inner) {
        out_body.push(b)
      }
    } else if id == 0x1C53BB6BU {
      let growth : Array[Int64] = [0L]
      let inner = mkv_rewrite_cues(
        body[b_start:b_end].to_owned(),
        delta,
        threshold.to_int64(),
        growth,
      )
      for b in mkv_elem_bytes(id, inner) {
        out_body.push(b)
      }
    } else if id == replace_id && replace_id != 0U {
      if !inserted[0] {
        for b in elem {
          out_body.push(b)
        }
        inserted[0] = true
      }
    } else {
      for i = pos; i < b_end; i = i + 1 {
        out_body.push(body[i])
      }
    }
    pos = b_end
  }
  if !inserted[0] {
    for b in elem {
      out_body.push(b)
    }
  }
  let out : Array[Byte] = []
  for i = 0; i < size_pos; i = i + 1 {
    out.push(file[i])
  }
  webm_size(out, out_body.length())
  out.append(out_body)
  Ok(Bytes::from_array(out))
}

///|
/// Append a `Tags` element carrying `tags` to a finished Matroska/WebM file.
/// Existing `Tags` elements are kept (Matroska tags are additive), so
/// appended strings win in readers that keep the last value of a key.
pub fn mkv_add_tags(
  file : Bytes,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  if tags.length() == 0 {
    return Ok(file)
  }
  mkv_write_level1(file, mkv_tags_element(tags), 0U)
}

///|
/// Replace every `Tags` element before the first Cluster with one container-level
/// `Tags` element carrying `tags`. Targeted track/chapter/attachment tags in
/// those replaced `Tags` elements are removed as well; an empty list writes an
/// empty Tags element (or leaves a file without Tags unchanged). Tags placed
/// after the first Cluster are rejected.
pub fn mkv_set_tags(
  file : Bytes,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  mkv_write_level1(
    file,
    mkv_tags_element(tags),
    0x1254C367U,
    insert_if_missing=tags.length() > 0,
  )
}

///|
/// EBML element id at `pos`: `(length, id with the marker bits kept)`, or
/// `(0, 0)` when malformed.
fn mkv_read_id(data : Bytes, pos : Int32) -> (Int32, UInt32) {
  if pos < 0 || pos >= data.length() {
    return (0, 0U)
  }
  let b = data[pos].to_int()
  let mut len = 1
  while len <= 4 && (b & (0x80 >> (len - 1))) == 0 {
    len = len + 1
  }
  if len > 4 || pos + len > data.length() {
    return (0, 0U)
  }
  let mut value = b.reinterpret_as_uint()
  for i = 1; i < len; i = i + 1 {
    value = (value << 8) | data[pos + i].to_uint()
  }
  (len, value)
}
