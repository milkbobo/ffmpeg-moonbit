///|
/// Audio-only FLAC stream-copy remux into Ogg FLAC from native FLAC, Matroska
/// and Ogg FLAC itself, and from Ogg FLAC into Matroska. STREAMINFO, metadata
/// blocks (including Vorbis comments) and coded frames are preserved.

///|
/// Parse Matroska FLAC CodecPrivate (`fLaC` + STREAMINFO + optional
/// metadata blocks) into the 34-byte STREAMINFO payload and metadata blocks.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn ogg_flac_matroska_headers(
  private : Bytes,
) -> Result[(Bytes, Array[Bytes]), String] {
  if private.length() == 34 {
    return Ok((private, []))
  }
  if private.length() < 42 || private[0:4].to_owned() != b"fLaC" {
    return Err("remux: invalid Matroska FLAC CodecPrivate")
  }
  if (private[4].to_int() & 0x7F) != 0 ||
    private[5].to_int() != 0 ||
    private[6].to_int() != 0 ||
    private[7].to_int() != 0x22 {
    return Err("remux: invalid Matroska FLAC CodecPrivate")
  }
  let streaminfo = private[8:42].to_owned()
  let headers : Array[Bytes] = []
  let mut cursor = 42
  while cursor < private.length() {
    if cursor + 4 > private.length() {
      return Err("remux: truncated Matroska FLAC metadata block")
    }
    let size = (private[cursor + 1].to_int() << 16) |
      (private[cursor + 2].to_int() << 8) |
      private[cursor + 3].to_int()
    let end = cursor + 4 + size
    if size < 0 || end > private.length() {
      return Err("remux: truncated Matroska FLAC metadata block")
    }
    headers.push(private[cursor:end].to_owned())
    cursor = end
  }
  Ok((streaminfo, headers))
}

///|
fn ogg_flac_frame_total(frames : Array[Bytes]) -> Result[Int64, String] {
  let mut total = 0L
  for frame in frames {
    let samples = match @libavcodec.flac_frame_samples(frame) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    total += samples.to_int64()
  }
  Ok(total)
}

///|
fn ogg_flac_write(
  streaminfo : Bytes,
  headers : Array[Bytes],
  frames : Array[Bytes],
  total_samples : Int64,
) -> Result[Bytes, String] {
  if frames.is_empty() {
    return Err("remux: FLAC stream has no frames")
  }
  let mux = match ogg_flac_muxer_new(streaminfo, headers, total_samples) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for frame in frames {
    if mux.write_packet(frame) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
fn native_flac_to_ogg(data : Bytes) -> Result[Bytes, String] {
  let (track, headers) = match @format_decode.av_flac_open_with_metadata(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // RFC 9639 recommends writing the Vorbis comment before other headers.
  let ordered = headers.filter(header => (header[0].to_int() & 0x7F) == 4)
  ordered.append(headers.filter(header => (header[0].to_int() & 0x7F) != 4))
  for i, header in ordered {
    let flags = (header[0].to_int() & 0x7F) |
      (if i + 1 == ordered.length() { 0x80 } else { 0 })
    if flags != header[0].to_int() {
      let updated : Array[Byte] = [flags.to_byte()]
      updated.append(header[1:].to_array())
      ordered[i] = Bytes::from_array(updated)
    }
  }
  ogg_flac_write(
    track.streaminfo,
    ordered,
    track.frames.map(frame => {
      let start = frame.pos.to_int()
      data[start:start + frame.size].to_owned()
    }),
    track.total_samples,
  )
}

///|
/// Stream-copy an audio-only Matroska FLAC track into Ogg FLAC.
pub fn av_matroska_to_ogg_flac(data : Bytes) -> Result[Bytes, String] {
  let source = match av_matroska_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  matroska_to_ogg_flac(source)
}

///|
fn matroska_to_ogg_flac(source : MatroskaHeader) -> Result[Bytes, String] {
  if source.tracks.length() != 1 {
    return Err("remux: Ogg FLAC output requires a single audio track")
  }
  let track = source.tracks[0]
  if track.track_type != 2UL {
    return Err("remux: Matroska track is not audio")
  }
  let codec_id = match track.codec_id {
    Some(v) => v
    None => return Err("remux: Matroska audio track has no codec id")
  }
  if codec_id != "A_FLAC" {
    return Err(
      "remux: Ogg FLAC output supports only FLAC audio, found \{codec_id}",
    )
  }
  let private = match track.codec_priv {
    Some(v) => v
    None => return Err("remux: Matroska FLAC track has no CodecPrivate")
  }
  let (streaminfo, headers) = match ogg_flac_matroska_headers(private) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rate = ogg_flac_bits(streaminfo, 80, 20).to_int()
  if rate <= 0 {
    return Err("remux: invalid Matroska FLAC STREAMINFO")
  }
  if track.codec_delay != 0UL {
    return Err("remux: Ogg FLAC output cannot preserve Matroska CodecDelay")
  }
  let frames : Array[Bytes] = []
  for packet in source.packets {
    if packet.stream_index != 0 {
      continue
    }
    if packet.discard_padding != 0L {
      return Err(
        "remux: Ogg FLAC output cannot preserve Matroska DiscardPadding",
      )
    }
    if packet.data.length() > 0 {
      frames.push(packet.data)
    }
  }
  if frames.is_empty() {
    return Err("remux: Matroska FLAC stream has no frames")
  }
  let total = ogg_flac_bits(streaminfo, 108, 36)
  let total_samples = if total > 0L {
    total
  } else {
    match ogg_flac_frame_total(frames) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  ogg_flac_write(streaminfo, headers, frames, total_samples)
}

///|
/// Rewrite an Ogg FLAC file into Ogg FLAC, preserving STREAMINFO, metadata
/// blocks, comment tags and coded frames.
pub fn av_ogg_flac_remux(data : Bytes) -> Result[Bytes, String] {
  match ogg_remux_audio_kind(data) {
    Some(RemuxFlac) => ()
    _ => return Err("remux: Ogg FLAC output supports only FLAC audio")
  }
  let demux = match av_ogg_flac_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let frames : Array[Bytes] = []
  for frame in demux.frames {
    frames.push(frame.data)
  }
  if frames.is_empty() {
    return Err("remux: Ogg FLAC stream has no frames")
  }
  ogg_flac_write(demux.streaminfo, demux.headers, frames, demux.total_samples)
}

///|
/// Stream-copy an Ogg FLAC file into an audio-only Matroska track.
fn ogg_remux_flac(data : Bytes) -> Result[Bytes, String] {
  let demux = match av_ogg_flac_open(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if demux.frames.is_empty() {
    return Err("remux: Ogg FLAC stream has no frames")
  }
  let rate = demux.sample_rate.to_int64()
  if rate <= 0L {
    return Err("remux: Ogg FLAC stream has no sample rate")
  }
  let mux = match
    mkv_flac_muxer_new(demux.streaminfo, headers=demux.headers, language="und") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  for frame in demux.frames {
    let samples = match @libavcodec.flac_frame_samples(frame.data) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let pts_ms = @libavutil.av_rescale(frame.pts, 1000L, rate)
    let end_ms = @libavutil.av_rescale(
      frame.pts + samples.to_int64(),
      1000L,
      rate,
    )
    let duration_ms = (end_ms - pts_ms).max(0L).to_int()
    if mux.write_packet(frame.data, pts_ms, duration_ms) is Err(e) {
      return Err(e)
    }
  }
  Ok(mux.finish())
}
