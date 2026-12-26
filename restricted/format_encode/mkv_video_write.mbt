// Minimal Matroska video-track writer for stream copy (one video track,
// SimpleBlocks in decode order). Based on FFmpeg n9.0.3
// libavformat/matroskaenc.c; LGPL-2.1-or-later.
// Copyright (c) 2007 David Conrad

///|
pub(all) struct MkvVideoEvent {
  pts_ms : Int64
  data : Bytes
  keyframe : Bool
}

///|
fn mkv_video_clusters(
  events : Array[MkvVideoEvent],
) -> (Array[Array[Byte]], Array[(Int64, Int32)]) {
  let clusters : Array[Array[Byte]] = []
  let cues : Array[(Int64, Int32)] = []
  let n = events.length()
  let mut start = 0
  while start < n {
    let limit = if start + 32 < n { start + 32 } else { n }
    let mut end = start
    let mut min_pts = events[start].pts_ms
    let mut max_pts = events[start].pts_ms
    while end < limit {
      let p = events[end].pts_ms
      let nmin = if p < min_pts { p } else { min_pts }
      let nmax = if p > max_pts { p } else { max_pts }
      if nmax - nmin > 30000L {
        break
      }
      min_pts = nmin
      max_pts = nmax
      end += 1
    }
    if end == start {
      end = start + 1
    }
    let base = min_pts
    let cluster : Array[Byte] = []
    webm_uint_elem(cluster, 0xE7, 1, base.reinterpret_as_uint64())
    let cluster_index = clusters.length()
    for i in start..<end {
      let e = events[i]
      if e.keyframe {
        cues.push((e.pts_ms, cluster_index))
      }
      let rel = (e.pts_ms - base).to_int()
      let block : Array[Byte] = [
        b'\x81',
        ((rel >> 8) & 0xFF).to_byte(),
        (rel & 0xFF).to_byte(),
        if e.keyframe {
          b'\x80'
        } else {
          b'\x00'
        },
      ]
      for b in e.data {
        block.push(b)
      }
      webm_elem(cluster, 0xA3, 1, block)
    }
    let elem : Array[Byte] = []
    webm_elem(elem, 0x1F43B675, 4, cluster)
    clusters.push(elem)
    start = end
  }
  (clusters, cues)
}

///|
/// Build a Matroska document with one video track and the given packets in
/// decode order. Timestamps are milliseconds relative to the first frame;
/// blocks are grouped into clusters so every relative timestamp fits the
/// signed 16-bit SimpleBlock field. `default_duration_ns` writes
/// DefaultDuration when non-zero.
pub fn mkv_video_document(
  codec_id : String,
  codec_private : Bytes,
  width : Int,
  height : Int,
  events : Array[MkvVideoEvent],
  default_duration_ns~ : UInt64 = 0UL,
  doctype~ : String = "matroska",
  duration_ms? : Double,
) -> Bytes {
  let header_body : Array[Byte] = []
  webm_uint_elem(header_body, 0x4286, 2, 1UL)
  webm_uint_elem(header_body, 0x42F7, 2, 1UL)
  webm_uint_elem(header_body, 0x42F2, 2, 4UL)
  webm_uint_elem(header_body, 0x42F3, 2, 8UL)
  webm_string_elem(header_body, 0x4282, 2, doctype)
  webm_uint_elem(header_body, 0x4287, 2, 4UL)
  webm_uint_elem(header_body, 0x4285, 2, 2UL)
  let ebml : Array[Byte] = []
  webm_elem(ebml, 0x1A45DFA3, 4, header_body)

  let info : Array[Byte] = []
  webm_uint_elem(info, 0x2AD7B1, 3, 1000000UL)
  webm_string_elem(info, 0x4D80, 2, "moonbit")
  webm_string_elem(info, 0x5741, 2, "moonbit")
  let default_ms = if default_duration_ns > 0UL {
    ((default_duration_ns + 999999UL) / 1000000UL).reinterpret_as_int64()
  } else {
    0L
  }
  let mut duration = 0L
  for e in events {
    let end = e.pts_ms + default_ms
    if end > duration {
      duration = end
    }
  }
  webm_float_elem(info, 0x4489, 2, duration_ms.unwrap_or(duration.to_double()))

  let video : Array[Byte] = []
  let w64 = width.reinterpret_as_uint().to_uint64()
  let h64 = height.reinterpret_as_uint().to_uint64()
  webm_uint_elem(video, 0xB0, 1, w64)
  webm_uint_elem(video, 0xBA, 1, h64)
  webm_uint_elem(video, 0x54B0, 2, w64)
  webm_uint_elem(video, 0x54BA, 2, h64)

  let track : Array[Byte] = []
  webm_uint_elem(track, 0xD7, 1, 1UL)
  webm_uint_elem(track, 0x73C5, 2, 1UL)
  webm_uint_elem(track, 0x83, 1, 1UL) // video
  webm_string_elem(track, 0x86, 1, codec_id)
  if codec_private.length() > 0 {
    let private_body : Array[Byte] = []
    for b in codec_private {
      private_body.push(b)
    }
    webm_elem(track, 0x63A2, 2, private_body)
  }
  if default_duration_ns > 0UL {
    webm_uint_elem(track, 0x23E383, 3, default_duration_ns)
  }
  webm_elem(track, 0xE0, 1, video)
  webm_elem(track, 0xEC, 1, [])

  let tracks : Array[Byte] = []
  webm_elem(tracks, 0xAE, 1, track)
  webm_elem(tracks, 0xEC, 1, [])

  let segment_body : Array[Byte] = []
  let info_elem : Array[Byte] = []
  webm_elem(info_elem, 0x1549A966, 4, info)
  let tracks_elem : Array[Byte] = []
  webm_elem(tracks_elem, 0x1654AE6B, 4, tracks)
  let (clusters, cues) = mkv_video_clusters(events)
  let empty_mid : Array[Array[Byte]] = []
  let (seekhead, cue_elem) = mkv_seekhead_cues_clusters(
    info_elem, tracks_elem, empty_mid, clusters, cues,
  )
  for part in [seekhead, info_elem, tracks_elem] {
    for b in part {
      segment_body.push(b)
    }
  }
  for cluster in clusters {
    for b in cluster {
      segment_body.push(b)
    }
  }
  for b in cue_elem {
    segment_body.push(b)
  }
  let segment : Array[Byte] = []
  webm_elem(segment, 0x18538067, 4, segment_body)
  let out : Array[Byte] = []
  for b in ebml {
    out.push(b)
  }
  for b in segment {
    out.push(b)
  }
  Bytes::from_array(out)
}
