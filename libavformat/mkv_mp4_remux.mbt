///|
/// Matroska/WebM to MP4 stream-copy remux: one H.264/HEVC video track plus
/// one AAC/Opus/MP3/AC-3/E-AC-3 audio track, or a single audio-only track,
/// or a single H.264/HEVC/VP9/AV1 video-only track. Coded samples, keyframes,
/// B-frame presentation timestamps, audio priming and trailing trim, and
/// file-level tags and chapters are preserved (video-only writers drop
/// tags and chapters).

///|
priv struct MkvMp4AudioInfo {
  codec : String
  sample_rate : Int32
  channels : Int32
  priming : Int32
  discard : Int32
  /// Fixed AAC frame length in samples (from DefaultDuration or 1024).
  default_samples : Int32
  aac_config : Bytes?
  audio_entry : Array[Byte]?
}

///|
fn mkv_mp4_us(ticks : Int64, time_scale : UInt64) -> Int64 {
  @libavutil.av_rescale(ticks, time_scale.reinterpret_as_int64(), 1000L)
}

///|
/// Matroska timestamp (time_scale nanoseconds per tick) in the 90 kHz MP4
/// video timescale.
fn mkv_mp4_90k(ticks : Int64, time_scale : UInt64) -> Int64 {
  @libavutil.av_rescale(mkv_mp4_us(ticks, time_scale), 90000L, 1000000L)
}

///|
fn mkv_mp4_ns_to_samples(ns : Int64, rate : Int32) -> Int32 {
  if ns <= 0L || rate <= 0 {
    0
  } else {
    @libavutil.av_rescale(ns, rate.to_int64(), 1000000000L).to_int()
  }
}

///|
fn mkv_mp4_be32(data : Bytes) -> UInt32 {
  if data.length() < 4 {
    return 0U
  }
  (data[0].to_uint() << 24) |
  (data[1].to_uint() << 16) |
  (data[2].to_uint() << 8) |
  data[3].to_uint()
}

///|
fn mkv_mp4_select_tracks(
  source : MatroskaHeader,
) -> Result[(Int32, Int32), String] {
  let mut video = -1
  let mut audio = -1
  for i, track in source.tracks {
    if track.track_type == 1UL {
      if video >= 0 {
        return Err("remux: MP4 supports only one video track")
      }
      video = i
    } else if track.track_type == 2UL {
      if audio >= 0 {
        return Err("remux: MP4 supports only one audio track")
      }
      audio = i
    } else {
      return Err("remux: MP4 subtitle tracks are not supported")
    }
  }
  if video < 0 || audio < 0 {
    return Err("remux: MP4 supports one video and one supported audio track")
  }
  Ok((video, audio))
}

///|
fn mkv_mp4_video_config(
  track : MkvTrack,
) -> Result[(String, Bytes), String] {
  match track.codec_id {
    Some("V_MPEG4/ISO/AVC") => {
      let avcc = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska H.264 track has no avcC")
      }
      Ok(("h264", avcc))
    }
    Some("V_MPEGH/ISO/HEVC") => {
      let hvcc = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska HEVC track has no hvcC")
      }
      Ok(("hevc", hvcc))
    }
    Some(other) =>
      Err("remux: MP4 supports only H.264 and HEVC video, found \{other}")
    None => Err("remux: Matroska video track has no codec id")
  }
}

