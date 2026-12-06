///|
/// MP4 to MPEG-TS stream copy, following the H.264/HEVC and AAC
/// packetization in FFmpeg 9.0.3's `mpegtsenc.c`, `h264_mp4toannexb.c`,
/// `hevc_mp4toannexb.c`, and `adtsenc.c`.
///
/// The original FFmpeg code and this port are LGPL-2.1-or-later.

///|
priv struct Mp4TsVideoConfig {
  hevc : Bool
  length_size : Int32
  parameter_sets : Bytes
}

///|
fn mp4_ts_video_config(track : Mp4Track) -> Result[Mp4TsVideoConfig, String] {
  let hevc = match mp4_remux_video_codec(track) {
    "h264" => false
    "hevc" => true
    _ => return Err("remux: MP4 to MPEG-TS requires H.264 or HEVC video")
  }
  guard track.extradata is Some(extra) &&
    extra.length() > 0 &&
    extra[0] == b'\x01' else {
    return Err("remux: MP4 video has no valid avcC or hvcC")
  }
  let parameter_sets = match
    (if hevc {
      hls_hvcc_params(extra, zero_byte=true)
    } else {
      hls_avcc_params(extra, zero_byte=true)
    }) {
    Ok(sets) => sets
    Err(error) => return Err(error)
  }
  let length_size = (extra[if hevc { 21 } else { 4 }].to_int() & 3) + 1
  Ok({ hevc, length_size, parameter_sets, })
}

///|
fn Mp4TsVideoConfig::annexb(
  self : Mp4TsVideoConfig,
  data : Bytes,
  random_access : Bool,
) -> Result[Bytes, String] {
  let nals : Array[(Int32, Int32)] = []
  let mut aud : (Int32, Int32)? = None
  let mut parameter_mask = 0
  let mut before_vcl = true
  let mut offset = 0
  while offset < data.length() {
    guard self.length_size <= data.length() - offset else {
      return Err("remux: truncated MP4 video NAL length")
    }
    let mut length = 0U
    for i in 0..<self.length_size {
      length = (length << 8) | data[offset + i].to_uint()
    }
    offset += self.length_size
    let header_size = if self.hevc { 2U } else { 1U }
    guard length >= header_size &&
      length <= (data.length() - offset).reinterpret_as_uint() else {
      return Err("remux: invalid MP4 video NAL length")
    }
    let size = length.reinterpret_as_int()
    let header = data[offset].to_int()
    let kind = if self.hevc { (header >> 1) & 63 } else { header & 31 }
    let aud_kind = if self.hevc { 35 } else { 9 }
    if kind == aud_kind && aud is None {
      aud = Some((offset, size))
    } else {
      nals.push((offset, size))
    }
    if before_vcl {
      if self.hevc {
        if kind >= 32 && kind <= 34 {
          parameter_mask = parameter_mask | (1 << (kind - 32))
        }
        before_vcl = kind >= 32
      } else {
        if kind == 7 || kind == 8 {
          parameter_mask = parameter_mask | (1 << (kind - 7))
        }
        before_vcl = kind < 1 || kind > 5
      }
    }
    offset += size
  }
  guard !nals.is_empty() else { return Err("remux: empty video access unit") }
  // Annex B access units start with an AUD. Keep any in-band parameter sets
  // and SEI, and fill in configuration at random-access points if necessary.
  let out : Array[Byte] = []
  match aud {
    Some((start, size)) =>
      hls_annexb_nal(out, data, start, size, zero_byte=true)
    None =>
      if self.hevc {
        hls_annexb_nal(out, b"\x46\x01\x50", 0, 3, zero_byte=true)
      } else {
        hls_annexb_nal(out, b"\x09\xf0", 0, 2, zero_byte=true)
      }
  }
  if random_access && parameter_mask != (if self.hevc { 7 } else { 3 }) {
    out.append(self.parameter_sets.to_array()[:])
  }
  for nal in nals {
    let (start, size) = nal
    hls_annexb_nal(out, data, start, size, zero_byte=true)
  }
  Ok(Bytes::from_array(out))
}

///|
fn mp4_ts_muxer(
  video : Mp4TsVideoConfig,
  audio : Mp4Track?,
) -> Result[TsMuxer, String] {
  let video_stream_type = if video.hevc { 0x24 } else { 0x1b }
  guard audio is Some(track) else {
    return Ok(ts_muxer_new(video_stream_type~, audio=false))
  }
  let audio_stream_type = match mp4_remux_audio_codec(track) {
    "aac" => 0x0f
    "ac3" => 0x81
    "eac3" => 0x87
    _ =>
      return Err("remux: MP4 to MPEG-TS accepts AAC-LC, AC-3 or E-AC-3 audio")
  }
  let mux = ts_muxer_new(
    video_stream_type~,
    audio_stream_type~,
    audio_language=if track.language == "und" { "" } else { track.language },
  )
  if audio_stream_type == 0x0f {
    guard track.extradata is Some(asc) && asc.length() >= 2 else {
      return Err("remux: MP4 AAC track has no AudioSpecificConfig")
    }
    let config = @libavcodec.new_mpeg4_audio_config()
    match @libavcodec.ff_mpeg4audio_get_config(config, asc, true) {
      Err(error) =>
        return Err("remux: invalid AAC AudioSpecificConfig: \{error}")
      Ok(_) => ()
    }
    guard config.object_type == 2 &&
      config.sbr != 1 &&
      config.ps != 1 &&
      !config.frame_length_short &&
      config.sampling_index < 13 &&
      config.chan_config >= 1 &&
      config.chan_config <= 7 else {
      return Err("remux: AAC needs an ADTS-compatible AAC-LC configuration")
    }
    if mux.enable_adts(config.sample_rate, config.chan_config) is Err(error) {
      return Err(error)
    }
  }
  Ok(mux)
}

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
  let config = match mp4_ts_video_config(video) {
    Ok(config) => config
    Err(error) => return Err(error)
  }
  let mux = match mp4_ts_muxer(config, audio) {
    Ok(mux) => mux
    Err(error) => return Err(error)
  }
  mp4_ts_write(data, mux, config, video, audio)
}
