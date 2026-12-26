///|
/// Audio-only Matroska writer for FLAC streams, built from the reviewed
/// EBML helper in restricted/format_encode.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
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
/// Wrap an Ogg FLAC file in an audio-only Matroska document (`A_FLAC`)
/// without re-encoding: the native FLAC stream extracted from the Ogg pages
/// is wrapped by `flac_to_mkv`.
pub fn ogg_flac_to_mkv(data : Bytes) -> Bytes raise {
  flac_to_mkv(ogg_flac_to_flac(data))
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
///|
fn mkv_xiph_lace(out : Array[Byte], size : Int) -> Unit {
  let mut left = size
  while left >= 255 {
    out.push((255).to_byte())
    left -= 255
  }
  out.push(left.to_byte())
}

///|
/// Build the Xiph-laced three-header Vorbis CodecPrivate block.
fn mkv_vorbis_codec_private(
  id : Bytes,
  comment : Bytes,
  setup : Bytes,
) -> Bytes {
  let out : Array[Byte] = []
  out.push((2).to_byte())
  mkv_xiph_lace(out, id.length())
  mkv_xiph_lace(out, comment.length())
  for b in id {
    out.push(b)
  }
  for b in comment {
    out.push(b)
  }
  for b in setup {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// Wrap an Ogg Vorbis file in an audio-only Matroska document (`A_VORBIS`,
/// Xiph-laced three-header CodecPrivate, one block per Vorbis packet using
/// the packet PTS/durations from the Ogg demuxer).
pub fn vorbis_to_mkv(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_ogg_vorbis_open(data))
  guard !demux.packets.is_empty() else {
    fail("restricted: Ogg Vorbis stream has no packets")
  }
  let rate = demux.sample_rate.to_int64()
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(
    audio,
    0xB5,
    1,
    demux.sample_rate.to_double(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    demux.channels.reinterpret_as_uint().to_uint64(),
  )
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut cursor = 0L
  for packet in demux.packets {
    let pts = if packet.pts >= 0L { packet.pts } else { cursor }
    let pts_ms = pts * 1000L / rate
    let end = pts + packet.duration.to_int64()
    let end_ms = end * 1000L / rate
    events.push({
      pts_ms,
      data: packet.data,
      duration_ms: (end_ms - pts_ms).to_int(),
    })
    cursor = end
  }
  let duration_ms = demux.total_samples.to_double() * 1000.0 / rate.to_double()
  let codec_private = mkv_vorbis_codec_private(
    demux.id_header,
    demux.comment_header,
    demux.setup_header,
  )
  @format_encode.mkv_audio_document(
    "A_VORBIS",
    codec_private,
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode a mono/stereo WAV as Ogg Vorbis (through `wav_to_ogg_vorbis`) and
/// wrap the stream in an audio-only Matroska document.
pub fn wav_to_mkv_vorbis(data : Bytes) -> Bytes raise {
  vorbis_to_mkv(wav_to_ogg_vorbis(data))
}///|
fn mkv_mpeg_audio_document(codec_id : String, data : Bytes) -> Bytes raise {
  let track = require(@format_shared.av_mp3_open(data))
  guard !track.frames.is_empty() else {
    fail("restricted: MPEG audio stream has no frames")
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
  let events : Array[@format_encode.MkvAudioEvent] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    let pts_ms = frame.pts * 1000L / rate
    let end_ms = (frame.pts + frame.duration.to_int64()) * 1000L / rate
    events.push({
      pts_ms,
      data: data[start:start + frame.size].to_owned(),
      duration_ms: (end_ms - pts_ms).to_int(),
    })
  }
  let duration_ms = track.total_samples.to_double() * 1000.0 / rate.to_double()
  @format_encode.mkv_audio_document(
    codec_id,
    b"",
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Wrap a raw MP3 elementary stream (optionally with leading ID3v2/Info
/// frame, skipped by `av_mp3_open`) in an audio-only Matroska document
/// (`A_MPEG/L3`, no CodecPrivate, one MP3 frame per block).
pub fn mp3_to_mkv(data : Bytes) -> Bytes raise {
  mkv_mpeg_audio_document("A_MPEG/L3", data)
}

///|
/// Wrap a raw MPEG-1 Layer II (MP2) elementary stream in an audio-only
/// Matroska document (`A_MPEG/L2`, no CodecPrivate, one frame per block).
pub fn mp2_to_mkv(data : Bytes) -> Bytes raise {
  mkv_mpeg_audio_document("A_MPEG/L2", data)
}

///|
/// Encode a mono/stereo WAV as MP3 at `bit_rate` and wrap it in an
/// audio-only Matroska document.
pub fn wav_to_mkv_mp3(data : Bytes, bit_rate : Int32) -> Bytes raise {
  mp3_to_mkv(wav_to_mp3(data, bit_rate))
}

///|
/// Encode a mono/stereo WAV as MP2 at `bit_rate` and wrap it in an
/// audio-only Matroska document.
pub fn wav_to_mkv_mp2(data : Bytes, bit_rate : Int32) -> Bytes raise {
  mp2_to_mkv(wav_to_mp2(data, bit_rate))
}
///|
/// Wrap an Ogg Speex stream in an audio-only Matroska document
/// (`A_MS/ACM`, CodecPrivate = 18-byte WAVEFORMATEX with Speex tag `0xA109`
/// and cbSize 80 followed by the 80-byte Speex header, one block per audio
/// packet).
pub fn speex_to_mkv(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_ogg_speex_open(data))
  guard !demux.packets.is_empty() else {
    fail("restricted: Ogg Speex stream has no packets")
  }
  guard demux.extradata.length() >= 80 && demux.channels > 0 && demux.rate > 0 else {
    fail("restricted: invalid Speex stream parameters")
  }
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(audio, 0xB5, 1, demux.rate.to_double())
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    demux.channels.reinterpret_as_uint().to_uint64(),
  )
  let cp : Array[Byte] = [
    b'\x09',
    b'\xa1',
    (demux.channels & 0xff).to_byte(),
    ((demux.channels >> 8) & 0xff).to_byte(),
  ]
  for i in 0..<4 {
    cp.push(((demux.rate >> (8 * i)) & 0xff).to_byte())
  }
  let avg = if demux.bitrate > 0 { demux.bitrate / 8 } else { 0 }
  for i in 0..<4 {
    cp.push(((avg >> (8 * i)) & 0xff).to_byte())
  }
  let align = demux.channels * 2
  cp.push((align & 0xff).to_byte())
  cp.push(((align >> 8) & 0xff).to_byte())
  cp.push(b'\x10')
  cp.push(b'\x00')
  cp.push(b'\x50')
  cp.push(b'\x00')
  for i in 0..<80 {
    cp.push(demux.extradata[i])
  }
  let rate = demux.rate.to_int64()
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut cursor = 0L
  for packet in demux.packets {
    let pts = if packet.pts >= 0L { packet.pts } else { cursor }
    let pts_ms = pts * 1000L / rate
    let end = pts + packet.duration.to_int64()
    let end_ms = end * 1000L / rate
    events.push({
      pts_ms,
      data: packet.data,
      duration_ms: (end_ms - pts_ms).to_int(),
    })
    cursor = end
  }
  let duration_ms = demux.total_samples.to_double() * 1000.0 /
    rate.to_double()
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    Bytes::from_array(cp),
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Wrap a Microsoft xWMA (WMA v1/v2) file in an audio-only Matroska document
/// (`A_MS/ACM`, CodecPrivate = WAVEFORMATEX with the xWMA format tag and
/// codec extradata, one block per coded packet).
pub fn xwma_to_mkv(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_xwma_open(data))
  guard demux.codec == "wmav1" || demux.codec == "wmav2" else {
    fail("restricted: xWMA codec is not WMA v1/v2")
  }
  guard demux.channels > 0 && demux.sample_rate > 0 &&
    demux.block_align > 0 && demux.bits_per_sample > 0 &&
    demux.bit_rate > 0 && !demux.packets.is_empty() else {
    fail("restricted: invalid xWMA stream parameters")
  }
  guard demux.extradata.length() <= 0xffff else {
    fail("restricted: xWMA extradata is too large")
  }
  let cp : Array[Byte] = []
  let push16 = fn(v : Int32) -> Unit {
    cp.push((v & 0xff).to_byte())
    cp.push(((v >> 8) & 0xff).to_byte())
  }
  push16(demux.format_tag)
  push16(demux.channels)
  for i in 0..<4 {
    cp.push(((demux.sample_rate >> (8 * i)) & 0xff).to_byte())
  }
  for i in 0..<4 {
    cp.push((((demux.bit_rate / 8) >> (8 * i)) & 0xff).to_byte())
  }
  push16(demux.block_align)
  push16(demux.bits_per_sample)
  push16(demux.extradata.length())
  for b in demux.extradata {
    cp.push(b)
  }
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(
    audio,
    0xB5,
    1,
    demux.sample_rate.to_double(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    demux.channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x6264,
    2,
    demux.bits_per_sample.reinterpret_as_uint().to_uint64(),
  )
  let n = demux.packets.length()
  let rate = demux.sample_rate.to_int64()
  let total = demux.duration
  let frame_samples = if total > 0L { total / n.to_int64() } else { 0L }
  guard frame_samples > 0L else {
    fail("restricted: xWMA stream has no packet duration")
  }
  let frame_ms = (frame_samples * 1000L + rate - 1L) / rate
  let events : Array[@format_encode.MkvAudioEvent] = []
  for i, p in demux.packets {
    let payload = require(demux.packet_data(data, p))
    let pts_ms = i.to_int64() * frame_samples * 1000L / rate
    events.push({
      pts_ms,
      data: payload,
      duration_ms: frame_ms.to_int(),
    })
  }
  let duration_ms = total.to_double() * 1000.0 / rate.to_double()
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    Bytes::from_array(cp),
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode an integer PCM WAV as WMA v1/v2 (`wav_to_wma`) and wrap the coded
/// packets in an audio-only Matroska document (`A_MS/ACM`).
pub fn wav_to_mkv_wma(
  data : Bytes,
  version : Int32,
  bit_rate : Int32,
) -> Bytes raise {
  xwma_to_mkv(wav_to_wma(data, version, bit_rate))
}

///|
/// Encode a mono/stereo 16/24/32-bit WAV as ALAC and wrap it in an
/// audio-only Matroska document (`A_ALAC`; CodecPrivate is the 24-byte
/// ALACSpecificConfig from the magic cookie).
pub fn wav_to_mkv_alac(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: Matroska ALAC supports mono or stereo WAV")
  }
  guard bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: Matroska ALAC needs a 16-, 24- or 32-bit integer PCM WAV")
  }
  let encoded = require(@audio_encode.alac_encode(samples, channels, rate, bits))
  let rate64 = rate.to_int64()
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(audio, 0xB5, 1, rate.to_double())
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x6264,
    2,
    bits.reinterpret_as_uint().to_uint64(),
  )
  let events : Array[@format_encode.MkvAudioEvent] = []
  let frame_size = encoded.frame_size.to_int64()
  for i, frame in encoded.frames {
    let start = i.to_int64() * frame_size
    let remaining = encoded.total_samples - start
    let dur = if remaining < frame_size { remaining } else { frame_size }
    let pts_ms = start * 1000L / rate64
    let end_ms = (start + dur) * 1000L / rate64
    events.push({
      pts_ms,
      data: frame,
      duration_ms: (end_ms - pts_ms).to_int(),
    })
  }
  let duration_ms = encoded.total_samples.to_double() * 1000.0 /
    rate64.to_double()
  let cookie = encoded.cookie
  guard cookie.length() >= 36 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  @format_encode.mkv_audio_document(
    "A_ALAC",
    cookie[12:36].to_owned(),
    audio,
    events,
    duration_ms=duration_ms,
  )
}
///|
/// Wrap ALAC packets and their 36-byte magic cookie in an audio-only
/// Matroska document (`A_ALAC`): CodecPrivate is the 24-byte
/// ALACSpecificConfig from `cookie[12:36]`, packet sizes are read from each
/// packet's ALAC element header and timestamps advance by the valid sample
/// counts.
pub fn mkv_alac_from_packets(
  cookie : Bytes,
  channels : Int,
  rate : Int,
  frames : Array[Bytes],
) -> Bytes raise {
  guard cookie.length() >= 36 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let bits = cookie[17].to_int()
  let frame_size = mov_be32(cookie, 12)
  guard channels > 0 && rate > 0 && bits > 0 && frame_size > 0 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  guard !frames.is_empty() else {
    fail("restricted: ALAC stream has no packets")
  }
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(audio, 0xB5, 1, rate.to_double())
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x6264,
    2,
    bits.reinterpret_as_uint().to_uint64(),
  )
  let rate64 = rate.to_int64()
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut cursor = 0L
  for frame in frames {
    let n = match mkv_alac_packet_samples(frame, frame_size) {
      Some(value) => value
      None => fail("restricted: invalid ALAC packet size")
    }
    let start = cursor
    let end = cursor + n.to_int64()
    let pts_ms = start * 1000L / rate64
    let end_ms = end * 1000L / rate64
    events.push({
      pts_ms,
      data: frame,
      duration_ms: (end_ms - pts_ms).to_int(),
    })
    cursor = end
  }
  let duration_ms = cursor.to_double() * 1000.0 / rate.to_double()
  @format_encode.mkv_audio_document(
    "A_ALAC",
    cookie[12:36].to_owned(),
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
fn mkv_pcm_document(
  codec_id : String,
  channels : Int32,
  rate : Int32,
  bits : Int32,
  payload : Bytes,
) -> Bytes raise {
  let width = bits / 8
  let stride = channels * width
  guard payload.length() > 0 && payload.length() % stride == 0 else {
    fail("restricted: Matroska PCM input has no complete frames")
  }
  let frames = payload.length() / stride
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(audio, 0xB5, 1, rate.to_double())
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x6264,
    2,
    bits.reinterpret_as_uint().to_uint64(),
  )
  let rate64 = rate.to_int64()
  let chunk_frames = 1024
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut start = 0
  while start < frames {
    let n = if frames - start < chunk_frames {
      frames - start
    } else {
      chunk_frames
    }
    let byte_start = start * stride
    let byte_len = n * stride
    let pts_ms = start.to_int64() * 1000L / rate64
    let end_ms = (start + n).to_int64() * 1000L / rate64
    events.push({
      pts_ms,
      data: payload[byte_start:byte_start + byte_len].to_owned(),
      duration_ms: (end_ms - pts_ms).to_int(),
    })
    start += n
  }
  let duration_ms = frames.to_double() * 1000.0 / rate.to_double()
  @format_encode.mkv_audio_document(
    codec_id,
    b"",
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Wrap an integer or IEEE-float PCM WAV in an audio-only Matroska
/// document. Integer WAVs become little-endian `A_PCM/INT/LIT`; float32 and
/// float64 WAVs become little-endian `A_PCM/FLOAT/IEEE`. The WAV channel
/// count, sample rate and bit depth go into the Audio element and the
/// samples are stored verbatim in 1024-frame blocks.
pub fn wav_to_mkv_pcm(data : Bytes) -> Bytes raise {
  match acw_wav_float_read(data) {
    Some((rate, channels, bits, payload)) => {
      guard bits == 32 || bits == 64 else {
        fail("restricted: Matroska float PCM needs a 32- or 64-bit float WAV")
      }
      mkv_pcm_document("A_PCM/FLOAT/IEEE", channels, rate, bits, payload)
    }
    None => {
      let (channels, rate, bits, payload) = telem_wav_payload(data)
      mkv_pcm_document("A_PCM/INT/LIT", channels, rate, bits, payload)
    }
  }
}

///|
/// Wrap a native TTA file in an audio-only Matroska document (`A_TTA1`,
/// no CodecPrivate, one block per TTA frame).
pub fn tta_to_mkv(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_tta_open(data))
  guard !track.frames.is_empty() else {
    fail("restricted: TTA stream has no frames")
  }
  let rate = track.header.sample_rate
  guard rate > 0 && track.header.channels > 0 else {
    fail("restricted: invalid TTA stream parameters")
  }
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(audio, 0xB5, 1, rate.to_double())
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    track.header.channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio,
    0x6264,
    2,
    track.header.bits.reinterpret_as_uint().to_uint64(),
  )
  let rate64 = rate.to_int64()
  let events : Array[@format_encode.MkvAudioEvent] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    let packet = data[start:start + frame.size].to_owned()
    let pts_ms = frame.pts * 1000L / rate64
    let end_ms = (frame.pts + frame.duration.to_int64()) * 1000L / rate64
    events.push({
      pts_ms,
      data: packet,
      duration_ms: (end_ms - pts_ms).to_int(),
    })
  }
  let duration_ms = track.header.total_samples.to_double() * 1000.0 /
    rate.to_double()
  @format_encode.mkv_audio_document(
    "A_TTA1",
    b"",
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode an integer PCM WAV as TTA and wrap it in an audio-only Matroska
/// document (`A_TTA1`).
pub fn wav_to_mkv_tta(data : Bytes) -> Bytes raise {
  tta_to_mkv(wav_to_tta(data))
}

///|
/// Wrap a native WavPack `.wv` file in an audio-only Matroska document
/// (`A_WAVPACK4`). CodecPrivate holds the 16-bit WavPack version little-endian;
/// each block is stored stripped as `samples`, `flags`, `crc` and payload,
/// matching FFmpeg's Matroska muxer/demuxer convention.
pub fn wavpack_to_mkv(data : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_wavpack_decode(data))
  guard audio.sample_rate > 0 && (audio.channels == 1 || audio.channels == 2) else {
    fail("restricted: Matroska WavPack requires mono or stereo input")
  }
  let rate = audio.sample_rate
  let rate64 = rate.to_int64()
  let audio_body : Array[Byte] = []
  @format_encode.webm_float_elem(audio_body, 0xB5, 1, rate.to_double())
  @format_encode.webm_uint_elem(
    audio_body,
    0x9F,
    1,
    audio.channels.reinterpret_as_uint().to_uint64(),
  )
  @format_encode.webm_uint_elem(
    audio_body,
    0x6264,
    2,
    audio.bits.reinterpret_as_uint().to_uint64(),
  )
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut pos = 0
  let mut cursor = 0L
  let mut version = -1
  while pos < data.length() {
    guard pos + 32 <= data.length() && data[pos:pos + 4] == b"wvpk"[:] else {
      fail("restricted: invalid WavPack block header")
    }
    let ck_size = mkv_wv_u32(data, pos + 4)
    guard ck_size >= 24 && ck_size <= data.length() - pos - 8 else {
      fail("restricted: invalid WavPack block size")
    }
    let block_size = ck_size + 8
    let block_version = mkv_wv_u16(data, pos + 8)
    if version < 0 {
      version = block_version
    } else {
      guard block_version == version else {
        fail("restricted: inconsistent WavPack block version")
      }
    }
    let samples = mkv_wv_u32(data, pos + 20)
    guard samples > 0 else {
      fail("restricted: invalid WavPack block sample count")
    }
    let flags = mkv_wv_u32(data, pos + 24)
    let crc = mkv_wv_u32(data, pos + 28)
    guard (flags & 0x1800) == 0x1800 else {
      fail("restricted: multichannel WavPack blocks are not supported")
    }
    let payload : Array[Byte] = []
    mkv_tta_push_le32(payload, samples)
    mkv_tta_push_le32(payload, flags)
    mkv_tta_push_le32(payload, crc)
    let mut p = pos + 32
    while p < pos + block_size {
      payload.push(data[p])
      p += 1
    }
    let pts_ms = cursor * 1000L / rate64
    let end = cursor + samples.to_int64()
    let end_ms = end * 1000L / rate64
    events.push({
      pts_ms,
      data: Bytes::from_array(payload),
      duration_ms: (end_ms - pts_ms).to_int(),
    })
    cursor = end
    pos += block_size
  }
  guard !events.is_empty() && version >= 0 else {
    fail("restricted: WavPack stream has no blocks")
  }
  let cp : Array[Byte] = [
    (version & 0xff).to_byte(),
    ((version >> 8) & 0xff).to_byte(),
  ]
  let duration_ms = cursor.to_double() * 1000.0 / rate.to_double()
  @format_encode.mkv_audio_document(
    "A_WAVPACK4",
    Bytes::from_array(cp),
    audio_body,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode a 16/24/32-bit integer PCM WAV (mono or stereo) as WavPack and
/// wrap it in an audio-only Matroska document (`A_WAVPACK4`).
pub fn wav_to_mkv_wavpack(data : Bytes) -> Bytes raise {
  wavpack_to_mkv(wav_to_wavpack(data))
}

///|
/// Build an 18-byte WAVEFORMATEX plus codec extradata for a Matroska
/// `A_MS/ACM` CodecPrivate block.
fn mkv_acm_codec_private(
  tag : Int32,
  channels : Int32,
  rate : Int32,
  byte_rate : Int32,
  block_align : Int32,
  bits : Int32,
  extra : Bytes,
) -> Bytes {
  let cp : Array[Byte] = []
  let push16 = fn(v : Int32) -> Unit {
    cp.push((v & 0xff).to_byte())
    cp.push(((v >> 8) & 0xff).to_byte())
  }
  let push32 = fn(v : Int32) -> Unit {
    for i in 0..<4 {
      cp.push(((v >> (8 * i)) & 0xff).to_byte())
    }
  }
  push16(tag)
  push16(channels)
  push32(rate)
  push32(byte_rate)
  push16(block_align)
  push16(bits)
  push16(extra.length())
  for b in extra {
    cp.push(b)
  }
  Bytes::from_array(cp)
}

///|
/// Matroska Audio element body shared by the `A_MS/ACM` writers.
fn mkv_acm_audio_body(
  rate : Int32,
  channels : Int32,
  bits : Int32,
) -> Array[Byte] {
  let audio : Array[Byte] = []
  @format_encode.webm_float_elem(audio, 0xB5, 1, rate.to_double())
  @format_encode.webm_uint_elem(
    audio,
    0x9F,
    1,
    channels.reinterpret_as_uint().to_uint64(),
  )
  if bits > 0 {
    @format_encode.webm_uint_elem(
      audio,
      0x6264,
      2,
      bits.reinterpret_as_uint().to_uint64(),
    )
  }
  audio
}

///|
/// Wrap raw G.711 codewords in an audio-only Matroska document
/// (`A_MS/ACM`, CodecPrivate = 18-byte WAVEFORMATEX, one block per 1024
/// sample frames).
fn mkv_g711_document(
  tag : Int32,
  coded : Bytes,
  channels : Int32,
  rate : Int32,
) -> Bytes {
  let avg = (rate.to_int64() * channels.to_int64()).to_int()
  let cp = mkv_acm_codec_private(tag, channels, rate, avg, channels, 8, b"")
  let audio = mkv_acm_audio_body(rate, channels, 8)
  let bytes_per_chunk = 1024 * channels
  let rate64 = rate.to_int64()
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut at = 0
  let mut cursor = 0L
  while at < coded.length() {
    let end = (at + bytes_per_chunk).min(coded.length())
    let packet = coded[at:end].to_owned()
    let samples = (packet.length() / channels).to_int64()
    let pts_ms = cursor * 1000L / rate64
    let next = cursor + samples
    let end_ms = next * 1000L / rate64
    events.push({ pts_ms, data: packet, duration_ms: (end_ms - pts_ms).to_int() })
    cursor = next
    at = end
  }
  let duration_ms = cursor.to_double() * 1000.0 / rate64.to_double()
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    cp,
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode an integer PCM WAV as G.711 A-law (`wav_to_alaw`) and wrap the
/// codewords in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX
/// tag `0x0006`, 8-bit, one block per 1024 sample frames).
pub fn wav_to_mkv_alaw(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels >= 1 && channels <= 0xffff else {
    fail("restricted: G.711 WAV has an invalid channel count")
  }
  guard rate.to_int64() * channels.to_int64() <= 0x7fffffffL else {
    fail("restricted: G.711 WAV parameters overflow")
  }
  let coded = @audio_encode.pcm_alaw_encode(telem_to_s16(samples, bits))
  guard coded.length() > 0 else { fail("restricted: WAV has no samples") }
  mkv_g711_document(0x0006, coded, channels, rate)
}

///|
/// Encode an integer PCM WAV as G.711 mu-law (`wav_to_mulaw`) and wrap the
/// codewords in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX
/// tag `0x0007`, 8-bit, one block per 1024 sample frames).
pub fn wav_to_mkv_mulaw(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels >= 1 && channels <= 0xffff else {
    fail("restricted: G.711 WAV has an invalid channel count")
  }
  guard rate.to_int64() * channels.to_int64() <= 0x7fffffffL else {
    fail("restricted: G.711 WAV parameters overflow")
  }
  let coded = @audio_encode.pcm_mulaw_encode(telem_to_s16(samples, bits))
  guard coded.length() > 0 else { fail("restricted: WAV has no samples") }
  mkv_g711_document(0x0007, coded, channels, rate)
}

///|
/// Encode a mono or stereo integer PCM WAV as MS ADPCM blocks and wrap them
/// in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX tag `0x0002`
/// with the 32-byte MS ADPCM coefficient table as codec extradata, one block
/// per packet).
/// Encode a mono or stereo integer PCM WAV as ADPCM blocks (`codec` is
/// `adpcm_ms`, `adpcm_ima_wav`, `adpcm_yamaha`, `adpcm_ima_oki`, `adpcm_ct`,
/// `adpcm_ima_dk4` or `adpcm_ima_dk3`) and wrap them in an audio-only
/// Matroska document (`A_MS/ACM`, WAVEFORMATEX tag from the encoder, one
/// block per packet).
fn mkv_adpcm_document(codec : String, data : Bytes, block_size : Int32) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 || channels == 2 else {
    fail("restricted: Matroska ADPCM needs a mono or stereo WAV")
  }
  let pcm = telem_to_s16(samples, bits)
  let encoded = require(
    @audio_encode.encode_adpcm_wav(
      pcm,
      codec,
      channels,
      block_size=block_size,
    ),
  )
  let extra = encoded.extradata
  guard extra.length() <= 0xffff else {
    fail("restricted: ADPCM extradata is too large")
  }
  let byte_rate64 = rate.to_int64() * block_size.to_int64() /
    encoded.samples_per_block.to_int64()
  guard byte_rate64 > 0L && byte_rate64 <= 0x7fffffffL else {
    fail("restricted: invalid ADPCM byte rate")
  }
  let cp = mkv_acm_codec_private(
    encoded.format_tag,
    channels,
    rate,
    byte_rate64.to_int(),
    block_size,
    4,
    extra,
  )
  let audio = mkv_acm_audio_body(rate, channels, 4)
  let payload = encoded.payload
  guard payload.length() > 0 && payload.length() % block_size == 0 else {
    fail("restricted: invalid ADPCM payload size")
  }
  let spb = encoded.samples_per_block.to_int64()
  let (events, duration_ms) = mkv_coded_events(
    rate,
    payload,
    block_size,
    _ => spb,
  )
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    cp,
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode a mono or stereo integer PCM WAV as the selected ADPCM codec
/// (see `mkv_adpcm_document`) and wrap the blocks in an audio-only Matroska
/// document (`A_MS/ACM`).
pub fn wav_to_mkv_adpcm(
  data : Bytes,
  codec : String,
  block_size : Int32,
) -> Bytes raise {
  mkv_adpcm_document(codec, data, block_size)
}

///|
/// MS ADPCM wrapper around `wav_to_mkv_adpcm` (tag `0x0002`).
pub fn wav_to_mkv_adpcm_ms(data : Bytes, block_size : Int32) -> Bytes raise {
  mkv_adpcm_document("adpcm_ms", data, block_size)
}

///|
/// Split coded audio into fixed-size packets with millisecond timestamps.
/// `samples_of` maps packet byte length to sample frames at `rate`.
fn mkv_coded_events(
  rate : Int32,
  coded : Bytes,
  bytes_per_chunk : Int32,
  samples_of : (Int) -> Int64,
) -> (Array[@format_encode.MkvAudioEvent], Double) {
  let rate64 = rate.to_int64()
  let events : Array[@format_encode.MkvAudioEvent] = []
  let mut at = 0
  let mut cursor = 0L
  while at < coded.length() {
    let end = (at + bytes_per_chunk).min(coded.length())
    let packet = coded[at:end].to_owned()
    let samples = samples_of(packet.length())
    let pts_ms = cursor * 1000L / rate64
    let next = cursor + samples
    let end_ms = next * 1000L / rate64
    events.push({ pts_ms, data: packet, duration_ms: (end_ms - pts_ms).to_int() })
    cursor = next
    at = end
  }
  (events, cursor.to_double() * 1000.0 / rate64.to_double())
}

///|
/// Encode a mono 16000 Hz integer PCM WAV as G.722 (`wav_to_g722`) and wrap
/// the codewords in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX
/// tag `0x028F`, 4-bit, one block per 1024 codewords).
pub fn wav_to_mkv_g722(data : Bytes) -> Bytes raise {
  let (channels, rate, bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 16000 else {
    fail("restricted: Matroska G.722 requires a mono 16000 Hz PCM WAV")
  }
  let coded = @audio_encode.encode_g722(telem_to_s16(samples, bits))
  guard coded.length() > 0 else {
    fail("restricted: G.722 WAV has no audio samples")
  }
  let cp = mkv_acm_codec_private(0x028f, 1, 16000, 16000, 1, 4, b"")
  let audio = mkv_acm_audio_body(16000, 1, 4)
  let (events, duration_ms) = mkv_coded_events(
    16000,
    coded,
    1024,
    n => n.to_int64() * 2L,
  )
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    cp,
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode a mono 8000 Hz integer PCM WAV as G.726 codewords at `bits` per
/// sample (2..5, MSB-first) and wrap them in an audio-only Matroska document
/// (`A_MS/ACM`, WAVEFORMATEX tag `0x0045`, one block per 1024 samples).
pub fn wav_to_mkv_g726(data : Bytes, bits : Int32) -> Bytes raise {
  let (channels, rate, in_bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: Matroska G.726 requires a mono 8000 Hz PCM WAV")
  }
  guard bits >= 2 && bits <= 5 else {
    fail("restricted: G.726 codeword width must be 2..=5")
  }
  let coded = require(
    @audio_encode.encode_g726(
      telem_to_s16(samples, in_bits),
      bits,
      little_endian=false,
    ),
  )
  guard coded.length() > 0 else {
    fail("restricted: G.726 WAV has no audio samples")
  }
  let align = if bits % 2 == 0 {
    1
  } else {
    bits
  }
  let cp = mkv_acm_codec_private(
    0x0045,
    1,
    8000,
    bits * 1000,
    align,
    bits,
    b"",
  )
  let audio = mkv_acm_audio_body(8000, 1, bits)
  let bytes_per_chunk = 128 * bits
  let (events, duration_ms) = mkv_coded_events(
    8000,
    coded,
    bytes_per_chunk,
    n => n.to_int64() * 8L / bits.to_int64(),
  )
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    cp,
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode a mono 8000 Hz integer PCM WAV as GSM 06.10 WAV49 blocks
/// (`wav_to_gsm` with `wav49 = true`) and wrap them in an audio-only Matroska
/// document (`A_MS/ACM`, WAVEFORMATEX tag `0x0031`, block align 65, 320
/// samples per block).
pub fn wav_to_mkv_gsm(data : Bytes) -> Bytes raise {
  let (channels, rate, _bits, samples) = telem_wav_samples(data)
  guard channels == 1 && rate == 8000 else {
    fail("restricted: Matroska GSM requires a mono 8000 Hz PCM WAV")
  }
  guard !samples.is_empty() else {
    fail("restricted: Matroska GSM needs at least one sample")
  }
  let coded = wav_to_gsm(data, true)
  guard coded.length() > 0 && coded.length() % 65 == 0 else {
    fail("restricted: invalid GSM WAV49 payload")
  }
  let cp = mkv_acm_codec_private(0x0031, 1, 8000, 1625, 65, 0, b"\x40\x01")
  let audio = mkv_acm_audio_body(8000, 1, 0)
  let (events, duration_ms) = mkv_coded_events(8000, coded, 65, _ => 320L)
  @format_encode.mkv_audio_document(
    "A_MS/ACM",
    cp,
    audio,
    events,
    duration_ms=duration_ms,
  )
}

///|
/// Encode a mono or stereo integer PCM WAV as IMA ADPCM WAV blocks and wrap
/// them in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX tag
/// `0x0011` with the 2-byte samples-per-block extradata, one block per
/// packet).
pub fn wav_to_mkv_adpcm_ima(data : Bytes, block_size : Int32) -> Bytes raise {
  mkv_adpcm_document("adpcm_ima_wav", data, block_size)
}
