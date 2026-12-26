///|
/// MP4 remux helpers for one H.264, HEVC, VP9 or AV1 video track plus one
/// AAC, Opus, MP3, AC-3 or E-AC-3 audio track, or a single audio-only or
/// video-only track. Coded samples, keyframes, relative DTS/CTS,
/// audio priming, file-level tags and chapters are preserved. The output
/// timeline starts at the first displayed video frame. Per-stream tags are
/// not retained.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
  } else if track.codec_id == "vp9" || track.codec == "vp09" {
    "vp9"
  } else if track.codec_id == "av1" || track.codec == "av01" {
    "av1"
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
  let mut avcc = match video.extradata {
    Some(v) => v
    None => return Err("remux: MP4 video track has no codec configuration")
  }
  if video_codec == "vp9" {
    // `av_mov_open` keeps the four normalized vpcC fields; rebuild a v1
    // vpcC payload for the sample entry with the default BT.709 colour
    // fields and an empty codec initialization record.
    if avcc.length() < 4 {
      return Err("remux: MP4 VP9 track has an invalid vpcC")
    }
    avcc = Bytes::from_array([
      avcc[0], 0, 0, 0, avcc[1], avcc[2], avcc[3], 2, 2, 2, 0, 0,
    ])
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
/// Remux an H.264/HEVC/VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3 MP4, or a single
/// audio-only AAC/Opus/MP3/AC-3/E-AC-3 track, or a single
/// H.264/HEVC/VP9/AV1 video-only track, without re-encoding.
pub fn av_mp4_remux(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if movie.tracks.length() == 1 &&
    movie.tracks[0].media_type is Audio &&
    movie.tracks[0].cenc_scheme == 0U {
    return mp4_audio_only_remux(data, movie, movie.tracks[0])
  }
  if movie.tracks.length() == 1 &&
    movie.tracks[0].media_type is Video &&
    movie.tracks[0].cenc_scheme == 0U {
    return mp4_video_only_remux(data, movie.tracks[0])
  }
  let (vi, _) = match mp4_remux_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match mp4_remux_video_codec(movie.tracks[vi]) {
    "h264" => mp4_remux_movie(data, movie, "h264", None)
    "hevc" => mp4_remux_movie(data, movie, "hevc", None)
    "vp9" => mp4_remux_movie(data, movie, "vp9", None)
    "av1" => mp4_remux_movie(data, movie, "av1", None)
    other => Err("remux: unsupported MP4 video codec '\{other}'")
  }
}

///|
/// Remux a single audio-only MP4 audio track (AAC/Opus/MP3/AC-3/E-AC-3)
/// without re-encoding, preserving priming and trailing discard.
fn mp4_audio_only_remux(
  data : Bytes,
  movie : Mp4Movie,
  track : Mp4Track,
) -> Result[Bytes, String] {
  let codec = mp4_remux_audio_codec(track)
  if codec == "" {
    return Err("remux: MP4 supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio")
  }
  if track.timescale == 0U || track.samples.length() == 0 {
    return Err("remux: MP4 audio track needs a timescale and samples")
  }
  let rate = track.sample_rate.reinterpret_as_int()
  let channels = track.channels.reinterpret_as_int()
  if rate <= 0 || channels < 1 || channels > 7 {
    return Err("remux: invalid MP4 audio parameters")
  }
  let samples = mp4_ts_samples(track)
  if samples.length() == 0 {
    return Err("remux: MP4 audio track has no samples")
  }
  let priming = track.skip_samples
  let discard = mov_audio_tail_discard(movie, track)
  match codec {
    "opus" => {
      let head = match track.extradata {
        Some(v) => v
        None => return Err("remux: MP4 Opus track has no OpusHead")
      }
      let parsed = match @libavcodec.opus_parse_head(head) {
        Ok(v) => v
        Err(_) => return Err("remux: MP4 Opus track has no valid OpusHead")
      }
      if parsed.channels < 1 || parsed.channels > 2 {
        return Err("remux: MP4 Opus supports only mono or stereo audio")
      }
      let pre_skip = if priming > 0 { priming } else { parsed.pre_skip }
      let input_rate = if parsed.input_sample_rate > 0U {
        parsed.input_sample_rate.reinterpret_as_int()
      } else {
        48000
      }
      let mux = match
        mp4_opus_muxer_new(
          channels=parsed.channels,
          pre_skip=pre_skip,
          input_sample_rate=input_rate,
          timescale=48000,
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
    "aac" => {
      let asc = match track.extradata {
        Some(v) => v
        None => return Err("remux: MP4 AAC track has no AudioSpecificConfig")
      }
      let config = asc
      let entry = mp4_av_aac_entry(rate, channels, config~)
      let mux = match
        mp4_audio_muxer_new(
          entry,
          rate,
          channels,
          priming=priming,
          audio_discard_padding=discard,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for sample in samples {
        let payload = match mp4_remux_sample(data, sample) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if sample.duration == 0U || sample.duration > 2147483647U {
          return Err("remux: invalid MP4 audio sample duration")
        }
        if mux.write_packet(
          payload,
          duration=sample.duration.reinterpret_as_int(),
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "mp3" => {
      let mux = match
        mp4_mp3_muxer_new(
          rate,
          channels=channels,
          timescale=track.timescale.reinterpret_as_int(),
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      // `Mp4Mp3Muxer` has no priming/discard fields; preserve sample
      // durations and payloads directly.
      for sample in samples {
        let payload = match mp4_remux_sample(data, sample) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if sample.duration == 0U || sample.duration > 2147483647U {
          return Err("remux: invalid MP4 audio sample duration")
        }
        if mux.write_packet(
          payload,
          duration=sample.duration.reinterpret_as_int(),
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "ac3" | "eac3" => {
      let first = match mp4_remux_sample(data, samples[0]) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hdr = match @libavcodec.ac3_parse_header(first) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      let entry = if codec == "ac3" {
        if hdr.bitstream_id > 10 {
          return Err("remux: E-AC-3 frame in an AC-3 track")
        }
        mp4_ac3_entry(hdr)
      } else {
        if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
          return Err("remux: frame is not an independent E-AC-3 frame")
        }
        mp4_eac3_entry(hdr)
      }
      let mux = match
        mp4_audio_muxer_new(
          entry,
          rate,
          channels,
          priming=priming,
          audio_discard_padding=discard,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for sample in samples {
        let payload = match mp4_remux_sample(data, sample) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if sample.duration == 0U || sample.duration > 2147483647U {
          return Err("remux: invalid MP4 audio sample duration")
        }
        if mux.write_packet(
          payload,
          duration=sample.duration.reinterpret_as_int(),
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    _ =>
      return Err(
        "remux: MP4 supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio",
      )
  }
}

///|
/// Remux a single video-only MP4 (H.264/HEVC/VP9/AV1) without re-encoding.
/// File-level tags and chapters are not carried by the video-only writers.
fn mp4_video_only_remux(
  data : Bytes,
  video : Mp4Track,
) -> Result[Bytes, String] {
  let video_codec = mp4_remux_video_codec(video)
  if video_codec == "" {
    return Err("remux: MP4 supports only H.264, HEVC, VP9 and AV1 video")
  }
  if video.timescale == 0U || video.samples.length() == 0 {
    return Err("remux: MP4 video track needs a timescale and samples")
  }
  let mut config = match video.extradata {
    Some(v) => v
    None => return Err("remux: MP4 video track has no codec configuration")
  }
  if video_codec == "vp9" {
    if config.length() < 4 {
      return Err("remux: MP4 VP9 track has an invalid vpcC")
    }
    if config.length() == 4 {
      config = Bytes::from_array([
        config[0], 0, 0, 0, config[1], config[2], config[3], 2, 2, 2, 0, 0,
      ])
    }
  } else if video_codec == "av1" {
    if config.length() < 4 {
      return Err("remux: MP4 AV1 track has an invalid av1C")
    }
  }
  let payloads : Array[Bytes] = []
  let durations : Array[Int32] = []
  let keys : Array[Bool] = []
  let cts_values : Array[Int32] = []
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
    payloads.push(payload)
    durations.push(duration)
    keys.push(sample.keyframe)
    cts_values.push(cts)
  }
  match video_codec {
    "h264" => {
      let mux = match
        mp4_h264_muxer_new(
          video.width,
          video.height,
          config,
          timescale=90000,
          language=video.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i in 0..<payloads.length() {
        if mux.write_packet(
          payloads[i],
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "hevc" => {
      let mux = match
        mp4_hevc_muxer_new(
          video.width,
          video.height,
          config,
          timescale=90000,
          language=video.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i in 0..<payloads.length() {
        if mux.write_packet(
          payloads[i],
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "vp9" => {
      let mux = match
        mp4_vp9_muxer_new(
          video.width,
          video.height,
          config,
          timescale=90000,
          language=video.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i in 0..<payloads.length() {
        if mux.write_packet(
          payloads[i],
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    _ => {
      let mux = match
        mp4_av1_muxer_new(
          video.width,
          video.height,
          config,
          timescale=90000,
          language=video.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i in 0..<payloads.length() {
        if mux.write_packet(
          payloads[i],
          duration=durations[i],
          keyframe=keys[i],
          cts=cts_values[i],
        )
          is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
  }
}
