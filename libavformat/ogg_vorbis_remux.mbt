///|
/// Audio-only Vorbis stream-copy remux into Ogg Vorbis from Matroska/WebM
/// and Ogg Vorbis itself. Identification, comment and setup headers, coded
/// packet payloads and the presentation length are preserved.

///|
/// Split Xiph-laced three-header Vorbis CodecPrivate into
/// (identification, comment, setup).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn ogg_vorbis_split_codec_private(
  private : Bytes,
) -> Result[(Bytes, Bytes, Bytes), String] {
  if private.length() < 4 || private[0].to_int() != 2 {
    return Err("EINVAL: invalid Vorbis CodecPrivate")
  }
  let mut cursor = 1
  let sizes : Array[Int32] = []
  for _ in 0..<2 {
    let mut size = 0
    let mut complete = false
    while cursor < private.length() {
      let value = private[cursor].to_int()
      cursor = cursor + 1
      size = size + value
      if value < 255 {
        complete = true
        break
      }
    }
    if !complete {
      return Err("EINVAL: truncated Vorbis CodecPrivate lacing")
    }
    sizes.push(size)
  }
  if sizes[0] < 7 ||
    sizes[1] < 7 ||
    cursor + sizes[0] + sizes[1] > private.length() {
    return Err("EINVAL: missing Vorbis headers in CodecPrivate")
  }
  let id = private[cursor:cursor + sizes[0]].to_owned()
  let comment = private[cursor + sizes[0]:cursor + sizes[0] + sizes[1]].to_owned()
  let setup = private[cursor + sizes[0] + sizes[1]:].to_owned()
  if id[0:7].to_owned() != b"\x01vorbis" ||
    comment[0:7].to_owned() != b"\x03vorbis" ||
    setup[0:7].to_owned() != b"\x05vorbis" {
    return Err("EINVAL: invalid Vorbis headers in CodecPrivate")
  }
  Ok((id, comment, setup))
}

