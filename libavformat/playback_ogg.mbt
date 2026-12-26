///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv enum PlaybackOggCodec {
  Vorbis
  Flac
  Speex
  Theora
}

///|
fn playback_ogg_codec(data : Bytes) -> PlaybackOggCodec? {
  guard data.length() >= 28 && data[26] != b'\x00' else { return None }
  let start = 27 + data[26].to_int()
  guard start + 7 <= data.length() else { return None }
  let first_segment = data[27].to_int()
  if first_segment >= 7 && data[start:start + 7].to_owned() == b"\x01vorbis" {
    Some(Vorbis)
  } else if first_segment >= 5 &&
    data[start:start + 5].to_owned() == b"\x7fFLAC" {
    Some(Flac)
  } else if first_segment >= 8 &&
    data[start:start + 8].to_owned() == b"Speex   " {
    Some(Speex)
  } else if first_segment >= 7 &&
    data[start:start + 7].to_owned() == b"\x80theora" {
    Some(Theora)
  } else {
    None
  }
}

///|
fn playback_ogg_open(
  data : Bytes,
  format_name : String,
  codec : PlaybackOggCodec,
) -> MediaFile raise MediaError {
  let (source, name, rate, channels, extradata) = match codec {
    Vorbis => {
      let d = match av_ogg_vorbis_open(data) {
        Ok(value) => value
        Err(e) => raise DemuxError(e)
      }
      let extra = playback_ogg_vorbis_extradata(d)
      (OggVorbis(d), "vorbis", d.sample_rate, d.channels, extra)
    }
    Flac => {
      let d = match av_ogg_flac_open(data) {
        Ok(value) => value
        Err(e) => raise DemuxError(e)
      }
      (OggFlac(d), "flac", d.sample_rate, d.channels, d.streaminfo)
    }
    Speex => {
      let d = match av_ogg_speex_open(data) {
        Ok(value) => value
        Err(e) => raise DemuxError(e)
      }
      (OggSpeex(d), "speex", d.rate, d.channels, d.extradata)
    }
    Theora => abort("unreachable: Theora opens through playback_ogg_open_theora")
  }
  {
    format_name,
    streams: [
      {
        index: 0,
        media_type: Audio,
        codec_id: name,
        sample_rate: rate,
        channels,
        width: 0,
        height: 0,
        extradata: Some(extradata),
        bits_per_coded_sample: 0,
        palette: None,
      },
    ],
    source,
    cursor: [0],
  }
}

///|
fn playback_ogg_open_theora(
  data : Bytes,
  format_name : String,
) -> MediaFile raise MediaError {
  let d = match av_ogg_theora_open(data) {
    Ok(value) => value
    Err(e) => raise DemuxError(e)
  }
  {
    format_name,
    streams: [
      {
        index: 0,
        media_type: Video,
        codec_id: "theora",
        sample_rate: 0,
        channels: 0,
        width: d.width,
        height: d.height,
        extradata: Some(d.extradata),
        bits_per_coded_sample: 0,
        palette: None,
      },
    ],
    source: OggTheora(d),
    cursor: [0],
  }
}

///|
fn playback_ogg_audio_decoder(
  info : StreamInfo,
) -> AudioDecoder raise MediaError {
  guard info.extradata is Some(extra) else {
    raise UnsupportedCodec(info.codec_id + " without extradata")
  }
  let dec : AudioDec = if info.codec_id == "flac" {
    guard flac_streaminfo_payload(extra) is Some(streaminfo) else {
      raise DecodeError("flac: invalid STREAMINFO")
    }
    AudioDec::Flac(streaminfo)
  } else {
    guard extra.length() >= 3 && extra[0] == b'\x02' else {
      raise DecodeError("vorbis: invalid Xiph header lacing")
    }
    let sizes = FixedArray::make(2, 0)
    let mut cursor = 1
    for index in 0..<2 {
      while true {
        guard cursor < extra.length() else {
          raise DecodeError("vorbis: truncated Xiph header lacing")
        }
        let value = extra[cursor].to_int()
        sizes[index] = sizes[index] + value
        cursor = cursor + 1
        if value < 255 {
          break
        }
      }
    }
    guard sizes[0] <= extra.length() - cursor &&
      sizes[1] < extra.length() - cursor - sizes[0] else {
      raise DecodeError("vorbis: truncated Xiph headers")
    }
    let id = extra[cursor:cursor + sizes[0]].to_owned()
    let setup = extra[cursor + sizes[0] + sizes[1]:].to_owned()
    match @libavcodec.vorbis_decoder_new(id, setup) {
      Ok(value) => Vorbis(value, { val: -1, })
      Err(e) => raise DecodeError(e)
    }
  }
  { dec, channels: info.channels, sample_rate: info.sample_rate, }
}
///|
/// Xiph-laced Vorbis headers for the facade's audio decoder: the number of
/// headers (3), 255-based lace sizes for the identification and comment
/// headers, then the three headers themselves.
fn playback_ogg_vorbis_extradata(d : OggVorbisDemux) -> Bytes {
  let lace : Array[Byte] = [b'\x02']
  for size in [d.id_header.length(), d.comment_header.length()] {
    for _ in 0..<(size / 255) {
      lace.push(b'\xff')
    }
    lace.push((size % 255).to_byte())
  }
  Bytes::from_array(lace) +
  d.id_header +
  d.comment_header +
  d.setup_header
}

