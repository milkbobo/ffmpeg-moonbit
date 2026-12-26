// Moved to patented/format_encode on 2026-12-08.
///|
/// Minimal WebM/AV1 writer: EBML header, Segment Info, one V_AV1 track and
/// SimpleBlocks split into as many Clusters as the signed 16-bit relative
/// timecodes need.  Reuses the EBML helpers from the Opus writer and keeps
/// the same level-boundary Void padding.  The EBML DocType defaults to
/// "webm" and can be switched to "matroska" for standalone .mkv output
/// (same CodecID and av1C private data).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2007 David Conrad

///|
pub(all) struct WebmAv1Muxer {
  width : Int32
  height : Int32
  doctype : String
  av1c : Bytes
  language : String
  packets : Array[Bytes]
  durations : Array[Int32]
  keyframes : Array[Bool]
}

///|
pub fn webm_av1_muxer_new(
  width : Int32,
  height : Int32,
  av1c : Bytes,
  doctype~ : String = "webm",
  language~ : String = "und",
) -> Result[WebmAv1Muxer, String] {
  if width <= 0 || height <= 0 || av1c.length() < 4 {
    return Err("EINVAL: invalid WebM/AV1 parameters")
  }
  if doctype != "webm" && doctype != "matroska" {
    return Err("EINVAL: DocType must be webm or matroska")
  }
  Ok({
    width,
    height,
    doctype,
    av1c,
    language: if language == "" {
      "und"
    } else {
      language
    },
    packets: [],
    durations: [],
    keyframes: [],
  })
}

///|
pub fn WebmAv1Muxer::write_packet(
  self : WebmAv1Muxer,
  packet : Bytes,
  duration~ : Int32 = 33,
  keyframe~ : Bool = false,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration <= 0 {
    return Err("EINVAL: empty AV1 packet or duration")
  }
  self.packets.push(packet)
  self.durations.push(duration)
  self.keyframes.push(keyframe)
  Ok(())
}

///|
/// All Clusters of the Segment plus `(keyframe_pts_ms, cluster_index)`
/// pairs for the video keyframe cues.
fn WebmAv1Muxer::clusters(
  self : WebmAv1Muxer,
) -> (Array[Array[Byte]], Array[(Int64, Int32)]) {
  let clusters : Array[Array[Byte]] = []
  let cues : Array[(Int64, Int32)] = []
  let mut ms = 0L
  let mut has_cluster = false
  let mut base = 0L
  let mut cluster : Array[Byte] = []
  for i in 0..<self.packets.length() {
    let packet = self.packets[i]
    let mut offset = ms - base
    if !has_cluster || offset > 32767L || offset < -32768L {
      if has_cluster {
        let elem : Array[Byte] = []
        webm_elem(elem, 0x1F43B675, 4, cluster)
        clusters.push(elem)
      }
      base = if !has_cluster && ms >= -32768L && ms <= 32767L {
        0L
      } else {
        ms
      }
      offset = ms - base
      cluster = []
      webm_uint_elem(cluster, 0xE7, 1, base.reinterpret_as_uint64())
      has_cluster = true
    }
    if self.keyframes[i] {
      cues.push((ms, clusters.length()))
    }
    let block : Array[Byte] = [
      b'\x81',
      ((offset >> 8) & 0xFF).to_int().to_byte(),
      (offset & 0xFF).to_int().to_byte(),
      if self.keyframes[i] {
        b'\x80'
      } else {
        b'\x00'
      },
    ]
    for b in packet {
      block.push(b)
    }
    webm_elem(cluster, 0xA3, 1, block)
    ms = ms + self.durations[i].to_int64()
  }
  if has_cluster {
    let elem : Array[Byte] = []
    webm_elem(elem, 0x1F43B675, 4, cluster)
    clusters.push(elem)
  } else {
    let body : Array[Byte] = []
    webm_uint_elem(body, 0xE7, 1, 0UL)
    let elem : Array[Byte] = []
    webm_elem(elem, 0x1F43B675, 4, body)
    clusters.push(elem)
  }
  (clusters, cues)
}

///|
pub fn WebmAv1Muxer::finish(self : WebmAv1Muxer) -> Bytes {
  let header_body : Array[Byte] = []
  webm_uint_elem(header_body, 0x4286, 2, 1UL)
  webm_uint_elem(header_body, 0x42F7, 2, 1UL)
  webm_uint_elem(header_body, 0x42F2, 2, 4UL)
  webm_uint_elem(header_body, 0x42F3, 2, 8UL)
  webm_string_elem(header_body, 0x4282, 2, self.doctype)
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
  webm_string_elem(track, 0x86, 1, "V_AV1")
  let av1c_body : Array[Byte] = []
  for b in self.av1c {
    av1c_body.push(b)
  }
  webm_elem(track, 0x63A2, 2, av1c_body)
  webm_elem(track, 0xE0, 1, video)
  webm_elem(track, 0xEC, 1, [])

  let tracks : Array[Byte] = []
  webm_elem(tracks, 0xAE, 1, track)
  webm_elem(tracks, 0xEC, 1, [])

  let info_elem : Array[Byte] = []
  webm_elem(info_elem, 0x1549A966, 4, info)
  let tracks_elem : Array[Byte] = []
  webm_elem(tracks_elem, 0x1654AE6B, 4, tracks)
  let (clusters, cue_entries) = self.clusters()
  let empty_mid : Array[Array[Byte]] = []
  let (seekhead, cues) = mkv_seekhead_cues_clusters(
    info_elem, tracks_elem, empty_mid, clusters, cue_entries,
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
