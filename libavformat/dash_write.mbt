///|
/// In-memory DASH VOD packaging for an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4
/// input. Video and audio use separate fMP4 Representations with explicit
/// SegmentTimelines. Optional CENC AES-CTR encryption writes encrypted sample
/// entries, per-fragment `senc` metadata and MPD `ContentProtection`.

///|
/// A complete DASH package. `files` contains the MPD, initialization segments
/// and numbered media segments, all relative to one output directory.
pub struct DashPackage {
  mpd_uri : String
  files : Array[(String, Bytes)]
}

///|
fn dash_hex2(value : Int32) -> String {
  let digits = "0123456789ABCDEF"
  let sb = StringBuilder()
  sb.write_char(digits.get_char((value >> 4) & 15).unwrap())
  sb.write_char(digits.get_char(value & 15).unwrap())
  sb.to_string()
}

///|
fn dash_h264_codec(avcc : Bytes) -> String {
  if avcc.length() < 8 {
    return "avc1"
  }
  let mut p = 6
  let num_sps = avcc[5].to_int() & 0x1F
  if num_sps == 0 || p + 2 > avcc.length() {
    return "avc1"
  }
  let len = (avcc[p].to_int() << 8) | avcc[p + 1].to_int()
  p += 2
  if len < 4 || p + len > avcc.length() {
    return "avc1"
  }
  "avc1." +
  dash_hex2(avcc[p + 1].to_int()) +
  dash_hex2(avcc[p + 2].to_int()) +
  dash_hex2(avcc[p + 3].to_int())
}

///|
fn dash_hevc_codec(_hvcc : Bytes) -> String {
  "hvc1.1.6.L93.B0"
}

///|
fn dash_bandwidth(bytes : Int64, seconds : Double) -> Int64 {
  if seconds <= 0.0 {
    return 1L
  }
  let value = (bytes.to_double() * 8.0 / seconds).to_int64()
  if value < 1L {
    1L
  } else {
    value
  }
}

///|
fn dash_video_samples(
  data : Bytes,
  video : Mp4Track,
  start : Int32,
  end : Int32,
) -> Result[Array[Fmp4Sample], String] {
  let samples : Array[Fmp4Sample] = []
  for i in start..<end {
    let sample = video.samples[i]
    let payload = match hls_mp4_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    samples.push(
      fmp4_sample(
        payload,
        sample.duration.reinterpret_as_int(),
        sample.keyframe,
        cts=(sample.pts - sample.dts).to_int(),
      ),
    )
  }
  Ok(samples)
}

///|
fn dash_audio_samples(
  data : Bytes,
  audio : Mp4Track,
  start : Int32,
  end : Int32,
) -> Result[Array[Fmp4Sample], String] {
  let samples : Array[Fmp4Sample] = []
  for i in start..<end {
    let sample = audio.samples[i]
    let payload = match hls_mp4_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    samples.push(
      fmp4_sample(payload, sample.duration.reinterpret_as_int(), true),
    )
  }
  Ok(samples)
}

///|
fn dash_sample_duration(track : Mp4Track, start : Int32, end : Int32) -> Int64 {
  let mut total = 0L
  for i in start..<end {
    total += track.samples[i].duration.to_int64()
  }
  total
}

///|
fn dash_audio_codec(audio : Mp4Track) -> String {
  let codec = mp4_remux_audio_codec(audio)
  if codec != "" {
    codec
  } else if audio.codec_id == "ac3" || audio.codec == "ac-3" {
    "ac3"
  } else if audio.codec_id == "eac3" || audio.codec == "ec-3" {
    "eac3"
  } else {
    ""
  }
}

///|
fn dash_audio_start(audio : Mp4Track) -> Result[Int32, String] {
  if audio.skip_samples <= 0 {
    return Ok(0)
  }
  let mut index = 0
  let mut skipped = 0L
  while index < audio.samples.length() &&
        skipped < audio.skip_samples.to_int64() {
    skipped += audio.samples[index].duration.to_int64()
    index += 1
  }
  if skipped != audio.skip_samples.to_int64() {
    return Err("dash: partial AAC priming frames are not supported")
  }
  Ok(index)
}

