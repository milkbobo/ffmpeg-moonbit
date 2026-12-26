///|
/// Audio-only Ogg Opus/Vorbis stream-copy remux into WebM or Matroska (and
/// Ogg Opus into MP4). Packet payloads, Opus pre-skip/end trim, Vorbis Xiph
/// headers and the presentation length are preserved; Ogg comment tags are
/// not carried.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv enum OggRemuxAudio {
  RemuxOpus
  RemuxVorbis
  RemuxFlac
}

///|
fn ogg_remux_audio_kind(data : Bytes) -> OggRemuxAudio? {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return None
  }
  let nseg = data[26].to_int()
  if nseg <= 0 || 27 + nseg > data.length() {
    return None
  }
  let mut payload = 0
  for i in 0..<nseg {
    payload = payload + data[27 + i].to_int()
  }
  let start = 27 + nseg
  let end = start + payload
  if end > data.length() {
    return None
  }
  if playback_ogg_bytes_at(data, start, end, b"OpusHead") {
    Some(RemuxOpus)
  } else if end - start >= 7 &&
    data[start] == b'\x01' &&
    playback_ogg_bytes_at(data, start + 1, end, b"vorbis") {
    Some(RemuxVorbis)
  } else if end - start >= 9 &&
    data[start] == b'\x7f' &&
    playback_ogg_bytes_at(data, start + 1, end, b"FLAC") {
    Some(RemuxFlac)
  } else {
    None
  }
}

///|
/// Validate an Ogg Opus stream for audio-only remux and compute its
/// presentation length (total packet samples minus pre-skip and end trim).
fn ogg_opus_remux_plan(data : Bytes) -> Result[(OggOpusDemux, Int64), String] {
  let demux = match av_ogg_opus_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if demux.channels < 1 || demux.channels > 2 {
    return Err("remux: Ogg Opus remux supports only mono or stereo audio")
  }
  if demux.packets.length() == 0 {
    return Err("remux: Ogg Opus stream has no packets")
  }
  let mut total_samples = 0L
  for packet in demux.packets {
    let parsed = match @opus_shared.opus_parse_packet(packet.data) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    total_samples += parsed.total_samples().to_int64()
  }
  let valid_frames = total_samples -
    demux.pre_skip.to_int64() -
    demux.end_trim.to_int64()
  if valid_frames <= 0L {
    return Err("remux: Ogg Opus stream has no presentation samples")
  }
  Ok((demux, valid_frames))
}

///|
fn ogg_remux_opus(data : Bytes, doctype : String) -> Result[Bytes, String] {
  let (demux, valid_frames) = match ogg_opus_remux_plan(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let input_rate = if demux.input_sample_rate > 0 {
    demux.input_sample_rate
  } else {
    48000
  }
  let mux = match
    webm_opus_muxer_new(
      channels=demux.channels,
      pre_skip=demux.pre_skip,
      input_sample_rate=input_rate,
      doctype~,
      language="und",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for packet in demux.packets {
    if mux.write_packet(packet.data) is Err(e) {
      return Err(e)
    }
  }
  mux.finish_trimmed(valid_frames)
}

///|
fn ogg_remux_opus_mp4(data : Bytes) -> Result[Bytes, String] {
  let (demux, valid_frames) = match ogg_opus_remux_plan(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let input_rate = if demux.input_sample_rate > 0 {
    demux.input_sample_rate
  } else {
    48000
  }
  let mux = match
    mp4_opus_muxer_new(
      channels=demux.channels,
      pre_skip=demux.pre_skip,
      input_sample_rate=input_rate,
      timescale=48000,
      language="und",
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for packet in demux.packets {
    if mux.write_packet(packet.data) is Err(e) {
      return Err(e)
    }
  }
  mux.finish_trimmed(valid_frames)
}

///|
fn ogg_remux_vorbis(data : Bytes, doctype : String) -> Result[Bytes, String] {
  let demux = match av_ogg_vorbis_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if demux.channels < 1 || demux.channels > 2 {
    return Err("remux: Ogg Vorbis remux supports only mono or stereo audio")
  }
  if demux.packets.length() == 0 || demux.total_samples <= 0L {
    return Err("remux: Ogg Vorbis stream has no presentation samples")
  }
  let rate = demux.sample_rate
  if rate <= 0 {
    return Err("remux: Ogg Vorbis stream has no sample rate")
  }
  let xiph = playback_ogg_vorbis_extradata(demux)
  let mux = match mkv_vorbis_muxer_new(xiph, doctype~) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for packet in demux.packets {
    let start = if packet.pts >= 0L { packet.pts } else { 0L }
    let pts_ms = @libavutil.av_rescale(start, 1000L, rate.to_int64())
    let end_ms = @libavutil.av_rescale(
      start + packet.duration.to_int64(),
      1000L,
      rate.to_int64(),
    )
    let duration_ms = (end_ms - pts_ms).max(0L).min(0x7fffffffL).to_int()
    if mux.write_packet(packet.data, pts_ms, duration_ms) is Err(e) {
      return Err(e)
    }
  }
  let last = demux.packets[demux.packets.length() - 1]
  let discard_ns = if last.end_trim > 0 {
    @libavutil.av_rescale(
      last.end_trim.to_int64(),
      1000000000L,
      rate.to_int64(),
    )
  } else {
    0L
  }
  let duration_ms = demux.total_samples.to_double() * 1000.0 / rate.to_double()
  Ok(mux.finish_trimmed(duration_ms, discard_padding_ns=discard_ns))
}

///|
/// Stream-copy an Ogg Opus or Ogg Vorbis file into WebM (audio-only).
pub fn av_ogg_to_webm(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxOpus) => ogg_remux_opus(data, "webm")
    Some(RemuxVorbis) => ogg_remux_vorbis(data, "webm")
    Some(RemuxFlac) =>
      Err("remux: WebM output supports only Opus and Vorbis audio, found flac")
    None => Err("remux: Ogg input supports only Opus and Vorbis audio streams")
  }
}

///|
/// Stream-copy an Ogg Opus file into audio-only MP4 (`Opus` sample entry
/// with dOps pre-skip and an edit-list trim).
pub fn av_ogg_to_mp4(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxOpus) => ogg_remux_opus_mp4(data)
    Some(RemuxVorbis) | Some(RemuxFlac) =>
      Err("remux: MP4 output supports Ogg Opus input only")
    None => Err("remux: Ogg input supports only Opus and Vorbis audio streams")
  }
}

