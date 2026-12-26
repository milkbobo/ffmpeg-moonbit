///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn playback_open_adts(data : Bytes) -> MediaFile raise MediaError {
  let track = match adts_open(data, for_playback=true) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  let (asc, multiplier, channels) = playback_adts_config(data, track.frames[0])
  {
    format_name: "aac",
    streams: [
      {
        index: 0,
        media_type: Audio,
        codec_id: "aac",
        sample_rate: track.sample_rate * multiplier,
        channels,
        width: 0,
        height: 0,
        extradata: Some(asc),
        bits_per_coded_sample: 0,
        palette: None,
      },
    ],
    source: RawAdts(track, data, multiplier),
    cursor: [0],
  }
}

///|
fn playback_adts_config(
  data : Bytes,
  first : RawAudioFrame,
) -> (Bytes, Int32, Int32) raise MediaError {
  let pos = first.pos.to_int()
  playback_adts_packet_config(
    data[pos:pos + first.size].to_owned(),
    first.duration,
  )
}

///|
fn playback_adts_packet_config(
  packet : Bytes,
  duration : Int32,
  asc? : Bytes,
) -> (Bytes, Int32, Int32) raise MediaError {
  // The ADTS header parse and the ASC synthesis live in
  // `patented/format_decode`; the SBR/PS presentation analysis stays a codec
  // call.
  let asc = match asc {
    Some(asc) => asc
    None =>
      match adts_frame_asc(packet) {
        Ok(asc) => asc
        Err(e) => raise DemuxError(e)
      }
  }
  match @patented_audio_decode.aac_adts_presentation(asc, aac_strip_adts(packet), duration) {
    Ok((scale, channels)) => (asc, scale, channels)
    Err(error) => raise DecodeError(error)
  }
}

///|
fn playback_adts_stream_info(
  info : StreamInfo,
  coded : Result[Bytes, String],
  asc? : Bytes,
) -> StreamInfo raise MediaError {
  let packet = match coded {
    Ok(packet) => packet
    Err(e) => raise DemuxError(e)
  }
  let (asc, multiplier, channels) = playback_adts_packet_config(
    packet,
    1024,
    asc?,
  )
  // Packet timestamps, when present, keep the AAC core time base. Stream
  // metadata describes the decoded output, which can have twice the core rate.
  {
    ..info,
    sample_rate: info.sample_rate * multiplier,
    channels,
    extradata: Some(asc),
  }
}