///|
/// Samples to drop from the end of a decoded Vorbis stream: the decoded
/// length minus the container's total samples, preserving the offset for
/// positive initial granules (matching the single-stream Vorbis path).
fn playback_ogg_vorbis_tail(
  demux : OggVorbisDemux,
  first_val : Int64,
  decoded_len : Int,
) -> Int {
  if demux.total_samples <= 0L || decoded_len <= 0 {
    return 0
  }
  let offset = if demux.packets.length() > 0 && demux.packets[0].granule == 0L {
    0L
  } else {
    first_val.max(0L)
  }
  (decoded_len.to_int64() - (demux.total_samples - offset).max(0L))
  .max(0L)
  .to_int()
}

///|
/// The audio logical stream of a multiplexed Ogg file.
pub(all) enum PlaybackOggAudioDemux {
  PlaybackOggOpus(OggOpusDemux)
  PlaybackOggVorbis(OggVorbisDemux)
  PlaybackOggFlac(OggFlacDemux)
  PlaybackOggSpeex(OggSpeexDemux)
}

///|
/// A multiplexed Ogg file with one Theora video stream and one audio stream
/// (Vorbis, Opus, FLAC or Speex). `packets` holds the video and audio packets
/// of both logical streams merged by presentation time.
pub(all) struct OggAvDemux {
  theora : OggTheoraDemux
  audio : PlaybackOggAudioDemux
  video_index : Int32
  audio_index : Int32
  packets : Array[MediaPacket]
}

///|
priv enum PlaybackOggLogicalKind {
  LogicalTheora
  LogicalVorbis
  LogicalFlac
  LogicalSpeex
  LogicalOpus
  LogicalOther
}

///|
priv struct PlaybackOggLogical {
  serial : Int32
  kind : PlaybackOggLogicalKind
  bytes : Array[Byte]
}

///|
fn playback_ogg_bytes_at(
  data : Bytes,
  start : Int32,
  end : Int32,
  magic : Bytes,
) -> Bool {
  if end - start < magic.length() {
    return false
  }
  let mut i = 0
  while i < magic.length() {
    if data[start + i] != magic[i] {
      return false
    }
    i += 1
  }
  true
}

///|
/// Classify a logical stream from its first (BOS) page payload.
fn playback_ogg_first_kind(
  data : Bytes,
  start : Int32,
  end : Int32,
) -> PlaybackOggLogicalKind {
  if end - start >= 7 &&
    data[start] == b'\x80' &&
    playback_ogg_bytes_at(data, start + 1, end, b"theora") {
    LogicalTheora
  } else if end - start >= 7 &&
    data[start] == b'\x01' &&
    playback_ogg_bytes_at(data, start + 1, end, b"vorbis") {
    LogicalVorbis
  } else if playback_ogg_bytes_at(data, start, end, b"\x7fFLAC") {
    LogicalFlac
  } else if playback_ogg_bytes_at(data, start, end, b"Speex   ") {
    LogicalSpeex
  } else if playback_ogg_bytes_at(data, start, end, b"OpusHead") {
    LogicalOpus
  } else {
    LogicalOther
  }
}

