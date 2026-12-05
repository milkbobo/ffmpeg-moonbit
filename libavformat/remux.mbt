///|
/// Small remux dispatcher and format-specific helpers for the `remux` CLI.
/// Supported matrix: ASF (H.264/MJPEG + WMA), MPEG-TS and Matroska
/// (H.264/HEVC + AAC/AC-3/E-AC-3), MP4
/// (H.264/HEVC + AAC/Opus/MP3/AC-3/E-AC-3).

///|
fn remux_mkv_duration(
  packets : Array[MkvPacket],
  index : Int32,
  time_scale : UInt64,
  fallback_ms : Int64,
) -> Int64 {
  let packet = packets[index]
  let mut i = index + 1
  while i < packets.length() {
    if packets[i].stream_index == packet.stream_index {
      let delta = packets[i].pts - packet.pts
      if delta > 0L {
        return @libavutil.av_rescale(
          delta,
          time_scale.reinterpret_as_int64(),
          1000000L,
        )
      }
      return fallback_ms
    }
    i += 1
  }
  let mut i = index - 1
  while i >= 0 {
    if packets[i].stream_index == packet.stream_index {
      let delta = packet.pts - packets[i].pts
      if delta > 0L {
        return @libavutil.av_rescale(
          delta,
          time_scale.reinterpret_as_int64(),
          1000000L,
        )
      }
      return fallback_ms
    }
    i -= 1
  }
  fallback_ms
}

///|
fn remux_matroska_audio_codec(codec_id : String?) -> String {
  match codec_id {
    Some("A_AAC") => "aac"
    Some("A_AC3") => "ac3"
    Some("A_EAC3") => "eac3"
    _ => ""
  }
}

