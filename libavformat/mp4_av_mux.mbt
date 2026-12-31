///|
/// Minimal H.264/HEVC + AAC MP4 writer with two tracks and an optional
/// mov-text (`tx3g`) subtitle track sharing one `mdat`. Video, audio and subtitle
/// samples occupy separate chunks; each track has its own sample table and
/// chunk offset.  Non-fragmented `moov` layout only.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2003 Thomas Raivio
/// Copyright (c) 2004 Gildas Bazin <gbazin at videolan dot org>
/// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>

///|
pub struct Mp4AvMuxer {
  width : Int32
  height : Int32
  avcc : Bytes
  /// "h264" (avc1), "hevc" (hvc1), "av1" (av01), "vp9" (vp09) or "mjpeg"
  /// (mp4v, complete JPEGs).
  video_codec : String
  video_packets : Array[Bytes]
  video_durations : Array[Int32]
  video_keyframes : Array[Bool]
  /// Presentation offsets (PTS - DTS) per video sample.
  video_cts : Array[Int32]
  sample_rate : Int32
  channels : Int32
  /// Audio codec: "aac", "mp3", "opus", "ac3" or "eac3".
  audio_codec : String
  /// Encoder delay/pre-skip in media samples, expressed as an audio `elst`.
  aac_priming : Int32
  /// Trailing audio samples trimmed by the `elst` edit duration.
  audio_discard_padding : Int32
  /// Explicit audio sample entry (AC-3/E-AC-3); AAC builds its own `esds`.
  audio_entry : Array[Byte]?
  /// Packed `mdhd` language codes for the video and audio tracks.
  video_language : Int32
  audio_language : Int32
  audio_packets : Array[Bytes]
  audio_durations : Array[Int32]
  cues : Array[Mp4SubtitleCue]
  tags : Array[(String, String)]
  chapters : Array[Mp4Chapter]
}

///|
pub fn mp4_av_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  sample_rate : Int32,
  channels : Int32,
  /// Leading AAC/Opus/AC-3/E-AC-3 samples to skip via `edts`/`elst`
  /// (also dOps pre-skip).
  aac_priming~ : Int32 = 0,
  /// Trailing audio samples trimmed by the edit-list duration.
  audio_discard_padding~ : Int32 = 0,
  /// Explicit audio sample entry (e.g. `mp4_ac3_entry`); built from
  /// `audio_codec` when None.
  audio_entry~ : Array[Byte]? = None,
  /// Preserve the source AAC AudioSpecificConfig when copying compressed packets.
  aac_config~ : Bytes? = None,
  /// Audio codec: "aac", "mp3", "opus", "ac3" or "eac3". AC-3/E-AC-3
  /// require an explicit `audio_entry` built from the first coded frame.
  audio_codec~ : String = "aac",
  /// Video sample entry: "h264", "hevc", "av1", "vp9", "mpeg2video",
  /// "mpeg1video" or "mjpeg" (`avcc` is unused).
  video_codec~ : String = "h264",
  /// ISO 639-2/T language codes for the `mdhd` boxes (unknown → "und").
  video_language~ : String = "und",
  audio_language~ : String = "und",
) -> Result[Mp4AvMuxer, String] {
  let known_video = video_codec == "h264" ||
    video_codec == "hevc" ||
    video_codec == "av1" ||
    video_codec == "vp9" ||
    video_codec == "mjpeg" ||
    video_codec == "mpeg2video" ||
    video_codec == "mpeg1video"
  let known_audio = audio_codec == "aac" ||
    audio_codec == "opus" ||
    audio_codec == "mp3" ||
    audio_codec == "ac3" ||
    audio_codec == "eac3"
  if audio_codec == "opus" && channels > 2 {
    return Err("EINVAL: MP4 Opus supports 1 or 2 channels")
  }
  if aac_config is Some(config) &&
    (
      audio_codec != "aac" ||
      audio_entry is Some(_) ||
      config.length() < 2 ||
      config.length() > 64
    ) {
    return Err("EINVAL: invalid AAC AudioSpecificConfig")
  }
  // avcC needs at least 7 bytes; hvcC/av1C/vpcC can be shorter; MJPEG and
  // MPEG-1/2 Video have none (the sequence header is in-band, as FFmpeg's
  // mov muxer writes it).
  let min_config = if video_codec == "h264" {
    7
  } else if video_codec == "mjpeg" ||
    video_codec == "mpeg2video" ||
    video_codec == "mpeg1video" {
    0
  } else {
    4
  }
  if width <= 0 ||
    height <= 0 ||
    !known_video ||
    !known_audio ||
    avcc.length() < min_config ||
    sample_rate <= 0 ||
    channels < 1 ||
    channels > 7 ||
    aac_priming < 0 ||
    audio_discard_padding < 0 {
    return Err("EINVAL: invalid MP4 A/V parameters")
  }
  match audio_entry {
    None =>
      if audio_codec == "ac3" || audio_codec == "eac3" {
        return Err("EINVAL: invalid MP4 A/V parameters")
      } else if audio_codec == "aac" {
        let mut rate_ok = false
        for rate in mp4_mux_rates() {
          if rate == sample_rate {
            rate_ok = true
          }
        }
        if !rate_ok {
          return Err("EINVAL: unsupported AAC sample rate")
        }
      }
    Some(entry) =>
      if entry.length() == 0 {
        return Err("EINVAL: invalid MP4 audio entry")
      }
  }
  Ok({
    width,
    height,
    avcc,
    video_codec,
    audio_codec,
    aac_priming,
    audio_discard_padding,
    audio_entry: match aac_config {
      Some(config) => Some(mp4_av_aac_entry(sample_rate, channels, config~))
      None => audio_entry
    },
    video_language: mp4_language_code(video_language),
    audio_language: mp4_language_code(audio_language),
    video_packets: [],
    video_durations: [],
    video_keyframes: [],
    video_cts: [],
    sample_rate,
    channels,
    audio_packets: [],
    audio_durations: [],
    cues: [],
    tags: [],
    chapters: [],
  })
}

