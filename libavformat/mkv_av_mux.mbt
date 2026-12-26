///|
/// Minimal Matroska writer with one H.264/HEVC/VP9/AV1 video track, one audio
/// track and an optional `S_TEXT/UTF8` subtitle track. Packets are interleaved by
/// millisecond timestamp; a new Cluster starts whenever a block leaves the
/// signed 16-bit relative timecode range, and video keyframe cues point at
/// the Cluster holding the keyframe.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2007 David Conrad

///|
pub struct MkvAvEvent {
  pts_ms : Int64
  track : Int32
  data : Bytes
  duration_ms : Int32
  keyframe : Bool
}

///|
pub struct MkvAvMuxer {
  width : Int32
  height : Int32
  avcc : Bytes
  video_codec_id : String
  sample_rate : Int32
  channels : Int32
  /// Audio CodecID ("A_AAC", "A_AC3", "A_EAC3", "A_MPEG/L3", "A_OPUS", "A_FLAC",
  /// "A_VORBIS") and optional CodecPrivate.
  audio_codec_id : String
  audio_private : Bytes
  /// PCM bit depth for codecs such as FLAC; zero omits the Matroska element.
  audio_bit_depth : Int32
  /// Encoder delay/pre-skip in samples, written as TrackEntry CodecDelay.
  audio_priming : Int32
  /// Samples to discard from the end of the last audio block.
  audio_discard_padding : Int32
  /// TrackLanguage of the video/audio/subtitle tracks ("und" default).
  video_language : String
  audio_language : String
  subtitle_language : String
  /// TrackFlagForced on the subtitle track.
  subtitle_forced : Bool
  events : Array[MkvAvEvent]
  cues : Array[MkvSubtitleCue]
  tags : Array[(String, String)]
  chapters : Array[MkvChapter]
  /// Whether an audio TrackEntry is written (`false` for video-only files).
  has_audio : Bool
}

///|
pub fn mkv_av_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  sample_rate : Int32,
  channels~ : Int32 = 2,
  audio_codec~ : String = "A_AAC",
  audio_private~ : Bytes = b"",
  audio_bit_depth~ : Int32 = 0,
  audio_priming~ : Int32 = 0,
  audio_discard_padding~ : Int32 = 0,
  video_language~ : String = "und",
  audio_language~ : String = "und",
  subtitle_language~ : String = "und",
  subtitle_forced~ : Bool = false,
  /// Video codec: "h264" (default), "hevc", "vp9" or "av1".
  video_codec~ : String = "h264",
) -> Result[MkvAvMuxer, String] {
  let video_codec_id = if video_codec == "hevc" {
    "V_MPEGH/ISO/HEVC"
  } else if video_codec == "h264" {
    "V_MPEG4/ISO/AVC"
  } else if video_codec == "vp9" {
    "V_VP9"
  } else if video_codec == "av1" {
    "V_AV1"
  } else {
    ""
  }
  let min_config = if video_codec == "hevc" {
    23
  } else if video_codec == "av1" {
    4
  } else if video_codec == "vp9" {
    0
  } else {
    7
  }
  if width <= 0 ||
    height <= 0 ||
    video_codec_id == "" ||
    avcc.length() < min_config ||
    sample_rate <= 0 ||
    channels < 1 ||
    channels > 7 ||
    audio_bit_depth < 0 ||
    audio_bit_depth > 64 ||
    audio_priming < 0 ||
    audio_discard_padding < 0 {
    return Err("EINVAL: invalid MKV A/V parameters")
  }
  Ok({
    width,
    height,
    avcc,
    video_codec_id,
    sample_rate,
    channels,
    audio_codec_id: audio_codec,
    audio_private,
    audio_bit_depth,
    audio_priming,
    audio_discard_padding,
    video_language: if video_language == "" {
      "und"
    } else {
      video_language
    },
    audio_language: if audio_language == "" {
      "und"
    } else {
      audio_language
    },
    subtitle_language: if subtitle_language == "" {
      "und"
    } else {
      subtitle_language
    },
    subtitle_forced,
    events: [],
    cues: [],
    tags: [],
    chapters: [],
    has_audio: true,
  })
}

