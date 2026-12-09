///|
fn mp4_ts_time(timestamp : Int64, timescale : UInt32) -> Int64 {
  @libavutil.av_rescale(timestamp, 90000L, timescale.to_int64())
}

///|
fn mp4_ts_samples(track : Mp4Track) -> Array[Mp4Sample] {
  let samples : Array[Mp4Sample] = []
  for sample in track.samples {
    // Keep edit-list preroll for decoder state, including AAC priming.
    // A discarded sample with an overlapping DTS comes from a later fragment.
    if sample.discard && samples.last() is Some(last) && sample.dts <= last.dts {
      continue
    }
    samples.push(sample)
  }
  samples
}

///|
fn mp4_ts_write(
  data : Bytes,
  mux : TsMuxer,
  config : Mp4TsVideoConfig,
  video : Mp4Track,
  audio : Mp4Track?,
) -> Result[Bytes, String] {
  let video_samples = mp4_ts_samples(video)
  let audio_samples = audio.map(mp4_ts_samples).unwrap_or([])
  guard video.timescale > 0U &&
    !video_samples.is_empty() &&
    video_samples[0].keyframe else {
    return Err("remux: MP4 video needs a timescale and an initial keyframe")
  }
  let audio_scale = audio.map(track => track.timescale).unwrap_or(1U)
  guard audio is None || (audio_scale > 0U && !audio_samples.is_empty()) else {
    return Err("remux: MP4 audio needs a timescale and at least one sample")
  }
  let video_start = mp4_ts_time(video_samples[0].dts, video.timescale)
  let earliest = if audio_samples.is_empty() {
    video_start
  } else {
    video_start.min(mp4_ts_time(audio_samples[0].dts, audio_scale))
  }
  // Use one shift in the output timebase, matching the 1.4 s default TS
  // lead-in used by the ffmpeg CLI without disturbing A/V sync.
  let offset = 126000L - earliest
  let mut last_tables = earliest
  let mut vi = 0
  let mut ai = 0
  while vi < video_samples.length() || ai < audio_samples.length() {
    let vdts = if vi < video_samples.length() {
      mp4_ts_time(video_samples[vi].dts, video.timescale)
    } else {
      9223372036854775807L
    }
    let adts = if ai < audio_samples.length() {
      mp4_ts_time(audio_samples[ai].dts, audio_scale)
    } else {
      9223372036854775807L
    }
    let dts = vdts.min(adts)
    if dts - last_tables >= 9000L && mux.wrote_tables {
      mux.pat()
      mux.pmt()
      last_tables = dts
    }
    if vi < video_samples.length() && vdts <= adts {
      let sample = video_samples[vi]
      let payload = match mp4_remux_sample(data, sample) {
        Ok(payload) => payload
        Err(error) => return Err(error)
      }
      let unit = match config.annexb(payload, sample.keyframe) {
        Ok(unit) => unit
        Err(error) => return Err(error)
      }
      let pts = mp4_ts_time(sample.pts, video.timescale) + offset
      mux.write_video(pts, unit, dts=vdts + offset)
      vi += 1
    } else {
      let sample = audio_samples[ai]
      let payload = match mp4_remux_sample(data, sample) {
        Ok(payload) => payload
        Err(error) => return Err(error)
      }
      if payload.length() == 0 ||
        (
          mux.adts_rate != 0 &&
          payload.length() > 0x1fff - @libavcodec.av_aac_adts_header_size
        ) {
        return Err("remux: invalid MP4 audio sample size for MPEG-TS")
      }
      mux.write_audio(mp4_ts_time(sample.pts, audio_scale) + offset, payload)
      ai += 1
    }
  }
  Ok(mux.finish_with_probe_padding())
}

///|
/// Stream-copy a clear MP4 with one H.264/HEVC video track and optional
/// AAC-LC, AC-3 or E-AC-3 audio to 188-byte MPEG-TS packets.
pub fn av_mp4_to_mpegts(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(movie) => movie
    Err(error) => return Err(error)
  }
  let (video, audio) = if movie.tracks.length() == 1 &&
    movie.tracks[0].media_type is Video &&
    movie.tracks[0].cenc_scheme == 0U {
    (movie.tracks[0], None)
  } else {
    match mp4_remux_tracks(movie) {
      Ok((vi, ai)) => (movie.tracks[vi], Some(movie.tracks[ai]))
      Err(error) => return Err(error)
    }
  }
  let config = match
    @patented_format_encode.mp4_ts_video_config(
      mp4_remux_video_codec(video),
      video.extradata,
    ) {
    Ok(config) => config
    Err(error) => return Err(error)
  }
  let audio_config = audio.map(track => {
    (mp4_remux_audio_codec(track), track.language, track.extradata)
  })
  let mux = match @patented_format_encode.mp4_ts_muxer(config, audio_config) {
    Ok(mux) => mux
    Err(error) => return Err(error)
  }
  mp4_ts_write(data, mux, config, video, audio)
}