///|
fn remux_matroska_video_audio(
  source : MatroskaHeader,
  expected_video : String,
  expected_audio : String,
) -> Result[Bytes, String] {
  let expected_codec = if expected_video == "hevc" {
    "V_MPEGH/ISO/HEVC"
  } else {
    "V_MPEG4/ISO/AVC"
  }
  let expected_audio_codec = match expected_audio {
    "aac" => "A_AAC"
    "ac3" => "A_AC3"
    "eac3" => "A_EAC3"
    _ => ""
  }
  if source.tracks.length() != 2 ||
    source.tracks[0].codec_id != Some(expected_codec) ||
    source.tracks[1].codec_id != Some(expected_audio_codec) {
    return Err(
      "remux: Matroska supports one \{expected_video} video and one \{expected_audio} audio track",
    )
  }
  let video = source.tracks[0]
  let audio = source.tracks[1]
  let sample_rate = audio.audio.samplerate.to_int()
  let video_fallback_ms = if video.default_duration > 0UL {
    @libavutil.av_rescale(
      video.default_duration.reinterpret_as_int64(),
      1000000000L,
      1000L,
    )
  } else {
    40L
  }
  let audio_frame_samples = if expected_audio == "aac" { 1024L } else { 1536L }
  let priming = @libavutil.av_rescale(
    audio.codec_delay.reinterpret_as_int64(),
    sample_rate.to_int64(),
    1000000000L,
  ).to_int()
  let mut discard_padding_ns = 0L
  for packet in source.packets {
    if packet.stream_index == 1 {
      discard_padding_ns = packet.discard_padding
    }
  }
  let discard_padding = @libavutil.av_rescale(
    discard_padding_ns,
    sample_rate.to_int64(),
    1000000000L,
  ).to_int()
  let mux = match
    mkv_av_muxer_new(
      video.video.pixel_width.to_int(),
      video.video.pixel_height.to_int(),
      video.codec_priv.unwrap_or(b""),
      sample_rate,
      channels=audio.audio.channels.to_int(),
      audio_codec=expected_audio_codec,
      audio_private=audio.codec_priv.unwrap_or(b""),
      audio_priming=priming,
      audio_discard_padding=discard_padding,
      video_codec=expected_video,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(source.metadata)
  mux.set_chapters(source.chapters)
  for i, packet in source.packets {
    let pts_ms = @libavutil.av_rescale(
      packet.pts,
      source.time_scale.reinterpret_as_int64(),
      1000000L,
    )
    let result = if packet.stream_index == 0 {
      let duration = remux_mkv_duration(
        source.packets,
        i,
        source.time_scale,
        video_fallback_ms,
      )
      mux.write_video(
        packet.data,
        pts_ms,
        duration.to_int(),
        keyframe=packet.is_keyframe,
      )
    } else {
      let duration = remux_mkv_duration(
        source.packets,
        i,
        source.time_scale,
        @libavutil.av_rescale(
          audio_frame_samples,
          1000L,
          audio.audio.samplerate.to_int().to_int64(),
        ),
      )
      mux.write_audio(packet.data, pts_ms, duration.to_int())
    }
    if result is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Remux a Matroska/WebM H.264+AAC file through `MkvAvMuxer`.
pub fn av_matroska_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_matroska_video_audio(source, "h264", "aac")
}

///|
/// Remux a Matroska/WebM HEVC+AAC file through `MkvAvMuxer`.
pub fn av_matroska_remux_hevc_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_matroska_video_audio(source, "hevc", "aac")
}

///|
/// Remux a Matroska/WebM H.264/HEVC + AAC/AC-3/E-AC-3 file.
pub fn av_matroska_remux(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.tracks.length() != 2 {
    return Err(
      "remux: Matroska supports exactly one video and one supported audio track",
    )
  }
  let audio = remux_matroska_audio_codec(source.tracks[1].codec_id)
  if audio == "" {
    return Err("remux: Matroska supports only AAC, AC-3 and E-AC-3 audio")
  }
  let video = match source.tracks[0].codec_id {
    Some("V_MPEG4/ISO/AVC") => "h264"
    Some("V_MPEGH/ISO/HEVC") => "hevc"
    _ => return Err("remux: unsupported Matroska video codec")
  }
  remux_matroska_video_audio(source, video, audio)
}

///|
/// Split ADTS-framed AAC bytes from a TS PES payload into access units.
fn remux_ts_aac_units(payload : Bytes) -> Result[Array[Bytes], String] {
  let units : Array[Bytes] = []
  let mut pos = 0
  while pos < payload.length() {
    if pos + 7 > payload.length() ||
      payload[pos] != 0xFF ||
      (payload[pos + 1].to_int() & 0xF6) != 0xF0 {
      return Err("remux: TS audio payload is not ADTS")
    }
    let header = @libavcodec.av_aac_adts_header_size
    let frame_len = ((payload[pos + 3].to_int() & 3) << 11) |
      (payload[pos + 4].to_int() << 3) |
      (payload[pos + 5].to_int() >> 5)
    if frame_len <= header || pos + frame_len > payload.length() {
      return Err("remux: invalid ADTS frame length")
    }
    units.push(payload[pos + header:pos + frame_len].to_owned())
    pos += frame_len
  }
  if units.length() == 0 {
    return Err("remux: empty TS audio payload")
  }
  Ok(units)
}

///|
fn remux_mpegts_video_audio(
  source : TsDemux,
  expected_video : String,
  expected_audio : String,
) -> Result[Bytes, String] {
  if source.streams.length() != 2 ||
    source.streams[0].codec != expected_video ||
    source.streams[1].codec != expected_audio {
    return Err(
      "remux: MPEG-TS supports one \{expected_video} video and one \{expected_audio} audio stream",
    )
  }
  let video_stream_type = if expected_video == "hevc" { 0x24 } else { 0x1B }
  let audio_stream_type = match expected_audio {
    "aac" => 0x0F
    "ac3" => 0x81
    "eac3" => 0x87
    _ => 0
  }
  if audio_stream_type == 0 {
    return Err("remux: MPEG-TS supports only AAC, AC-3 and E-AC-3 audio")
  }
  let mux = ts_muxer_new(video_stream_type~, audio_stream_type~)
  let mut has_audio = false
  // The source ADTS header carries the real rate and channel configuration.
  let mut rate = 48000
  let mut channels = 1
  if expected_audio == "aac" {
    for packet in source.packets {
      if packet.stream_index == 1 && packet.payload.length() >= 4 {
        has_audio = true
        let index = (packet.payload[2].to_int() >> 2) & 0xF
        channels = ((packet.payload[2].to_int() & 1) << 2) |
          (packet.payload[3].to_int() >> 6)
        rate = match index {
          0 => 96000
          1 => 88200
          2 => 64000
          3 => 48000
          4 => 32000
          5 => 24000
          6 => 22050
          7 => 16000
          8 => 12000
          9 => 11025
          10 => 8000
          11 => 7350
          _ => 48000
        }
        break
      }
    }
    if !has_audio {
      return Err("remux: TS has no audio packets")
    }
    if mux.enable_adts(rate, channels) is Err(e) {
      return Err(e)
    }
  } else {
    for packet in source.packets {
      if packet.stream_index == 1 {
        has_audio = true
        break
      }
    }
    if !has_audio {
      return Err("remux: TS has no audio packets")
    }
  }
  for packet in source.packets {
    if packet.stream_index == 0 {
      mux.write_video(packet.pts, packet.payload, dts=packet.dts)
    } else if expected_audio == "aac" {
      let units = match remux_ts_aac_units(packet.payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, unit in units {
        let pts = packet.pts +
          @libavutil.av_rescale(i.to_int64() * 1024L, 90000L, rate.to_int64())
        mux.write_audio(pts, unit)
      }
    } else {
      mux.write_audio(packet.pts, packet.payload)
    }
  }
  Ok(mux.finish())
}

///|
/// Remux an MPEG-TS H.264+AAC file through `TsMuxer`.
pub fn av_mpegts_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_mpegts_video_audio(source, "h264", "aac")
}

///|
/// Remux an MPEG-TS HEVC+AAC file through `TsMuxer`.
pub fn av_mpegts_remux_hevc_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  remux_mpegts_video_audio(source, "hevc", "aac")
}

///|
/// Remux an MPEG-TS H.264/HEVC + AAC/AC-3/E-AC-3 file.
pub fn av_mpegts_remux(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.streams.length() != 2 {
    return Err(
      "remux: MPEG-TS supports exactly one video and one supported audio stream",
    )
  }
  let audio = source.streams[1].codec
  if audio != "aac" && audio != "ac3" && audio != "eac3" {
    return Err("remux: MPEG-TS supports only AAC, AC-3 and E-AC-3 audio")
  }
  let video = match source.streams[0].codec {
    "h264" => "h264"
    "hevc" => "hevc"
    _ => return Err("remux: unsupported MPEG-TS video codec")
  }
  remux_mpegts_video_audio(source, video, audio)
}

///|
/// Remux to an explicitly selected output container.
pub fn av_remux_to(
  data : Bytes,
  output_format~ : String,
) -> Result[Bytes, String] {
  match output_format.to_lower() {
    "asf" | "wmv" | "wma" => av_asf_remux(data)
    "mpegts" | "ts" | "m2ts" => av_mpegts_remux(data)
    "matroska" | "mkv" | "webm" => av_matroska_remux(data)
    "mp4" | "m4v" => av_mp4_remux(data)
    other => Err("remux: unsupported output format '\{other}'")
  }
}