///|
pub fn Mp4AvMuxer::write_video(
  self : Mp4AvMuxer,
  packet : Bytes,
  duration~ : Int32 = 3000,
  keyframe~ : Bool = false,
  cts~ : Int32 = 0,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration <= 0 {
    return Err("EINVAL: invalid MP4 video packet")
  }
  self.video_packets.push(packet)
  self.video_durations.push(duration)
  self.video_keyframes.push(keyframe)
  self.video_cts.push(cts)
  Ok(())
}

///|
pub fn Mp4AvMuxer::write_audio(
  self : Mp4AvMuxer,
  packet : Bytes,
  duration~ : Int32 = 1024,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration <= 0 {
    return Err("EINVAL: invalid MP4 audio packet")
  }
  self.audio_packets.push(packet)
  self.audio_durations.push(duration)
  Ok(())
}

///|
/// `esds` in the layout `movenc` uses for MP4 (four-byte descriptor lengths,
/// the track id as ES_ID).  The average bit rate is the one value that can be
/// derived from the samples; FFmpeg's maximum rate and buffer size come from
/// encoder side data and are written as the average rate and 0 (the rate is
/// capped at 2^31 - 1, the limit of the port's byte helpers).
fn mp4_av_esds(
  track_id : Int32,
  object_type : Int32,
  stream_type : Int32,
  avg_bit_rate : Int64,
) -> Array[Byte] {
  let avg = if avg_bit_rate > 0x7FFFFFFFL { 0x7FFFFFFFL } else { avg_bit_rate }
  let avg32 = avg.to_int().reinterpret_as_uint()
  let body : Array[Byte] = []
  mp4_u32(body, 0U)
  body.push(b'\x03') // ES_Descriptor, length 27
  body.push(b'\x80')
  body.push(b'\x80')
  body.push(b'\x80')
  body.push(b'\x1B')
  mp4_u16(body, track_id)
  body.push(b'\x00')
  body.push(b'\x04') // DecoderConfigDescriptor, length 13
  body.push(b'\x80')
  body.push(b'\x80')
  body.push(b'\x80')
  body.push(b'\x0D')
  body.push(object_type.to_byte())
  body.push(stream_type.to_byte())
  for _ in 0..<3 {
    body.push(b'\x00') // bufferSizeDB
  }
  mp4_u32(body, avg32) // maxBitrate
  mp4_u32(body, avg32) // avgBitrate
  body.push(b'\x06') // SLConfigDescriptor, length 1
  body.push(b'\x80')
  body.push(b'\x80')
  body.push(b'\x80')
  body.push(b'\x01')
  body.push(b'\x02')
  mp4_box("esds", body)
}

