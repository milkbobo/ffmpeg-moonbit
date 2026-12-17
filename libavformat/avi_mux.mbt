///|
/// MoonBit port of the FFmpeg 9.0.3 AVI muxer (`libavformat/avienc.c`,
/// `libavformat/riffenc.c`): writes RIFF AVI with `hdrl` (`avih` + `strl`
/// `strh`/`strf` WAVEFORMATEX + optional `strn`), `LIST INFO` metadata,
/// `LIST movi` audio chunks (`00wb`, `01wb`, ...), and `idx1` index.
///
/// With `AviMuxer::new(.., video=..)` one video stream is written first
/// (`vids` + BITMAPINFOHEADER, chunks `00dc`). Unlike `avienc.c`, the
/// OpenDML master index, the `JUNK` padding and `vprp` chunks are not
/// written, so the output is not byte-identical to FFmpeg's; FFmpeg reads it
/// back with identical frames and samples.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Configuration for one audio stream written by `AviMuxer`.
pub struct AviAudioStreamConfig {
  codec : String
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
  bit_rate : Int32
  block_align : Int32
  frame_size : Int32
  codec_tag : UInt32
  extradata : Bytes
  title : String
}

///|
/// Build an `AviAudioStreamConfig` with sensible defaults for PCM and common
/// compressed audio codecs.
pub fn AviAudioStreamConfig::new(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  bits_per_sample~ : Int32 = 16,
  bit_rate~ : Int32 = 0,
  block_align~ : Int32 = 0,
  frame_size~ : Int32 = 0,
  codec_tag~ : UInt32 = 0U,
  extradata~ : Bytes = b"",
  title~ : String = "",
) -> AviAudioStreamConfig {
  {
    codec,
    sample_rate,
    channels,
    bits_per_sample,
    bit_rate,
    block_align,
    frame_size,
    codec_tag,
    extradata,
    title,
  }
}

///|
/// Configuration of the optional video stream written by `AviMuxer` (stream 0).
/// H.264 packets are Annex B and MJPEG packets are JPEG pictures, both
/// written as stored.
pub struct AviVideoStreamConfig {
  /// FourCC stored in `strh`/`strf`, e.g. `avi_mux_tag("H264")` or `"MJPG"`.
  codec_tag : UInt32
  width : Int32
  height : Int32
  /// Bits per pixel written to the bitmap header; 24 unless set.
  bits_per_sample : Int32
  /// Average frame rate, stored as the stream's rate/scale.
  frame_rate_num : Int32
  frame_rate_den : Int32
  /// Bits per second counted into the header's data rate.
  bit_rate : Int32
}

///|
/// Build an `AviVideoStreamConfig`.
pub fn AviVideoStreamConfig::new(
  codec_tag : UInt32,
  width : Int32,
  height : Int32,
  frame_rate~ : (Int32, Int32) = (25, 1),
  bits_per_sample~ : Int32 = 24,
  bit_rate~ : Int32 = 0,
) -> AviVideoStreamConfig {
  { codec_tag, width, height, bits_per_sample, frame_rate_num: frame_rate.0, frame_rate_den: frame_rate.1, bit_rate }
}

///|
/// FourCC of a stream tag given as four characters, in the little-endian
/// order RIFF chunks store it in.
pub fn avi_mux_tag(tag : String) -> UInt32 {
  (tag[3].to_uint() << 24) |
  (tag[2].to_uint() << 16) |
  (tag[1].to_uint() << 8) |
  tag[0].to_uint()
}

///|
fn avi_mux_u16le(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
}

