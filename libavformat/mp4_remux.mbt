///|
/// MP4 remux helpers for one H.264 or HEVC video track plus one AAC, Opus,
/// MP3, AC-3 or E-AC-3 audio track. Coded samples, keyframes, relative DTS/CTS,
/// audio priming, file-level tags and chapters are preserved. The output
/// timeline starts at the first displayed video frame. Per-stream tags are
/// not retained.

///|
fn mp4_remux_tracks(movie : Mp4Movie) -> Result[(Int32, Int32), String] {
  if movie.tracks.length() != 2 {
    return Err(
      "remux: MP4 supports exactly one video and one supported audio track",
    )
  }
  let mut video = -1
  let mut audio = -1
  for i, track in movie.tracks {
    if track.cenc_scheme != 0U {
      return Err("remux: encrypted MP4 tracks are not supported")
    }
    match track.media_type {
      Video => {
        if video >= 0 {
          return Err("remux: MP4 supports only one video track")
        }
        video = i
      }
      Audio => {
        if audio >= 0 {
          return Err("remux: MP4 supports only one audio track")
        }
        audio = i
      }
      _ => return Err("remux: MP4 subtitle tracks are not supported")
    }
  }
  if video < 0 || audio < 0 {
    return Err("remux: MP4 supports one video and one supported audio track")
  }
  Ok((video, audio))
}

///|
fn mp4_remux_video_codec(track : Mp4Track) -> String {
  if track.codec_id == "h264" ||
    track.codec == "avc1" ||
    track.codec == "avc2" ||
    track.codec == "avc3" ||
    track.codec == "avc4" {
    "h264"
  } else if track.codec_id == "hevc" ||
    track.codec == "hvc1" ||
    track.codec == "hev1" {
    "hevc"
  } else {
    ""
  }
}

///|
fn mp4_remux_audio_codec(track : Mp4Track) -> String {
  if track.codec_id == "aac" && track.codec == "mp4a" {
    "aac"
  } else if track.codec_id == "mp3" &&
    (track.codec == "mp4a" || track.codec == ".mp3") {
    "mp3"
  } else if track.codec_id == "opus" || track.codec == "Opus" {
    "opus"
  } else if track.codec_id == "ac3" || track.codec == "ac-3" {
    "ac3"
  } else if track.codec_id == "eac3" || track.codec == "ec-3" {
    "eac3"
  } else {
    ""
  }
}

///|
fn mp4_remux_sample(data : Bytes, sample : Mp4Sample) -> Result[Bytes, String] {
  let length = sample.size.to_int64()
  if sample.offset < 0L || sample.offset > data.length().to_int64() - length {
    return Err("remux: MP4 sample extends past end of file")
  }
  let start = sample.offset.to_int()
  Ok(data[start:start + length.to_int()].to_owned())
}

///|
fn mp4_remux_movie(
  data : Bytes,
  movie : Mp4Movie,
  expected_video : String,
  expected_audio : String?,
) -> Result[Bytes, String] {
  let (vi, ai) = match mp4_remux_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let video_codec = mp4_remux_video_codec(video)
  if video_codec != expected_video {
    return Err("remux: expected \{expected_video} video, found \{video_codec}")
  }
  let audio_codec = mp4_remux_audio_codec(audio)
  if audio_codec == "" {
    return Err("remux: MP4 supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio")
  }
  match expected_audio {
    Some(expected) =>
      if audio_codec != expected {
        return Err("remux: expected \{expected} audio, found \{audio_codec}")
      }
    None => ()
  }
  if video.samples.length() == 0 || audio.samples.length() == 0 {
    return Err("remux: MP4 video and audio tracks must both contain samples")
  }
  if video.timescale == 0U || audio.timescale == 0U {
    return Err("remux: MP4 track has no timescale")
  }
  let avcc = match video.extradata {
    Some(v) => v
    None => return Err("remux: MP4 video track has no codec configuration")
  }
  let audio_entry = match audio_codec {
    "ac3" | "eac3" => {
      if audio.timescale != audio.sample_rate {
        return Err(
          "remux: AC-3/E-AC-3 audio must use its sample rate as timescale",
        )
      }
      let first = match mp4_remux_sample(data, audio.samples[0]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hdr = match @libavcodec.ac3_parse_header(first) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      if audio_codec == "ac3" {
        if hdr.bitstream_id > 10 {
          return Err("remux: E-AC-3 frame in an AC-3 track")
        }
        Some(mp4_ac3_entry(hdr))
      } else {
        if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
          return Err("remux: frame is not an independent E-AC-3 frame")
        }
        Some(mp4_eac3_entry(hdr))
      }
    }
    _ => None
  }
  let mux = match
    mp4_av_muxer_new(
      video.width,
      video.height,
      avcc,
      audio.sample_rate.reinterpret_as_int(),
      audio.channels.reinterpret_as_int(),
      aac_priming=audio.skip_samples,
      audio_entry~,
      aac_config=if audio_codec == "aac" { audio.extradata } else { None },
      audio_codec~,
      video_codec~,
      video_language=video.language,
      audio_language=audio.language,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(movie.metadata)
  mux.set_chapters(movie.chapters)
  for sample in video.samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let duration = @libavutil.av_rescale(
      sample.duration.to_int64(),
      90000L,
      video.timescale.to_int64(),
    ).to_int()
    let cts = @libavutil.av_rescale(
      sample.pts - sample.dts,
      90000L,
      video.timescale.to_int64(),
    ).to_int()
    let duration = if duration > 0 { duration } else { 1 }
    if duration > 2147483647 || cts < -2147483648 || cts > 2147483647 {
      return Err("remux: MP4 video timestamp exceeds 32-bit range")
    }
    if mux.write_video(payload, duration~, keyframe=sample.keyframe, cts~)
      is Err(e) {
      return Err(e)
    }
  }
  for sample in audio.samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if sample.duration == 0U || sample.duration > 2147483647U {
      return Err("remux: invalid MP4 audio sample duration")
    }
    if mux.write_audio(payload, duration=sample.duration.reinterpret_as_int())
      is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Remux an H.264+AAC MP4 without re-encoding.
pub fn av_mp4_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mp4_remux_movie(data, movie, "h264", Some("aac"))
}

///|
/// Remux a HEVC+AAC MP4 without re-encoding.
pub fn av_mp4_remux_hevc_aac(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mp4_remux_movie(data, movie, "hevc", Some("aac"))
}

///|
/// Remux an H.264/HEVC + AAC/Opus/MP3/AC-3/E-AC-3 MP4 without re-encoding.
pub fn av_mp4_remux(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (vi, _) = match mp4_remux_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match mp4_remux_video_codec(movie.tracks[vi]) {
    "h264" => mp4_remux_movie(data, movie, "h264", None)
    "hevc" => mp4_remux_movie(data, movie, "hevc", None)
    other => Err("remux: unsupported MP4 video codec '\{other}'")
  }
}
