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
/// Stream-copy an audio-only Opus MP4 track to MPEG-TS. The DVB Opus
/// access units carry the edit-list pre-skip and trailing discard.
fn mp4_ts_write_audio_only(
  data : Bytes,
  movie : Mp4Movie,
  track : Mp4Track,
) -> Result[Bytes, String] {
  let head = match track.extradata {
    Some(v) => v
    None => return Err("remux: MP4 Opus track has no OpusHead")
  }
  let parsed = match @libavcodec.opus_parse_head(head) {
    Ok(v) => v
    Err(_) => return Err("remux: MP4 Opus track has no valid OpusHead")
  }
  if parsed.channels < 1 || parsed.channels > 2 {
    return Err("remux: MPEG-TS Opus supports only mono or stereo audio")
  }
  let samples = mp4_ts_samples(track)
  if samples.length() == 0 {
    return Err("remux: MP4 audio track has no samples")
  }
  let packets : Array[Bytes] = []
  let mut total = 0L
  for sample in samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let packet = match @opus_shared.opus_parse_packet(payload) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    total += packet.total_samples().to_int64()
    packets.push(payload)
  }
  let priming = track.skip_samples
  let discard = mov_audio_tail_discard(movie, track)
  let valid = total - priming.to_int64() - discard.to_int64()
  if valid <= 0L {
    return Err("remux: MP4 Opus track has no presentation samples")
  }
  av_ts_mux_opus(packets, parsed.channels, priming, valid)
}

///|
fn mp4_ts_write(
  data : Bytes,
  mux : TsMuxer,
  config : Mp4TsVideoConfig,
  video : Mp4Track,
  audio : Mp4Track?,
  audio_priming~ : Int32 = 0,
  audio_discard~ : Int32 = 0,
) -> Result[Bytes, String] {
  let video_samples = mp4_ts_samples(video)
  let audio_samples = audio.map(mp4_ts_samples).unwrap_or([])
  let audio_is_opus = match audio {
    Some(track) => mp4_remux_audio_codec(track) == "opus"
    None => false
  }
  let opus_payloads : Array[Bytes] = []
  let opus_samples_count : Array[Int32] = []
  let mut opus_total = 0L
  if audio_is_opus {
    for sample in audio_samples {
      let payload = match mp4_remux_sample(data, sample) {
        Ok(payload) => payload
        Err(error) => return Err(error)
      }
      let packet = match @opus_shared.opus_parse_packet(payload) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid Opus packet: \{e}")
      }
      let n = packet.total_samples()
      opus_payloads.push(payload)
      opus_samples_count.push(n)
      opus_total += n.to_int64()
    }
    if opus_total <= (audio_priming + audio_discard).to_int64() {
      return Err("remux: MP4 Opus track has no presentation samples")
    }
  }
  let opus_valid_end = opus_total - audio_discard.to_int64()
  let mut opus_skip = audio_priming
  let mut opus_offset = 0L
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
      let pts = mp4_ts_time(sample.pts, audio_scale) + offset
      if audio_is_opus {
        let n = opus_samples_count[ai]
        let start_trim = opus_skip.min(n)
        let stop = opus_offset + n.to_int64()
        let end_trim = (stop - opus_valid_end).max(0L).to_int()
        opus_skip -= start_trim
        opus_offset = stop
        let unit = ts_opus_access_unit(opus_payloads[ai], start_trim, end_trim)
        mux.write_audio(pts, unit)
      } else {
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
        mux.write_audio(pts, payload)
      }
      ai += 1
    }
  }
  Ok(mux.finish_with_probe_padding())
}

///|
/// Stream-copy a clear MP4 with one H.264/HEVC video track and optional
/// AAC-LC, AC-3, E-AC-3 or Opus audio (or audio-only Opus) to 188-byte
/// MPEG-TS packets.
pub fn av_mp4_to_mpegts(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(movie) => movie
    Err(error) => return Err(error)
  }
  if movie.tracks.length() == 1 &&
    movie.tracks[0].media_type is Audio &&
    movie.tracks[0].cenc_scheme == 0U &&
    mp4_remux_audio_codec(movie.tracks[0]) == "opus" {
    return mp4_ts_write_audio_only(data, movie, movie.tracks[0])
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
  let audio_priming = match audio {
    Some(track) => track.skip_samples
    None => 0
  }
  let audio_discard = match audio {
    Some(track) => mov_audio_tail_discard(movie, track)
    None => 0
  }
  mp4_ts_write(data, mux, config, video, audio, audio_priming~, audio_discard~)
}
