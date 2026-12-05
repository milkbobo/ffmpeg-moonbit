///|
/// Small remux dispatcher and format-specific helpers for the `remux` CLI.
/// Supported matrix: ASF (H.264/MJPEG + WMA), MPEG-TS and Matroska (H.264 + AAC).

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
      return @libavutil.av_rescale(
        packets[i].pts - packet.pts, time_scale.reinterpret_as_int64(), 1000000L,
      )
    }
    i += 1
  }
  let mut i = index - 1
  while i >= 0 {
    if packets[i].stream_index == packet.stream_index {
      return @libavutil.av_rescale(
        packet.pts - packets[i].pts, time_scale.reinterpret_as_int64(), 1000000L,
      )
    }
    i -= 1
  }
  fallback_ms
}

///|
/// Remux a Matroska/WebM H.264+AAC file through `MkvAvMuxer`.
pub fn av_matroska_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.tracks.length() != 2 ||
    source.tracks[0].codec_id != Some("V_MPEG4/ISO/AVC") ||
    source.tracks[1].codec_id != Some("A_AAC") {
    return Err("remux: Matroska supports one H.264 video and one AAC audio track")
  }
  let video = source.tracks[0]
  let audio = source.tracks[1]
  let sample_rate = audio.audio.samplerate.to_int()
  let priming = @libavutil.av_rescale(
    audio.codec_delay.reinterpret_as_int64(), sample_rate.to_int64(), 1000000000L,
  ).to_int()
  let mux = match mkv_av_muxer_new(
    video.video.pixel_width.to_int(),
    video.video.pixel_height.to_int(),
    video.codec_priv.unwrap_or(b""),
    sample_rate,
    channels=audio.audio.channels.to_int(),
    audio_private=audio.codec_priv.unwrap_or(b""),
    audio_priming=priming,
  ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  mux.set_tags(source.metadata)
  mux.set_chapters(source.chapters)
  for i, packet in source.packets {
    let pts_ms = @libavutil.av_rescale(
      packet.pts, source.time_scale.reinterpret_as_int64(), 1000000L,
    )
    let result = if packet.stream_index == 0 {
      let duration = remux_mkv_duration(source.packets, i, source.time_scale, 40L)
      mux.write_video(packet.data, pts_ms, duration.to_int(), keyframe=packet.is_keyframe)
    } else {
      let duration = remux_mkv_duration(
        source.packets, i, source.time_scale,
        @libavutil.av_rescale(1024L, 1000L, audio.audio.samplerate.to_int().to_int64()),
      )
      mux.write_audio(packet.data, pts_ms, duration.to_int())
    }
    if result is Err(e) { return Err(e) }
  }
  Ok(mux.finish())
}

///|
/// Split ADTS-framed AAC bytes from a TS PES payload into access units.
fn remux_ts_aac_units(payload : Bytes) -> Result[Array[Bytes], String] {
  let units : Array[Bytes] = []
  let mut pos = 0
  while pos < payload.length() {
    if pos + 7 > payload.length() || payload[pos] != 0xFF ||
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
  if units.length() == 0 { return Err("remux: empty TS audio payload") }
  Ok(units)
}

///|
/// Remux an MPEG-TS H.264+AAC file through `TsMuxer`.
pub fn av_mpegts_remux_h264_aac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.streams.length() != 2 || source.streams[0].codec != "h264" ||
    source.streams[1].codec != "aac" {
    return Err("remux: MPEG-TS supports one H.264 video and one AAC audio stream")
  }
  let mux = ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x0F)
  let mut has_audio = false
  // The source ADTS header carries the real rate and channel configuration.
  let mut rate = 48000
  let mut channels = 1
  for packet in source.packets {
    if packet.stream_index == 1 && packet.payload.length() >= 4 {
      has_audio = true
      let index = (packet.payload[2].to_int() >> 2) & 0xF
      channels = ((packet.payload[2].to_int() & 1) << 2) | (packet.payload[3].to_int() >> 6)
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
  if !has_audio { return Err("remux: TS has no audio packets") }
  if mux.enable_adts(rate, channels) is Err(e) { return Err(e) }
  for packet in source.packets {
    if packet.stream_index == 0 {
      mux.write_video(packet.pts, packet.payload, dts=packet.dts)
    } else {
      let units = match remux_ts_aac_units(packet.payload) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      for i, unit in units {
        let pts = packet.pts + @libavutil.av_rescale(
          i.to_int64() * 1024L, 90000L, rate.to_int64(),
        )
        mux.write_audio(pts, unit)
      }
    }
  }
  Ok(mux.finish())
}

///|
/// Remux to an explicitly selected output container.
pub fn av_remux_to(
  data : Bytes,
  output_format~ : String,
) -> Result[Bytes, String] {
  match output_format.to_lower() {
    "asf" | "wmv" | "wma" => av_asf_remux(data)
    "mpegts" | "ts" | "m2ts" => av_mpegts_remux_h264_aac(data)
    "matroska" | "mkv" | "webm" => av_matroska_remux_h264_aac(data)
    other => Err("remux: unsupported output format '\{other}'")
  }
}