///|
/// Total sample bytes * 8 * timescale / media duration.
fn mp4_av_avg_bit_rate(
  packets : Array[Bytes],
  timescale : Int32,
  duration : Int32,
) -> Int64 {
  let mut total = 0L
  for p in packets {
    total = total + p.length().to_int64()
  }
  if duration <= 0 {
    0L
  } else {
    total * 8L * timescale.to_int64() / duration.to_int64()
  }
}

///|
/// MPEG-4 Visual sample entry (`mp4v` + `esds`) for an MJPEG track.
fn mp4_av_mjpeg_entry(
  width : Int32,
  height : Int32,
  avg_bit_rate : Int64,
) -> Array[Byte] {
  mp4_av_mp4v_entry(width, height, avg_bit_rate, 0x6C)
}

///|
/// `mp4v` sample entry with an `esds` whose objectTypeIndication is
/// `object_type` (0x61 MPEG-2 Main Profile, 0x6A MPEG-1 Video, 0x6C MJPEG).
/// The samples carry the coded pictures directly.
fn mp4_av_mp4v_entry(
  width : Int32,
  height : Int32,
  avg_bit_rate : Int64,
  object_type : Int32,
) -> Array[Byte] {
  let body : Array[Byte] = []
  for _ in 0..<6 {
    body.push(b'\x00')
  }
  mp4_u16(body, 1) // data reference index
  for _ in 0..<16 {
    body.push(b'\x00') // pre_defined, reserved, pre_defined x3
  }
  mp4_u16(body, width)
  mp4_u16(body, height)
  mp4_u32(body, 0x00480000U) // 72 dpi
  mp4_u32(body, 0x00480000U)
  mp4_u32(body, 0U)
  mp4_u16(body, 1) // frame count
  for _ in 0..<32 {
    body.push(b'\x00') // compressorname
  }
  mp4_u16(body, 0x0018) // depth
  mp4_u16(body, 0xFFFF) // pre_defined = -1
  body.append(mp4_av_esds(1, object_type, 0x11, avg_bit_rate))
  mp4_box("mp4v", body)
}

///|
/// MPEG-4 Audio sample entry (`mp4a` + `esds`) for an MP3 track: object type
/// 0x6B (ISO/IEC 11172-3) above 24 kHz, 0x69 (14496-3) otherwise.
fn mp4_av_mp3_entry(
  rate : Int32,
  channels : Int32,
  avg_bit_rate : Int64,
) -> Array[Byte] {
  let body : Array[Byte] = []
  for _ in 0..<6 {
    body.push(b'\x00')
  }
  mp4_u16(body, 1) // data reference index
  mp4_u16(body, 0) // version
  mp4_u16(body, 0) // revision level
  mp4_u32(body, 0U)
  mp4_u16(body, channels)
  mp4_u16(body, 16)
  mp4_u16(body, 0) // compression id
  mp4_u16(body, 0) // packet size
  mp4_u32(body, (rate << 16).reinterpret_as_uint())
  body.append(
    mp4_av_esds(2, if rate > 24000 { 0x6B } else { 0x69 }, 0x15, avg_bit_rate),
  )
  mp4_box("mp4a", body)
}