///|
fn mkv_mp4_audio_config(
  track : MkvTrack,
  audio_packets : Array[Bytes],
  last_discard_ns : Int64,
) -> Result[MkvMp4AudioInfo, String] {
  match track.codec_id {
    Some("A_AAC") => {
      let config = match track.codec_priv {
        Some(v) => v
        None =>
          return Err("remux: Matroska AAC track has no AudioSpecificConfig")
      }
      let rate = track.audio.samplerate.to_int()
      let channels = track.audio.channels.to_int()
      if rate <= 0 || channels < 1 || channels > 7 {
        return Err("remux: invalid Matroska AAC parameters")
      }
      let default_samples = if track.default_duration > 0UL {
        let samples = mkv_mp4_ns_to_samples(
          track.default_duration.reinterpret_as_int64(),
          rate,
        )
        if samples > 0 {
          samples
        } else {
          1024
        }
      } else {
        1024
      }
      Ok({
        codec: "aac",
        sample_rate: rate,
        channels,
        priming: mkv_mp4_ns_to_samples(
          track.codec_delay.reinterpret_as_int64(),
          rate,
        ),
        discard: mkv_mp4_ns_to_samples(last_discard_ns, rate),
        default_samples,
        aac_config: Some(config),
        audio_entry: None,
      })
    }
    Some("A_OPUS") => {
      let extra = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska Opus track has no OpusHead")
      }
      let head = match @libavcodec.opus_parse_head(extra) {
        Ok(v) => v
        Err(_) => return Err("remux: Matroska Opus track has no valid OpusHead")
      }
      if head.channels < 1 || head.channels > 2 {
        return Err("remux: MP4 Opus supports 1 or 2 channels")
      }
      Ok({
        codec: "opus",
        sample_rate: 48000,
        channels: head.channels,
        priming: head.pre_skip,
        discard: mkv_mp4_ns_to_samples(last_discard_ns, 48000),
        default_samples: 0,
        aac_config: None,
        audio_entry: None,
      })
    }
    Some("A_MPEG/L3") => {
      let first = audio_packets[0]
      let hdr = match
        @libavcodec.avpriv_mpegaudio_decode_header(mkv_mp4_be32(first)) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid Matroska MP3 frame")
      }
      let rate = if track.audio.samplerate.to_int() > 0 {
        track.audio.samplerate.to_int()
      } else {
        hdr.sample_rate
      }
      let channels = if track.audio.channels.to_int() > 0 {
        track.audio.channels.to_int()
      } else {
        hdr.nb_channels
      }
      if rate <= 0 || channels < 1 || channels > 7 {
        return Err("remux: invalid Matroska MP3 parameters")
      }
      Ok({
        codec: "mp3",
        sample_rate: rate,
        channels,
        priming: mkv_mp4_ns_to_samples(
          track.codec_delay.reinterpret_as_int64(),
          rate,
        ),
        discard: mkv_mp4_ns_to_samples(last_discard_ns, rate),
        default_samples: 0,
        aac_config: None,
        audio_entry: None,
      })
    }
    Some("A_AC3") | Some("A_EAC3") => {
      let eac3 = track.codec_id == Some("A_EAC3")
      let first = audio_packets[0]
      let hdr = match @libavcodec.ac3_parse_header(first) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      if eac3 {
        if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
          return Err("remux: frame is not an independent E-AC-3 frame")
        }
      } else if hdr.bitstream_id > 10 {
        return Err("remux: E-AC-3 frame in an AC-3 track")
      }
      let rate = hdr.sample_rate
      let channels = hdr.channels
      let entry = if eac3 { mp4_eac3_entry(hdr) } else { mp4_ac3_entry(hdr) }
      Ok({
        codec: if eac3 { "eac3" } else { "ac3" },
        sample_rate: rate,
        channels,
        priming: mkv_mp4_ns_to_samples(
          track.codec_delay.reinterpret_as_int64(),
          rate,
        ),
        discard: mkv_mp4_ns_to_samples(last_discard_ns, rate),
        default_samples: 0,
        aac_config: None,
        audio_entry: Some(entry),
      })
    }
    Some(other) =>
      Err(
        "remux: MP4 supports only AAC, Opus, MP3, AC-3 and E-AC-3 audio, found \{other}",
      )
    None => Err("remux: Matroska audio track has no codec id")
  }
}

///|
/// Per-presentation-timestamp video frame durations in the 90 kHz timescale,
/// derived from neighbouring distinct timestamps (the last frame repeats the
/// previous gap).
fn mkv_mp4_video_pts_durations(
  video_packets : Array[MkvPacket],
  time_scale : UInt64,
  fallback : Int64,
) -> Map[Int64, Int64] {
  let pts_ticks : Array[Int64] = []
  for packet in video_packets {
    if packet.pts >= 0L {
      pts_ticks.push(packet.pts)
    }
  }
  pts_ticks.sort()
  let unique : Array[Int64] = []
  for p in pts_ticks {
    if unique.length() == 0 || unique[unique.length() - 1] != p {
      unique.push(p)
    }
  }
  let durations : Map[Int64, Int64] = Map([])
  if unique.length() >= 2 {
    let pts90 : Array[Int64] = Array::make(unique.length(), 0L)
    for i in 0..<unique.length() {
      pts90[i] = mkv_mp4_90k(unique[i], time_scale)
    }
    for i in 0..<(unique.length() - 1) {
      let d = pts90[i + 1] - pts90[i]
      durations[unique[i]] = if d > 0L { d } else { fallback }
    }
    let last = unique.length() - 1
    let prev = pts90[last] - pts90[last - 1]
    durations[unique[last]] = if prev > 0L { prev } else { fallback }
  }
  durations
}