///|
/// Video-only Matroska muxer: one H.264/HEVC/VP9/AV1 video track and no
/// audio track.
pub fn mkv_video_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  video_codec~ : String = "h264",
) -> Result[MkvAvMuxer, String] {
  let video_codec_id = if video_codec == "hevc" {
    "V_MPEGH/ISO/HEVC"
  } else if video_codec == "h264" {
    "V_MPEG4/ISO/AVC"
  } else if video_codec == "vp9" {
    "V_VP9"
  } else if video_codec == "av1" {
    "V_AV1"
  } else {
    ""
  }
  let min_config = if video_codec == "hevc" {
    23
  } else if video_codec == "av1" {
    4
  } else if video_codec == "vp9" {
    0
  } else {
    7
  }
  if width <= 0 ||
    height <= 0 ||
    video_codec_id == "" ||
    avcc.length() < min_config {
    return Err("EINVAL: invalid MKV video parameters")
  }
  Ok({
    width,
    height,
    avcc,
    video_codec_id,
    sample_rate: 0,
    channels: 0,
    audio_codec_id: "",
    audio_private: b"",
    audio_bit_depth: 0,
    audio_priming: 0,
    audio_discard_padding: 0,
    video_language: "und",
    audio_language: "und",
    subtitle_language: "und",
    subtitle_forced: false,
    events: [],
    cues: [],
    tags: [],
    chapters: [],
    has_audio: false,
  })
}

///|
pub fn MkvAvMuxer::write_video(
  self : MkvAvMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
  keyframe~ : Bool = false,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration_ms <= 0 || pts_ms < 0L {
    return Err("EINVAL: invalid WebM video packet")
  }
  self.events.push({ pts_ms, track: 1, data: packet, duration_ms, keyframe, })
  Ok(())
}

///|
pub fn MkvAvMuxer::write_audio(
  self : MkvAvMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if !self.has_audio {
    return Err("EINVAL: this Matroska muxer has no audio track")
  }
  let min_pts = -self.audio_offset_ms()
  if packet.length() == 0 || duration_ms <= 0 || pts_ms < min_pts {
    return Err("EINVAL: invalid WebM audio packet")
  }
  self.events.push({
    pts_ms,
    track: 2,
    data: packet,
    duration_ms,
    keyframe: true,
  })
  Ok(())
}

///|
/// Set the container-level `Tags` (SimpleTag name/value pairs).
pub fn MkvAvMuxer::set_tags(
  self : MkvAvMuxer,
  tags : Array[(String, String)],
) -> Unit {
  self.tags.clear()
  for pair in tags {
    self.tags.push(pair)
  }
}

///|
/// Set the container `Chapters`.
pub fn MkvAvMuxer::set_chapters(
  self : MkvAvMuxer,
  chapters : Array[MkvChapter],
) -> Unit {
  self.chapters.clear()
  for chapter in chapters {
    self.chapters.push(chapter)
  }
}

///|
/// Add an `S_TEXT/UTF8` cue; the subtitle track is written only when at least
/// one cue exists.
pub fn MkvAvMuxer::write_subtitle(
  self : MkvAvMuxer,
  start_ms : Int64,
  end_ms : Int64,
  text : String,
) -> Result[Unit, String] {
  if start_ms < 0L || end_ms < start_ms || text == "" {
    return Err("EINVAL: invalid subtitle cue")
  }
  self.cues.push(({ start_ms, end_ms, text, } : MkvSubtitleCue))
  Ok(())
}

///|
/// One cluster block: a SimpleBlock for video/audio, a BlockGroup for
/// subtitles (BlockDuration carries the cue length).
priv struct MkvAvBlock {
  pts_ms : Int64
  dts_ms : Int64
  track : Int32
  data : Bytes
  duration_ms : Int64
  keyframe : Bool
  group : Bool
  discard_padding_ns : Int64
}

