///|
/// Encode mono or stereo PCM as AAC-LC in Matroska at the source sample rate.
/// CodecDelay and DiscardPadding preserve the PCM presentation length.
pub fn DecodedAudio::to_mkv_aac(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("Matroska AAC-LC export requires mono or stereo")
  }
  let frame_size = 1024L
  let rate = self.sample_rate.to_int64()
  let delay_ns = @libavutil.av_rescale(frame_size, 1000000000L, rate)
  let mux = match
    mkv_aac_muxer_new(
      self.sample_rate,
      channels=self.channels,
      codec_delay_ns=delay_ns.reinterpret_as_uint64(),
    ) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let count = self.samples[0].length().to_int64()
  let mut offset = 0L
  self.encode_aac_lc(payload => {
    let pts = @libavutil.av_rescale(offset, 1000L, rate)
    offset += frame_size
    let end = @libavutil.av_rescale(offset, 1000L, rate)
    mux.write_packet(payload.to_owned(), pts, (end - pts).to_int())
  })
  let padding_ns = @libavutil.av_rescale(
    offset - frame_size - count,
    1000000000L,
    rate,
  )
  mux.serialize(Some(count.to_double() * 1000.0 / rate.to_double()), padding_ns)
}

///|
/// One FLAC-in-Matroska track. CodecPrivate is the native `fLaC` marker plus
/// STREAMINFO (and any extra metadata blocks); packets are FLAC frames.
pub struct MkvFlacMuxer {
  streaminfo : Bytes
  headers : Array[Bytes]
  sample_rate : Int32
  channels : Int32
  bits : Int32
  language : String
  events : Array[MkvAudioEvent]
}

