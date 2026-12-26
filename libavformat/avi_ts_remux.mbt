///|
/// Stream-copy remux of AVI files into MPEG-TS: one H.264 video track with
/// optional one AAC or MP3 audio track, video-only H.264, or audio-only
/// AAC/MP3. Reuses the AVI H.264 avcC/Annex B conversion and AAC/MP3 frame
/// extraction of the AVI-to-MP4 writer. A/V and video-only streams keep the
/// 1.4-second TS lead-in; audio-only output starts at zero and uses AAC ADTS
/// wrapping or raw MP3 frames.

///|
/// MPEG-TS audio stream type for an AVI audio track.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn avi_ts_audio_stream_type(audio : AviMp4Audio) -> Int32 {
  if audio.codec == "aac" {
    0x0F
  } else if audio.sample_rate >= 32000 {
    0x03
  } else {
    0x04
  }
}

///|
/// AAC audio object type from an AudioSpecificConfig (AAC-LC when unknown).
fn avi_ts_aac_object_type(asc : Bytes) -> Int32 {
  if asc.length() == 0 {
    return 2
  }
  let object_type = (asc[0].to_int() >> 3) & 0x1F
  if object_type >= 1 && object_type <= 4 {
    object_type
  } else {
    2
  }
}

///|
/// Stream-copy an audio-only AVI AAC/MP3 track into MPEG-TS.
fn avi_ts_write_audio_only(audio : AviMp4Audio) -> Result[Bytes, String] {
  let stream_type = avi_ts_audio_stream_type(audio)
  let mux = ts_muxer_new(video=false, audio_stream_type=stream_type)
  if audio.codec == "aac" {
    let object_type = avi_ts_aac_object_type(audio.asc)
    if mux.enable_adts(audio.sample_rate, audio.channels, object_type~)
      is Err(e) {
      return Err(e)
    }
  }
  let rate = audio.sample_rate.to_int64()
  let mut pos = 0L
  for i, frame in audio.frames {
    let pts = @libavutil.av_rescale(pos, 90000L, rate)
    mux.write_audio(pts, frame)
    pos += audio.durations[i].to_int64()
  }
  Ok(mux.finish_with_probe_padding())
}

///|
/// Stream-copy an AVI H.264 video track with optional AAC/MP3 audio into
/// MPEG-TS.
fn avi_ts_write_video(
  video : AviMp4Video,
  audio : AviMp4Audio?,
) -> Result[Bytes, String] {
  let audio_stream_type = match audio {
    Some(a) => avi_ts_audio_stream_type(a)
    None => 0x0F
  }
  let mux = ts_muxer_new(
    video_stream_type=0x1B,
    audio_stream_type~,
    audio=audio is Some(_),
  )
  match audio {
    Some(a) =>
      if a.codec == "aac" {
        let object_type = avi_ts_aac_object_type(a.asc)
        if mux.enable_adts(a.sample_rate, a.channels, object_type~)
          is Err(e) {
          return Err(e)
        }
      }
    None => ()
  }
  let events : Array[MkvTsEvent] = []
  let mut order = 0
  let offset = 126000L
  for i, sample in video.samples {
    let annexb = match hls_h264_annexb(video.avcc, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let pts = offset + i.to_int64() * video.duration.to_int64()
    events.push({ time: pts, pts, is_video: true, data: annexb, order })
    order += 1
  }
  match audio {
    Some(a) => {
      let rate = a.sample_rate.to_int64()
      let mut pos = 0L
      for i, frame in a.frames {
        let pts = offset + @libavutil.av_rescale(pos, 90000L, rate)
        events.push({
          time: pts,
          pts,
          is_video: false,
          data: frame,
          order,
        })
        order += 1
        pos += a.durations[i].to_int64()
      }
    }
    None => ()
  }
  events.sort_by((x, y) => if x.time != y.time {
    x.time.compare(y.time)
  } else {
    x.order.compare(y.order)
  })
  let mut last_tables = if events.length() > 0 {
    events[0].time
  } else {
    offset
  }
  for e in events {
    if e.time - last_tables >= 9000L && mux.wrote_tables {
      mux.pat()
      mux.pmt()
      last_tables = e.time
    }
    if e.is_video {
      mux.write_video(e.pts, e.data, dts=e.time)
    } else {
      mux.write_audio(e.pts, e.data)
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an AVI file (H.264 video with optional AAC/MP3 audio,
/// video-only H.264, or audio-only AAC/MP3) into MPEG-TS.
pub fn av_avi_to_mpegts(data : Bytes) -> Result[Bytes, String] {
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
          "remux: MPEG-TS supports only H.264 video from AVI, found \{other}",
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
          "remux: MPEG-TS supports only AAC and MP3 audio from AVI, found \{other}",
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
    (Some(v), a) => avi_ts_write_video(v, a)
    (None, Some(a)) => avi_ts_write_audio_only(a)
    (None, None) => Err("remux: AVI has no video or audio track")
  }
}
