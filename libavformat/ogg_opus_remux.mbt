///|
/// Audio-only Opus stream-copy remux into Ogg Opus from MP4, Matroska/WebM,
/// Enhanced FLV, MPEG-TS or Ogg Opus itself. Opus packet payloads, pre-skip,
/// input sample rate and the presentation length are preserved; container
/// tags and trailing padding that the source already dropped cannot be
/// recovered.

///|
/// Sum the decoded sample counts of raw Opus packets.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn ogg_opus_total_samples(packets : Array[Bytes]) -> Result[Int64, String] {
  let mut total = 0L
  for packet in packets {
    let parsed = match @opus_shared.opus_parse_packet(packet) {
      Ok(v) => v
      Err(e) => return Err("remux: invalid Opus packet: \{e}")
    }
    total += parsed.total_samples().to_int64()
  }
  Ok(total)
}

///|
/// Write raw Opus packets as an Ogg Opus stream trimmed to `valid_samples`.
fn ogg_opus_write(
  channels : Int32,
  pre_skip : Int32,
  input_sample_rate : Int32,
  packets : Array[Bytes],
  valid_samples : Int64,
) -> Result[Bytes, String] {
  if channels < 1 || channels > 2 {
    return Err("remux: Ogg Opus output supports only mono or stereo audio")
  }
  if pre_skip < 0 || pre_skip > 65535 {
    return Err("remux: invalid Opus pre-skip")
  }
  let input_rate = if input_sample_rate > 0 {
    input_sample_rate
  } else {
    48000
  }
  let mux = match
    ogg_opus_muxer_new(
      channels~,
      pre_skip~,
      input_sample_rate=input_rate,
      serial=0x12345678,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for packet in packets {
    if mux.write_packet(packet) is Err(e) {
      return Err(e)
    }
  }
  mux.finish_trimmed(valid_samples)
}

///|
/// Stream-copy an audio-only MP4 Opus track into Ogg Opus.
pub fn av_mp4_to_ogg_opus(data : Bytes) -> Result[Bytes, String] {
  let movie = match av_mov_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if movie.tracks.length() != 1 {
    return Err("remux: Ogg Opus output requires a single audio track")
  }
  let track = movie.tracks[0]
  if track.cenc_scheme != 0U {
    return Err("remux: encrypted MP4 tracks are not supported")
  }
  match track.media_type {
    Audio => ()
    _ => return Err("remux: MP4 track is not audio")
  }
  let codec = mp4_remux_audio_codec(track)
  if codec != "opus" {
    let found = if codec != "" { codec } else { track.codec }
    return Err(
      "remux: Ogg Opus output supports only Opus audio, found \{found}",
    )
  }
  let head = match track.extradata {
    Some(v) => v
    None => return Err("remux: MP4 Opus track has no OpusHead")
  }
  let parsed = match @libavcodec.opus_parse_head(head) {
    Ok(v) => v
    Err(_) => return Err("remux: MP4 Opus track has no valid OpusHead")
  }
  if parsed.channels < 1 || parsed.channels > 2 {
    return Err("remux: Ogg Opus output supports only mono or stereo audio")
  }
  let pre_skip = if parsed.pre_skip > 0 {
    parsed.pre_skip
  } else {
    track.skip_samples
  }
  let discard = mov_audio_tail_discard(movie, track)
  let samples = mp4_ts_samples(track)
  if samples.is_empty() {
    return Err("remux: MP4 audio track has no samples")
  }
  let packets : Array[Bytes] = []
  for sample in samples {
    let payload = match mp4_remux_sample(data, sample) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if payload.length() > 0 {
      packets.push(payload)
    }
  }
  if packets.is_empty() {
    return Err("remux: MP4 audio track has no samples")
  }
  let total = match ogg_opus_total_samples(packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let valid = total - pre_skip.to_int64() - discard.to_int64()
  if valid <= 0L {
    return Err("remux: MP4 Opus track has no presentation samples")
  }
  let input_rate = if parsed.input_sample_rate > 0U {
    parsed.input_sample_rate.reinterpret_as_int()
  } else {
    48000
  }
  ogg_opus_write(parsed.channels, pre_skip, input_rate, packets, valid)
}

///|
/// Stream-copy an audio-only Matroska/WebM Opus track into Ogg Opus.
pub fn av_matroska_to_ogg_opus(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  matroska_to_ogg_opus(source)
}

///|
fn matroska_to_ogg_opus(source : MatroskaHeader) -> Result[Bytes, String] {
  if source.tracks.length() != 1 {
    return Err("remux: Ogg Opus output requires a single audio track")
  }
  let track = source.tracks[0]
  if track.track_type != 2UL {
    return Err("remux: Matroska track is not audio")
  }
  let codec_id = match track.codec_id {
    Some(v) => v
    None => return Err("remux: Matroska audio track has no codec id")
  }
  if codec_id != "A_OPUS" {
    return Err(
      "remux: Ogg Opus output supports only Opus audio, found \{codec_id}",
    )
  }
  let head = match track.codec_priv {
    Some(v) => v
    None => return Err("remux: Matroska Opus track has no OpusHead")
  }
  let parsed = match @libavcodec.opus_parse_head(head) {
    Ok(v) => v
    Err(_) => return Err("remux: Matroska Opus track has no valid OpusHead")
  }
  if parsed.channels < 1 || parsed.channels > 2 {
    return Err("remux: Ogg Opus output supports only mono or stereo audio")
  }
  let delay_samples = @libavutil.av_rescale(
    track.codec_delay.reinterpret_as_int64(),
    48000L,
    1000000000L,
  ).to_int()
  let pre_skip = if parsed.pre_skip > 0 {
    parsed.pre_skip
  } else {
    delay_samples
  }
  let packets : Array[Bytes] = []
  let mut last_discard_ns = 0L
  for packet in source.packets {
    if packet.stream_index != 0 {
      continue
    }
    if (last_discard_ns != 0L && !packet.data.is_empty()) ||
      (packet.data.is_empty() && packet.discard_padding != 0L) {
      return Err(
        "remux: Ogg Opus output cannot preserve non-final DiscardPadding",
      )
    }
    if !packet.data.is_empty() {
      packets.push(packet.data)
      last_discard_ns = packet.discard_padding
    }
  }
  if packets.is_empty() {
    return Err("remux: Matroska Opus stream has no packets")
  }
  if last_discard_ns < 0L {
    return Err(
      "remux: Ogg Opus output does not support negative DiscardPadding",
    )
  }
  let discard = @libavutil.av_rescale(last_discard_ns, 48000L, 1000000000L)
  let total = match ogg_opus_total_samples(packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let valid = total - pre_skip.to_int64() - discard
  if valid <= 0L {
    return Err("remux: Matroska Opus track has no presentation samples")
  }
  let input_rate = if parsed.input_sample_rate > 0U {
    parsed.input_sample_rate.reinterpret_as_int()
  } else {
    48000
  }
  ogg_opus_write(parsed.channels, pre_skip, input_rate, packets, valid)
}

///|
/// Stream-copy an audio-only Enhanced FLV Opus stream into Ogg Opus.
pub fn av_flv_to_ogg_opus(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flv_open(data) {
    Ok(_) =>
      return Err(
        "remux: Ogg Opus output supports only audio-only FLV input",
      )
    Err("flv: no video track") =>
      match av_flv_audio_open(data) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    Err(e) => return Err(e)
  }
  if track.codec != "opus" {
    return Err(
      "remux: Ogg Opus output supports only Opus audio, found \{track.codec}",
    )
  }
  if track.channels < 1 || track.channels > 2 {
    return Err("remux: Ogg Opus output supports only mono or stereo audio")
  }
  let head = match track.extradata {
    Some(v) => v
    None => return Err("remux: FLV Opus track has no OpusHead")
  }
  let parsed = match @libavcodec.opus_parse_head(head) {
    Ok(v) => v
    Err(_) => return Err("remux: FLV Opus track has no valid OpusHead")
  }
  if parsed.channels < 1 || parsed.channels > 2 {
    return Err("remux: Ogg Opus output supports only mono or stereo audio")
  }
  let pre_skip = if parsed.pre_skip > 0 {
    parsed.pre_skip
  } else {
    track.priming
  }
  if track.packets.is_empty() {
    return Err("remux: FLV Opus stream has no packets")
  }
  let packets : Array[Bytes] = []
  for packet in track.packets {
    if packet.size > 0 {
      let start = packet.pos
      let end = start + packet.size
      if start < 0 || end > data.length() {
        return Err("remux: FLV audio packet out of range")
      }
      packets.push(data[start:end].to_owned())
    }
  }
  if packets.is_empty() {
    return Err("remux: FLV Opus stream has no packets")
  }
  let total = match ogg_opus_total_samples(packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let valid = total - pre_skip.to_int64()
  if valid <= 0L {
    return Err("remux: FLV Opus track has no presentation samples")
  }
  let input_rate = if parsed.input_sample_rate > 0U {
    parsed.input_sample_rate.reinterpret_as_int()
  } else {
    48000
  }
  ogg_opus_write(parsed.channels, pre_skip, input_rate, packets, valid)
}

///|
/// Stream-copy an audio-only MPEG-TS Opus stream into Ogg Opus.
pub fn av_mpegts_to_ogg_opus(data : Bytes) -> Result[Bytes, String] {
  let source = match av_mpegts_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.streams.length() != 1 ||
    source.streams[0].codec_type != "audio" {
    return Err("remux: Ogg Opus output requires a single audio stream")
  }
  let stream = source.streams[0]
  if stream.codec != "opus" {
    return Err(
      "remux: Ogg Opus output supports only Opus audio, found \{stream.codec}",
    )
  }
  let audio_packets : Array[TsPacket] = []
  for packet in source.packets {
    if packet.stream_index == 0 {
      audio_packets.push(packet)
    }
  }
  if audio_packets.is_empty() {
    return Err("remux: MPEG-TS audio track has no packets")
  }
  let plan = match ts_opus_remux_plan(stream, audio_packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let valid = plan.total_samples -
    plan.pre_skip.to_int64() -
    plan.discard.to_int64()
  if valid <= 0L {
    return Err("remux: MPEG-TS Opus stream has no presentation samples")
  }
  ogg_opus_write(plan.channels, plan.pre_skip, 48000, plan.packets, valid)
}

///|
/// Rewrite an Ogg Opus file into Ogg Opus, preserving pre-skip, input
/// sample rate and the presentation length.
pub fn av_ogg_opus_remux(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxOpus) => ()
    _ => return Err("remux: Ogg Opus output supports only Opus audio")
  }
  let (demux, valid_frames) = match ogg_opus_remux_plan(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let packets : Array[Bytes] = []
  for packet in demux.packets {
    packets.push(packet.data)
  }
  let input_rate = if demux.input_sample_rate > 0 {
    demux.input_sample_rate
  } else {
    48000
  }
  ogg_opus_write(
    demux.channels,
    demux.pre_skip,
    input_rate,
    packets,
    valid_frames,
  )
}
