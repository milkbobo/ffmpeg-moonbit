///|
/// MP4 to Matroska stream-copy remux (H.264/HEVC video plus optional AAC,
/// Opus, MP3, AC-3 or E-AC-3 audio). Coded samples, keyframes, video
/// presentation timestamps (B-frames), audio priming and file-level tags and
/// chapters are preserved; the timeline starts at the earliest presentation
/// timestamp and must fit the muxer's single Cluster (16-bit timecodes).

///|
fn mp4_mkv_ms(timestamp : Int64, timescale : UInt32) -> Int64 {
  @libavutil.av_rescale(timestamp, 1000L, timescale.to_int64())
}

///|
fn mp4_mkv_tracks(movie : Mp4Movie) -> Result[(Int32, Int32), String] {
  let mut video = -1
  let mut audio = -1
  for i, track in movie.tracks {
    if track.cenc_scheme != 0U {
      return Err("remux: encrypted MP4 tracks are not supported")
    }
    match track.media_type {
      Mp4MediaType::Video => {
        if video >= 0 {
          return Err("remux: MP4 supports only one video track")
        }
        video = i
      }
      Mp4MediaType::Audio => {
        if audio >= 0 {
          return Err("remux: MP4 supports only one audio track")
        }
        audio = i
      }
      _ => return Err("remux: MP4 subtitle tracks are not supported")
    }
  }
  if video < 0 {
    return Err("remux: MP4 has no supported video track")
  }
  Ok((video, audio))
}

///|
fn mp4_mkv_audio_codec_id(codec : String) -> String {
  match codec {
    "aac" => "A_AAC"
    "opus" => "A_OPUS"
    "mp3" => "A_MPEG/L3"
    "ac3" => "A_AC3"
    "eac3" => "A_EAC3"
    _ => ""
  }
}

///|
/// The earliest presentation timestamp across the video and audio samples,
/// in milliseconds, used to zero the Matroska timeline.
fn mp4_mkv_origin_ms(
  video : Mp4Track,
  video_samples : Array[Mp4Sample],
  audio : Mp4Track?,
  audio_samples : Array[Mp4Sample],
) -> Int64 {
  let mut origin = 0L
  let mut have = false
  for sample in video_samples {
    let ms = mp4_mkv_ms(sample.pts, video.timescale)
    if !have || ms < origin {
      origin = ms
      have = true
    }
  }
  match audio {
    Some(track) =>
      for sample in audio_samples {
        let ms = mp4_mkv_ms(sample.pts, track.timescale)
        if !have || ms < origin {
          origin = ms
          have = true
        }
      }
    None => ()
  }
  origin
}

///|
/// Stream-copy a clear MP4 with one H.264/HEVC video track and optional one
/// AAC, Opus, MP3, AC-3 or E-AC-3 audio track into Matroska.
pub fn av_mp4_to_matroska(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (vi, ai) = match mp4_mkv_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video = movie.tracks[vi]
  let video_codec = {
    let name = mov_codec_name(video.codec, video.codec_id)
    if name == "h264" || name == "hevc" || name == "vp9" || name == "av1" {
      name
    } else {
      ""
    }
  }
  if video_codec == "" {
    return Err(
      "remux: Matroska supports only H.264, HEVC, VP9 and AV1 video",
    )
  }
  if video.timescale == 0U || video.samples.length() == 0 {
    return Err("remux: MP4 video track needs a timescale and samples")
  }
  let avcc = if video_codec == "vp9" {
    b""
  } else {
    match video.extradata {
      Some(v) => v
      None => return Err("remux: MP4 video track has no codec configuration")
    }
  }
  let video_samples = mp4_ts_samples(video)
  if video_samples.length() == 0 {
    return Err("remux: MP4 video track has no samples")
  }
  let audio : Mp4Track? = if ai >= 0 {
    Some(movie.tracks[ai])
  } else {
    None
  }
  let mut audio_codec = ""
  let mut audio_samples : Array[Mp4Sample] = []
  match audio {
    Some(track) => {
      audio_codec = mp4_remux_audio_codec(track)
      if audio_codec == "" {
        return Err(
          "remux: Matroska supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio",
        )
      }
      if track.timescale == 0U || track.samples.length() == 0 {
        return Err("remux: MP4 audio track needs a timescale and samples")
      }
      let rate = track.sample_rate.reinterpret_as_int()
      let channels = track.channels.reinterpret_as_int()
      if rate <= 0 || channels < 1 || channels > 7 {
        return Err("remux: invalid MP4 audio parameters")
      }
      audio_samples = mp4_ts_samples(track)
      if audio_samples.length() == 0 {
        return Err("remux: MP4 audio track has no samples")
      }
    }
    None => ()
  }
  let origin = mp4_mkv_origin_ms(video, video_samples, audio, audio_samples)
  let mux = match audio {
    Some(track) => {
      let audio_private = if audio_codec == "aac" {
        track.extradata.unwrap_or(b"")
      } else if audio_codec == "opus" {
        match track.extradata {
          Some(v) => v
          None => return Err("remux: MP4 Opus track has no OpusHead")
        }
      } else {
        b""
      }
      let priming = track.skip_samples
      let discard_padding = mov_audio_tail_discard(movie, track)
      mkv_av_muxer_new(
        video.width,
        video.height,
        avcc,
        track.sample_rate.reinterpret_as_int(),
        channels=track.channels.reinterpret_as_int(),
        audio_codec=mp4_mkv_audio_codec_id(audio_codec),
        audio_private~,
        audio_priming=priming,
        audio_discard_padding=discard_padding,
        video_codec~,
        video_language=video.language,
        audio_language=track.language,
      )
    }
    None => mkv_video_muxer_new(video.width, video.height, avcc, video_codec~)
  }
  let mux = match mux {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(movie.metadata)
  let chapters : Array[MkvChapter] = []
  for i, chapter in movie.chapters {
    let start_ns = chapter.start_100ns * 100L
    let end_ns = if i + 1 < movie.chapters.length() {
      Some(movie.chapters[i + 1].start_100ns * 100L)
    } else {
      None
    }
    chapters.push(mkv_chapter_new(start_ns, end_ns, chapter.title))
  }
  mux.set_chapters(chapters)
  for sample in video_samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let pts_ms = mp4_mkv_ms(sample.pts, video.timescale) - origin
    let duration_ms = mp4_mkv_ms(sample.duration.to_int64(), video.timescale)
    let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
    if pts_ms < 0L || pts_ms > 32767L || duration_ms > 2147483647L {
      return Err("remux: MP4 video timestamp exceeds the Matroska range")
    }
    if mux.write_video(
      payload,
      pts_ms,
      duration_ms.to_int(),
      keyframe=sample.keyframe,
    )
      is Err(e) {
      return Err(e)
    }
  }
  match audio {
    Some(track) =>
      for sample in audio_samples {
        let payload = match mp4_remux_sample(data, sample) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let pts_ms = mp4_mkv_ms(sample.pts, track.timescale) - origin
        let duration_ms = mp4_mkv_ms(sample.duration.to_int64(), track.timescale)
        let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
        if pts_ms < 0L || pts_ms > 32767L || duration_ms > 2147483647L {
          return Err("remux: MP4 audio timestamp exceeds the Matroska range")
        }
        if mux.write_audio(payload, pts_ms, duration_ms.to_int()) is Err(e) {
          return Err(e)
        }
      }
    None => ()
  }
  Ok(mux.finish())
}
