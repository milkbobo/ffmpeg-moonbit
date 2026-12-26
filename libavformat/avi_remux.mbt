///|
/// Stream-copy remux into AVI: one H.264 video track with optional one AAC
/// or MP3 audio track, a video-only H.264 track, or an audio-only AAC/MP3
/// track. H.264 samples are stored as Annex B access units with in-band
/// parameter sets (AVI carries no video extradata); AAC carries the
/// AudioSpecificConfig in the WAVEFORMATEX and MP3 stores MPEG Layer III
/// frames. AVI has no presentation timestamps or edit lists, so B-frame
/// reorder timing and AAC priming/trailing trim are not representable.

///|
/// Reduce a period fraction to the `(scale, rate)` pair AVI stores in
/// `strh`; a frame lasts `scale / rate` seconds.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn avi_remux_reduce(num : Int64, den : Int64) -> (Int32, Int32) {
  if num <= 0L || den <= 0L {
    return (1, 25)
  }
  let g = avi_mux_gcd(num, den)
  let n = num / g
  let d = den / g
  if n <= 0L || d <= 0L || n > 2147483647L || d > 2147483647L {
    return (1, 25)
  }
  (n.to_int(), d.to_int())
}

///|
fn avi_remux_be32_at(data : Bytes, pos : Int32) -> UInt32 {
  if pos + 4 > data.length() {
    return 0U
  }
  (data[pos].to_uint() << 24) |
  (data[pos + 1].to_uint() << 16) |
  (data[pos + 2].to_uint() << 8) |
  data[pos + 3].to_uint()
}

///|
/// First MP3 frame parameters as `(sample_rate, channels, frame_samples)`.
fn avi_remux_mp3_info(data : Bytes) -> Result[(Int32, Int32, Int32), String] {
  let word = avi_remux_be32_at(data, 0)
  if !@libavcodec.ff_mpa_check_header(word) {
    return Err("remux: invalid AVI MP3 frame")
  }
  let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
    Ok(v) => v
    Err(_) => return Err("remux: invalid AVI MP3 frame")
  }
  if hdr.layer != 3 {
    return Err("remux: AVI MP3 audio requires Layer III")
  }
  let samples = if hdr.lsf != 0 { 576 } else { 1152 }
  Ok((hdr.sample_rate, hdr.nb_channels, samples))
}

///|
/// AAC AudioSpecificConfig parameters as `(sample_rate, channels, frame_samples)`.
fn avi_remux_aac_info(asc : Bytes) -> Result[(Int32, Int32, Int32), String] {
  let cfg = match @patented_format_decode.aac_container_config(asc) {
    Ok(v) => v
    Err(_) => return Err("remux: invalid AVI AAC AudioSpecificConfig")
  }
  let frame_samples = if cfg.frame_length > 0 { cfg.frame_length } else { 1024 }
  Ok((cfg.sample_rate, cfg.channels, frame_samples))
}

///|
fn avi_remux_audio_config(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  frame_samples : Int32,
  extradata : Bytes,
) -> Result[AviAudioStreamConfig, String] {
  if sample_rate <= 0 || channels < 1 || channels > 7 {
    return Err("remux: invalid AVI audio parameters")
  }
  let frame_samples = if frame_samples > 0 { frame_samples } else { 1 }
  if codec == "aac" {
    if extradata.length() < 2 || extradata.length() > 64 {
      return Err("remux: AVI AAC track has no AudioSpecificConfig")
    }
    Ok(
      AviAudioStreamConfig::new(
        "aac",
        sample_rate,
        channels,
        bits_per_sample=16,
        frame_size=frame_samples,
        extradata~,
      ),
    )
  } else if codec == "mp3" {
    Ok(
      AviAudioStreamConfig::new(
        "mp3",
        sample_rate,
        channels,
        bits_per_sample=0,
        frame_size=frame_samples,
        block_align=1152,
        extradata=b"",
      ),
    )
  } else {
    Err("remux: AVI supports only AAC and MP3 audio, found \{codec}")
  }
}

///|
/// Validated audio stream payload for AVI muxing.
priv struct AviRemuxAudio {
  codec : String
  sample_rate : Int32
  channels : Int32
  frame_samples : Int32
  extradata : Bytes
  frames : Array[Bytes]
}