///|
/// Write Vorbis packets given their decoded block sample counts, keeping
/// `total_samples` presentation samples by trimming the final packet.
fn ogg_vorbis_write(
  id_header : Bytes,
  comment_header : Bytes,
  setup_header : Bytes,
  packets : Array[Bytes],
  block_samples : Array[Int32],
  total_samples : Int64,
) -> Result[Bytes, String] {
  if packets.length() == 0 || packets.length() != block_samples.length() {
    return Err("remux: Ogg Vorbis stream has no packets")
  }
  if total_samples <= 0L {
    return Err("remux: Ogg Vorbis stream has no presentation samples")
  }
  let samples : Array[Int32] = Array::make(packets.length(), 0)
  let mut raw_total = 0L
  for i in 1..<packets.length() {
    if block_samples[i] <= 0 {
      return Err("remux: invalid Ogg Vorbis packet duration")
    }
    samples[i] = block_samples[i]
    raw_total += block_samples[i].to_int64()
  }
  let trim = raw_total - total_samples
  if trim < 0L {
    return Err("remux: Ogg Vorbis presentation length exceeds decoded packets")
  }
  let last = packets.length() - 1
  if last == 0 || trim > samples[last].to_int64() {
    return Err("remux: Ogg Vorbis end trim exceeds the final packet")
  }
  samples[last] = (samples[last].to_int64() - trim).to_int()
  let mux = match
    ogg_vorbis_muxer_new(
      id_header,
      comment_header,
      setup_header,
      preserve_comment=true,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for i, packet in packets {
    mux.write_packet(packet, samples[i])
  }
  Ok(mux.finish())
}

///|
/// Stream-copy an audio-only Matroska/WebM Vorbis track into Ogg Vorbis.
pub fn av_matroska_to_ogg_vorbis(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  matroska_to_ogg_vorbis(source)
}

///|
fn matroska_to_ogg_vorbis(source : MatroskaHeader) -> Result[Bytes, String] {
  if source.tracks.length() != 1 {
    return Err("remux: Ogg Vorbis output requires a single audio track")
  }
  let track = source.tracks[0]
  if track.track_type != 2UL {
    return Err("remux: Matroska track is not audio")
  }
  let codec_id = match track.codec_id {
    Some(v) => v
    None => return Err("remux: Matroska audio track has no codec id")
  }
  if codec_id != "A_VORBIS" {
    return Err(
      "remux: Ogg Vorbis output supports only Vorbis audio, found \{codec_id}",
    )
  }
  let private = match track.codec_priv {
    Some(v) => v
    None => return Err("remux: Matroska Vorbis track has no CodecPrivate")
  }
  let (id, comment, setup) = match ogg_vorbis_split_codec_private(private) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let channels = track.audio.channels.to_int()
  let rate = track.audio.samplerate.to_int()
  if channels < 1 || channels > 2 {
    return Err("remux: Ogg Vorbis output supports only mono or stereo audio")
  }
  if rate <= 0 {
    return Err("remux: Ogg Vorbis stream has no sample rate")
  }
  if track.codec_delay != 0UL {
    return Err("remux: Ogg Vorbis output cannot preserve Matroska CodecDelay")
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
        "remux: Ogg Vorbis output cannot preserve non-final DiscardPadding",
      )
    }
    if !packet.data.is_empty() {
      packets.push(packet.data)
      last_discard_ns = packet.discard_padding
    }
  }
  if packets.is_empty() {
    return Err("remux: Matroska Vorbis stream has no packets")
  }
  if last_discard_ns < 0L {
    return Err(
      "remux: Ogg Vorbis output does not support negative DiscardPadding",
    )
  }
  let block_samples = match
    @format_decode.ogg_vorbis_packet_durations(id, setup, packets) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut total = 0L
  for i in 1..<block_samples.length() {
    total += block_samples[i].to_int64()
  }
  let discard = if last_discard_ns > 0L {
    @libavutil.av_rescale(last_discard_ns, rate.to_int64(), 1000000000L)
  } else {
    0L
  }
  let total_samples = total - discard
  ogg_vorbis_write(id, comment, setup, packets, block_samples, total_samples)
}

///|
/// Rewrite an Ogg Vorbis file into Ogg Vorbis, preserving headers, tags,
/// packets and the presentation length.
pub fn av_ogg_vorbis_remux(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxVorbis) => ()
    _ => return Err("remux: Ogg Vorbis output supports only Vorbis audio")
  }
  let demux = match av_ogg_vorbis_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if demux.channels < 1 || demux.channels > 2 {
    return Err("remux: Ogg Vorbis output supports only mono or stereo audio")
  }
  if demux.packets.is_empty() || demux.total_samples <= 0L {
    return Err("remux: Ogg Vorbis stream has no presentation samples")
  }
  let packets : Array[Bytes] = []
  let block_samples : Array[Int32] = []
  for packet in demux.packets {
    packets.push(packet.data)
    block_samples.push(packet.duration + packet.end_trim)
  }
  ogg_vorbis_write(
    demux.id_header,
    demux.comment_header,
    demux.setup_header,
    packets,
    block_samples,
    demux.total_samples,
  )
}

///|
/// Stream-copy an audio-only Matroska Opus, Vorbis or FLAC track into Ogg.
pub fn av_matroska_to_ogg(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if source.tracks.length() != 1 {
    return Err("remux: Ogg output requires a single audio track")
  }
  let track = source.tracks[0]
  if track.track_type != 2UL {
    return Err("remux: Matroska track is not audio")
  }
  let codec_id = match track.codec_id {
    Some(v) => v
    None => return Err("remux: Matroska audio track has no codec id")
  }
  match codec_id {
    "A_OPUS" => matroska_to_ogg_opus(source)
    "A_VORBIS" => matroska_to_ogg_vorbis(source)
    "A_FLAC" => matroska_to_ogg_flac(source)
    _ =>
      Err(
        "remux: Ogg output supports only Opus, Vorbis and FLAC audio, found \{codec_id}",
      )
  }
}