///|
fn dash_prepend_sidx(
  media : Bytes,
  timescale : Int32,
  earliest : Int64,
  duration : Int64,
) -> Result[Bytes, String] {
  if media.length() < 8 {
    return Err("dash: truncated fMP4 segment")
  }
  let styp_size = (media[0].to_int() << 24) |
    (media[1].to_int() << 16) |
    (media[2].to_int() << 8) |
    media[3].to_int()
  if styp_size <= 0 || styp_size >= media.length() {
    return Err("dash: invalid fMP4 styp size")
  }
  let sidx = match
    fmp4_sidx(1, timescale, earliest, [
      Fmp4SidxRef::new(media.length() - styp_size, duration),
    ]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out : Array[Byte] = []
  for i in 0..<styp_size {
    out.push(media[i])
  }
  for byte in sidx {
    out.push(byte)
  }
  for i in styp_size..<media.length() {
    out.push(media[i])
  }
  Ok(Bytes::from_array(out))
}

///|
/// Package an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 as a static DASH VOD
/// presentation. AAC retains complete-frame priming trimming; Opus keeps all
/// coded samples and stores its pre-skip in `dOps`; AC-3/E-AC-3 use `dac3` /
/// `dec3` initialization segments built from the first coded frame. When `key`
/// and `kid` are supplied, samples are encrypted with CENC AES-CTR and the MPD
/// emits `ContentProtection`.
pub fn av_dash_write(
  data : Bytes,
  segment_time~ : Double = 2.0,
  mpd_uri~ : String = "manifest.mpd",
  key~ : Bytes? = None,
  kid~ : Bytes? = None,
) -> Result[DashPackage, String] {
  if (key is None) != (kid is None) {
    return Err("dash: CENC requires both key and kid")
  }
  if key is Some(material) && material.length() != 16 {
    return Err("dash: CENC key must be 16 bytes")
  }
  if kid is Some(value) && value.length() != 16 {
    return Err("dash: CENC kid must be 16 bytes")
  }
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (vi, ai) = match mp4_remux_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err("dash: \{e}")
  }
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let video_codec = mp4_remux_video_codec(video)
  if video_codec != "h264" && video_codec != "hevc" {
    return Err("dash: only H.264 and HEVC video are supported")
  }
  let audio_codec = dash_audio_codec(audio)
  if audio_codec != "aac" &&
    audio_codec != "opus" &&
    audio_codec != "ac3" &&
    audio_codec != "eac3" {
    return Err("dash: only AAC, Opus, AC-3 and E-AC-3 audio are supported")
  }
  if audio_codec == "opus" &&
    (
      audio.sample_rate != 48000U ||
      audio.timescale != audio.sample_rate ||
      audio.channels > 2U
    ) {
    return Err(
      "dash: Opus audio must use a 48 kHz timescale and at most 2 channels",
    )
  }
  if (audio_codec == "ac3" || audio_codec == "eac3") &&
    audio.timescale != audio.sample_rate {
    return Err("dash: AC-3/E-AC-3 audio must use its sample rate as timescale")
  }
  if video.samples.length() == 0 || audio.samples.length() == 0 {
    return Err("dash: video and audio tracks must both contain samples")
  }
  if video.timescale == 0U || audio.timescale == 0U {
    return Err("dash: MP4 track has no timescale")
  }
  let extradata = match video.extradata {
    Some(v) => v
    None => return Err("dash: video track has no codec configuration")
  }
  let ranges = match hls_segment_ranges(video, segment_time) {
    Ok(v) => v
    Err(e) => return Err("dash: \{e}")
  }
  let audio_start = if audio_codec == "aac" {
    match dash_audio_start(audio) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  } else {
    0
  }
  if audio_start >= audio.samples.length() {
    return Err("dash: audio track is fully consumed by priming")
  }
  let files : Array[(String, Bytes)] = []
  let video_init = if video_codec == "hevc" {
    match
      fmp4_hevc_init_segment(
        video.width,
        video.height,
        video.timescale.reinterpret_as_int(),
        extradata,
        cenc_kid=kid,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  } else {
    match
      fmp4_h264_init_segment(
        video.width,
        video.height,
        video.timescale.reinterpret_as_int(),
        extradata,
        cenc_kid=kid,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  let audio_init = if audio_codec == "ac3" || audio_codec == "eac3" {
    let first_frame = match hls_mp4_sample(data, audio.samples[0]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if audio_codec == "ac3" {
      match
        fmp4_ac3_init_segment(
          first_frame,
          language=audio.language,
          priming=audio.skip_samples,
          cenc_kid=kid,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    } else {
      match
        fmp4_eac3_init_segment(
          first_frame,
          language=audio.language,
          priming=audio.skip_samples,
          cenc_kid=kid,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    }
  } else if audio_codec == "opus" {
    match
      fmp4_opus_init_segment(
        audio.channels.reinterpret_as_int(),
        audio.skip_samples,
        audio.sample_rate.reinterpret_as_int(),
        audio.timescale.reinterpret_as_int(),
        language=audio.language,
        cenc_kid=kid,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  } else {
    match
      fmp4_aac_init_segment(
        audio.sample_rate.reinterpret_as_int(),
        audio.channels.reinterpret_as_int(),
        language=audio.language,
        cenc_kid=kid,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  files.push(("init-stream0.m4s", video_init))
  files.push(("init-stream1.m4s", audio_init))
  let video_timeline : Array[DashTimelineSegment] = []
  let audio_timeline : Array[DashTimelineSegment] = []
  let mut video_time = 0L
  let mut audio_time = 0L
  let mut video_bytes = 0L
  let mut audio_bytes = 0L
  let mut audio_cursor = audio_start
  let mut first = true
  for i, range in ranges {
    let (vstart, vend) = range
    let start_pts = video.samples[vstart].pts
    let end_pts = hls_range_end_pts(video, vstart, vend)
    let aend = hls_audio_range(
      audio,
      video.timescale,
      audio_cursor,
      start_pts,
      end_pts,
      first,
    )
    if aend == audio_cursor {
      return Err("dash: segment has no audio samples")
    }
    let vsamples = match dash_video_samples(data, video, vstart, vend) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let asamples = match dash_audio_samples(data, audio, audio_cursor, aend) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let sequence = i + 1
    // Keep the source DTS in tfdt, including negative H.264 reorder and Opus
    // pre-skip values. The MPD/sidx timeline below is presentation-based and
    // starts at zero.
    let video_base = video.samples[vstart].dts
    let audio_base = audio.samples[audio_cursor].dts
    let vduration = dash_sample_duration(video, vstart, vend)
    let aduration = dash_sample_duration(audio, audio_cursor, aend)
    let audio_presentation_duration = if first &&
      (audio_codec == "opus" || audio_codec == "ac3" || audio_codec == "eac3") {
      aduration - audio.skip_samples.to_int64()
    } else {
      aduration
    }
    if audio_presentation_duration <= 0L {
      return Err("dash: audio priming consumes the first audio segment")
    }
    let video_media = match key {
      Some(material) =>
        match
          fmp4_cenc_media_segment_signed(
            1, sequence, video_base, vsamples, material, vstart, 1,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      None =>
        match fmp4_media_segment_signed(1, sequence, video_base, vsamples) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
    }
    let audio_media = match key {
      Some(material) =>
        match
          fmp4_cenc_media_segment_signed(
            1, sequence, audio_base, asamples, material, audio_cursor, 2,
          ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      None =>
        match fmp4_media_segment_signed(1, sequence, audio_base, asamples) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
    }
    let video_media = match
      dash_prepend_sidx(
        video_media,
        video.timescale.reinterpret_as_int(),
        video_time,
        vduration,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let audio_media = match
      dash_prepend_sidx(
        audio_media,
        audio.timescale.reinterpret_as_int(),
        audio_time,
        audio_presentation_duration,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    files.push(("chunk-stream0-\{sequence}.m4s", video_media))
    files.push(("chunk-stream1-\{sequence}.m4s", audio_media))
    video_timeline.push(DashTimelineSegment::new(vduration, start=video_time))
    audio_timeline.push(
      DashTimelineSegment::new(audio_presentation_duration, start=audio_time),
    )
    video_time += vduration
    audio_time += audio_presentation_duration
    video_bytes += video_media.length().to_int64()
    audio_bytes += audio_media.length().to_int64()
    audio_cursor = aend
    first = false
  }
  if audio_cursor != audio.samples.length() {
    return Err("dash: not all audio samples were assigned to segments")
  }
  let video_seconds = video_time.to_double() / video.timescale.to_double()
  let audio_seconds = audio_time.to_double() / audio.timescale.to_double()
  let duration = if movie.timescale > 0U && movie.duration > 0UL {
    movie.duration.to_double() / movie.timescale.to_double()
  } else if video_seconds > audio_seconds {
    video_seconds
  } else {
    audio_seconds
  }
  let codecs = if video_codec == "hevc" {
    dash_hevc_codec(extradata)
  } else {
    dash_h264_codec(extradata)
  }
  let video_adaptation = DashTimelineAdaptation::new(
    "video",
    "video/mp4",
    codecs,
    "0",
    dash_bandwidth(video_bytes, video_seconds),
    video.timescale.to_int64(),
    1L,
    "init-stream0.m4s",
    "chunk-stream0-$Number$.m4s",
    video_timeline,
    width=video.width,
    height=video.height,
    lang=video.language,
    content_protection=if key is Some(_) { "cenc" } else { "" },
  )
  let audio_adaptation = DashTimelineAdaptation::new(
    "audio",
    "audio/mp4",
    if audio_codec == "opus" {
      "opus"
    } else if audio_codec == "ac3" {
      "ac-3"
    } else if audio_codec == "eac3" {
      "ec-3"
    } else {
      "mp4a.40.2"
    },
    "1",
    dash_bandwidth(audio_bytes, audio_seconds),
    audio.timescale.to_int64(),
    1L,
    "init-stream1.m4s",
    "chunk-stream1-$Number$.m4s",
    audio_timeline,
    sample_rate=audio.sample_rate.reinterpret_as_int(),
    lang=audio.language,
    content_protection=if key is Some(_) { "cenc" } else { "" },
  )
  let mpd = dash_write_timeline_mpd(
    [video_adaptation, audio_adaptation],
    media_duration_seconds=duration,
  )
  files.push((mpd_uri, @utf8.encode(mpd)))
  Ok({ mpd_uri, files, })
}