///|
/// Stream-copy an Ogg Opus or Ogg Vorbis file into Matroska (audio-only).
pub fn av_ogg_to_matroska(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxOpus) => ogg_remux_opus(data, "matroska")
    Some(RemuxVorbis) => ogg_remux_vorbis(data, "matroska")
    Some(RemuxFlac) => ogg_remux_flac(data)
    None =>
      Err(
        "remux: Ogg input supports only Opus, Vorbis and FLAC audio streams",
      )
  }
}

///|
/// Stream-copy an Ogg Opus file into audio-only MPEG-TS with DVB Opus
/// access units (start/end trims from pre-skip and end trim).
fn ogg_remux_opus_ts(data : Bytes) -> Result[Bytes, String] {
  let (demux, valid_frames) = match ogg_opus_remux_plan(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let packets : Array[Bytes] = []
  for packet in demux.packets {
    packets.push(packet.data)
  }
  av_ts_mux_opus(packets, demux.channels, demux.pre_skip, valid_frames)
}

///|
/// Stream-copy an Ogg Opus file into audio-only MPEG-TS.
pub fn av_ogg_to_mpegts(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxOpus) => ogg_remux_opus_ts(data)
    Some(RemuxVorbis) | Some(RemuxFlac) =>
      Err("remux: MPEG-TS output supports Ogg Opus input only")
    None => Err("remux: Ogg input supports only Opus and Vorbis audio streams")
  }
}

///|
/// Stream-copy an Ogg Opus file into an audio-only Enhanced FLV file.
fn ogg_remux_opus_flv(data : Bytes) -> Result[Bytes, String] {
  let (demux, _) = match ogg_opus_remux_plan(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let head = demux.extradata
  if head.length() < 19 {
    return Err("remux: Ogg Opus stream has no OpusHead")
  }
  let events : Array[FlvRemuxEvent] = []
  let mut offset = 0L
  let mut order = 0
  for packet in demux.packets {
    let parsed = match @opus_shared.opus_parse_packet(packet.data) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    let pts = @libavutil.av_rescale(offset, 1000L, 48000L)
    let duration_ms = @libavutil.av_rescale(
      parsed.total_samples().to_int64(),
      1000L,
      48000L,
    )
    events.push({
      time_ms: pts,
      pts_ms: pts,
      duration_ms: duration_ms.max(1L).to_int(),
      keyframe: true,
      data: packet.data,
      is_video: false,
      order,
    })
    order += 1
    offset += parsed.total_samples().to_int64()
  }
  flv_remux_finish_audio_only(
    48000,
    demux.channels,
    b"",
    "opus",
    events,
    opus_head=head,
  )
}

///|
/// Stream-copy an Ogg Opus file into an audio-only Enhanced FLV file.
pub fn av_ogg_to_flv(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxOpus) => ogg_remux_opus_flv(data)
    Some(RemuxVorbis) | Some(RemuxFlac) =>
      Err("remux: FLV output supports Ogg Opus input only")
    None => Err("remux: Ogg input supports only Opus and Vorbis audio streams")
  }
}