///|
/// Stream-copy a Matroska/WebM file into MP4: one H.264/HEVC video track
/// plus one AAC/Opus/MP3/AC-3/E-AC-3 audio track, a single audio-only
/// AAC/Opus/MP3/AC-3/E-AC-3 track, or a single video-only
/// H.264/HEVC/VP9/AV1 track.
pub fn av_matroska_to_mp4(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.tracks.length() == 1 && source.tracks[0].track_type == 2UL {
    return mkv_audio_only_to_mp4(source, 0)
  }
  if source.tracks.length() == 1 && source.tracks[0].track_type == 1UL {
    return mkv_video_only_to_mp4(source, 0)
  }
  let (vi, ai) = match mkv_mp4_select_tracks(source) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video = source.tracks[vi]
  let audio_track = source.tracks[ai]
  let (video_codec, avcc) = match mkv_mp4_video_config(video) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let width = video.video.pixel_width.to_int()
  let height = video.video.pixel_height.to_int()
  if width <= 0 || height <= 0 {
    return Err("remux: Matroska video track has no dimensions")
  }
  let video_packets : Array[MkvPacket] = []
  let audio_packets : Array[Bytes] = []
  let mut last_discard_ns = 0L
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if packet.stream_index == ai {
      audio_packets.push(packet.data)
      last_discard_ns = packet.discard_padding
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: Matroska video track has no packets")
  }
  if audio_packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  let audio = match mkv_mp4_audio_config(
    audio_track,
    audio_packets,
    last_discard_ns,
  ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mux = match
    mp4_av_muxer_new(
      width,
      height,
      avcc,
      audio.sample_rate,
      audio.channels,
      aac_priming=audio.priming,
      audio_discard_padding=audio.discard,
      audio_entry=audio.audio_entry,
      aac_config=audio.aac_config,
      audio_codec=audio.codec,
      video_codec~,
      video_language=video.language,
      audio_language=audio_track.language,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(source.metadata.map(pair => (pair.0.to_lower(), pair.1)))
  let chapters : Array[Mp4Chapter] = []
  for chapter in source.chapters {
    chapters.push(mp4_chapter_new(chapter.start_ns / 100L, chapter.title))
  }
  mux.set_chapters(chapters)
  let fallback_duration = if video.default_duration > 0UL {
    let d = @libavutil.av_rescale(
      video.default_duration.reinterpret_as_int64(),
      90000L,
      1000000000L,
    )
    if d > 0L {
      d
    } else {
      3000L
    }
  } else if video.video.frame_rate > 0.0 {
    let d = (90000.0 / video.video.frame_rate).round().to_int64()
    if d > 0L {
      d
    } else {
      3000L
    }
  } else {
    3000L
  }
  let durations = mkv_mp4_video_pts_durations(
    video_packets,
    source.time_scale,
    fallback_duration,
  )
  let mut dts = 0L
  for packet in video_packets {
    let pts = if packet.pts >= 0L {
      mkv_mp4_90k(packet.pts, source.time_scale)
    } else {
      dts
    }
    let duration = match durations.get(packet.pts) {
      Some(d) => d
      None => fallback_duration
    }
    let duration = if duration > 0L { duration } else { fallback_duration }
    let cts = pts - dts
    if duration > 2147483647L || cts < -2147483648L || cts > 2147483647L {
      return Err("remux: Matroska video timestamp exceeds 32-bit range")
    }
    if mux.write_video(
      packet.data,
      duration=duration.to_int(),
      keyframe=packet.is_keyframe,
      cts=cts.to_int(),
    )
      is Err(e) {
      return Err(e)
    }
    dts = dts + duration
  }
  for packet in audio_packets {
    let duration = match mkv_mp4_audio_packet_duration(
      audio.codec,
      packet,
      audio.default_samples,
    ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if duration <= 0 {
      return Err("remux: invalid MP4 audio packet duration")
    }
    if mux.write_audio(packet, duration~) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Samples in one Matroska audio packet for MP4 sample tables.
fn mkv_mp4_audio_packet_duration(
  codec : String,
  packet : Bytes,
  default_samples : Int32,
) -> Result[Int32, String] {
  match codec {
    "aac" => Ok(default_samples)
    "opus" => {
      let parsed = match @opus_shared.opus_parse_packet(packet) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid Opus packet: \{e}")
      }
      Ok(parsed.total_samples())
    }
    "mp3" => {
      let hdr = match
        @libavcodec.avpriv_mpegaudio_decode_header(mkv_mp4_be32(packet)) {
        Ok(v) => v
        Err(_) => return Err("remux: invalid Matroska MP3 frame")
      }
      Ok(
        if hdr.layer == 1 {
          384
        } else if hdr.layer == 2 {
          1152
        } else if hdr.lsf != 0 {
          576
        } else {
          1152
        },
      )
    }
    _ => {
      let hdr = match @libavcodec.ac3_parse_header(packet) {
        Ok(v) => v
        Err(e) => return Err("remux: invalid AC-3/E-AC-3 audio frame: \{e}")
      }
      Ok(hdr.num_blocks * 256)
    }
  }
}

///|
/// Stream-copy a single audio-only Matroska audio track (AAC/Opus/MP3/
/// AC-3/E-AC-3) into MP4, preserving priming and trailing trim.
fn mkv_audio_only_to_mp4(
  source : MatroskaHeader,
  ai : Int32,
) -> Result[Bytes, String] {
  let track = source.tracks[ai]
  let audio_packets : Array[MkvPacket] = []
  let audio_data : Array[Bytes] = []
  let mut last_discard_ns = 0L
  for packet in source.packets {
    if packet.stream_index == ai {
      audio_packets.push(packet)
      audio_data.push(packet.data)
      last_discard_ns = packet.discard_padding
    }
  }
  if audio_packets.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  let audio = match mkv_mp4_audio_config(track, audio_data, last_discard_ns) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sample_rate = audio.sample_rate
  let channels = audio.channels
  match audio.codec {
    "opus" => {
      let extra = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska Opus track has no OpusHead")
      }
      let head = match @libavcodec.opus_parse_head(extra) {
        Ok(v) => v
        Err(_) => return Err("remux: Matroska Opus track has no valid OpusHead")
      }
      let input_rate = if head.input_sample_rate > 0U {
        head.input_sample_rate.reinterpret_as_int()
      } else {
        48000
      }
      let mux = match
        mp4_opus_muxer_new(
          channels=channels,
          pre_skip=audio.priming,
          input_sample_rate=input_rate,
          timescale=48000,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let mut total = 0L
      for packet in audio_packets {
        let duration = match mkv_mp4_audio_packet_duration(
          "opus",
          packet.data,
          0,
        ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        total += duration.to_int64()
        if mux.write_packet(packet.data) is Err(e) {
          return Err(e)
        }
      }
      let valid = total - audio.priming.to_int64() - audio.discard.to_int64()
      if valid <= 0L {
        return Err("remux: Matroska Opus track has no presentation samples")
      }
      mux.finish_trimmed(valid)
    }
    "mp3" => {
      let object_type = if sample_rate > 24000 { 0x6B } else { 0x69 }
      let entry = mp4_mp3_entry(sample_rate, channels, object_type)
      let mux = match
        mp4_audio_muxer_new(
          entry,
          sample_rate,
          channels,
          priming=audio.priming,
          audio_discard_padding=audio.discard,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let duration = match mkv_mp4_audio_packet_duration(
          "mp3",
          packet.data,
          audio.default_samples,
        ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if duration <= 0 {
          return Err("remux: invalid MP4 audio packet duration")
        }
        if mux.write_packet(packet.data, duration~) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "aac" => {
      let config = match audio.aac_config {
        Some(v) => v
        None =>
          return Err("remux: Matroska AAC track has no AudioSpecificConfig")
      }
      let entry = mp4_av_aac_entry(sample_rate, channels, config~)
      let mux = match
        mp4_audio_muxer_new(
          entry,
          sample_rate,
          channels,
          priming=audio.priming,
          audio_discard_padding=audio.discard,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let duration = audio.default_samples
        if duration <= 0 {
          return Err("remux: invalid MP4 audio packet duration")
        }
        if mux.write_packet(packet.data, duration~) is Err(e) {
          return Err(e)
        }
      }
      Ok(mux.finish())
    }
    "ac3" | "eac3" => {
      let entry = match audio.audio_entry {
        Some(v) => v
        None => return Err("remux: invalid MP4 audio entry")
      }
      let mux = match
        mp4_audio_muxer_new(
          entry,
          sample_rate,
          channels,
          priming=audio.priming,
          audio_discard_padding=audio.discard,
          language=track.language,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for packet in audio_packets {
        let duration = match mkv_mp4_audio_packet_duration(
          audio.codec,
          packet.data,
          audio.default_samples,
        ) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if duration <= 0 {
          return Err("remux: invalid MP4 audio packet duration")
        }
        if mux.write_packet(packet.data, duration~) is Err(e) {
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
/// Video codec configuration for a single video-only Matroska track.
fn mkv_mp4_video_only_config(
  track : MkvTrack,
) -> Result[(String, Bytes), String] {
  match track.codec_id {
    Some("V_MPEG4/ISO/AVC") => {
      let avcc = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska H.264 track has no avcC")
      }
      Ok(("h264", avcc))
    }
    Some("V_MPEGH/ISO/HEVC") => {
      let hvcc = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska HEVC track has no hvcC")
      }
      Ok(("hevc", hvcc))
    }
    Some("V_VP9") => {
      let config = match track.codec_priv {
        Some(v) if v.length() >= 8 => v
        Some(v) if v.length() == 4 =>
          Bytes::from_array([
            v[0], 0, 0, 0, v[1], v[2], v[3], 2, 2, 2, 0, 0,
          ])
        Some(_) => return Err("remux: Matroska VP9 track has an invalid vpcC")
        None => Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0])
      }
      Ok(("vp9", config))
    }
    Some("V_AV1") => {
      let av1c = match track.codec_priv {
        Some(v) => v
        None => return Err("remux: Matroska AV1 track has no av1C")
      }
      if av1c.length() < 4 {
        return Err("remux: Matroska AV1 track has an invalid av1C")
      }
      Ok(("av1", av1c))
    }
    Some(other) =>
      Err(
        "remux: MP4 supports only H.264, HEVC, VP9 and AV1 video, found \{other}",
      )
    None => Err("remux: Matroska video track has no codec id")
  }
}

///|
/// Stream-copy a single video-only Matroska/WebM track into MP4.
/// The single-track writers do not carry file tags or chapters.
fn mkv_video_only_to_mp4(
  source : MatroskaHeader,
  vi : Int32,
) -> Result[Bytes, String] {
  let video = source.tracks[vi]
  let (video_codec, config) = match mkv_mp4_video_only_config(video) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let width = video.video.pixel_width.to_int()
  let height = video.video.pixel_height.to_int()
  if width <= 0 || height <= 0 {
    return Err("remux: Matroska video track has no dimensions")
  }
  let video_packets : Array[MkvPacket] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: Matroska video track has no packets")
  }
  let fallback_duration = if video.default_duration > 0UL {
    let d = @libavutil.av_rescale(
      video.default_duration.reinterpret_as_int64(),
      90000L,
      1000000000L,
    )
    if d > 0L {
      d
    } else {
      3000L
    }
  } else if video.video.frame_rate > 0.0 {
    let d = (90000.0 / video.video.frame_rate).round().to_int64()
    if d > 0L {
      d
    } else {
      3000L
    }
  } else {
    3000L
  }
  let durations = mkv_mp4_video_pts_durations(
    video_packets,
    source.time_scale,
    fallback_duration,
  )
  let payloads : Array[Bytes] = []
  let durs : Array[Int32] = []
  let cts_values : Array[Int32] = []
  let keys : Array[Bool] = []
  let mut dts = 0L
  for packet in video_packets {
    let pts = if packet.pts >= 0L {
      mkv_mp4_90k(packet.pts, source.time_scale)
    } else {
      dts
    }
    let duration = match durations.get(packet.pts) {
      Some(d) => d
      None => fallback_duration
    }
    let duration = if duration > 0L { duration } else { fallback_duration }
    let cts = pts - dts
    if duration > 2147483647L || cts < -2147483648L || cts > 2147483647L {
      return Err("remux: Matroska video timestamp exceeds 32-bit range")
    }
    payloads.push(packet.data)
    durs.push(duration.to_int())
    cts_values.push(cts.to_int())
    keys.push(packet.is_keyframe)
    dts = dts + duration
  }
  match video_codec {
    "h264" => {
      let mux = match
        mp4_h264_muxer_new(
          width,
          height,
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
          duration=durs[i],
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
          width,
          height,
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
          duration=durs[i],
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
          width,
          height,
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
          duration=durs[i],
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
          width,
          height,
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
          duration=durs[i],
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