///|
/// Split the Ogg pages by logical stream (the serial number), keeping each
/// stream's pages in order. Concatenating one stream's pages yields a valid
/// single-stream Ogg buffer because every page keeps its own sequence number
/// and CRC. Returns `None` when the page layout is malformed.
fn playback_ogg_scan(data : Bytes) -> Array[PlaybackOggLogical]? {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return None
  }
  let streams : Array[PlaybackOggLogical] = []
  let mut pos = 0
  while pos + 27 <= data.length() {
    if data[pos:pos + 4].to_owned() != b"OggS" {
      return None
    }
    let nseg = data[pos + 26].to_int()
    if pos + 27 + nseg > data.length() {
      return None
    }
    let mut payload = 0
    let mut i = 0
    while i < nseg {
      payload += data[pos + 27 + i].to_int()
      i += 1
    }
    let page_end = pos + 27 + nseg + payload
    if page_end > data.length() {
      return None
    }
    let serial = (data[pos + 14].to_uint() |
      (data[pos + 15].to_uint() << 8) |
      (data[pos + 16].to_uint() << 16) |
      (data[pos + 17].to_uint() << 24)).reinterpret_as_int()
    let mut idx = -1
    let mut j = 0
    while j < streams.length() {
      if streams[j].serial == serial {
        idx = j
      }
      j += 1
    }
    if idx < 0 {
      streams.push({
        serial,
        kind: playback_ogg_first_kind(data, pos + 27 + nseg, page_end),
        bytes: [],
      })
      idx = streams.length() - 1
    }
    let target = streams[idx]
    let mut k = pos
    while k < page_end {
      target.bytes.push(data[k])
      k += 1
    }
    pos = page_end
  }
  Some(streams)
}

///|
fn playback_ogg_audio_stream_info(
  audio : PlaybackOggAudioDemux,
  index : Int32,
) -> StreamInfo {
  let (codec, rate, channels, extra) = match audio {
    PlaybackOggOpus(d) => ("opus", 48000, d.channels, d.extradata)
    PlaybackOggVorbis(d) =>
      ("vorbis", d.sample_rate, d.channels, playback_ogg_vorbis_extradata(d))
    PlaybackOggFlac(d) => ("flac", d.sample_rate, d.channels, d.streaminfo)
    PlaybackOggSpeex(d) => ("speex", d.rate, d.channels, d.extradata)
  }
  {
    index,
    media_type: Audio,
    codec_id: codec,
    sample_rate: rate,
    channels,
    width: 0,
    height: 0,
    extradata: Some(extra),
    bits_per_coded_sample: 0,
    palette: None,
  }
}

///|
fn playback_ogg_audio_packets(
  audio : PlaybackOggAudioDemux,
  index : Int32,
) -> (Array[MediaPacket], Double) {
  let packets : Array[MediaPacket] = []
  let rate = match audio {
    PlaybackOggOpus(d) => {
      for p in d.packets {
        packets.push({
          stream_index: index,
          data: p.data,
          pts: p.pts,
          keyframe: true,
        })
      }
      48000.0
    }
    PlaybackOggVorbis(d) => {
      for p in d.packets {
        packets.push({
          stream_index: index,
          data: p.data,
          pts: p.pts.max(0L),
          keyframe: true,
        })
      }
      d.sample_rate.to_double()
    }
    PlaybackOggFlac(d) => {
      for f in d.frames {
        packets.push({
          stream_index: index,
          data: f.data,
          pts: f.pts,
          keyframe: true,
        })
      }
      d.sample_rate.to_double()
    }
    PlaybackOggSpeex(d) => {
      for p in d.packets {
        packets.push({
          stream_index: index,
          data: p.data,
          pts: p.pts,
          keyframe: true,
        })
      }
      d.rate.to_double()
    }
  }
  (packets, rate)
}