///|
pub fn mkv_flac_muxer_new(
  streaminfo : Bytes,
  headers~ : Array[Bytes] = [],
  language~ : String = "und",
) -> Result[MkvFlacMuxer, String] {
  if streaminfo.length() != 34 {
    return Err("EINVAL: invalid FLAC STREAMINFO")
  }
  let sample_rate = ogg_flac_bits(streaminfo, 80, 20).to_int()
  let channels = ogg_flac_bits(streaminfo, 100, 3).to_int() + 1
  let bits = ogg_flac_bits(streaminfo, 103, 5).to_int() + 1
  if sample_rate <= 0 {
    return Err("EINVAL: invalid FLAC sample rate")
  }
  for block in headers {
    if block.length() < 4 {
      return Err("EINVAL: invalid FLAC metadata block")
    }
  }
  Ok({
    streaminfo,
    headers,
    sample_rate,
    channels,
    bits,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
pub fn MkvFlacMuxer::write_packet(
  self : MkvFlacMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if packet.length() < 6 || duration_ms < 0 || pts_ms < 0L {
    return Err("EINVAL: invalid MKV/FLAC frame")
  }
  self.events.push({ pts_ms, data: packet, duration_ms, })
  Ok(())
}

///|
fn MkvFlacMuxer::codec_private(self : MkvFlacMuxer) -> Bytes {
  let out : Array[Byte] = []
  for b in b"fLaC" {
    out.push(b)
  }
  out.push(if self.headers.length() == 0 { b'\x80' } else { b'\x00' })
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x22')
  for b in self.streaminfo {
    out.push(b)
  }
  for block in self.headers {
    for b in block {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
pub fn MkvFlacMuxer::finish(self : MkvFlacMuxer) -> Bytes {
  self.serialize(None)
}

///|
fn MkvFlacMuxer::serialize(self : MkvFlacMuxer, duration_ms : Double?) -> Bytes {
  let audio : Array[Byte] = []
  webm_float_elem(audio, 0xB5, 1, self.sample_rate.to_double())
  webm_uint_elem(
    audio,
    0x9F,
    1,
    self.channels.reinterpret_as_uint().to_uint64(),
  )
  webm_uint_elem(audio, 0x6264, 2, self.bits.reinterpret_as_uint().to_uint64())
  mkv_audio_document(
    "A_FLAC",
    self.codec_private(),
    audio,
    self.events,
    language=self.language,
    duration_ms?,
  )
}

///|
/// Wrap native FLAC frames in Matroska, preserving STREAMINFO and coded data.
pub fn av_mkv_mux_flac(data : Bytes) -> Result[Bytes, String] {
  let track = match av_flac_open(data) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  guard !track.frames.is_empty() &&
    data.length().to_int64() + track.frames.length().to_int64() * 32L <=
    0x7fffffffL - 1024L else {
    return Err("mkv: empty or oversized FLAC stream")
  }
  let mux = match mkv_flac_muxer_new(track.streaminfo) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let rate = track.sample_rate.to_int64()
  for frame in track.frames {
    let start = frame.pos.to_int()
    let packet = data[start:start + frame.size].to_owned()
    let pts = @libavutil.av_rescale(frame.pts, 1000L, rate)
    let end = @libavutil.av_rescale(
      frame.pts + frame.duration.to_int64(),
      1000L,
      rate,
    )
    if mux.write_packet(packet, pts, (end - pts).to_int()) is Err(error) {
      return Err(error)
    }
  }
  let duration_ms = track.total_samples.to_double() * 1000.0 / rate.to_double()
  Ok(mux.serialize(Some(duration_ms)))
}

///|
/// Encode 16-, 24- or 32-bit FLAC in Matroska.
pub fn DecodedAudio::to_mkv_flac(
  self : DecodedAudio,
  bits~ : Int32 = 24,
) -> Bytes raise MediaError {
  let encoded = self.encode_flac_pcm(bits)
  guard self.channel_mask == 0U ||
    self.channel_mask == flac_default_channel_mask(encoded.channels) else {
    raise UnsupportedCodec(
      "Matroska FLAC export requires a standard FLAC channel layout",
    )
  }
  match av_mkv_mux_flac(encoded.file()) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
}

///|
/// One AC-3 or E-AC-3 track in Matroska (`A_AC3` / `A_EAC3`).  The codec
/// state is fully in-band, so no CodecPrivate is written.
pub struct MkvAc3Muxer {
  codec_id : String
  sample_rate : Int32
  channels : Int32
  language : String
  events : Array[MkvAudioEvent]
}

///|
pub fn mkv_ac3_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  language~ : String = "und",
) -> Result[MkvAc3Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 6 {
    return Err("EINVAL: invalid MKV/AC-3 stream parameters")
  }
  Ok({
    codec_id: "A_AC3",
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
pub fn mkv_eac3_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  language~ : String = "und",
) -> Result[MkvAc3Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 6 {
    return Err("EINVAL: invalid MKV/E-AC-3 stream parameters")
  }
  Ok({
    codec_id: "A_EAC3",
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
/// One MP3 track in Matroska (`A_MPEG/L3`).  MP3 frames are self-describing,
/// so no CodecPrivate is written.
pub fn mkv_mp3_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  language~ : String = "und",
) -> Result[MkvAc3Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 2 {
    return Err("EINVAL: invalid MKV/MP3 stream parameters")
  }
  Ok({
    codec_id: "A_MPEG/L3",
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
pub fn MkvAc3Muxer::write_packet(
  self : MkvAc3Muxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if packet.length() < 2 || duration_ms <= 0 || pts_ms < 0L {
    return Err("EINVAL: invalid MKV/AC-3 packet")
  }
  self.events.push({ pts_ms, data: packet, duration_ms, })
  Ok(())
}

///|
pub fn MkvAc3Muxer::finish(self : MkvAc3Muxer) -> Bytes {
  let audio : Array[Byte] = []
  webm_float_elem(audio, 0xB5, 1, self.sample_rate.to_double())
  webm_uint_elem(
    audio,
    0x9F,
    1,
    self.channels.reinterpret_as_uint().to_uint64(),
  )
  mkv_audio_document(
    self.codec_id,
    b"",
    audio,
    self.events,
    language=self.language,
  )
}