///|
fn mp4_av_stbl(
  entry : Array[Byte],
  packets : Array[Bytes],
  durations : Array[Int32],
  keyframes : Array[Bool],
  cts : Array[Int32],
  chunk_offset : Int32,
) -> Array[Byte] {
  let stsd_body : Array[Byte] = []
  mp4_u32(stsd_body, 1U)
  stsd_body.append(entry)
  let stsd = mp4_full_box("stsd", 0, 0, stsd_body)
  let runs : Array[(Int32, Int32)] = []
  for d in durations {
    if runs.length() > 0 && runs[runs.length() - 1].1 == d {
      runs[runs.length() - 1] = (runs[runs.length() - 1].0 + 1, d)
    } else {
      runs.push((1, d))
    }
  }
  let stts_body : Array[Byte] = []
  mp4_u32(stts_body, runs.length().reinterpret_as_uint())
  for run in runs {
    mp4_u32(stts_body, run.0.reinterpret_as_uint())
    mp4_u32(stts_body, run.1.reinterpret_as_uint())
  }
  let parts : Array[Array[Byte]] = [stsd, mp4_full_box("stts", 0, 0, stts_body)]
  match mp4_ctts_box(cts) {
    Some(box) => parts.push(box)
    None => ()
  }
  let sync : Array[Int32] = []
  for i in 0..<keyframes.length() {
    if keyframes[i] {
      sync.push(i + 1)
    }
  }
  if sync.length() > 0 {
    let body : Array[Byte] = []
    mp4_u32(body, sync.length().reinterpret_as_uint())
    for n in sync {
      mp4_u32(body, n.reinterpret_as_uint())
    }
    parts.push(mp4_full_box("stss", 0, 0, body))
  }
  let count = packets.length()
  let stsc_body : Array[Byte] = []
  mp4_u32(stsc_body, if count > 0 { 1U } else { 0U })
  if count > 0 {
    mp4_u32(stsc_body, 1U)
    mp4_u32(stsc_body, count.reinterpret_as_uint())
    mp4_u32(stsc_body, 1U)
  }
  parts.push(mp4_full_box("stsc", 0, 0, stsc_body))
  let stsz_body : Array[Byte] = []
  mp4_u32(stsz_body, 0U)
  mp4_u32(stsz_body, count.reinterpret_as_uint())
  for p in packets {
    mp4_u32(stsz_body, p.length().reinterpret_as_uint())
  }
  parts.push(mp4_full_box("stsz", 0, 0, stsz_body))
  let stco_body : Array[Byte] = []
  mp4_u32(stco_body, if count > 0 { 1U } else { 0U })
  if count > 0 {
    mp4_u32(stco_body, chunk_offset.reinterpret_as_uint())
  }
  parts.push(mp4_full_box("stco", 0, 0, stco_body))
  mp4_box("stbl", mp4_cat(parts))
}

///|
fn mp4_av_trak(
  track_id : Int32,
  volume : Int32,
  width : Int32,
  height : Int32,
  media_timescale : Int32,
  media_duration : Int32,
  movie_duration : Int32,
  handler : String,
  language : Int32,
  media_header : Array[Byte],
  entry : Array[Byte],
  edts : Array[Byte],
  packets : Array[Bytes],
  durations : Array[Int32],
  keyframes : Array[Bool],
  cts : Array[Int32],
  chunk_offset : Int32,
) -> Array[Byte] {
  let tkhd_body : Array[Byte] = []
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, track_id.reinterpret_as_uint())
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, movie_duration.reinterpret_as_uint())
  for _ in 0..<2 {
    mp4_u32(tkhd_body, 0U)
  }
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, volume)
  mp4_u16(tkhd_body, 0)
  mp4_matrix(tkhd_body)
  mp4_u32(tkhd_body, (width << 16).reinterpret_as_uint())
  mp4_u32(tkhd_body, (height << 16).reinterpret_as_uint())
  let tkhd = mp4_full_box("tkhd", 0, 7, tkhd_body)

  let mdhd_body : Array[Byte] = []
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, media_timescale.reinterpret_as_uint())
  mp4_u32(mdhd_body, media_duration.reinterpret_as_uint())
  mp4_u16(mdhd_body, language)
  mp4_u16(mdhd_body, 0)
  let mdhd = mp4_full_box("mdhd", 0, 0, mdhd_body)

  let hdlr_body : Array[Byte] = []
  mp4_u32(hdlr_body, 0U)
  mp4_tag(hdlr_body, handler)
  for _ in 0..<3 {
    mp4_u32(hdlr_body, 0U)
  }
  mp4_tag(
    hdlr_body,
    if handler == "vide" {
      "VideoHandler"
    } else if handler == "soun" {
      "SoundHandler"
    } else {
      "SubtitleHandler"
    },
  )
  hdlr_body.push(b'\x00')
  let hdlr = mp4_full_box("hdlr", 0, 0, hdlr_body)

  let url_body : Array[Byte] = []
  mp4_u32(url_body, 1U)
  let url = mp4_box("url ", url_body)
  let dref_body : Array[Byte] = []
  mp4_u32(dref_body, 1U)
  dref_body.append(url)
  let dinf = mp4_box("dinf", mp4_full_box("dref", 0, 0, dref_body))
  let stbl = mp4_av_stbl(
    entry, packets, durations, keyframes, cts, chunk_offset,
  )
  let minf = mp4_box("minf", mp4_cat([media_header, dinf, stbl]))
  let mdia = mp4_box("mdia", mp4_cat([mdhd, hdlr, minf]))
  mp4_box("trak", mp4_cat([tkhd, edts, mdia]))
}