///|
/// Audio codec delay expressed in the millisecond cluster timescale, rounded
/// like av_rescale_q (AV_ROUND_NEAR_INF).
fn MkvAvMuxer::audio_offset_ms(self : MkvAvMuxer) -> Int64 {
  if self.audio_priming <= 0 || self.sample_rate <= 0 {
    0L
  } else {
    (self.audio_priming.to_int64() * 1000L + self.sample_rate.to_int64() / 2L) /
    self.sample_rate.to_int64()
  }
}

///|
/// All blocks, stably ordered by timestamp.
fn mkv_av_blocks(mux : MkvAvMuxer) -> Array[MkvAvBlock] {
  let out : Array[MkvAvBlock] = []
  // Per-track decode order is preserved: blocks interleave by accumulated
  // DTS, while the SimpleBlock timecode keeps the presentation timestamp.
  let mut video_dts = 0L
  let audio_offset = mux.audio_offset_ms()
  let mut audio_total = 0
  for e in mux.events {
    if e.track == 2 {
      audio_total = audio_total + 1
    }
  }
  let mut audio_index = 0
  for e in mux.events {
    let pts = if e.track == 2 { e.pts_ms + audio_offset } else { e.pts_ms }
    let discard_ns = if e.track == 2 {
      let last = audio_index == audio_total - 1
      audio_index = audio_index + 1
      if last && mux.audio_discard_padding > 0 {
        (
          mux.audio_discard_padding.to_int64() * 1000000000L +
          mux.sample_rate.to_int64() / 2L
        ) /
        mux.sample_rate.to_int64()
      } else {
        0L
      }
    } else {
      0L
    }
    let dts = if e.track == 1 {
      let d = video_dts
      video_dts = video_dts + e.duration_ms.to_int64()
      d
    } else if e.track == 2 {
      // Audio has no B-frame reordering; keep DTS on the declared PTS instead
      // of accumulating millisecond-rounded durations.
      pts
    } else {
      pts
    }
    out.push({
      pts_ms: pts,
      dts_ms: dts,
      track: e.track,
      data: e.data,
      duration_ms: e.duration_ms.to_int64(),
      keyframe: e.keyframe,
      group: false,
      discard_padding_ns: discard_ns,
    })
  }
  for cue in mkv_subtitle_sorted(mux.cues) {
    out.push({
      pts_ms: cue.start_ms,
      dts_ms: cue.start_ms,
      track: 3,
      data: utf8_from_string(cue.text),
      duration_ms: cue.end_ms - cue.start_ms,
      keyframe: false,
      group: true,
      discard_padding_ns: 0L,
    })
  }
  for i = 1; i < out.length(); i = i + 1 {
    let item = out[i]
    let mut j = i
    while j > 0 && out[j - 1].dts_ms > item.dts_ms {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = item
  }
  out
}

///|
/// All Clusters of the Segment, stably ordered by timestamp, plus
/// `(keyframe_pts_ms, cluster_index)` pairs for the video keyframe cues.
fn MkvAvMuxer::clusters(
  self : MkvAvMuxer,
) -> (Array[Array[Byte]], Array[(Int64, Int32)]) {
  let clusters : Array[Array[Byte]] = []
  let cues : Array[(Int64, Int32)] = []
  let mut has_cluster = false
  let mut base = 0L
  let mut cluster : Array[Byte] = []
  for e in mkv_av_blocks(self) {
    let mut offset = e.pts_ms - base
    if !has_cluster || offset > 32767L || offset < -32768L {
      if has_cluster {
        // Keep the last child a leaf so a level ending exactly at the Cluster
        // end does not swallow a following Cluster (same workaround as the
        // subtitle writer).
        webm_elem(cluster, 0xEC, 1, [])
        let elem : Array[Byte] = []
        webm_elem(elem, 0x1F43B675, 4, cluster)
        clusters.push(elem)
      }
      base = if !has_cluster && e.pts_ms >= -32768L && e.pts_ms <= 32767L {
        0L
      } else {
        e.pts_ms
      }
      offset = e.pts_ms - base
      cluster = []
      webm_uint_elem(cluster, 0xE7, 1, base.reinterpret_as_uint64())
      has_cluster = true
    }
    if e.track == 1 && e.keyframe {
      cues.push((e.pts_ms, clusters.length()))
    }
    let block : Array[Byte] = [
      if e.track == 1 {
        b'\x81'
      } else if e.track == 2 {
        b'\x82'
      } else {
        b'\x83'
      },
      ((offset >> 8) & 0xFF).to_int().to_byte(),
      (offset & 0xFF).to_int().to_byte(),
      if e.keyframe {
        b'\x80'
      } else {
        b'\x00'
      },
    ]
    for b in e.data {
      block.push(b)
    }
    if e.group || e.discard_padding_ns != 0L {
      let group : Array[Byte] = []
      webm_elem(group, 0xA1, 1, block) // Block
      if e.group {
        webm_uint_elem(group, 0x9B, 1, e.duration_ms.reinterpret_as_uint64())
      }
      if e.discard_padding_ns != 0L {
        mkv_sint_elem(group, 0x75A2, 2, e.discard_padding_ns)
      }
      webm_elem(cluster, 0xA0, 1, group) // BlockGroup
    } else {
      webm_elem(cluster, 0xA3, 1, block)
    }
  }
  if has_cluster {
    webm_elem(cluster, 0xEC, 1, [])
    let elem : Array[Byte] = []
    webm_elem(elem, 0x1F43B675, 4, cluster)
    clusters.push(elem)
  } else {
    // Keep the historical empty Cluster for empty or subtitle-only files.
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
pub fn MkvAvMuxer::finish(self : MkvAvMuxer) -> Bytes {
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
  let mut duration = 0L
  for e in self.events {
    let end = e.pts_ms + e.duration_ms.to_int64()
    if end > duration {
      duration = end
    }
  }
  for cue in self.cues {
    if cue.end_ms > duration {
      duration = cue.end_ms
    }
  }
  webm_float_elem(info, 0x4489, 2, duration.to_double())

  let video : Array[Byte] = []
  webm_uint_elem(video, 0xB0, 1, self.width.reinterpret_as_uint().to_uint64())
  webm_uint_elem(video, 0xBA, 1, self.height.reinterpret_as_uint().to_uint64())
  let vtrack : Array[Byte] = []
  webm_uint_elem(vtrack, 0xD7, 1, 1UL)
  webm_uint_elem(vtrack, 0x73C5, 2, 1UL)
  webm_uint_elem(vtrack, 0x83, 1, 1UL)
  webm_string_elem(vtrack, 0x22B59C, 3, self.video_language)
  webm_string_elem(vtrack, 0x86, 1, self.video_codec_id)
  if self.avcc.length() > 0 {
    let avcc_body : Array[Byte] = []
    for b in self.avcc {
      avcc_body.push(b)
    }
    webm_elem(vtrack, 0x63A2, 2, avcc_body)
  }
  webm_elem(vtrack, 0xE0, 1, video)
  webm_elem(vtrack, 0xEC, 1, [])

  let tracks : Array[Byte] = []
  webm_elem(tracks, 0xAE, 1, vtrack)
  if self.has_audio {
    let audio : Array[Byte] = []
    webm_float_elem(audio, 0xB5, 1, self.sample_rate.to_double())
    webm_uint_elem(
      audio,
      0x9F,
      1,
      self.channels.reinterpret_as_uint().to_uint64(),
    )
    if self.audio_bit_depth > 0 {
      webm_uint_elem(
        audio,
        0x6264,
        2,
        self.audio_bit_depth.reinterpret_as_uint().to_uint64(),
      )
    }
    let atrack : Array[Byte] = []
    webm_uint_elem(atrack, 0xD7, 1, 2UL)
    webm_uint_elem(atrack, 0x73C5, 2, 2UL)
    webm_uint_elem(atrack, 0x83, 1, 2UL)
    webm_string_elem(atrack, 0x22B59C, 3, self.audio_language)
    webm_string_elem(atrack, 0x86, 1, self.audio_codec_id)
    if self.audio_priming > 0 {
      let delay_ns = (
          self.audio_priming.to_int64() * 1000000000L +
          self.sample_rate.to_int64() / 2L
        ) /
        self.sample_rate.to_int64()
      webm_uint_elem(atrack, 0x56AA, 2, delay_ns.reinterpret_as_uint64())
    }
    if self.audio_codec_id == "A_OPUS" {
      @pending_format_encode.webm_opus_seek_preroll(atrack)
    }
    let private = if self.audio_private.length() > 0 {
      self.audio_private
    } else if self.audio_codec_id == "A_AAC" {
      mkv_av_aac_asc(self.sample_rate, self.channels)
    } else {
      b""
    }
    if private.length() > 0 {
      let private_body : Array[Byte] = []
      for b in private {
        private_body.push(b)
      }
      webm_elem(atrack, 0x63A2, 2, private_body)
    }
    webm_elem(atrack, 0xE1, 1, audio)
    webm_elem(atrack, 0xEC, 1, [])
    webm_elem(tracks, 0xAE, 1, atrack)
  }
  if self.cues.length() > 0 {
    let strack : Array[Byte] = []
    webm_uint_elem(strack, 0xD7, 1, 3UL) // TrackNumber
    webm_uint_elem(strack, 0x73C5, 2, 3UL) // TrackUID
    webm_uint_elem(strack, 0x83, 1, 17UL) // TrackType: subtitle
    webm_uint_elem(strack, 0x9C, 1, 0UL) // FlagLacing
    webm_string_elem(strack, 0x22B59C, 3, self.subtitle_language)
    if self.subtitle_forced {
      webm_uint_elem(strack, 0x55AA, 2, 1UL) // FlagForced
    }
    webm_string_elem(strack, 0x86, 1, "S_TEXT/UTF8")
    webm_elem(tracks, 0xAE, 1, strack)
  }
  webm_elem(tracks, 0xEC, 1, [])

  let info_elem : Array[Byte] = []
  webm_elem(info_elem, 0x1549A966, 4, info)
  let tracks_elem : Array[Byte] = []
  webm_elem(tracks_elem, 0x1654AE6B, 4, tracks)
  let mid : Array[Array[Byte]] = []
  if self.chapters.length() > 0 {
    // The helpers return complete level-1 elements.
    mid.push(mkv_chapters_element(self.chapters))
  }
  if self.tags.length() > 0 {
    mid.push(mkv_tags_element(self.tags))
  }
  let (clusters, cue_entries) = self.clusters()
  let (seekhead, cues) = mkv_seekhead_cues_clusters(
    info_elem, tracks_elem, mid, clusters, cue_entries,
  )
  let segment_body : Array[Byte] = []
  for part in [seekhead, info_elem, tracks_elem] {
    for b in part {
      segment_body.push(b)
    }
  }
  for part in mid {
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

///|
/// H.264 + AC-3 A/V Matroska muxer.
pub fn mkv_av_ac3_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  sample_rate : Int32,
  channels : Int32,
) -> Result[MkvAvMuxer, String] {
  mkv_av_muxer_new(
    width,
    height,
    avcc,
    sample_rate,
    channels~,
    audio_codec="A_AC3",
  )
}

///|
/// H.264 + E-AC-3 A/V Matroska muxer.
pub fn mkv_av_eac3_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  sample_rate : Int32,
  channels : Int32,
) -> Result[MkvAvMuxer, String] {
  mkv_av_muxer_new(
    width,
    height,
    avcc,
    sample_rate,
    channels~,
    audio_codec="A_EAC3",
  )
}