///|
fn avi_mux_u32le(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn avi_mux_patch_u32le(out : Array[Byte], pos : Int32, v : UInt32) -> Unit {
  out[pos] = (v & 0xFFU).to_byte()
  out[pos + 1] = ((v >> 8) & 0xFFU).to_byte()
  out[pos + 2] = ((v >> 16) & 0xFFU).to_byte()
  out[pos + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn avi_mux_fourcc(out : Array[Byte], tag : String) -> Unit {
  for i in 0..<4 {
    out.push((tag[i].to_int() & 0xFF).to_byte())
  }
}

///|
fn avi_mux_utf8(out : Array[Byte], s : String) -> Unit {
  for ch in s {
    let cp = ch.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
}

///|
fn avi_mux_start_chunk(out : Array[Byte], fourcc : String) -> Int32 {
  avi_mux_fourcc(out, fourcc)
  let size_pos = out.length()
  avi_mux_u32le(out, 0U)
  size_pos
}

///|
fn avi_mux_end_chunk(out : Array[Byte], size_pos : Int32) -> Unit {
  let payload_len = out.length() - (size_pos + 4)
  avi_mux_patch_u32le(out, size_pos, payload_len.reinterpret_as_uint())
  if (payload_len & 1) != 0 {
    out.push(b'\x00')
  }
}

///|
fn avi_mux_codec_tag(codec : String) -> UInt32 {
  match codec {
    "pcm_u8" | "pcm_s16le" | "pcm_s24le" | "pcm_s32le" => 0x0001U
    "adpcm_ms" => 0x0002U
    "pcm_f32le" | "pcm_f64le" => 0x0003U
    "pcm_alaw" => 0x0006U
    "pcm_mulaw" => 0x0007U
    "adpcm_ima_wav" => 0x0011U
    "gsm_ms" => 0x0031U
    "adpcm_g726" => 0x0045U
    "mp1" | "mp2" => 0x0050U
    "mp3" => 0x0055U
    "aac" => 0x00FFU
    "wmav1" => 0x0160U
    "wmav2" => 0x0161U
    "wmapro" => 0x0162U
    "wmalossless" => 0x0163U
    "wmavoice" => 0x000AU
    "ac3" => 0x2000U
    "dts" => 0x2001U
    "flac" => 0xF1ACU
    _ => 0U
  }
}

///|
fn avi_mux_is_pcm_codec(codec : String) -> Bool {
  match codec {
    "pcm_u8"
    | "pcm_s16le"
    | "pcm_s24le"
    | "pcm_s32le"
    | "pcm_f32le"
    | "pcm_f64le"
    | "pcm_alaw"
    | "pcm_mulaw" => true
    _ => false
  }
}

///|
fn avi_mux_default_bps(codec : String, given : Int32) -> Int32 {
  match codec {
    "pcm_u8" | "pcm_alaw" | "pcm_mulaw" => 8
    "pcm_s16le" => 16
    "pcm_s24le" => 24
    "pcm_s32le" | "pcm_f32le" => 32
    "pcm_f64le" => 64
    _ => if given > 0 { given } else { 0 }
  }
}

///|
fn avi_mux_gcd(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
fn avi_mux_info_fourcc(key : String) -> String? {
  let lower = key.to_lower()
  match lower {
    "title" | "inam" => Some("INAM")
    "artist" | "iart" => Some("IART")
    "album" | "iprd" => Some("IPRD")
    "comment" | "icmt" => Some("ICMT")
    "genre" | "ignr" => Some("IGNR")
    "date" | "creation_time" | "icrd" => Some("ICRD")
    "encoder" | "software" | "isft" => Some("ISFT")
    "copyright" | "icop" => Some("ICOP")
    "track" | "iprt" | "itrk" => Some("IPRT")
    "subject" | "isbj" => Some("ISBJ")
    "language" | "ilng" => Some("ILNG")
    _ => if key.length() == 4 && key[0] == 'I' { Some(key) } else { None }
  }
}

///|
fn avi_mux_stream_fourcc(index : Int32, is_video : Bool) -> String {
  let d0 = (48 + index / 10 % 10).unsafe_to_char()
  let d1 = (48 + index % 10).unsafe_to_char()
  let sb = StringBuilder()
  sb.write_char(d0)
  sb.write_char(d1)
  sb.write_string(if is_video { "dc" } else { "wb" })
  sb.to_string()
}

///|
priv struct AviMuxStreamState {
  au_ssize : Int32
  is_video : Bool
  strh_len_pos : Int32
  strh_bufsize_pos : Int32
  mut packet_count : Int32
  mut audio_bytes : Int64
  mut max_packet_size : Int32
}

///|
priv struct AviMuxIdxEntry {
  stream_index : Int32
  flags : UInt32
  rel_pos : UInt32
  size : UInt32
}

///|
/// Streaming AVI audio container muxer (`avienc.c`).
pub struct AviMuxer {
  priv buf : Array[Byte]
  priv riff_size_pos : Int32
  priv movi_size_pos : Int32
  priv movi_fourcc_pos : Int32
  priv streams : Array[AviMuxStreamState]
  priv idx1 : Array[AviMuxIdxEntry]
  priv frames_hdr_all_pos : Int32
}

///|
/// Create an AVI muxer for one or more audio streams (`avi_write_header`).
/// With `video`, a video stream is written first as stream 0 and the audio
/// streams follow at indices 1.. .
pub fn AviMuxer::new(
  configs : Array[AviAudioStreamConfig],
  tags~ : Array[(String, String)] = [],
  video~ : AviVideoStreamConfig? = None,
) -> Result[AviMuxer, String] {
  if configs.length() > 99 || (configs.is_empty() && video is None) {
    return Err("avi mux: expected 1..99 audio streams or a video stream")
  }
  if video is Some(v) &&
    (v.width <= 0 ||
    v.height <= 0 ||
    v.height > 65535 ||
    v.width > 65535 ||
    v.frame_rate_num <= 0 ||
    v.frame_rate_den <= 0 ||
    v.codec_tag == 0U) {
    return Err("avi mux: invalid video stream")
  }
  let audio_count = configs.length()
  let stream_count = audio_count + (if video is Some(_) { 1 } else { 0 })
  let buf : Array[Byte] = []
  let riff_size_pos = avi_mux_start_chunk(buf, "RIFF")
  avi_mux_fourcc(buf, "AVI ")

  // Pre-resolve per-stream parameters so `avih` max_bytes_per_sec is accurate.
  let tags_resolved : Array[UInt32] = []
  let bps_resolved : Array[Int32] = []
  let align_resolved : Array[Int32] = []
  let bitrate_resolved : Array[Int32] = []
  let scale_resolved : Array[Int32] = []
  let rate_resolved : Array[Int32] = []
  let mut total_bitrate = 0L

  for cfg in configs {
    if cfg.sample_rate <= 0 || cfg.channels <= 0 {
      return Err("avi mux: invalid sample rate or channel count")
    }
    let wtag = if cfg.codec_tag != 0U {
      cfg.codec_tag
    } else {
      avi_mux_codec_tag(cfg.codec)
    }
    if wtag == 0U {
      return Err("avi mux: unsupported audio codec '\{cfg.codec}'")
    }
    let bps = avi_mux_default_bps(cfg.codec, cfg.bits_per_sample)
    let is_pcm = avi_mux_is_pcm_codec(cfg.codec)
    let align = if cfg.block_align > 0 {
      cfg.block_align
    } else if is_pcm {
      cfg.channels * bps / 8
    } else if cfg.codec == "mp3" || cfg.codec == "mp2" || cfg.codec == "mp1" {
      1
    } else {
      0
    }
    let br = if cfg.bit_rate > 0 {
      cfg.bit_rate
    } else if is_pcm {
      cfg.sample_rate * cfg.channels * bps
    } else {
      128000
    }
    // `ff_parse_specific_params` in riffenc.c
    let (raw_scale, raw_rate) = if cfg.frame_size > 0 && cfg.sample_rate > 0 {
      (cfg.frame_size.to_int64(), cfg.sample_rate.to_int64())
    } else if is_pcm {
      (1L, cfg.sample_rate.to_int64())
    } else {
      let s = if align > 0 { align.to_int64() * 8L } else { 8L }
      let r = if br > 0 {
        br.to_int64()
      } else {
        8L * cfg.sample_rate.to_int64()
      }
      (s, r)
    }
    let g = avi_mux_gcd(raw_scale, raw_rate)
    let scale = (raw_scale / g).to_int()
    let rate = (raw_rate / g).to_int()

    tags_resolved.push(wtag)
    bps_resolved.push(bps)
    align_resolved.push(align)
    bitrate_resolved.push(br)
    scale_resolved.push(scale)
    rate_resolved.push(rate)
    total_bitrate = total_bitrate + br.to_int64()
  }

  // LIST hdrl
  let hdrl_size_pos = avi_mux_start_chunk(buf, "LIST")
  avi_mux_fourcc(buf, "hdrl")

  // avih (56 bytes)
  let avih_size_pos = avi_mux_start_chunk(buf, "avih")
  let usec_per_frame = match video {
    Some(v) => 1000000L * v.frame_rate_num.to_int64() / v.frame_rate_den.to_int64()
    None => 0L
  }
  avi_mux_u32le(buf, usec_per_frame.to_int().reinterpret_as_uint()) // dwMicroSecPerFrame
  let video_bitrate = match video {
    Some(v) => v.bit_rate.to_int64()
    None => 0L
  }
  let max_bps = ((total_bitrate + video_bitrate) / 8L)
    .min(2147483647L)
    .to_int()
    .reinterpret_as_uint()
  avi_mux_u32le(buf, max_bps) // dwMaxBytesPerSec
  avi_mux_u32le(buf, 0U) // dwPaddingGranularity
  // AVIF_HASINDEX (0x10) | AVIF_ISINTERLEAVED (0x100) | AVIF_TRUSTCKTYPE (0x800)
  avi_mux_u32le(buf, 0x00000910U)
  let frames_hdr_all_pos = buf.length()
  avi_mux_u32le(buf, 0U) // dwTotalFrames (patched in finish)
  avi_mux_u32le(buf, 0U) // dwInitialFrames
  avi_mux_u32le(buf, stream_count.reinterpret_as_uint()) // dwStreams
  avi_mux_u32le(buf, 1048576U) // dwSuggestedBufferSize
  match video {
    Some(v) => {
      avi_mux_u32le(buf, v.width.reinterpret_as_uint()) // dwWidth
      avi_mux_u32le(buf, v.height.reinterpret_as_uint()) // dwHeight
    }
    None => {
      avi_mux_u32le(buf, 0U) // dwWidth
      avi_mux_u32le(buf, 0U) // dwHeight
    }
  }
  for _ in 0..<4 {
    avi_mux_u32le(buf, 0U) // dwReserved[4]
  }
  avi_mux_end_chunk(buf, avih_size_pos)

  // LIST strl per stream: the video stream first, then the audio streams.
  let streams : Array[AviMuxStreamState] = []
  if video is Some(v) {
    let strl_size_pos = avi_mux_start_chunk(buf, "LIST")
    avi_mux_fourcc(buf, "strl")
    let strh_size_pos = avi_mux_start_chunk(buf, "strh")
    avi_mux_fourcc(buf, "vids")
    avi_mux_u32le(buf, v.codec_tag) // fccHandler
    avi_mux_u32le(buf, 0U) // dwFlags
    avi_mux_u16le(buf, 0U) // wPriority
    avi_mux_u16le(buf, 0U) // wLanguage
    avi_mux_u32le(buf, 0U) // dwInitialFrames
    avi_mux_u32le(buf, v.frame_rate_num.reinterpret_as_uint()) // dwScale
    avi_mux_u32le(buf, v.frame_rate_den.reinterpret_as_uint()) // dwRate
    avi_mux_u32le(buf, 0U) // dwStart
    let strh_len_pos = buf.length()
    avi_mux_u32le(buf, 0U) // dwLength (patched in finish)
    let strh_bufsize_pos = buf.length()
    avi_mux_u32le(buf, 1048576U) // dwSuggestedBufferSize (patched in finish)
    avi_mux_u32le(buf, 0xFFFFFFFFU) // dwQuality = -1
    avi_mux_u32le(buf, 0U) // dwSampleSize
    avi_mux_u32le(buf, 0U) // rcFrame left/top
    avi_mux_u16le(buf, v.width.reinterpret_as_uint()) // rcFrame right
    avi_mux_u16le(buf, v.height.reinterpret_as_uint()) // rcFrame bottom
    avi_mux_end_chunk(buf, strh_size_pos)

    // strf (BITMAPINFOHEADER)
    let bits = if v.bits_per_sample > 0 { v.bits_per_sample } else { 24 }
    let strf_size_pos = avi_mux_start_chunk(buf, "strf")
    avi_mux_u32le(buf, 40U) // biSize
    avi_mux_u32le(buf, v.width.reinterpret_as_uint()) // biWidth
    avi_mux_u32le(buf, v.height.reinterpret_as_uint()) // biHeight
    avi_mux_u16le(buf, 1U) // biPlanes
    avi_mux_u16le(buf, bits.reinterpret_as_uint()) // biBitCount
    avi_mux_u32le(buf, v.codec_tag) // biCompression
    let image_bytes = (v.width.to_int64() * v.height.to_int64() * bits.to_int64() + 7L) / 8L
    avi_mux_u32le(buf, image_bytes.to_int().reinterpret_as_uint()) // biSizeImage
    avi_mux_u32le(buf, 0U) // biXPelsPerMeter
    avi_mux_u32le(buf, 0U) // biYPelsPerMeter
    avi_mux_u32le(buf, 0U) // biClrUsed
    avi_mux_u32le(buf, 0U) // biClrImportant
    avi_mux_end_chunk(buf, strf_size_pos)
    avi_mux_end_chunk(buf, strl_size_pos)
    streams.push({
      au_ssize: 0,
      is_video: true,
      strh_len_pos,
      strh_bufsize_pos,
      packet_count: 0,
      audio_bytes: 0L,
      max_packet_size: 0,
    })
  }
  for i in 0..<configs.length() {
    let cfg = configs[i]
    let wtag = tags_resolved[i]
    let bps = bps_resolved[i]
    let align = align_resolved[i]
    let br = bitrate_resolved[i]
    let scale = scale_resolved[i]
    let rate = rate_resolved[i]

    let strl_size_pos = avi_mux_start_chunk(buf, "LIST")
    avi_mux_fourcc(buf, "strl")

    // strh (56 bytes)
    let strh_size_pos = avi_mux_start_chunk(buf, "strh")
    avi_mux_fourcc(buf, "auds")
    avi_mux_u32le(buf, 1U) // fccHandler = 1 for audio in avienc.c
    avi_mux_u32le(buf, 0U) // dwFlags
    avi_mux_u16le(buf, 0U) // wPriority
    avi_mux_u16le(buf, 0U) // wLanguage
    avi_mux_u32le(buf, 0U) // dwInitialFrames
    avi_mux_u32le(buf, scale.reinterpret_as_uint()) // dwScale
    avi_mux_u32le(buf, rate.reinterpret_as_uint()) // dwRate
    avi_mux_u32le(buf, 0U) // dwStart
    let strh_len_pos = buf.length()
    avi_mux_u32le(buf, 0U) // dwLength (patched in finish)
    let strh_bufsize_pos = buf.length()
    avi_mux_u32le(buf, 12288U) // dwSuggestedBufferSize (patched in finish)
    avi_mux_u32le(buf, 0xFFFFFFFFU) // dwQuality = -1
    avi_mux_u32le(buf, align.reinterpret_as_uint()) // dwSampleSize
    avi_mux_u32le(buf, 0U) // rcFrame left/top
    avi_mux_u16le(buf, 0U) // rcFrame right
    avi_mux_u16le(buf, 0U) // rcFrame bottom
    avi_mux_end_chunk(buf, strh_size_pos)

    // strf (WAVEFORMATEX)
    let strf_size_pos = avi_mux_start_chunk(buf, "strf")
    avi_mux_u16le(buf, wtag)
    avi_mux_u16le(buf, cfg.channels.reinterpret_as_uint())
    avi_mux_u32le(buf, cfg.sample_rate.reinterpret_as_uint())
    let avg_bytes_per_sec = (br / 8).reinterpret_as_uint()
    avi_mux_u32le(buf, avg_bytes_per_sec)
    avi_mux_u16le(buf, align.reinterpret_as_uint())
    avi_mux_u16le(buf, bps.reinterpret_as_uint())
    if wtag == 0x0055U && cfg.extradata.is_empty() {
      // MPEGLAYER3WAVEFORMAT (12 bytes extra, mirrors riffenc.c)
      avi_mux_u16le(buf, 12U)
      avi_mux_u16le(buf, 1U) // wID = MPEGLAYER3_ID_MPEG
      avi_mux_u32le(buf, 2U) // fdwFlags = MPEGLAYER3_FLAG_PADDING_OFF
      let mp3_blk = if cfg.frame_size > 0 && cfg.sample_rate > 0 {
        (br.to_int64() *
        cfg.frame_size.to_int64() /
        (8L * cfg.sample_rate.to_int64())).to_int()
      } else {
        1152
      }
      avi_mux_u16le(buf, mp3_blk.reinterpret_as_uint())
      avi_mux_u16le(buf, 1U) // nFramesPerBlock
      avi_mux_u16le(buf, 0U) // nCodecDelay
    } else if wtag != 0x0001U || !cfg.extradata.is_empty() {
      avi_mux_u16le(buf, cfg.extradata.length().reinterpret_as_uint())
      for b in cfg.extradata {
        buf.push(b)
      }
    }
    avi_mux_end_chunk(buf, strf_size_pos)

    // Optional stream title (`strn`)
    if cfg.title.length() > 0 {
      let strn_size_pos = avi_mux_start_chunk(buf, "strn")
      avi_mux_utf8(buf, cfg.title)
      buf.push(b'\x00')
      avi_mux_end_chunk(buf, strn_size_pos)
    }

    avi_mux_end_chunk(buf, strl_size_pos)
    streams.push({
      au_ssize: align,
      is_video: false,
      strh_len_pos,
      strh_bufsize_pos,
      packet_count: 0,
      audio_bytes: 0L,
      max_packet_size: 0,
    })
  }

  avi_mux_end_chunk(buf, hdrl_size_pos)

  // LIST INFO metadata (ff_riff_write_info)
  let info_items : Array[(String, String)] = []
  for kv in tags {
    if kv.1.length() > 0 {
      match avi_mux_info_fourcc(kv.0) {
        Some(fcc) => info_items.push((fcc, kv.1))
        None => ()
      }
    }
  }
  if !info_items.is_empty() {
    let info_size_pos = avi_mux_start_chunk(buf, "LIST")
    avi_mux_fourcc(buf, "INFO")
    for item in info_items {
      let item_size_pos = avi_mux_start_chunk(buf, item.0)
      avi_mux_utf8(buf, item.1)
      buf.push(b'\x00')
      avi_mux_end_chunk(buf, item_size_pos)
    }
    avi_mux_end_chunk(buf, info_size_pos)
  }

  // LIST movi
  let movi_size_pos = avi_mux_start_chunk(buf, "LIST")
  let movi_fourcc_pos = buf.length()
  avi_mux_fourcc(buf, "movi")

  Ok({
    buf,
    riff_size_pos,
    movi_size_pos,
    movi_fourcc_pos,
    streams,
    idx1: [],
    frames_hdr_all_pos,
  })
}

///|
/// Write one packet into `LIST movi` (`avi_write_packet_internal`). With a
/// video stream, index 0 is video and the audio streams start at 1.
pub fn AviMuxer::write_packet(
  self : AviMuxer,
  stream_index : Int32,
  data : Bytes,
  is_keyframe~ : Bool = true,
) -> Result[Unit, String] {
  if stream_index < 0 || stream_index >= self.streams.length() {
    return Err("avi mux: invalid stream index")
  }
  let st = self.streams[stream_index]
  let size = data.length()
  let rel_pos = (self.buf.length() - self.movi_fourcc_pos).reinterpret_as_uint()
  let flags = if is_keyframe { 0x10U } else { 0U }
  self.idx1.push({
    stream_index,
    flags,
    rel_pos,
    size: size.reinterpret_as_uint(),
  })
  st.packet_count = st.packet_count + 1
  st.audio_bytes = st.audio_bytes + size.to_int64()
  if size > st.max_packet_size {
    st.max_packet_size = size
  }
  avi_mux_fourcc(
    self.buf,
    avi_mux_stream_fourcc(stream_index, st.is_video),
  )
  avi_mux_u32le(self.buf, size.reinterpret_as_uint())
  for b in data {
    self.buf.push(b)
  }
  if (size & 1) != 0 {
    self.buf.push(b'\x00')
  }
  Ok(())
}

///|
/// Finalize `LIST movi`, append `idx1`, patch `strh` counters and RIFF size
/// (`avi_write_idx1` + `avi_write_counters` + `avi_write_trailer`).
pub fn AviMuxer::finish(self : AviMuxer) -> Bytes {
  avi_mux_end_chunk(self.buf, self.movi_size_pos)

  // idx1
  let idx1_size_pos = avi_mux_start_chunk(self.buf, "idx1")
  for entry in self.idx1 {
    avi_mux_fourcc(
      self.buf,
      avi_mux_stream_fourcc(entry.stream_index, self.streams[entry.stream_index].is_video),
    )
    avi_mux_u32le(self.buf, entry.flags)
    avi_mux_u32le(self.buf, entry.rel_pos)
    avi_mux_u32le(self.buf, entry.size)
  }
  avi_mux_end_chunk(self.buf, idx1_size_pos)

  // Patch strh.dwLength and strh.dwSuggestedBufferSize
  let mut total_frames = 0
  for st in self.streams {
    let length_val = if st.au_ssize == 0 {
      st.packet_count.reinterpret_as_uint()
    } else {
      (st.audio_bytes / st.au_ssize.to_int64()).to_int().reinterpret_as_uint()
    }
    avi_mux_patch_u32le(self.buf, st.strh_len_pos, length_val)
    avi_mux_patch_u32le(
      self.buf,
      st.strh_bufsize_pos,
      st.max_packet_size.reinterpret_as_uint(),
    )
    if st.is_video {
      total_frames = total_frames.max(st.packet_count)
    }
  }
  // avih.dwTotalFrames is the video frame count (`avi_write_counters`).
  if self.streams[0].is_video {
    avi_mux_patch_u32le(
      self.buf,
      self.frames_hdr_all_pos,
      total_frames.reinterpret_as_uint(),
    )
  }

  avi_mux_end_chunk(self.buf, self.riff_size_pos)
  Bytes::from_array(self.buf)
}

///|
/// Convenience helper to mux a single audio stream's packets into an AVI file.
pub fn av_avi_mux_audio(
  stream : AviAudioStreamConfig,
  packets : Array[Bytes],
  tags~ : Array[(String, String)] = [],
) -> Result[Bytes, String] {
  let mux = match AviMuxer::new([stream], tags~) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  for pkt in packets {
    match mux.write_packet(0, pkt) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Export `DecodedAudio` as a standard 16-bit PCM AVI file.
pub fn DecodedAudio::to_avi_pcm(
  self : DecodedAudio,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.sample_rate > 0 else {
    raise DecodeError("avi mux: invalid audio format")
  }
  guard self.samples.length() >= self.channels else {
    raise DecodeError("avi mux: missing channel planes")
  }
  let n = self.samples[0].length()
  let ch = self.channels
  let block_align = ch * 2
  let cfg = AviAudioStreamConfig::new(
    "pcm_s16le",
    self.sample_rate,
    ch,
    bits_per_sample=16,
    block_align~,
  )
  let mux = match AviMuxer::new([cfg], tags~) {
    Ok(m) => m
    Err(e) => raise DemuxError(e)
  }
  // Write in ~1024-sample chunks (standard AVI audio chunking)
  let chunk_samples = 1024
  let mut pos = 0
  while pos < n {
    let take = (n - pos).min(chunk_samples)
    let raw : Array[Byte] = Array::make(take * block_align, b'\x00')
    let mut off = 0
    for i in pos..<(pos + take) {
      for c in 0..<ch {
        let scaled = self.samples[c][i] * 32768.0
        let mut v = if scaled >= 0.0 {
          (scaled + 0.5).to_int()
        } else {
          (scaled - 0.5).to_int()
        }
        if v < -32768 {
          v = -32768
        } else if v > 32767 {
          v = 32767
        }
        let u = v.reinterpret_as_uint()
        raw[off] = (u & 0xFFU).to_byte()
        raw[off + 1] = ((u >> 8) & 0xFFU).to_byte()
        off = off + 2
      }
    }
    match mux.write_packet(0, Bytes::from_array(raw)) {
      Ok(_) => ()
      Err(e) => raise DemuxError(e)
    }
    pos = pos + take
  }
  mux.finish()
}