///|
/// Set the file-level iTunes tags (`udta/meta/ilst`).
pub fn Mp4AvMuxer::set_tags(
  self : Mp4AvMuxer,
  tags : Array[(String, String)],
) -> Unit {
  self.tags.clear()
  for pair in tags {
    self.tags.push(pair)
  }
}

///|
/// Set the file-level `chpl` chapters.
pub fn Mp4AvMuxer::set_chapters(
  self : Mp4AvMuxer,
  chapters : Array[Mp4Chapter],
) -> Unit {
  self.chapters.clear()
  for chapter in chapters {
    self.chapters.push(chapter)
  }
}

///|
/// Add a mov-text cue; the subtitle track is written only when at least one
/// cue exists. Cues must not overlap (MP4 sample timing is duration-based).
pub fn Mp4AvMuxer::write_subtitle(
  self : Mp4AvMuxer,
  start_ms : Int64,
  end_ms : Int64,
  text : String,
) -> Result[Unit, String] {
  if start_ms < 0L || end_ms < start_ms || text == "" {
    return Err("EINVAL: invalid subtitle cue")
  }
  if utf8_from_string(text).length() > 65535 {
    return Err("EINVAL: subtitle cue text exceeds 65535 bytes")
  }
  if self.cues.length() > 0 &&
    start_ms < self.cues[self.cues.length() - 1].end_ms {
    return Err("EINVAL: overlapping subtitle cues")
  }
  self.cues.push(({ start_ms, end_ms, text, } : Mp4SubtitleCue))
  Ok(())
}

