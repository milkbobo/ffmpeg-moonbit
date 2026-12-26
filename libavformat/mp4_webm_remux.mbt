///|
/// MP4 to WebM stream-copy remux: one VP9 or AV1 video track plus optional
/// one Opus audio track, or an audio-only Opus track. Coded samples, keyframes, audio pre-skip and file
/// languages are preserved; the timeline starts at the earliest presentation
/// timestamp and spans as many Clusters as needed.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn mp4_webm_ms(timestamp : Int64, timescale : UInt32) -> Int64 {
  @libavutil.av_rescale(timestamp, 1000L, timescale.to_int64())
}

///|
fn mp4_webm_tracks(movie : Mp4Movie) -> Result[(Int32, Int32), String] {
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
  if video < 0 && audio < 0 {
    return Err("remux: MP4 has no supported video track")
  }
  Ok((video, audio))
}

///|
fn mp4_webm_video_codec(track : Mp4Track) -> String {
  let name = mov_codec_name(track.codec, track.codec_id)
  if name == "vp9" || name == "av1" {
    name
  } else {
    ""
  }
}

///|
fn mp4_webm_origin_ms(
  video : Mp4Track,
  video_samples : Array[Mp4Sample],
  audio : Mp4Track?,
  audio_samples : Array[Mp4Sample],
) -> Int64 {
  let mut origin = 0L
  let mut have = false
  for sample in video_samples {
    let ms = mp4_webm_ms(sample.pts, video.timescale)
    if !have || ms < origin {
      origin = ms
      have = true
    }
  }
  match audio {
    Some(track) =>
      for sample in audio_samples {
        let ms = mp4_webm_ms(sample.pts, track.timescale)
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
/// Stream-copy a clear MP4 with one VP9 or AV1 video track and optional one
/// Opus audio track into WebM.
pub fn av_mp4_to_webm(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (vi, ai) = match mp4_webm_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if vi < 0 {
    return mp4_audio_only_to_webm(data, movie, ai)
  }
  let video = movie.tracks[vi]
  let video_codec = mp4_webm_video_codec(video)
  if video_codec == "" {
    return Err("remux: WebM supports only VP9 and AV1 MP4 video")
  }
  if video.timescale == 0U || video.samples.length() == 0 {
    return Err("remux: MP4 video track needs a timescale and samples")
  }
  let av1c = if video_codec == "av1" {
    match video.extradata {
      Some(v) =>
        if v.length() >= 4 {
          v
        } else {
          return Err("remux: MP4 AV1 track has an invalid av1C")
        }
      None => return Err("remux: MP4 AV1 track has no av1C")
    }
  } else {
    b""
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
  let mut audio_samples : Array[Mp4Sample] = []
  let mut channels = 0
  let mut pre_skip = 0
  let mut discard_padding = 0
  match audio {
    Some(track) => {
      if mp4_remux_audio_codec(track) != "opus" {
        return Err("remux: WebM supports only Opus audio")
      }
      if track.timescale == 0U || track.samples.length() == 0 {
        return Err("remux: MP4 audio track needs a timescale and samples")
      }
      match track.extradata {
        Some(extra) =>
          match opus_head_parse(extra) {
            Some((c, ps, _)) => {
              channels = c
              pre_skip = ps
            }
            None => return Err("remux: MP4 Opus track has no valid OpusHead")
          }
        None => return Err("remux: MP4 Opus track has no OpusHead")
      }
      if channels < 1 || channels > 2 {
        return Err("remux: WebM supports only mono or stereo Opus audio")
      }
      discard_padding = mov_audio_tail_discard(movie, track)
      audio_samples = mp4_ts_samples(track)
      if audio_samples.length() == 0 {
        return Err("remux: MP4 audio track has no samples")
      }
    }
    None => ()
  }
  match audio {
    None => {
      if video_codec == "vp9" {
        let mux = match
          webm_vp9_muxer_new(
            video.width,
            video.height,
            language=video.language,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for sample in video_samples {
          let payload = match mp4_remux_sample(data, sample) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let duration_ms = mp4_webm_ms(
            sample.duration.to_int64(),
            video.timescale,
          )
          let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
          if mux.write_packet(
            payload,
            duration=duration_ms.to_int(),
            keyframe=sample.keyframe,
          )
            is Err(e) {
            return Err(e)
          }
        }
        Ok(mux.finish())
      } else {
        let mux = match
          webm_av1_muxer_new(
            video.width,
            video.height,
            av1c,
            language=video.language,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for sample in video_samples {
          let payload = match mp4_remux_sample(data, sample) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          let duration_ms = mp4_webm_ms(
            sample.duration.to_int64(),
            video.timescale,
          )
          let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
          if mux.write_packet(
            payload,
            duration=duration_ms.to_int(),
            keyframe=sample.keyframe,
          )
            is Err(e) {
            return Err(e)
          }
        }
        Ok(mux.finish())
      }
    }
    Some(track) => {
      let origin = mp4_webm_origin_ms(
        video,
        video_samples,
        audio,
        audio_samples,
      )
      let mux = match
        webm_av_muxer_new(
          video.width,
          video.height,
          channels~,
          pre_skip~,
          audio_discard_padding=discard_padding,
          video_language=video.language,
          audio_language=track.language,
          video_codec~,
          av1c~,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for sample in video_samples {
        let payload = match mp4_remux_sample(data, sample) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let pts_ms = mp4_webm_ms(sample.pts, video.timescale) - origin
        let duration_ms = mp4_webm_ms(sample.duration.to_int64(), video.timescale)
        let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
        if pts_ms < 0L || duration_ms > 2147483647L {
          return Err("remux: MP4 video timestamp exceeds the WebM range")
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
      for sample in audio_samples {
        let payload = match mp4_remux_sample(data, sample) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let pts_ms = mp4_webm_ms(sample.pts, track.timescale) - origin
        let duration_ms = mp4_webm_ms(sample.duration.to_int64(), track.timescale)
        let duration_ms = if duration_ms > 0L { duration_ms } else { 1L }
        if pts_ms < 0L || duration_ms > 2147483647L {
          return Err("remux: MP4 audio timestamp exceeds the WebM range")
        }
        if mux.write_audio(payload, pts_ms, duration_ms.to_int()) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
  }
}

///|
/// Stream-copy an audio-only MP4 Opus track into WebM.
fn mp4_audio_only_to_webm(
  data : Bytes,
  movie : Mp4Movie,
  ai : Int32,
) -> Result[Bytes, String] {
  let track = movie.tracks[ai]
  if mp4_remux_audio_codec(track) != "opus" {
    return Err("remux: WebM supports only Opus audio")
  }
  if track.timescale == 0U || track.samples.length() == 0 {
    return Err("remux: MP4 audio track needs a timescale and samples")
  }
  let head = match track.extradata {
    Some(v) => v
    None => return Err("remux: MP4 Opus track has no OpusHead")
  }
  let parsed = match @libavcodec.opus_parse_head(head) {
    Ok(v) => v
    Err(_) => return Err("remux: MP4 Opus track has no valid OpusHead")
  }
  if parsed.channels < 1 || parsed.channels > 2 {
    return Err("remux: WebM supports only mono or stereo Opus audio")
  }
  let pre_skip = if parsed.pre_skip > 0 {
    parsed.pre_skip
  } else {
    track.skip_samples
  }
  let input_rate = if parsed.input_sample_rate > 0U {
    parsed.input_sample_rate.reinterpret_as_int()
  } else {
    48000
  }
  let discard = mov_audio_tail_discard(movie, track)
  let samples = mp4_ts_samples(track)
  if samples.length() == 0 {
    return Err("remux: MP4 audio track has no samples")
  }
  let mux = match
    webm_opus_muxer_new(
      channels=parsed.channels,
      pre_skip=pre_skip,
      input_sample_rate=input_rate,
      doctype="webm",
      language=track.language,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut total = 0L
  for sample in samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let parsed_packet = match @opus_shared.opus_parse_packet(payload) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    total += parsed_packet.total_samples().to_int64()
    if mux.write_packet(payload) is Err(e) {
      return Err(e)
    }
  }
  let valid = total - pre_skip.to_int64() - discard.to_int64()
  if valid <= 0L {
    return Err("remux: MP4 Opus track has no presentation samples")
  }
  mux.finish_trimmed(valid)
}