///|
/// Merge the video and audio packets by presentation time; on equal
/// timestamps the video packet comes first and each stream keeps its own
/// packet order.
fn playback_ogg_merge_av(
  video : Array[MediaPacket],
  video_rate : Double,
  audio : Array[MediaPacket],
  audio_rate : Double,
) -> Array[MediaPacket] {
  let out : Array[MediaPacket] = []
  let mut vi = 0
  let mut ai = 0
  while vi < video.length() || ai < audio.length() {
    let take_video = if vi >= video.length() {
      false
    } else if ai >= audio.length() {
      true
    } else if video_rate > 0.0 && audio_rate > 0.0 {
      // An untimed video packet (negative sentinel) sorts as time zero;
      // negative audio timestamps are real (Opus pre-skip).
      let vp = if video[vi].pts < 0L { 0L } else { video[vi].pts }
      let ap = audio[ai].pts
      vp.to_double() / video_rate <= ap.to_double() / audio_rate
    } else {
      true
    }
    if take_video {
      out.push(video[vi])
      vi += 1
    } else {
      out.push(audio[ai])
      ai += 1
    }
  }
  out
}

///|
/// Open an Ogg file that carries both a Theora video stream and an audio
/// stream (Vorbis, Opus, FLAC or Speex) as one `MediaFile` with two streams in
/// BOS page order. Returns `None` for single-stream files and for layouts
/// without either a Theora or an audio logical stream, so the caller keeps the
/// existing single-stream adapters.
fn playback_ogg_open_multiplexed(
  data : Bytes,
  format_name : String,
) -> MediaFile? raise MediaError {
  let streams = match playback_ogg_scan(data) {
    Some(v) => v
    None => return None
  }
  let mut video_pos = -1
  let mut audio_pos = -1
  let mut i = 0
  while i < streams.length() {
    if video_pos < 0 && streams[i].kind is LogicalTheora {
      video_pos = i
    }
    if audio_pos < 0 &&
      streams[i].kind is (LogicalVorbis | LogicalFlac | LogicalSpeex |
        LogicalOpus) {
      audio_pos = i
    }
    i += 1
  }
  if video_pos < 0 || audio_pos < 0 {
    return None
  }
  let video_bytes = Bytes::from_array(streams[video_pos].bytes)
  let audio_bytes = Bytes::from_array(streams[audio_pos].bytes)
  let theora = match av_ogg_theora_open(video_bytes) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  let audio : PlaybackOggAudioDemux = match streams[audio_pos].kind {
    LogicalVorbis =>
      match av_ogg_vorbis_open(audio_bytes) {
        Ok(v) => PlaybackOggVorbis(v)
        Err(e) => raise DemuxError(e)
      }
    LogicalFlac =>
      match av_ogg_flac_open(audio_bytes) {
        Ok(v) => PlaybackOggFlac(v)
        Err(e) => raise DemuxError(e)
      }
    LogicalSpeex =>
      match av_ogg_speex_open(audio_bytes) {
        Ok(v) => PlaybackOggSpeex(v)
        Err(e) => raise DemuxError(e)
      }
    LogicalOpus =>
      match av_ogg_opus_open(audio_bytes) {
        Ok(v) => PlaybackOggOpus(v)
        Err(e) => raise DemuxError(e)
      }
    _ => abort("unreachable: Ogg logical stream has no audio demuxer")
  }
  let (video_index, audio_index) = if video_pos < audio_pos {
    (0, 1)
  } else {
    (1, 0)
  }
  let video_stream : StreamInfo = {
    index: video_index,
    media_type: Video,
    codec_id: "theora",
    sample_rate: 0,
    channels: 0,
    width: theora.width,
    height: theora.height,
    extradata: Some(theora.extradata),
    bits_per_coded_sample: 0,
    palette: None,
  }
  let audio_stream = playback_ogg_audio_stream_info(audio, audio_index)
  let info : Array[StreamInfo] = if video_index == 0 {
    [video_stream, audio_stream]
  } else {
    [audio_stream, video_stream]
  }
  let video_rate = if theora.fps_num > 0 && theora.fps_den > 0 {
    theora.fps_num.to_double() / theora.fps_den.to_double()
  } else {
    0.0
  }
  let video_packets : Array[MediaPacket] = []
  for p in theora.packets {
    video_packets.push({
      stream_index: video_index,
      data: p.data,
      pts: p.pts,
      keyframe: p.keyframe,
    })
  }
  let (audio_packets, audio_rate) = playback_ogg_audio_packets(
    audio,
    audio_index,
  )
  Some({
    format_name,
    streams: info,
    source: OggAv({
      theora,
      audio,
      video_index,
      audio_index,
      packets: playback_ogg_merge_av(
        video_packets,
        video_rate,
        audio_packets,
        audio_rate,
      ),
    }),
    cursor: [0],
  })
}