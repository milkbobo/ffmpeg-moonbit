///|
/// Stream-copy remux of AVI files into Matroska: one H.264 video track
/// with optional one AAC or MP3 audio track, video-only H.264, or audio-only
/// AAC/MP3. Reuses the AVI H.264 avcC/Annex B conversion and AAC/MP3 frame
/// extraction of the AVI-to-MP4 writer; AVI's fixed `strh` frame period
/// becomes millisecond video timestamps.

///|
/// Millisecond `(pts, duration)` of video frame `index` at the AVI stream's
/// fixed frame period (stored in 90 kHz ticks).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn avi_mkv_video_timing(
  duration_ticks : Int32,
  index : Int32,
) -> (Int64, Int32) {
  let pts_ms = @libavutil.av_rescale(
    index.to_int64() * duration_ticks.to_int64(),
    1000L,
    90000L,
  )
  let d = @libavutil.av_rescale(duration_ticks.to_int64(), 1000L, 90000L)
  (pts_ms, if d > 0L { d.to_int() } else { 1 })
}

///|
/// Stream-copy an audio-only AVI AAC/MP3 track into Matroska.
fn avi_mkv_write_audio_only(audio : AviMp4Audio) -> Result[Bytes, String] {
  let rate = audio.sample_rate.to_int64()
  let frames : Array[(Bytes, Int32)] = []
  let mut pos = 0L
  for i, frame in audio.frames {
    frames.push((frame, audio.durations[i]))
  }
  if audio.codec == "aac" {
    let mux = match
      mkv_aac_muxer_new(
        audio.sample_rate,
        channels=audio.channels,
        asc=Some(audio.asc),
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for item in frames {
      let (frame, samples) = item
      let pts_ms = @libavutil.av_rescale(pos, 1000L, rate)
      let d = @libavutil.av_rescale(samples.to_int64(), 1000L, rate)
      let duration_ms = if d > 0L { d.to_int() } else { 1 }
      if mux.write_packet(frame, pts_ms, duration_ms) is Err(e) {
        return Err(e)
      }
      pos += samples.to_int64()
    }
    Ok(mux.finish())
  } else {
    let mux = match mkv_mp3_muxer_new(audio.sample_rate, audio.channels) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for item in frames {
      let (frame, samples) = item
      let pts_ms = @libavutil.av_rescale(pos, 1000L, rate)
      let d = @libavutil.av_rescale(samples.to_int64(), 1000L, rate)
      let duration_ms = if d > 0L { d.to_int() } else { 1 }
      if mux.write_packet(frame, pts_ms, duration_ms) is Err(e) {
        return Err(e)
      }
      pos += samples.to_int64()
    }
    Ok(mux.finish())
  }
}

///|
/// Stream-copy a video-only AVI H.264 track into Matroska.
fn avi_mkv_write_video_only(
  video : AviMp4Video,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  let mux = match
    mkv_video_muxer_new(video.width, video.height, video.avcc, video_codec="h264") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(tags)
  for i, sample in video.samples {
    let (pts_ms, duration_ms) = avi_mkv_video_timing(video.duration, i)
    if mux.write_video(
      sample,
      pts_ms,
      duration_ms,
      keyframe=video.keyframes[i],
    )
      is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an AVI H.264 video track plus AAC/MP3 audio track into
/// Matroska.
fn avi_mkv_write_av(
  video : AviMp4Video,
  audio : AviMp4Audio,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  let audio_codec_id = if audio.codec == "aac" { "A_AAC" } else { "A_MPEG/L3" }
  let audio_private : Bytes = if audio.codec == "aac" {
    audio.asc
  } else {
    b""
  }
  let mux = match
    mkv_av_muxer_new(
      video.width,
      video.height,
      video.avcc,
      audio.sample_rate,
      channels=audio.channels,
      audio_codec=audio_codec_id,
      audio_private~,
      video_codec="h264",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(tags)
  for i, sample in video.samples {
    let (pts_ms, duration_ms) = avi_mkv_video_timing(video.duration, i)
    if mux.write_video(
      sample,
      pts_ms,
      duration_ms,
      keyframe=video.keyframes[i],
    )
      is Err(e) {
      return Err(e)
    }
  }
  let rate = audio.sample_rate.to_int64()
  let mut pos = 0L
  for i, frame in audio.frames {
    let pts_ms = @libavutil.av_rescale(pos, 1000L, rate)
    let d = @libavutil.av_rescale(audio.durations[i].to_int64(), 1000L, rate)
    let duration_ms = if d > 0L { d.to_int() } else { 1 }
    if mux.write_audio(frame, pts_ms, duration_ms) is Err(e) {
      return Err(e)
    }
    pos += audio.durations[i].to_int64()
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an AVI file (H.264 video with optional AAC/MP3 audio,
/// video-only H.264, or audio-only AAC/MP3) into Matroska.
pub fn av_avi_to_matroska(data : Bytes) -> Result[Bytes, String] {
  let demux = match av_avi_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for track in demux.tracks {
    match track.stream_type {
      Video =>
        if vi >= 0 {
          return Err("remux: AVI supports only one video track")
        } else {
          vi = track.index
        }
      Audio =>
        if ai >= 0 {
          return Err("remux: AVI supports only one audio track")
        } else {
          ai = track.index
        }
      _ => return Err("remux: AVI supports only video and audio tracks")
    }
  }
  if vi < 0 && ai < 0 {
    return Err("remux: AVI has no video or audio track")
  }
  let video : AviMp4Video? = if vi >= 0 {
    let track = demux.tracks[vi]
    match track.codec {
      "h264" => ()
      other =>
        return Err(
          "remux: Matroska supports only H.264 video from AVI, found \{other}",
        )
    }
    Some(
      match avi_mp4_video(demux, data, vi) {
        Ok(v) => v
        Err(e) => return Err(e)
      },
    )
  } else {
    None
  }
  let audio : AviMp4Audio? = if ai >= 0 {
    let track = demux.tracks[ai]
    match track.codec {
      "aac" | "mp3" => ()
      other =>
        return Err(
          "remux: Matroska supports only AAC and MP3 audio from AVI, found \{other}",
        )
    }
    Some(
      match avi_mp4_audio(demux, data, ai) {
        Ok(v) => v
        Err(e) => return Err(e)
      },
    )
  } else {
    None
  }
  match (video, audio) {
    (Some(v), None) => avi_mkv_write_video_only(v, demux.tags)
    (None, Some(a)) => avi_mkv_write_audio_only(a)
    (Some(v), Some(a)) => avi_mkv_write_av(v, a, demux.tags)
    (None, None) => Err("remux: AVI has no video or audio track")
  }
}