///|
pub fn Mp4AvMuxer::finish(self : Mp4AvMuxer) -> Bytes {
  let ftyp_body : Array[Byte] = []
  mp4_tag(ftyp_body, "isom")
  mp4_u32(ftyp_body, 0x200U)
  let video_brand = if self.video_codec == "h264" {
    "avc1"
  } else if self.video_codec == "hevc" {
    "hvc1"
  } else if self.video_codec == "av1" {
    "av01"
  } else if self.video_codec == "vp9" {
    "vp09"
  } else {
    "mp4v"
  }
  for brand in ["isom", "iso2", video_brand, "mp41"] {
    mp4_tag(ftyp_body, brand)
  }
  let ftyp = mp4_box("ftyp", ftyp_body)
  let vdata : Array[Byte] = []
  for p in self.video_packets {
    for b in p {
      vdata.push(b)
    }
  }
  let adata : Array[Byte] = []
  for p in self.audio_packets {
    for b in p {
      adata.push(b)
    }
  }
  let has_subs = self.cues.length() > 0
  let (sub_samples, sub_us) = if has_subs {
    mp4_subtitle_samples(self.cues)
  } else {
    ([], [])
  }
  let sdata : Array[Byte] = []
  for p in sub_samples {
    for b in p {
      sdata.push(b)
    }
  }
  let mdat_body : Array[Byte] = []
  mdat_body.append(vdata)
  mdat_body.append(adata)
  mdat_body.append(sdata)
  let mdat = mp4_box("mdat", mdat_body)
  let video_offset = ftyp.length() + 8
  let audio_offset = video_offset + vdata.length()
  let sub_offset = audio_offset + adata.length()

  let mut vdur = 0
  for d in self.video_durations {
    vdur = vdur + d
  }
  // First displayed frame: trims the B-frame reorder delay with an edit
  // list so the video presentation starts at 0 like the decoded source.
  let mut vfirst_pts = 0L
  let mut dts_acc = 0L
  for i in 0..<self.video_durations.length() {
    let c = if i < self.video_cts.length() {
      self.video_cts[i].to_int64()
    } else {
      0L
    }
    let pts = dts_acc + c
    if i == 0 || pts < vfirst_pts {
      vfirst_pts = pts
    }
    dts_acc = dts_acc + self.video_durations[i].to_int64()
  }
  if vfirst_pts < 0L {
    vfirst_pts = 0L
  }
  let mut adur = 0
  for d in self.audio_durations {
    adur = adur + d
  }
  let aprim = if self.aac_priming < adur { self.aac_priming } else { adur }
  let a_left = adur - aprim
  let atrim = if self.audio_discard_padding < a_left {
    self.audio_discard_padding
  } else {
    a_left
  }
  let a_display = a_left - atrim
  let vms = vdur.to_int64() * 1000L / 90000L
  let ams = a_display.to_int64() * 1000L / self.sample_rate.to_int64()
  let mut sub_ms = 0L
  let sub_durations : Array[Int32] = []
  for d in sub_us {
    // Cue millisecond grid: the microsecond durations divide exactly.
    sub_ms = sub_ms + d / 1000L
    sub_durations.push((d / 1000L).to_int())
  }
  let mut movie_ms = if vms > ams { vms } else { ams }
  if sub_ms > movie_ms {
    movie_ms = sub_ms
  }
  let movie_ms = movie_ms.to_int()
  // Trim the B-frame reorder delay while keeping the full presentation
  // length, matching the edit list FFmpeg writes for such sources.
  let vedts : Array[Byte] = if vfirst_pts > 0L && vfirst_pts < vdur.to_int64() {
    mp4_edit_list_at(vfirst_pts.to_int(), movie_ms)
  } else {
    []
  }
  let aedts : Array[Byte] = if aprim > 0 || atrim > 0 {
    mp4_edit_list(aprim, adur - atrim, 1000, self.sample_rate)
  } else {
    []
  }
  let mvhd_body : Array[Byte] = []
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, 1000U)
  mp4_u32(mvhd_body, movie_ms.reinterpret_as_uint())
  mp4_u32(mvhd_body, 0x00010000U)
  mp4_u16(mvhd_body, 0x0100)
  mp4_u16(mvhd_body, 0)
  for _ in 0..<2 {
    mp4_u32(mvhd_body, 0U)
  }
  mp4_matrix(mvhd_body)
  for _ in 0..<6 {
    mp4_u32(mvhd_body, 0U)
  }
  mp4_u32(mvhd_body, if has_subs { 4U } else { 3U })
  let mvhd = mp4_full_box("mvhd", 0, 0, mvhd_body)

  let ventry = match self.video_codec {
    "hevc" => mp4_hevc_entry(self.width, self.height, self.avcc)
    "av1" => mp4_av1_entry(self.width, self.height, self.avcc)
    "vp9" => mp4_vp9_entry(self.width, self.height, self.avcc)
    "mjpeg" =>
      mp4_av_mjpeg_entry(
        self.width,
        self.height,
        mp4_av_avg_bit_rate(self.video_packets, 90000, vdur),
      )
    "mpeg2video" | "mpeg1video" =>
      mp4_av_mp4v_entry(
        self.width,
        self.height,
        mp4_av_avg_bit_rate(self.video_packets, 90000, vdur),
        if self.video_codec == "mpeg1video" { 0x6A } else { 0x61 },
      )
    _ => {
      let h264 = mp4_h264_muxer_new(
        self.width,
        self.height,
        self.avcc,
        timescale=90000,
      ).unwrap()
      h264.video_entry()
    }
  }
  let vmhd_body : Array[Byte] = []
  mp4_u16(vmhd_body, 0)
  for _ in 0..<3 {
    mp4_u16(vmhd_body, 0)
  }
  let vmhd = mp4_full_box("vmhd", 0, 1, vmhd_body)
  let vtrack = mp4_av_trak(
    1,
    0,
    self.width,
    self.height,
    90000,
    vdur,
    vms.to_int(),
    "vide",
    self.video_language,
    vmhd,
    ventry,
    vedts,
    self.video_packets,
    self.video_durations,
    self.video_keyframes,
    self.video_cts,
    video_offset,
  )

  let aentry = match self.audio_entry {
    Some(entry) => entry
    None =>
      if self.audio_codec == "opus" {
        mp4_opus_entry(self.channels, self.aac_priming, self.sample_rate)
      } else if self.audio_codec == "mp3" {
        mp4_av_mp3_entry(
          self.sample_rate,
          self.channels,
          mp4_av_avg_bit_rate(self.audio_packets, self.sample_rate, adur),
        )
      } else {
        mp4_av_aac_entry(self.sample_rate, self.channels)
      }
  }
  let smhd_body : Array[Byte] = []
  mp4_u16(smhd_body, 0)
  mp4_u16(smhd_body, 0)
  let smhd = mp4_full_box("smhd", 0, 0, smhd_body)
  let empty_keys : Array[Bool] = []
  for _ in 0..<self.audio_packets.length() {
    empty_keys.push(false)
  }
  let atrack = mp4_av_trak(
    2,
    0x0100,
    0,
    0,
    self.sample_rate,
    adur,
    ams.to_int(),
    "soun",
    self.audio_language,
    smhd,
    aentry,
    aedts,
    self.audio_packets,
    self.audio_durations,
    empty_keys,
    [],
    audio_offset,
  )
  let nmhd = mp4_full_box("nmhd", 0, 0, [])
  let empty_sub_keys : Array[Bool] = []
  for _ in 0..<sub_samples.length() {
    empty_sub_keys.push(false)
  }
  let strack = if has_subs {
    mp4_av_trak(
      3,
      0,
      0,
      0,
      1000,
      sub_ms.to_int(),
      sub_ms.to_int(),
      "sbtl",
      0x55C4,
      nmhd,
      mp4_tx3g_sample_entry(),
      [],
      sub_samples,
      sub_durations,
      empty_sub_keys,
      [],
      sub_offset,
    )
  } else {
    []
  }
  let udta = if self.tags.length() > 0 || self.chapters.length() > 0 {
    mp4_udta_box(self.tags, self.chapters)
  } else {
    []
  }
  let children = if has_subs {
    mp4_cat([mvhd, vtrack, atrack, strack, udta])
  } else {
    mp4_cat([mvhd, vtrack, atrack, udta])
  }
  let moov = mp4_box("moov", children)
  Bytes::from_array(mp4_cat([ftyp, mdat, moov]))
}

