// Moved to the restricted format_encode package on 2026-12-08.
///|
/// SeekHead + Cues writer shared by the WebM/Matroska muxers.
/// Positions are relative to the Segment data start, as Matroska requires.

///|
/// Fixed-width (8-byte) EBML unsigned integer: keeps the SeekHead size
/// independent of the position values.
///
/// Copyright (c) 2007 David Conrad
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn mkv_fixed_uint_elem(
  dst : Array[Byte],
  id : UInt32,
  id_len : Int32,
  value : UInt64,
) -> Unit {
  let body : Array[Byte] = []
  for i in 0..<8 {
    body.push(((value >> (8 * (7 - i))) & 0xFFUL).to_int().to_byte())
  }
  webm_elem(dst, id, id_len, body)
}

///|
fn mkv_seek_entry(dst : Array[Byte], id : UInt32, position : Int64) -> Unit {
  let body : Array[Byte] = []
  let id_body : Array[Byte] = []
  for i in 0..<4 {
    id_body.push(((id >> (8 * (3 - i))) & 0xFFU).to_byte())
  }
  webm_elem(body, 0x53AB, 2, id_body) // SeekID
  mkv_fixed_uint_elem(body, 0x53AC, 2, position.reinterpret_as_uint64())
  webm_elem(dst, 0x4DBB, 2, body)
}

///|
/// Build `(SeekHead, Cues)` for children laid out as
/// `SeekHead | Info | Tracks | Cluster(s) | Cues`. `key_times_ms` are the
/// video keyframe presentation times; all cues point at the first cluster.
pub fn mkv_seekhead_cues(
  info : Array[Byte],
  tracks : Array[Byte],
  cluster : Array[Byte],
  key_times_ms : Array[Int64],
) -> (Array[Byte], Array[Byte]) {
  let empty : Array[Array[Byte]] = []
  mkv_seekhead_cues_mid(info, tracks, empty, cluster, key_times_ms)
}

///|
/// Same as `mkv_seekhead_cues` with additional level-1 elements (Tags,
/// Chapters) placed between Tracks and the Cluster; SeekHead entries only
/// cover Info/Tracks/Cues. All cues point at the first Cluster.
pub fn mkv_seekhead_cues_mid(
  info : Array[Byte],
  tracks : Array[Byte],
  mid : Array[Array[Byte]],
  cluster : Array[Byte],
  key_times_ms : Array[Int64],
) -> (Array[Byte], Array[Byte]) {
  let clusters : Array[Array[Byte]] = [cluster]
  let cues : Array[(Int64, Int32)] = []
  for t in key_times_ms {
    cues.push((t, 0))
  }
  mkv_seekhead_cues_clusters(info, tracks, mid, clusters, cues)
}

///|
/// Build `(SeekHead, Cues)` for one or more Clusters laid out as
/// `SeekHead | Info | Tracks | mid... | Cluster0 Cluster1 ... | Cues`.
/// `cues` holds `(time_ms, cluster_index)` pairs for the video keyframes.
pub fn mkv_seekhead_cues_clusters(
  info : Array[Byte],
  tracks : Array[Byte],
  mid : Array[Array[Byte]],
  clusters : Array[Array[Byte]],
  cues : Array[(Int64, Int32)],
) -> (Array[Byte], Array[Byte]) {
  let has_cues = cues.length() > 0
  // Measure the SeekHead with the final number of entries (fixed widths).
  let dummy : Array[Byte] = []
  mkv_seek_entry(dummy, 0x1549A966U, 0L) // Info
  mkv_seek_entry(dummy, 0x1654AE6BU, 0L) // Tracks
  if has_cues {
    mkv_seek_entry(dummy, 0x1C53BB6BU, 0L) // Cues
  }
  let probe : Array[Byte] = []
  webm_elem(probe, 0x114D9B74, 4, dummy)
  let seekhead_len = probe.length()
  let info_pos = seekhead_len.to_int64()
  let tracks_pos = info_pos + info.length().to_int64()
  let mut mid_len = 0L
  for e in mid {
    mid_len = mid_len + e.length().to_int64()
  }
  let cluster_pos = tracks_pos + tracks.length().to_int64() + mid_len
  let cluster_positions : Array[Int64] = []
  let mut cues_pos = cluster_pos
  for cluster in clusters {
    cluster_positions.push(cues_pos)
    cues_pos = cues_pos + cluster.length().to_int64()
  }
  let seekhead_body : Array[Byte] = []
  mkv_seek_entry(seekhead_body, 0x1549A966U, info_pos)
  mkv_seek_entry(seekhead_body, 0x1654AE6BU, tracks_pos)
  if has_cues {
    mkv_seek_entry(seekhead_body, 0x1C53BB6BU, cues_pos)
  }
  let seekhead : Array[Byte] = []
  webm_elem(seekhead, 0x114D9B74, 4, seekhead_body)
  let out_cues : Array[Byte] = []
  if has_cues {
    let cues_body : Array[Byte] = []
    for pair in cues {
      let (t, cluster_index) = pair
      let pos = if cluster_index >= 0 &&
        cluster_index < cluster_positions.length() {
        cluster_positions[cluster_index]
      } else {
        cluster_pos
      }
      let pos_body : Array[Byte] = []
      webm_uint_elem(pos_body, 0xF7, 1, 1UL) // CueTrack
      webm_uint_elem(pos_body, 0xF1, 1, pos.reinterpret_as_uint64())
      let point : Array[Byte] = []
      webm_uint_elem(point, 0xB3, 1, t.reinterpret_as_uint64())
      webm_elem(point, 0xB7, 1, pos_body)
      webm_elem(cues_body, 0xBB, 1, point)
    }
    webm_elem(out_cues, 0x1C53BB6B, 4, cues_body)
  }
  (seekhead, out_cues)
}