///|
/// Write an audio-only AVI file from one AAC or MP3 track.
fn avi_remux_write_audio_only(
  audio : AviRemuxAudio,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  if audio.frames.length() == 0 {
    return Err("remux: AVI audio track has no frames")
  }
  let cfg = match
    avi_remux_audio_config(
      audio.codec,
      audio.sample_rate,
      audio.channels,
      audio.frame_samples,
      audio.extradata,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  av_avi_mux_audio(cfg, audio.frames, tags~)
}

///|
/// Write the merged video and audio chunks in presentation-time order so
/// the file stays interleaved like an FFmpeg AVI.
fn avi_remux_write(
  width : Int32,
  height : Int32,
  frame_rate : (Int32, Int32),
  video_frames : Array[(Bytes, Bool)],
  audio : AviRemuxAudio,
  tags : Array[(String, String)],
  video_tag~ : UInt32 = 0U,
) -> Result[Bytes, String] {
  if width <= 0 || height <= 0 {
    return Err("remux: AVI video track has no dimensions")
  }
  if video_frames.length() == 0 {
    return Err("remux: AVI video track has no frames")
  }
  if audio.frames.length() == 0 {
    return Err("remux: AVI audio track has no frames")
  }
  let audio_cfg = match
    avi_remux_audio_config(
      audio.codec,
      audio.sample_rate,
      audio.channels,
      audio.frame_samples,
      audio.extradata,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tag = if video_tag != 0U { video_tag } else { avi_mux_tag("H264") }
  let vcfg = AviVideoStreamConfig::new(tag, width, height, frame_rate~)
  let mux = match AviMuxer::new([audio_cfg], tags~, video=Some(vcfg)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (vscale, vrate) = frame_rate
  let a_period = if audio.frame_samples > 0 {
    audio.frame_samples
  } else {
    1
  }
  let mut vi = 0
  let mut ai = 0
  while vi < video_frames.length() || ai < audio.frames.length() {
    let write_video = if vi >= video_frames.length() {
      false
    } else if ai >= audio.frames.length() {
      true
    } else {
      let vtime = vi.to_int64() *
        vscale.to_int64() *
        audio.sample_rate.to_int64()
      let atime = ai.to_int64() * a_period.to_int64() * vrate.to_int64()
      vtime <= atime
    }
    if write_video {
      let (frame, keyframe) = video_frames[vi]
      if mux.write_packet(0, frame, is_keyframe=keyframe) is Err(e) {
        return Err(e)
      }
      vi += 1
    } else {
      if mux.write_packet(1, audio.frames[ai]) is Err(e) {
        return Err(e)
      }
      ai += 1
    }
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an MP4 file with one H.264 video track and one AAC/MP3
/// audio track into AVI.
pub fn av_mp4_to_avi(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if movie.tracks.length() == 1 &&
    movie.tracks[0].media_type is Video &&
    movie.tracks[0].cenc_scheme == 0U {
    let video = movie.tracks[0]
    let (width, height, frame_rate, video_frames) = match
      avi_remux_mp4_video(data, video) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return avi_remux_write_video_only(
      width,
      height,
      frame_rate,
      video_frames,
      movie.metadata,
    )
  }
  if movie.tracks.length() == 1 &&
    movie.tracks[0].media_type is Audio &&
    movie.tracks[0].cenc_scheme == 0U {
    let audio = match avi_remux_mp4_audio(data, movie.tracks[0]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return avi_remux_write_audio_only(audio, movie.metadata)
  }
  let (vi, ai) = match mp4_remux_tracks(movie) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let (width, height, frame_rate, video_frames) = match
    avi_remux_mp4_video(data, video) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let audio_info = match avi_remux_mp4_audio(data, audio) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  avi_remux_write(
    width,
    height,
    frame_rate,
    video_frames,
    audio_info,
    movie.metadata,
  )
}

///|
/// Stream-copy a Matroska/WebM file with one H.264 video track and one
/// AAC/MP3 audio track into AVI.
pub fn av_matroska_to_avi(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for i, track in source.tracks {
    if track.track_type == 1UL {
      if vi >= 0 {
        return Err("remux: Matroska supports only one video track")
      }
      vi = i
    } else if track.track_type == 2UL {
      if ai >= 0 {
        return Err("remux: Matroska supports only one audio track")
      }
      ai = i
    } else {
      return Err("remux: Matroska supports only video and audio tracks")
    }
  }
  if vi < 0 {
    if ai < 0 {
      return Err("remux: Matroska has no video or audio track")
    }
    let audio_frames : Array[Bytes] = []
    for packet in source.packets {
      if packet.stream_index == ai && packet.data.length() > 0 {
        audio_frames.push(packet.data)
      }
    }
    let audio_info = match
      avi_remux_mkv_audio(source.tracks[ai], audio_frames) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return avi_remux_write_audio_only(audio_info, source.metadata)
  }
  if ai < 0 {
    let (width, height, frame_rate, video_frames) = match
      avi_remux_mkv_video(source, vi) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return avi_remux_write_video_only(
      width,
      height,
      frame_rate,
      video_frames,
      source.metadata,
    )
  }
  let video = source.tracks[vi]
  let audio = source.tracks[ai]
  match video.codec_id {
    Some("V_MPEG4/ISO/AVC") => ()
    Some(other) =>
      return Err("remux: AVI supports only H.264 video, found \{other}")
    None => return Err("remux: Matroska video track has no codec id")
  }
  let avcc = match video.codec_priv {
    Some(v) if v.length() >= 7 => v
    _ => return Err("remux: Matroska H.264 track has no avcC")
  }
  let video_packets : Array[MkvPacket] = []
  let audio_frames : Array[Bytes] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if packet.stream_index == ai && packet.data.length() > 0 {
      audio_frames.push(packet.data)
    }
  }
  if video_packets.length() == 0 {
    return Err("remux: Matroska video track has no packets")
  }
  let audio_info = match avi_remux_mkv_audio(audio, audio_frames) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let video_frames : Array[(Bytes, Bool)] = []
  for packet in video_packets {
    if packet.data.length() == 0 {
      continue
    }
    let annexb = match hls_h264_annexb(avcc, packet.data) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    video_frames.push((annexb, packet.is_keyframe))
  }
  let mut frame_rate = (1, 25)
  let mut have_fps = false
  if video.default_duration > 0UL {
    frame_rate = avi_remux_reduce(
      video.default_duration.reinterpret_as_int64(),
      1000000000L,
    )
    have_fps = true
  }
  if !have_fps {
    let pts_values : Array[Int64] = []
    for packet in video_packets {
      if packet.pts >= 0L {
        pts_values.push(packet.pts)
      }
    }
    pts_values.sort()
    if pts_values.length() >= 2 {
      let mut best = 0L
      for i in 1..<pts_values.length() {
        let gap = pts_values[i] - pts_values[i - 1]
        if gap > 0L && (best == 0L || gap < best) {
          best = gap
        }
      }
      if best > 0L {
        frame_rate = avi_remux_reduce(
          best,
          source.time_scale.reinterpret_as_int64(),
        )
      }
    }
  }
  avi_remux_write(
    video.video.pixel_width.to_int(),
    video.video.pixel_height.to_int(),
    frame_rate,
    video_frames,
    audio_info,
    source.metadata,
  )
}

///|
/// Stream-copy an MPEG-TS file with one H.264 video track and one AAC/MP3
/// audio track into AVI.
pub fn av_mpegts_to_avi(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut vi = -1
  let mut ai = -1
  for i, stream in source.streams {
    if stream.codec_type == "video" {
      if vi >= 0 {
        return Err("remux: MPEG-TS supports only one video track")
      }
      vi = i
    } else if stream.codec_type == "audio" {
      if ai >= 0 {
        return Err("remux: MPEG-TS supports only one audio track")
      }
      ai = i
    } else {
      return Err("remux: MPEG-TS supports only video and audio streams")
    }
  }
  if vi < 0 && ai < 0 {
    return Err("remux: MPEG-TS has no video or audio track")
  }
  let video_packets : Array[TsPacket] = []
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == vi {
      video_packets.push(packet)
    } else if packet.stream_index == ai {
      audio_packets.push(packet)
    }
  }
  if ai >= 0 && audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  if vi < 0 {
    let audio_info = match
      avi_remux_ts_audio(source.streams[ai], audio_packets) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return avi_remux_write_audio_only(audio_info, [])
  }
  let video_codec = match source.streams[vi].codec {
    "h264" => "h264"
    other =>
      return Err("remux: AVI supports only H.264 video, found \{other}")
  }
  if video_packets.length() == 0 {
    return Err("remux: MPEG-TS video track has no packets")
  }
  let sps_list : Array[Bytes] = []
  let pps_list : Array[Bytes] = []
  for packet in video_packets {
    for nal in ts_mkv_annexb_nals(packet.payload) {
      let t = ts_mkv_nal_type(video_codec, nal)
      if t == 7 && !sps_list.contains(nal) {
        sps_list.push(nal)
      } else if t == 8 && !pps_list.contains(nal) {
        pps_list.push(nal)
      }
    }
  }
  if sps_list.length() == 0 || pps_list.length() == 0 {
    return Err("remux: MPEG-TS video has no parameter sets")
  }
  if sps_list[0].length() < 4 {
    return Err("remux: invalid MPEG-TS H.264 SPS")
  }
  let config = ts_mkv_build_avcc(sps_list, pps_list)
  let params = codec_parameters_from_extradata(
    video_codec,
    Some(config),
    0,
    0,
    0,
    0,
  )
  let width = params.width
  let height = params.height
  if width <= 0 || height <= 0 {
    return Err("remux: MPEG-TS video track has no dimensions")
  }
  let video_frames : Array[(Bytes, Bool)] = []
  let dts_values : Array[Int64] = []
  for packet in video_packets {
    let nals = ts_mkv_annexb_nals(packet.payload)
    let body : Array[Byte] = []
    for nal in nals {
      let t = ts_mkv_nal_type(video_codec, nal)
      if t != 7 && t != 8 {
        let len = nal.length()
        body.push(((len >> 24) & 0xFF).to_byte())
        body.push(((len >> 16) & 0xFF).to_byte())
        body.push(((len >> 8) & 0xFF).to_byte())
        body.push((len & 0xFF).to_byte())
        for b in nal {
          body.push(b)
        }
      }
    }
    if body.length() == 0 {
      continue
    }
    let annexb = match hls_h264_annexb(config, Bytes::from_array(body)) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    video_frames.push((annexb, ts_video_keyframe(video_codec, packet.payload)))
    if packet.dts != ts_nopts {
      dts_values.push(packet.dts)
    } else if packet.pts != ts_nopts {
      dts_values.push(packet.pts)
    }
  }
  if video_frames.length() == 0 {
    return Err("remux: MPEG-TS video track has no frames")
  }
  let mut frame_rate = (1, 25)
  if dts_values.length() >= 2 {
    let mut best = 0L
    for i in 1..<dts_values.length() {
      let gap = dts_values[i] - dts_values[i - 1]
      if gap > 0L && (best == 0L || gap < best) {
        best = gap
      }
    }
    if best > 0L {
      frame_rate = avi_remux_reduce(best, 90000L)
    }
  }
  if ai < 0 {
    return avi_remux_write_video_only(width, height, frame_rate, video_frames, [])
  }
  let audio_info = match
    avi_remux_ts_audio(source.streams[ai], audio_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  avi_remux_write(
    width,
    height,
    frame_rate,
    video_frames,
    audio_info,
    [],
  )
}

///|
/// Write video-only AVI chunks without an audio stream.
fn avi_remux_write_video_only(
  width : Int32,
  height : Int32,
  frame_rate : (Int32, Int32),
  video_frames : Array[(Bytes, Bool)],
  tags : Array[(String, String)],
  video_tag~ : UInt32 = 0U,
) -> Result[Bytes, String] {
  if width <= 0 || height <= 0 {
    return Err("remux: AVI video track has no dimensions")
  }
  if video_frames.length() == 0 {
    return Err("remux: AVI video track has no frames")
  }
  let tag = if video_tag != 0U { video_tag } else { avi_mux_tag("H264") }
  let vcfg = AviVideoStreamConfig::new(tag, width, height, frame_rate~)
  let mux = match AviMuxer::new([], tags~, video=Some(vcfg)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for frame in video_frames {
    let (data, keyframe) = frame
    if mux.write_packet(0, data, is_keyframe=keyframe) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Validate the H.264 MP4 video track and convert its samples to Annex B.
fn avi_remux_mp4_video(
  data : Bytes,
  video : Mp4Track,
) -> Result[(Int32, Int32, (Int32, Int32), Array[(Bytes, Bool)]), String] {
  let video_codec = mp4_remux_video_codec(video)
  if video_codec != "h264" {
    let found = if video_codec == "" { video.codec } else { video_codec }
    return Err("remux: AVI supports only H.264 video, found \{found}")
  }
  let avcc = match video.extradata {
    Some(v) if v.length() >= 7 => v
    _ => return Err("remux: MP4 H.264 track has no avcC")
  }
  let video_samples = mp4_ts_samples(video)
  if video_samples.length() == 0 {
    return Err("remux: MP4 video track has no packets")
  }
  let mut frame_rate = (1, 25)
  for sample in video_samples {
    if sample.duration > 0U && video.timescale > 0U {
      frame_rate = avi_remux_reduce(
        sample.duration.to_int64(),
        video.timescale.to_int64(),
      )
      break
    }
  }
  let video_frames : Array[(Bytes, Bool)] = []
  for sample in video_samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if payload.length() == 0 {
      continue
    }
    let annexb = match hls_h264_annexb(avcc, payload) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    video_frames.push((annexb, sample.keyframe))
  }
  Ok((video.width, video.height, frame_rate, video_frames))
}

///|
/// Validate the H.264 Matroska video track and convert its samples to Annex B.
fn avi_remux_mkv_video(
  source : MatroskaHeader,
  vi : Int32,
) -> Result[(Int32, Int32, (Int32, Int32), Array[(Bytes, Bool)]), String] {
  let video = source.tracks[vi]
  match video.codec_id {
    Some("V_MPEG4/ISO/AVC") => ()
    Some(other) =>
      return Err("remux: AVI supports only H.264 video, found \{other}")
    None => return Err("remux: Matroska video track has no codec id")
  }
  let avcc = match video.codec_priv {
    Some(v) if v.length() >= 7 => v
    _ => return Err("remux: Matroska H.264 track has no avcC")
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
  let video_frames : Array[(Bytes, Bool)] = []
  for packet in video_packets {
    if packet.data.length() == 0 {
      continue
    }
    let annexb = match hls_h264_annexb(avcc, packet.data) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    video_frames.push((annexb, packet.is_keyframe))
  }
  let mut frame_rate = (1, 25)
  let mut have_fps = false
  if video.default_duration > 0UL {
    frame_rate = avi_remux_reduce(
      video.default_duration.reinterpret_as_int64(),
      1000000000L,
    )
    have_fps = true
  }
  if !have_fps {
    let pts_values : Array[Int64] = []
    for packet in video_packets {
      if packet.pts >= 0L {
        pts_values.push(packet.pts)
      }
    }
    pts_values.sort()
    if pts_values.length() >= 2 {
      let mut best = 0L
      for i in 1..<pts_values.length() {
        let gap = pts_values[i] - pts_values[i - 1]
        if gap > 0L && (best == 0L || gap < best) {
          best = gap
        }
      }
      if best > 0L {
        frame_rate = avi_remux_reduce(
          best,
          source.time_scale.reinterpret_as_int64(),
        )
      }
    }
  }
  Ok((
    video.video.pixel_width.to_int(),
    video.video.pixel_height.to_int(),
    frame_rate,
    video_frames,
  ))
}

///|
/// Validate and collect the AAC/MP3 audio track of an MP4 file.
fn avi_remux_mp4_audio(
  data : Bytes,
  audio : Mp4Track,
) -> Result[AviRemuxAudio, String] {
  let audio_kind = mp4_remux_audio_codec(audio)
  if audio_kind != "aac" && audio_kind != "mp3" {
    let found = if audio_kind != "" {
      audio_kind
    } else if audio.codec_id != "" {
      audio.codec_id
    } else {
      audio.codec
    }
    return Err("remux: AVI supports only AAC and MP3 audio, found \{found}")
  }
  let audio_samples = mp4_ts_samples(audio)
  if audio_samples.length() == 0 {
    return Err("remux: MP4 audio track has no packets")
  }
  let audio_frames : Array[Bytes] = []
  for sample in audio_samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if payload.length() > 0 {
      audio_frames.push(payload)
    }
  }
  if audio_frames.length() == 0 {
    return Err("remux: MP4 audio track has no packets")
  }
  let mut sample_rate = audio.sample_rate.reinterpret_as_int()
  let mut channels = audio.channels.reinterpret_as_int()
  let mut frame_samples = 1024
  let mut audio_extradata : Bytes = b""
  if audio_kind == "aac" {
    let asc = match audio.extradata {
      Some(v) => v
      None => return Err("remux: MP4 AAC track has no AudioSpecificConfig")
    }
    let (asc_rate, asc_channels, asc_frame) = match
      avi_remux_aac_info(asc) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if sample_rate <= 0 {
      sample_rate = asc_rate
    }
    if channels <= 0 {
      channels = asc_channels
    }
    frame_samples = asc_frame
    audio_extradata = asc
  } else {
    let (mp3_rate, mp3_channels, mp3_frame) = match
      avi_remux_mp3_info(audio_frames[0]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if sample_rate <= 0 {
      sample_rate = mp3_rate
    }
    if channels <= 0 {
      channels = mp3_channels
    }
    frame_samples = mp3_frame
  }
  Ok({
    codec: audio_kind,
    sample_rate,
    channels,
    frame_samples,
    extradata: audio_extradata,
    frames: audio_frames,
  })
}

///|
/// Validate and collect the AAC/MP3 audio track of a Matroska file.
fn avi_remux_mkv_audio(
  audio : MkvTrack,
  audio_frames : Array[Bytes],
) -> Result[AviRemuxAudio, String] {
  let audio_kind = match audio.codec_id {
    Some("A_AAC") => "aac"
    Some("A_MPEG/L3") => "mp3"
    Some(other) =>
      return Err("remux: AVI supports only AAC and MP3 audio, found \{other}")
    None => return Err("remux: Matroska audio track has no codec id")
  }
  if audio_frames.length() == 0 {
    return Err("remux: Matroska audio track has no packets")
  }
  let mut sample_rate = audio.audio.samplerate.to_int()
  let mut channels = audio.audio.channels.to_int()
  let mut frame_samples = 1024
  let mut audio_extradata : Bytes = b""
  if audio_kind == "aac" {
    let asc = match audio.codec_priv {
      Some(v) => v
      None => return Err("remux: Matroska AAC track has no AudioSpecificConfig")
    }
    let (asc_rate, asc_channels, asc_frame) = match
      avi_remux_aac_info(asc) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if sample_rate <= 0 {
      sample_rate = asc_rate
    }
    if channels <= 0 {
      channels = asc_channels
    }
    frame_samples = asc_frame
    audio_extradata = asc
  } else {
    let (mp3_rate, mp3_channels, mp3_frame) = match
      avi_remux_mp3_info(audio_frames[0]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if sample_rate <= 0 {
      sample_rate = mp3_rate
    }
    if channels <= 0 {
      channels = mp3_channels
    }
    frame_samples = mp3_frame
  }
  Ok({
    codec: audio_kind,
    sample_rate,
    channels,
    frame_samples,
    extradata: audio_extradata,
    frames: audio_frames,
  })
}

///|
/// Validate and collect the AAC/MP3 audio track of an MPEG-TS file.
fn avi_remux_ts_audio(
  audio_stream : TsStream,
  audio_packets : Array[TsPacket],
) -> Result[AviRemuxAudio, String] {
  if audio_packets.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let mut audio_kind = ""
  let mut sample_rate = 0
  let mut channels = 0
  let mut frame_samples = 1024
  let mut audio_extradata : Bytes = b""
  let audio_frames : Array[Bytes] = []
  match audio_stream.codec {
    "aac" => {
      audio_kind = "aac"
      let info = match ts_mkv_audio_info(audio_stream, audio_packets) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      sample_rate = info.sample_rate
      channels = info.channels
      frame_samples = if info.frame_samples > 0 {
        info.frame_samples
      } else {
        1024
      }
      audio_extradata = info.private_data
      for packet in audio_packets {
        let units = match remux_ts_aac_units(packet.payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        for unit in units {
          audio_frames.push(unit)
        }
      }
    }
    "mp3" => {
      audio_kind = "mp3"
      let (mp3_rate, mp3_channels, mp3_frame) = match
        avi_remux_mp3_info(audio_packets[0].payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      sample_rate = mp3_rate
      channels = mp3_channels
      frame_samples = mp3_frame
      for packet in audio_packets {
        let payload = packet.payload
        let mut pos = 0
        while pos < payload.length() {
          let word = ts_flv_be32_at(payload, pos)
          if !@libavcodec.ff_mpa_check_header(word) {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
            Ok(v) => v
            Err(_) => return Err("remux: invalid MPEG-TS MP3 frame")
          }
          if hdr.layer != 3 ||
            hdr.frame_size <= 0 ||
            pos + hdr.frame_size > payload.length() {
            return Err("remux: invalid MPEG-TS MP3 frame")
          }
          audio_frames.push(
            payload[pos:pos + hdr.frame_size].to_owned(),
          )
          pos += hdr.frame_size
        }
      }
    }
    other =>
      return Err("remux: AVI supports only AAC and MP3 audio, found \{other}")
  }
  if audio_frames.length() == 0 {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  Ok({
    codec: audio_kind,
    sample_rate,
    channels,
    frame_samples,
    extradata: audio_extradata,
    frames: audio_frames,
  })
}

///|
/// Whether extradata is an ISO BMFF `avcC` record (AVI H.264 chunks are
/// usually Annex B, but some muxers store avcC in the bitmap header).
fn avi_remux_avcc_config(extra : Bytes) -> Bool {
  extra.length() >= 7 &&
  extra[0].to_int() == 1 &&
  (extra[4].to_int() & 0xFC) == 0xFC
}

///|
/// Validate and collect the AAC/MP3 audio track of an AVI file.
fn avi_remux_avi_audio(
  demux : AviDemux,
  data : Bytes,
  ai : Int32,
) -> Result[AviRemuxAudio, String] {
  let track = demux.tracks[ai]
  match track.codec {
    "aac" => {
      let wf = match track.audio {
        Some(v) => v
        None => return Err("remux: AVI audio track has no format")
      }
      let mut asc : Bytes = track.extradata
      if asc.is_empty() {
        asc = wf.extradata
      }
      if asc.is_empty() {
        return Err("remux: AVI AAC track has no AudioSpecificConfig")
      }
      let (asc_rate, asc_channels, asc_frame) = match
        avi_remux_aac_info(asc) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let mut sample_rate = wf.sample_rate
      let mut channels = wf.channels
      if sample_rate <= 0 {
        sample_rate = asc_rate
      }
      if channels <= 0 {
        channels = asc_channels
      }
      let frames : Array[Bytes] = []
      for pkt in demux.packets {
        if pkt.stream_index == ai {
          let payload = match demux.packet_data(data, pkt) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if payload.length() > 0 {
            frames.push(payload)
          }
        }
      }
      if frames.length() == 0 {
        return Err("remux: AVI audio track has no packets")
      }
      Ok({
        codec: "aac",
        sample_rate,
        channels,
        frame_samples: asc_frame,
        extradata: asc,
        frames,
      })
    }
    "mp3" => {
      let raw_bytes : Array[Byte] = []
      for pkt in demux.packets {
        if pkt.stream_index == ai {
          let payload = match demux.packet_data(data, pkt) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          for b in payload {
            raw_bytes.push(b)
          }
        }
      }
      if raw_bytes.is_empty() {
        return Err("remux: AVI audio track has no packets")
      }
      let bytes = Bytes::from_array(raw_bytes)
      let (mp3_rate, mp3_channels, mp3_frame) = match
        avi_remux_mp3_info(bytes) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let frames : Array[Bytes] = []
      let mut pos = 0
      while pos < bytes.length() {
        let word = avi_remux_be32_at(bytes, pos)
        if !@libavcodec.ff_mpa_check_header(word) {
          return Err("remux: invalid AVI MP3 frame")
        }
        let hdr = match @libavcodec.avpriv_mpegaudio_decode_header(word) {
          Ok(v) => v
          Err(_) => return Err("remux: invalid AVI MP3 frame")
        }
        if hdr.layer != 3 ||
          hdr.frame_size <= 0 ||
          pos + hdr.frame_size > bytes.length() {
          return Err("remux: invalid AVI MP3 frame")
        }
        frames.push(bytes[pos:pos + hdr.frame_size].to_owned())
        pos += hdr.frame_size
      }
      let (sample_rate, channels) = match track.audio {
        Some(wf) =>
          (
            if wf.sample_rate > 0 { wf.sample_rate } else { mp3_rate },
            if wf.channels > 0 { wf.channels } else { mp3_channels },
          )
        None => (mp3_rate, mp3_channels)
      }
      Ok({
        codec: "mp3",
        sample_rate,
        channels,
        frame_samples: mp3_frame,
        extradata: b"",
        frames,
      })
    }
    other =>
      return Err("remux: AVI supports only AAC and MP3 audio, found \{other}")
  }
}

///|
/// Rewrite an AVI file in place: one H.264 video track with optional one
/// AAC/MP3 audio track, video-only H.264, or audio-only AAC/MP3. INFO tags
/// and the video fourcc/frame rate are preserved; stream-level titles are
/// not carried over.
pub fn av_avi_remux(data : Bytes) -> Result[Bytes, String] {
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
  let mut width = 0
  let mut height = 0
  let mut frame_rate = (1, 25)
  let mut video_tag = 0U
  let video_frames : Array[(Bytes, Bool)] = []
  if vi >= 0 {
    let vt = demux.tracks[vi]
    match vt.codec {
      "h264" => ()
      other =>
        return Err("remux: AVI supports only H.264 video, found \{other}")
    }
    let raw_frames : Array[(Bytes, Bool)] = []
    for pkt in demux.packets {
      if pkt.stream_index == vi {
        let payload = match demux.packet_data(data, pkt) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if payload.length() > 0 {
          raw_frames.push((payload, pkt.is_keyframe))
        }
      }
    }
    if raw_frames.is_empty() {
      return Err("remux: AVI video track has no frames")
    }
    let convert = avi_remux_avcc_config(vt.extradata) &&
      !avi_h264_annexb_payload(raw_frames[0].0)
    for item in raw_frames {
      let (payload, keyframe) = item
      if convert {
        let annexb = match hls_h264_annexb(vt.extradata, payload) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        video_frames.push((annexb, keyframe))
      } else {
        video_frames.push((payload, keyframe))
      }
    }
    width = vt.width
    height = vt.height
    if width <= 0 || height <= 0 {
      return Err("remux: AVI video track has no dimensions")
    }
    let scale = vt.scale.reinterpret_as_int()
    let rate = vt.rate.reinterpret_as_int()
    frame_rate = if scale > 0 && rate > 0 { (scale, rate) } else { (1, 25) }
    video_tag = if vt.codec_tag != 0U {
      vt.codec_tag
    } else {
      avi_mux_tag("H264")
    }
  }
  let audio : AviRemuxAudio? = if ai >= 0 {
    Some(
      match avi_remux_avi_audio(demux, data, ai) {
        Ok(v) => v
        Err(e) => return Err(e)
      },
    )
  } else {
    None
  }
  if vi < 0 {
    match audio {
      Some(a) => avi_remux_write_audio_only(a, demux.tags)
      None => Err("remux: AVI has no video or audio track")
    }
  } else {
    match audio {
      Some(a) =>
        avi_remux_write(
          width,
          height,
          frame_rate,
          video_frames,
          a,
          demux.tags,
          video_tag~,
        )
      None =>
        avi_remux_write_video_only(
          width,
          height,
          frame_rate,
          video_frames,
          demux.tags,
          video_tag~,
        )
    }
  }
}
