///|
/// Stream-copy remux of AVI files into FLV: one H.264 video track with
/// optional one mono/stereo AAC or MP3 audio track, video-only H.264, or
/// audio-only AAC/MP3. Reuses the AVI H.264 avcC/Annex B conversion and
/// AAC/MP3 frame extraction of the AVI-to-MP4 writer. FLV has no edit list,
/// so AVI's fixed frame rate becomes sequential timestamps and AAC priming
/// stays in the copied samples.

///|
/// Stream-copy an audio-only AVI AAC/MP3 track into FLV.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn avi_flv_write_audio_only(audio : AviMp4Audio) -> Result[Bytes, String] {
  if audio.sample_rate <= 0 || audio.channels < 1 || audio.channels > 2 {
    return Err("remux: FLV audio supports only mono or stereo audio")
  }
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  let rate = audio.sample_rate.to_int64()
  let mut pos = 0L
  for i, frame in audio.frames {
    let pts_ms = @libavutil.av_rescale(pos, 1000L, rate)
    let d = @libavutil.av_rescale(audio.durations[i].to_int64(), 1000L, rate)
    if d > 2147483647L {
      return Err("remux: AVI audio timestamp exceeds the FLV range")
    }
    let duration_ms = if d > 0L { d.to_int() } else { 1 }
    if pts_ms < 0L || pts_ms > 0x7fffffffL {
      return Err("remux: AVI audio timestamp exceeds the FLV range")
    }
    events.push({
      time_ms: pts_ms,
      pts_ms,
      duration_ms,
      keyframe: true,
      data: frame,
      is_video: false,
      order,
    })
    order += 1
    pos += audio.durations[i].to_int64()
  }
  let aac_asc = if audio.codec == "aac" { audio.asc } else { b"" }
  flv_remux_finish_audio_only(
    audio.sample_rate,
    audio.channels,
    aac_asc,
    audio.codec,
    events,
    opus_head=b"",
  )
}

///|
/// Stream-copy an AVI H.264 video track with optional AAC/MP3 audio into
/// FLV.
fn avi_flv_write_video(
  video : AviMp4Video,
  audio : AviMp4Audio?,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  let events : Array[FlvRemuxEvent] = []
  let mut order = 0
  for i, sample in video.samples {
    let (pts_ms, duration_ms) = avi_mkv_video_timing(video.duration, i)
    if pts_ms < 0L || pts_ms > 0x7fffffffL {
      return Err("remux: AVI video timestamp exceeds the FLV range")
    }
    events.push({
      time_ms: pts_ms,
      pts_ms,
      duration_ms,
      keyframe: video.keyframes[i],
      data: sample,
      is_video: true,
      order,
    })
    order += 1
  }
  let mut sample_rate = 0
  let mut channels = 0
  let mut aac_asc : Bytes = b""
  let mut audio_codec = "aac"
  match audio {
    Some(a) => {
      if a.sample_rate <= 0 || a.channels < 1 || a.channels > 2 {
        return Err("remux: FLV audio supports only mono or stereo audio")
      }
      sample_rate = a.sample_rate
      channels = a.channels
      audio_codec = a.codec
      if a.codec == "aac" {
        aac_asc = a.asc
      }
      let rate = a.sample_rate.to_int64()
      let mut pos = 0L
      for i, frame in a.frames {
        let pts_ms = @libavutil.av_rescale(pos, 1000L, rate)
        let d = @libavutil.av_rescale(a.durations[i].to_int64(), 1000L, rate)
        if d > 2147483647L {
          return Err("remux: AVI audio timestamp exceeds the FLV range")
        }
        let duration_ms = if d > 0L { d.to_int() } else { 1 }
        if pts_ms < 0L || pts_ms > 0x7fffffffL {
          return Err("remux: AVI audio timestamp exceeds the FLV range")
        }
        events.push({
          time_ms: pts_ms,
          pts_ms,
          duration_ms,
          keyframe: true,
          data: frame,
          is_video: false,
          order,
        })
        order += 1
        pos += a.durations[i].to_int64()
      }
    }
    None => ()
  }
  let fps = 90000.0 / video.duration.to_double()
  let q = @libavutil.av_d2q(fps, 1000)
  let (fps_num, fps_den) = if q.num > 0 && q.den > 0 {
    (q.num, q.den)
  } else {
    (0, 1)
  }
  flv_remux_finish(
    video.width,
    video.height,
    video.avcc,
    "h264",
    fps_num,
    fps_den,
    sample_rate,
    channels,
    aac_asc,
    audio_codec,
    tags.map(pair => (pair.0.to_lower(), pair.1)),
    events,
  )
}

///|
/// Stream-copy an AVI file (H.264 video with optional mono/stereo AAC/MP3
/// audio, video-only H.264, or audio-only AAC/MP3) into FLV.
pub fn av_avi_to_flv(data : Bytes) -> Result[Bytes, String] {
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
          "remux: FLV supports only H.264 video from AVI, found \{other}",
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
          "remux: FLV supports only AAC and MP3 audio from AVI, found \{other}",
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
    (Some(v), a) => avi_flv_write_video(v, a, demux.tags)
    (None, Some(a)) => avi_flv_write_audio_only(a)
    (None, None) => Err("remux: AVI has no video or audio track")
  }
}
