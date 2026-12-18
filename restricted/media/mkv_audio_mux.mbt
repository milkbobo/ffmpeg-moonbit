///|
/// Audio-only Matroska writer for FLAC streams, built from the reviewed
/// EBML helper in restricted/format_encode.

///|
fn mkv_flac_codec_private(streaminfo : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for b in b"fLaC" {
    out.push(b)
  }
  out.push(b'\x80')
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x22')
  for b in streaminfo {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Wrap native FLAC file bytes in an audio-only Matroska document
/// (`A_FLAC`, codec private `fLaC` + STREAMINFO, one FLAC frame per block).
pub fn flac_to_mkv(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_flac_open(data))
  guard !track.frames.is_empty() else {
    fail("restricted: FLAC stream has no frames")
  }
  let rate = track.sample_rate.to_int64()
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(
    audio,
    0xB5,
    1,
    track.sample_rate.to_double(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    track.channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x6264,
    2,
    track.bits.reinterpret_as_uint().to_uint64(),
  )
  let events : Array[@format_encode.MkvAudioEvent] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    let packet = data[start:start + frame.size].to_owned()
    let pts_ms = frame.pts * 1000L / rate
    let end_ms = (frame.pts + frame.duration.to_int64()) * 1000L / rate
    events.push({
      pts_ms,
      data: packet,
      duration_ms: (end_ms - pts_ms).to_int(),
    })
  }
  let duration_ms = track.total_samples.to_double() * 1000.0 / rate.to_double()
  @format_encode.mkv_audio_document(
    "A_FLAC",
    mkv_flac_codec_private(track.streaminfo),
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode an integer PCM WAV as FLAC (through `wav_to_flac`) and wrap the
/// resulting frames in an audio-only Matroska document.
pub fn wav_to_mkv_flac(data : Bytes) -> Bytes raise {
  flac_to_mkv(wav_to_flac(data))
}
