// Moved to patented/format_encode on 2026-12-08.
///|
/// Minimal MKV/H.264 writer: EBML header, Segment Info, one V_MPEG4/ISO/AVC
/// track and SimpleBlock Clusters (a new Cluster starts whenever a block
/// leaves the signed 16-bit relative timecode range). Reuses the EBML
/// helpers from the Opus writer and keeps the same level-boundary Void
/// padding.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2007 David Conrad

///|
pub(all) struct MkvH264Muxer {
  width : Int32
  height : Int32
  avcc : Bytes
  language : String
  packets : Array[Bytes]
  durations : Array[Int32]
  keyframes : Array[Bool]
  /// Optional presentation timestamp in ms per packet (-1 = cumulative).
  pts : Array[Int64]
}

///|
pub fn mkv_h264_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  language~ : String = "und",
) -> Result[MkvH264Muxer, String] {
  if width <= 0 || height <= 0 || avcc.length() < 7 {
    return Err("EINVAL: invalid MKV/H.264 parameters")
  }
  Ok({
    width,
    height,
    avcc,
    language: if language == "" {
      "und"
    } else {
      language
    },
    packets: [],
    durations: [],
    keyframes: [],
    pts: [],
  })
}

///|
pub fn MkvH264Muxer::write_packet(
  self : MkvH264Muxer,
  packet : Bytes,
  duration~ : Int32 = 33,
  keyframe~ : Bool = false,
  pts_ms~ : Int64 = -1L,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration <= 0 || (pts_ms < 0L && pts_ms != -1L) {
    return Err("EINVAL: empty H.264 packet or duration")
  }
  self.packets.push(packet)
  self.durations.push(duration)
  self.keyframes.push(keyframe)
  self.pts.push(pts_ms)
  Ok(())
}

///|
/// Split a single video track's blocks into Clusters whenever a block
/// leaves the signed 16-bit relative timecode range, plus
/// `(keyframe_pts_ms, cluster_index)` pairs for the Cues.
fn mkv_video_clusters(
  packets : Array[Bytes],
  durations : Array[Int32],
  keyframes : Array[Bool],
  pts : Array[Int64],
) -> (Array[Array[Byte]], Array[(Int64, Int32)]) {
  let clusters : Array[Array[Byte]] = []
  let cues : Array[(Int64, Int32)] = []
  let mut has_cluster = false
  let mut base = 0L
  let mut cluster : Array[Byte] = []
  let mut ms = 0L
  for i in 0..<packets.length() {
    let t = if pts[i] >= 0L { pts[i] } else { ms }
    let mut offset = t - base
    if !has_cluster || offset > 32767L || offset < -32768L {
      if has_cluster {
        // Keep the last child a leaf so a level ending exactly at the Cluster
        // end does not swallow a following Cluster.
        webm_elem(cluster, 0xEC, 1, [])
        let elem : Array[Byte] = []
        webm_elem(elem, 0x1F43B675, 4, cluster)
        clusters.push(elem)
      }
      base = if !has_cluster && t >= -32768L && t <= 32767L {
        0L
      } else {
        t
      }
      offset = t - base
      cluster = []
      webm_uint_elem(cluster, 0xE7, 1, base.reinterpret_as_uint64())
      has_cluster = true
    }
    if keyframes[i] {
      cues.push((t, clusters.length()))
    }
    let block : Array[Byte] = [
      b'\x81',
      ((offset >> 8) & 0xFF).to_int().to_byte(),
      (offset & 0xFF).to_int().to_byte(),
      if keyframes[i] {
        b'\x80'
      } else {
        b'\x00'
      },
    ]
    for b in packets[i] {
      block.push(b)
    }
    webm_elem(cluster, 0xA3, 1, block)
    ms = ms + durations[i].to_int64()
  }
  if has_cluster {
    webm_elem(cluster, 0xEC, 1, [])
    let elem : Array[Byte] = []
    webm_elem(elem, 0x1F43B675, 4, cluster)
    clusters.push(elem)
  } else {
    let body : Array[Byte] = []
    webm_uint_elem(body, 0xE7, 1, 0UL)
    webm_elem(body, 0xEC, 1, [])
    let elem : Array[Byte] = []
    webm_elem(elem, 0x1F43B675, 4, body)
    clusters.push(elem)
  }
  (clusters, cues)
}

///|
pub fn MkvH264Muxer::finish(self : MkvH264Muxer) -> Bytes {
  let header_body : Array[Byte] = []
  webm_uint_elem(header_body, 0x4286, 2, 1UL)
  webm_uint_elem(header_body, 0x42F7, 2, 1UL)
  webm_uint_elem(header_body, 0x42F2, 2, 4UL)
  webm_uint_elem(header_body, 0x42F3, 2, 8UL)
  webm_string_elem(header_body, 0x4282, 2, "matroska")
  webm_uint_elem(header_body, 0x4287, 2, 4UL)
  webm_uint_elem(header_body, 0x4285, 2, 2UL)
  let ebml : Array[Byte] = []
  webm_elem(ebml, 0x1A45DFA3, 4, header_body)

  let info : Array[Byte] = []
  webm_uint_elem(info, 0x2AD7B1, 3, 1000000UL)
  webm_string_elem(info, 0x4D80, 2, "moonbit")
  webm_string_elem(info, 0x5741, 2, "moonbit")
  let mut total = 0
  for d in self.durations {
    total = total + d
  }
  webm_float_elem(info, 0x4489, 2, total.to_double())

  let video : Array[Byte] = []
  webm_uint_elem(video, 0xB0, 1, self.width.reinterpret_as_uint().to_uint64())
  webm_uint_elem(video, 0xBA, 1, self.height.reinterpret_as_uint().to_uint64())

  let track : Array[Byte] = []
  webm_uint_elem(track, 0xD7, 1, 1UL)
  webm_uint_elem(track, 0x73C5, 2, 1UL)
  webm_uint_elem(track, 0x83, 1, 1UL) // video
  webm_string_elem(track, 0x22B59C, 3, self.language)
  webm_string_elem(track, 0x86, 1, "V_MPEG4/ISO/AVC")
  let avcc_body : Array[Byte] = []
  for b in self.avcc {
    avcc_body.push(b)
  }
  webm_elem(track, 0x63A2, 2, avcc_body)
  webm_elem(track, 0xE0, 1, video)
  webm_elem(track, 0xEC, 1, [])

  let tracks : Array[Byte] = []
  webm_elem(tracks, 0xAE, 1, track)
  webm_elem(tracks, 0xEC, 1, [])

  let info_elem : Array[Byte] = []
  webm_elem(info_elem, 0x1549A966, 4, info)
  let tracks_elem : Array[Byte] = []
  webm_elem(tracks_elem, 0x1654AE6B, 4, tracks)
  let (clusters, cue_entries) = mkv_video_clusters(
    self.packets, self.durations, self.keyframes, self.pts,
  )
  let no_mid : Array[Array[Byte]] = []
  let (seekhead, cues) = mkv_seekhead_cues_clusters(
    info_elem, tracks_elem, no_mid, clusters, cue_entries,
  )
  let segment_body : Array[Byte] = []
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
  for b in cues {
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
