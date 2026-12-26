///|
/// In-memory DASH VOD packaging for an H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4
/// input. Video and audio use separate fMP4 Representations with explicit
/// SegmentTimelines. Optional CENC AES-CTR encryption writes encrypted sample
/// entries, per-fragment `senc` metadata and MPD `ContentProtection`.

///|
/// A complete DASH package. `files` contains the MPD, initialization segments
/// and numbered media segments, all relative to one output directory.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub struct DashPackage {
  mpd_uri : String
  files : Array[(String, Bytes)]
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
  let writer = @patented_format_encode.dash_vod_writer_new(
    video_init,
    audio_init,
    video_timescale=video.timescale.reinterpret_as_int(),
    audio_timescale=audio.timescale.reinterpret_as_int(),
  )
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
    if writer.write_segment(
      video_media,
      vduration,
      audio_media,
      audio_presentation_duration,
    ) is Err(e) {
      return Err(e)
    }
    audio_cursor = aend
    first = false
  }
  if audio_cursor != audio.samples.length() {
    return Err("dash: not all audio samples were assigned to segments")
  }
  let duration = if movie.timescale > 0U && movie.duration > 0UL {
    Some(movie.duration.to_double() / movie.timescale.to_double())
  } else {
    None
  }
  let files = writer.finish(
    mpd_uri,
    duration,
    video_codec~,
    video_extradata=extradata,
    video_width=video.width,
    video_height=video.height,
    video_language=video.language,
    audio_codec~,
    audio_rate=audio.sample_rate.reinterpret_as_int(),
    audio_language=audio.language,
    encrypted=key is Some(_),
  )
  Ok({ mpd_uri, files, })
}