///|
/// H.264 + AC-3 A/V MP4 muxer.  `first_audio_frame` supplies the `dac3`
/// fields and the audio sample rate/channel count.
pub fn mp4_av_ac3_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  first_audio_frame : Bytes,
) -> Result[Mp4AvMuxer, String] {
  let hdr = match @libavcodec.ac3_parse_header(first_audio_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id > 10 {
    return Err("EINVAL: E-AC-3 frame in an AC-3 muxer")
  }
  mp4_av_muxer_new(
    width,
    height,
    avcc,
    hdr.sample_rate,
    hdr.channels,
    audio_entry=Some(mp4_ac3_entry(hdr)),
  )
}

///|
/// H.264 + E-AC-3 A/V MP4 muxer.
pub fn mp4_av_eac3_muxer_new(
  width : Int32,
  height : Int32,
  avcc : Bytes,
  first_audio_frame : Bytes,
) -> Result[Mp4AvMuxer, String] {
  let hdr = match @libavcodec.ac3_parse_header(first_audio_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
    return Err("EINVAL: frame is not an independent E-AC-3 frame")
  }
  mp4_av_muxer_new(
    width,
    height,
    avcc,
    hdr.sample_rate,
    hdr.channels,
    audio_entry=Some(mp4_eac3_entry(hdr)),
  )
}

///|
/// Video-only MP4 carrying one MPEG-2 (`video_codec` "mpeg2video", esds
/// objectTypeIndication 0x61) or MPEG-1 ("mpeg1video", 0x6A) track. Samples
/// are complete coded pictures in decode order; the first sample starts with
/// the sequence header, as FFmpeg's mov muxer writes it.
pub fn mp4_mpeg_video_document(
  video_codec : String,
  width : Int32,
  height : Int32,
  packets : Array[Bytes],
  durations : Array[Int32],
  keyframes : Array[Bool],
  cts : Array[Int32],
  language : Int32,
) -> Bytes {
  let mut vdur = 0
  for d in durations {
    vdur = vdur + d
  }
  let object_type = if video_codec == "mpeg1video" { 0x6A } else { 0x61 }
  let entry = mp4_av_mp4v_entry(
    width,
    height,
    mp4_av_avg_bit_rate(packets, 90000, vdur),
    object_type,
  )
  mp4_video_document(
    width,
    height,
    90000,
    entry,
    packets,
    durations,
    keyframes,
    cts,
    language,
    brands=["isom", "iso2", "mp4v", "mp41"],
  )
}
