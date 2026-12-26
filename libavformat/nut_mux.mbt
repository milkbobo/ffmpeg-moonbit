///|
/// MoonBit port of the FFmpeg 9.0.3 NUT container muxer (`libavformat/nutenc.c`).
/// Copyright (c) 2004-2007 Michael Niedermayer
///
/// Supports single- and multi-stream audio muxing with standard NUT v3 framing:
/// ID string, MAIN / STREAM / INFO headers, periodic SYNCPOINT packets,
/// per-packet CRC-32 (`ff_crc04C11DB7_update`), and trailing INDEX packet.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
const NUT_MUX_VERSION : Int32 = 3

///|
const NUT_MUX_MAX_DISTANCE : Int32 = 32768

///|
/// Configuration for one audio stream written into a NUT container.
pub struct NutAudioStreamConfig {
  codec : String
  sample_rate : Int32
  channels : Int32
  codec_tag : UInt32
  time_base_num : Int32
  time_base_den : Int32
  extradata : Bytes
  tags : Array[(String, String)]
}

///|
/// Build a NUT audio stream configuration with sensible defaults (`time_base =
/// 1 / sample_rate`, automatic codec tag lookup).
pub fn NutAudioStreamConfig::new(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  codec_tag~ : UInt32 = 0U,
  time_base_num~ : Int32 = 0,
  time_base_den~ : Int32 = 0,
  extradata~ : Bytes = b"",
  tags~ : Array[(String, String)] = [],
) -> NutAudioStreamConfig {
  {
    codec,
    sample_rate,
    channels,
    codec_tag,
    time_base_num,
    time_base_den,
    extradata,
    tags,
  }
}

///|
/// Configuration for the optional video stream written into a NUT container.
/// Supported codecs: `"h264"`, `"hevc"`, `"mjpeg"`, `"vp9"`.
pub struct NutVideoStreamConfig {
  codec : String
  codec_tag : UInt32
  width : Int32
  height : Int32
  time_base_num : Int32
  time_base_den : Int32
  extradata : Bytes
}

///|
/// Build a NUT video stream configuration (`time_base = 1 / 25` and an
/// automatic codec tag lookup by default).
pub fn NutVideoStreamConfig::new(
  codec : String,
  width : Int32,
  height : Int32,
  codec_tag~ : UInt32 = 0U,
  time_base_num~ : Int32 = 0,
  time_base_den~ : Int32 = 0,
  extradata~ : Bytes = b"",
) -> NutVideoStreamConfig {
  { codec, codec_tag, width, height, time_base_num, time_base_den, extradata }
}

///|
priv struct NutMuxStreamState {
  is_video : Bool
  width : Int32
  height : Int32
  sample_rate : Int32
  channels : Int32
  extradata : Bytes
  tags : Array[(String, String)]
  codec_tag : UInt32
  tb_index : Int32
  tb_num : Int32
  tb_den : Int32
  msb_pts_shift : Int32
  max_pts_distance : Int64
  mut last_pts : Int64
  mut last_flags : Int32
  keyframe_pts : Array[Int64]
}

///|
/// Incremental in-memory NUT container muxer.
pub struct NutMuxer {
  priv out : Array[Byte]
  priv streams : Array[NutMuxStreamState]
  priv tb_num : Array[Int32]
  priv tb_den : Array[Int32]
  priv tags : Array[(String, String)]
  priv syncpoint_pos : Array[Int64]
  priv mut last_syncpoint_pos : Int64
  priv mut header_count : Int32
  priv mut max_pts : Int64
  priv mut max_pts_tb_idx : Int32
  priv mut has_pts : Bool
}

///|
fn nut_mux_audio_tag_from_codec(codec : String) -> UInt32 {
  match codec {
    "pcm_f32be" => nut_mktag(32, 68, 70, 80)
    "pcm_f32le" => nut_mktag(80, 70, 68, 32)
    "pcm_f64be" => nut_mktag(64, 68, 70, 80)
    "pcm_f64le" => nut_mktag(80, 70, 68, 64)
    "pcm_s16be" => nut_mktag(16, 68, 83, 80)
    "pcm_s16le" => nut_mktag(80, 83, 68, 16)
    "pcm_s24be" => nut_mktag(24, 68, 83, 80)
    "pcm_s24le" => nut_mktag(80, 83, 68, 24)
    "pcm_s32be" => nut_mktag(32, 68, 83, 80)
    "pcm_s32le" => nut_mktag(80, 83, 68, 32)
    "pcm_s8" => nut_mktag(80, 83, 68, 8)
    "pcm_u16be" => nut_mktag(16, 68, 85, 80)
    "pcm_u16le" => nut_mktag(80, 85, 68, 16)
    "pcm_u24be" => nut_mktag(24, 68, 85, 80)
    "pcm_u24le" => nut_mktag(80, 85, 68, 24)
    "pcm_u32be" => nut_mktag(32, 68, 85, 80)
    "pcm_u32le" => nut_mktag(80, 85, 68, 32)
    "pcm_u8" => nut_mktag(80, 85, 68, 8)
    "pcm_alaw" => nut_mktag(65, 76, 65, 87)
    "pcm_mulaw" => nut_mktag(85, 76, 65, 87)
    "opus" => nut_mktag(79, 112, 117, 115)
    "wavpack" => nut_mktag(119, 118, 112, 107)
    "alac" => nut_mktag(97, 108, 97, 99)
    "mp2" => 0x0050U
    "mp3" => 0x0055U
    "aac" => 0x00FFU
    "wmav1" => 0x0160U
    "wmav2" => 0x0161U
    "wmapro" => 0x0162U
    "wmalossless" => 0x0163U
    "wmavoice" => 0x000AU
    "adpcm_ms" => 0x0002U
    "adpcm_ima_wav" => 0x0011U
    "gsm_ms" => 0x0031U
    "adpcm_g726" => 0x0045U
    "ac3" => 0x2000U
    "dts" => 0x2001U
    "vorbis" => 0x566FU
    "speex" => 0xA109U
    "flac" => 0xF1ACU
    _ => 0U
  }
}

///|
/// Video codec name → NUT fourcc (`ff_nut_video_tags` and the RIFF bitmap
/// tags, the order `ff_codec_get_id` searches them in `nut.c`).
fn nut_mux_video_tag_from_codec(codec : String) -> UInt32 {
  match codec {
    "hevc" => nut_mktag(72, 69, 86, 67)
    "vp9" => nut_mktag(86, 80, 57, 48)
    "h264" => nut_mktag(72, 50, 54, 52)
    "mjpeg" => nut_mktag(77, 74, 80, 71)
    _ => 0U
  }
}

///|
fn nut_mux_metadata_key(key : String) -> String {
  match key.to_lower() {
    "artist" => "Author"
    "date" => "CreationTime"
    "filename" => "SourceFilename"
    "language" => "X-Language"
    "disposition" => "X-Disposition"
    _ => key
  }
}

///|
fn nut_mux_v_len(val : UInt64) -> Int32 {
  let mut v = val >> 7
  let mut n = 1
  while v != 0UL {
    v = v >> 7
    n = n + 1
  }
  n
}

///|
fn nut_mux_put_v(out : Array[Byte], val : UInt64) -> Unit {
  let mut i = nut_mux_v_len(val) - 1
  while i > 0 {
    out.push((0x80UL | ((val >> (7 * i)) & 0x7FUL)).to_byte())
    i = i - 1
  }
  out.push((val & 0x7FUL).to_byte())
}

///|
fn nut_mux_put_s(out : Array[Byte], val : Int64) -> Unit {
  let u = if val > 0L {
    val.reinterpret_as_uint64() * 2UL - 1UL
  } else {
    (-val).reinterpret_as_uint64() * 2UL
  }
  nut_mux_put_v(out, u)
}

///|
fn nut_mux_put_bytes(out : Array[Byte], data : Bytes) -> Unit {
  for b in data {
    out.push(b)
  }
}

///|
fn nut_mux_put_str(out : Array[Byte], s : String) -> Unit {
  let b : Array[Byte] = []
  for ch in s {
    let cp = ch.to_int()
    if cp < 0x80 {
      b.push(cp.to_byte())
    } else if cp < 0x800 {
      b.push((0xC0 | (cp >> 6)).to_byte())
      b.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      b.push((0xE0 | (cp >> 12)).to_byte())
      b.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      b.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      b.push((0xF0 | (cp >> 18)).to_byte())
      b.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      b.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      b.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  nut_mux_put_v(out, b.length().to_int64().reinterpret_as_uint64())
  for byte in b {
    out.push(byte)
  }
}

///|
fn nut_mux_put_u32_le(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn nut_mux_put_u64_be(out : Array[Byte], v : UInt64) -> Unit {
  out.push(((v >> 56) & 0xFFUL).to_byte())
  out.push(((v >> 48) & 0xFFUL).to_byte())
  out.push(((v >> 40) & 0xFFUL).to_byte())
  out.push(((v >> 32) & 0xFFUL).to_byte())
  out.push(((v >> 24) & 0xFFUL).to_byte())
  out.push(((v >> 16) & 0xFFUL).to_byte())
  out.push(((v >> 8) & 0xFFUL).to_byte())
  out.push((v & 0xFFUL).to_byte())
}

///|
fn nut_mux_put_tt(
  out : Array[Byte],
  tb_count : Int32,
  tb_index : Int32,
  val : Int64,
) -> Unit {
  let v = val.reinterpret_as_uint64() *
    tb_count.to_int64().reinterpret_as_uint64() +
    tb_index.to_int64().reinterpret_as_uint64()
  nut_mux_put_v(out, v)
}

///|
fn nut_mux_put_packet(
  out : Array[Byte],
  startcode : UInt64,
  body : Array[Byte],
) -> Unit {
  let body_bytes = Bytes::from_array(body)
  let forw_ptr = body_bytes.length() + 4
  let hdr : Array[Byte] = []
  nut_mux_put_u64_be(hdr, startcode)
  nut_mux_put_v(hdr, forw_ptr.to_int64().reinterpret_as_uint64())
  let hdr_bytes = Bytes::from_array(hdr)
  nut_mux_put_bytes(out, hdr_bytes)
  if forw_ptr > 4096 {
    let hdr_crc = ff_crc04C11DB7_update(0U, hdr_bytes)
    nut_mux_put_u32_le(out, hdr_crc)
  }
  nut_mux_put_bytes(out, body_bytes)
  let body_crc = ff_crc04C11DB7_update(0U, body_bytes)
  nut_mux_put_u32_le(out, body_crc)
}

///|
fn nut_mux_write_mainheader(m : NutMuxer, body : Array[Byte]) -> Unit {
  nut_mux_put_v(body, NUT_MUX_VERSION.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, m.streams.length().to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, NUT_MUX_MAX_DISTANCE.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, m.tb_num.length().to_int64().reinterpret_as_uint64())
  for i in 0..<m.tb_num.length() {
    nut_mux_put_v(body, m.tb_num[i].to_int64().reinterpret_as_uint64())
    nut_mux_put_v(body, m.tb_den[i].to_int64().reinterpret_as_uint64())
  }
  // Compact 256-entry frame_code table (skipping 'N' = 78 per NUT spec):
  //   [0]     = FLAG_INVALID (count=1)
  //   [1]     = FLAG_CODED | FLAG_KEY (pts=0, mul=1, stream=0, size=0, count=1)
  //   [2]     = FLAG_CODED            (pts=0, mul=1, stream=0, size=0, count=1)
  //   [3..255 \ {'N'}] = FLAG_INVALID (count=252)
  // Entry 0: tmp_mul=1, tmp_size=0 -> count = tmp_mul - tmp_size = 1
  nut_mux_put_v(body, NUT_FLAG_INVALID.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, 0UL)
  // Entry 1: keyframe coded entry (count=1)
  nut_mux_put_v(
    body,
    (NUT_FLAG_CODED | NUT_FLAG_KEY).to_int64().reinterpret_as_uint64(),
  )
  nut_mux_put_v(body, 0UL)
  // Entry 2: non-keyframe coded entry (count=1)
  nut_mux_put_v(body, NUT_FLAG_CODED.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, 0UL)
  // Entries 3..255 excluding 'N' (78): 252 invalid entries
  nut_mux_put_v(body, NUT_FLAG_INVALID.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, 6UL) // tmp_fields = 6
  nut_mux_put_s(body, 0L) // pts_delta
  nut_mux_put_v(body, 1UL) // size_mul
  nut_mux_put_v(body, 0UL) // stream_id
  nut_mux_put_v(body, 0UL) // size_lsb
  nut_mux_put_v(body, 0UL) // reserved_count
  nut_mux_put_v(body, 252UL) // count
  // No elision headers (header_count - 1 = 0)
  nut_mux_put_v(body, 0UL)
}

///|
fn nut_mux_write_streamheader(
  st : NutMuxStreamState,
  stream_id : Int32,
  body : Array[Byte],
) -> Unit {
  nut_mux_put_v(body, stream_id.to_int64().reinterpret_as_uint64())
  // stream_class: 0 = video, 1 = audio
  nut_mux_put_v(body, if st.is_video { 0UL } else { 1UL })
  nut_mux_put_v(body, 4UL) // fourcc length = 4
  nut_mux_put_u32_le(body, st.codec_tag)
  nut_mux_put_v(body, st.tb_index.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, st.msb_pts_shift.to_int64().reinterpret_as_uint64())
  nut_mux_put_v(body, st.max_pts_distance.reinterpret_as_uint64())
  nut_mux_put_v(body, 0UL) // decode_delay
  body.push(b'\x00') // stream_flags
  nut_mux_put_v(
    body,
    st.extradata.length().to_int64().reinterpret_as_uint64(),
  )
  nut_mux_put_bytes(body, st.extradata)
  if st.is_video {
    // Video-specific parameters: width, height, sar_num, sar_den, csp
    nut_mux_put_v(body, st.width.to_int64().reinterpret_as_uint64())
    nut_mux_put_v(body, st.height.to_int64().reinterpret_as_uint64())
    nut_mux_put_v(body, 0UL) // sar_num (unspecified)
    nut_mux_put_v(body, 0UL) // sar_den (unspecified)
    nut_mux_put_v(body, 0UL) // colorspace_type (unspecified)
  } else {
    // Audio-specific parameters: samplerate_num, samplerate_den, channel_count
    nut_mux_put_v(body, st.sample_rate.to_int64().reinterpret_as_uint64())
    nut_mux_put_v(body, 1UL)
    nut_mux_put_v(body, st.channels.to_int64().reinterpret_as_uint64())
  }
}

///|
fn nut_mux_write_info(
  stream_id_plus1 : Int32,
  tags : Array[(String, String)],
  body : Array[Byte],
) -> Unit {
  nut_mux_put_v(body, stream_id_plus1.to_int64().reinterpret_as_uint64())
  nut_mux_put_s(body, 0L) // chapter_id
  nut_mux_put_v(body, 0UL) // timestamp_start
  nut_mux_put_v(body, 0UL) // length
  nut_mux_put_v(body, tags.length().to_int64().reinterpret_as_uint64())
  for kv in tags {
    let (k, v) = kv
    nut_mux_put_str(body, nut_mux_metadata_key(k))
    nut_mux_put_s(body, -1L)
    nut_mux_put_str(body, v)
  }
}

///|
fn nut_mux_write_headers(m : NutMuxer) -> Unit {
  let body : Array[Byte] = []
  nut_mux_write_mainheader(m, body)
  nut_mux_put_packet(m.out, NUT_MAIN_STARTCODE, body)
  for i in 0..<m.streams.length() {
    let sb : Array[Byte] = []
    nut_mux_write_streamheader(m.streams[i], i, sb)
    nut_mux_put_packet(m.out, NUT_STREAM_STARTCODE, sb)
  }
  let gb : Array[Byte] = []
  nut_mux_write_info(0, m.tags, gb)
  nut_mux_put_packet(m.out, NUT_INFO_STARTCODE, gb)
  for i in 0..<m.streams.length() {
    if !m.streams[i].tags.is_empty() {
      let ib : Array[Byte] = []
      nut_mux_write_info(i + 1, m.streams[i].tags, ib)
      nut_mux_put_packet(m.out, NUT_INFO_STARTCODE, ib)
    }
  }
  m.last_syncpoint_pos = -1L
  m.header_count = m.header_count + 1
}

///|
fn nut_mux_lsb2full(
  msb_pts_shift : Int32,
  last_pts : Int64,
  lsb : Int64,
) -> Int64 {
  let mask = (1L << msb_pts_shift) - 1L
  let delta = 1L << (msb_pts_shift - 1)
  ((last_pts - delta) & mask.lnot()) +
  lsb +
  (if ((last_pts - delta) & mask) > lsb { 1L << msb_pts_shift } else { 0L })
}

///|
fn nut_mux_compare_ts(
  ts_a : Int64,
  num_a : Int32,
  den_a : Int32,
  ts_b : Int64,
  num_b : Int32,
  den_b : Int32,
) -> Int32 {
  let lhs = ts_a * num_a.to_int64() * den_b.to_int64()
  let rhs = ts_b * num_b.to_int64() * den_a.to_int64()
  if lhs < rhs {
    -1
  } else if lhs > rhs {
    1
  } else {
    0
  }
}

///|
/// Create a new NUT container muxer. With `video` the video stream is stream
/// 0 and the audio streams follow as 1...
pub fn NutMuxer::new(
  streams : Array[NutAudioStreamConfig],
  tags~ : Array[(String, String)] = [],
  video~ : NutVideoStreamConfig? = None,
) -> Result[NutMuxer, String] {
  if streams.is_empty() && video is None {
    return Err("nut_mux: at least one stream is required")
  }
  let tb_num : Array[Int32] = []
  let tb_den : Array[Int32] = []
  let states : Array[NutMuxStreamState] = []
  if video is Some(v) {
    let tag = if v.codec_tag != 0U {
      v.codec_tag
    } else {
      nut_mux_video_tag_from_codec(v.codec)
    }
    if tag == 0U {
      return Err("nut_mux: unsupported codec '" + v.codec + "'")
    }
    if v.width <= 0 || v.height <= 0 {
      return Err("nut_mux: invalid width or height")
    }
    let raw_num = if v.time_base_num > 0 { v.time_base_num } else { 1 }
    let raw_den = if v.time_base_den > 0 { v.time_base_den } else { 25 }
    let g = nut_gcd(raw_num.to_int64(), raw_den.to_int64()).to_int()
    let num = raw_num / g
    let den = raw_den / g
    tb_num.push(num)
    tb_den.push(den)
    states.push({
      is_video: true,
      width: v.width,
      height: v.height,
      sample_rate: 0,
      channels: 0,
      extradata: v.extradata,
      tags: [],
      codec_tag: tag,
      tb_index: 0,
      tb_num: num,
      tb_den: den,
      msb_pts_shift: 14,
      max_pts_distance: (den / num).to_int64(),
      last_pts: 0L,
      last_flags: 0,
      keyframe_pts: [-1L],
    })
  }
  for i in 0..<streams.length() {
    let cfg = streams[i]
    if cfg.sample_rate <= 0 || cfg.channels <= 0 {
      return Err("nut_mux: invalid sample_rate or channels")
    }
    let tag = if cfg.codec_tag != 0U {
      cfg.codec_tag
    } else {
      nut_mux_audio_tag_from_codec(cfg.codec)
    }
    if tag == 0U {
      return Err("nut_mux: unsupported codec '" + cfg.codec + "'")
    }
    let raw_num = if cfg.time_base_num > 0 { cfg.time_base_num } else { 1 }
    let raw_den = if cfg.time_base_den > 0 {
      cfg.time_base_den
    } else {
      cfg.sample_rate
    }
    let g = nut_gcd(raw_num.to_int64(), raw_den.to_int64()).to_int()
    let num = raw_num / g
    let den = raw_den / g
    let mut tb_idx = -1
    for j in 0..<tb_num.length() {
      if tb_num[j] == num && tb_den[j] == den {
        tb_idx = j
        break
      }
    }
    if tb_idx < 0 {
      tb_idx = tb_num.length()
      tb_num.push(num)
      tb_den.push(den)
    }
    let msb_shift = if 1000L * num.to_int64() >= den.to_int64() {
      7
    } else {
      14
    }
    let max_d = if den > num { den } else { num }
    let max_pts_distance = (max_d / num).to_int64()
    states.push({
      is_video: false,
      width: 0,
      height: 0,
      sample_rate: cfg.sample_rate,
      channels: cfg.channels,
      extradata: cfg.extradata,
      tags: cfg.tags,
      codec_tag: tag,
      tb_index: tb_idx,
      tb_num: num,
      tb_den: den,
      msb_pts_shift: msb_shift,
      max_pts_distance,
      last_pts: 0L,
      last_flags: 0,
      keyframe_pts: [-1L],
    })
  }
  let out : Array[Byte] = []
  // NUT file ID string + NUL terminator ("nut/multimedia container\0")
  nut_mux_put_bytes(out, b"nut/multimedia container\x00")
  let muxer : NutMuxer = {
    out,
    streams: states,
    tb_num,
    tb_den,
    tags,
    syncpoint_pos: [],
    last_syncpoint_pos: -1L,
    header_count: 0,
    max_pts: 0L,
    max_pts_tb_idx: 0,
    has_pts: false,
  }
  nut_mux_write_headers(muxer)
  Ok(muxer)
}

///|
fn nut_mux_emit_syncpoint(
  m : NutMuxer,
  stream_index : Int32,
  dts : Int64,
) -> Unit {
  let st = m.streams[stream_index]
  // Reset every stream's last_pts to the syncpoint timestamp in its time base.
  for i in 0..<m.streams.length() {
    let s = m.streams[i]
    s.last_pts = @libavutil.av_rescale_rnd(
      dts,
      st.tb_num.to_int64() * s.tb_den.to_int64(),
      st.tb_den.to_int64() * s.tb_num.to_int64(),
      @libavutil.av_round_down,
    )
    s.keyframe_pts.push(-1L)
  }
  let sp_pos = m.out.length().to_int64()
  let prev_pos = if m.syncpoint_pos.is_empty() {
    0L
  } else {
    m.syncpoint_pos[m.syncpoint_pos.length() - 1]
  }
  let back_ptr_div16 = if m.syncpoint_pos.is_empty() {
    0UL
  } else {
    ((sp_pos - prev_pos) >> 4).reinterpret_as_uint64()
  }
  let body : Array[Byte] = []
  nut_mux_put_tt(body, m.tb_num.length(), st.tb_index, dts)
  nut_mux_put_v(body, back_ptr_div16)
  nut_mux_put_packet(m.out, NUT_SYNCPOINT_STARTCODE, body)
  m.last_syncpoint_pos = sp_pos
  m.syncpoint_pos.push(sp_pos)
}

///|
/// Write one packet (audio or video) to the NUT container. Video packets
/// carry the same fields as in the source container (Annex B for H.264 and
/// HEVC), and `is_keyframe` must mark the IDR/IRAP pictures.
/// `pts` must be non-negative in the target stream's time base (`1 / sample_rate`
/// for audio, `time_base` for video by default).
pub fn NutMuxer::write_packet(
  self : NutMuxer,
  stream_index : Int32,
  data : Bytes,
  pts : Int64,
  is_keyframe~ : Bool = true,
) -> Result[Unit, String] {
  if stream_index < 0 || stream_index >= self.streams.length() {
    return Err("nut_mux: stream_index out of range")
  }
  if pts < 0L {
    return Err("nut_mux: negative pts not supported")
  }
  let st = self.streams[stream_index]
  let cur_pos = self.out.length().to_int64()
  let mut store_sp = self.last_syncpoint_pos < 0L
  if is_keyframe && (st.last_flags & NUT_FLAG_KEY) == 0 {
    store_sp = true
  }
  if !store_sp &&
    cur_pos + data.length().to_int64() + 30L >=
    self.last_syncpoint_pos + NUT_MUX_MAX_DISTANCE.to_int64() {
    store_sp = true
  }
  if store_sp {
    nut_mux_emit_syncpoint(self, stream_index, pts)
  }

  let lsb_mask = (1L << st.msb_pts_shift) - 1L
  let mut coded_pts = pts & lsb_mask
  if nut_mux_lsb2full(st.msb_pts_shift, st.last_pts, coded_pts) != pts {
    coded_pts = pts + (1L << st.msb_pts_shift)
  }

  let mut needed = 0
  if is_keyframe {
    needed = needed | NUT_FLAG_KEY
  }
  if stream_index != 0 {
    needed = needed | NUT_FLAG_STREAM_ID
  }
  if data.length() > 0 {
    needed = needed | NUT_FLAG_SIZE_MSB
  }
  if pts != st.last_pts {
    needed = needed | NUT_FLAG_CODED_PTS
  }
  let pts_diff = if pts >= st.last_pts {
    pts - st.last_pts
  } else {
    st.last_pts - pts
  }
  if data.length() > 2 * NUT_MUX_MAX_DISTANCE || pts_diff > st.max_pts_distance {
    needed = needed | NUT_FLAG_CHECKSUM
  }

  // frame_code 1 has flags = FLAG_CODED | FLAG_KEY, frame_code 2 has FLAG_CODED
  let fc_byte = if is_keyframe { 1 } else { 2 }
  let fc_flags = if is_keyframe {
    NUT_FLAG_CODED | NUT_FLAG_KEY
  } else {
    NUT_FLAG_CODED
  }
  let xor_flags = (fc_flags ^ needed) & NUT_FLAG_CODED.lnot()

  let hdr : Array[Byte] = []
  hdr.push(fc_byte.to_byte())
  nut_mux_put_v(hdr, xor_flags.to_int64().reinterpret_as_uint64())
  if (needed & NUT_FLAG_STREAM_ID) != 0 {
    nut_mux_put_v(hdr, stream_index.to_int64().reinterpret_as_uint64())
  }
  if (needed & NUT_FLAG_CODED_PTS) != 0 {
    nut_mux_put_v(hdr, coded_pts.reinterpret_as_uint64())
  }
  if (needed & NUT_FLAG_SIZE_MSB) != 0 {
    nut_mux_put_v(hdr, data.length().to_int64().reinterpret_as_uint64())
  }
  let hdr_bytes = Bytes::from_array(hdr)
  nut_mux_put_bytes(self.out, hdr_bytes)
  if (needed & NUT_FLAG_CHECKSUM) != 0 {
    let crc = ff_crc04C11DB7_update(0U, hdr_bytes)
    nut_mux_put_u32_le(self.out, crc)
  }
  nut_mux_put_bytes(self.out, data)

  st.last_flags = needed
  st.last_pts = pts
  let sp_idx = self.syncpoint_pos.length()
  if is_keyframe && sp_idx > 0 && st.keyframe_pts[sp_idx] < 0L {
    st.keyframe_pts[sp_idx] = pts
  }
  if !self.has_pts ||
    nut_mux_compare_ts(
      self.max_pts,
      self.tb_num[self.max_pts_tb_idx],
      self.tb_den[self.max_pts_tb_idx],
      pts,
      st.tb_num,
      st.tb_den,
    ) <
    0 {
    self.max_pts = pts
    self.max_pts_tb_idx = st.tb_index
    self.has_pts = true
  }
  Ok(())
}

///|
fn nut_mux_write_index(m : NutMuxer, body : Array[Byte]) -> Unit {
  nut_mux_put_tt(body, m.tb_num.length(), m.max_pts_tb_idx, m.max_pts)
  let sp_count = m.syncpoint_pos.length()
  nut_mux_put_v(body, sp_count.to_int64().reinterpret_as_uint64())
  let mut prev_pos = 0L
  for pos in m.syncpoint_pos {
    nut_mux_put_v(body, ((pos >> 4) - (prev_pos >> 4)).reinterpret_as_uint64())
    prev_pos = pos
  }
  for i in 0..<m.streams.length() {
    let st = m.streams[i]
    let mut last_pts = -1L
    let mut j = 0
    while j < sp_count {
      let mut cur_pts = st.keyframe_pts[j]
      if j > 0 && cur_pts >= 0L && cur_pts == st.keyframe_pts[j - 1] {
        cur_pts = -1L
        st.keyframe_pts[j] = -1L
      }
      let has_kf = cur_pts >= 0L
      let flag = if has_kf != (j + 1 == sp_count) { 1 } else { 0 }
      let start_j = j
      let mut n = 0
      while j < sp_count {
        let j_has = st.keyframe_pts[j] >= 0L
        let j_val = if j_has { 1 } else { 0 }
        if j_val != flag {
          break
        }
        n = n + 1
        j = j + 1
      }
      nut_mux_put_v(
        body,
        (1 + 2 * flag + 4 * n).to_int64().reinterpret_as_uint64(),
      )
      let mut k = start_j
      while k <= j && k < sp_count {
        let kp = st.keyframe_pts[k]
        if kp >= 0L && kp > last_pts {
          nut_mux_put_v(body, (kp - last_pts).reinterpret_as_uint64())
          last_pts = kp
        }
        k = k + 1
      }
      j = j + 1
    }
  }
  let payload_size = body.length().to_int64() + 8L + 4L
  let idx_ptr = 8L +
    payload_size +
    nut_mux_v_len(payload_size.reinterpret_as_uint64()).to_int64() +
    (if payload_size > 4096L { 4L } else { 0L })
  nut_mux_put_u64_be(body, idx_ptr.reinterpret_as_uint64())
}

///|
/// Finalize the NUT container (writes repeated headers and INDEX packet if
/// any syncpoints were emitted) and return the complete file bytes.
pub fn NutMuxer::finish(self : NutMuxer) -> Bytes {
  if self.header_count < 2 {
    nut_mux_write_headers(self)
  }
  if !self.syncpoint_pos.is_empty() {
    let idx_body : Array[Byte] = []
    nut_mux_write_index(self, idx_body)
    nut_mux_put_packet(self.out, NUT_INDEX_STARTCODE, idx_body)
  }
  Bytes::from_array(self.out)
}

///|
/// Convenience single-stream NUT audio muxer: takes `(pts, payload)` packets.
pub fn av_nut_mux_audio(
  stream : NutAudioStreamConfig,
  packets : Array[(Int64, Bytes)],
  tags~ : Array[(String, String)] = [],
) -> Result[Bytes, String] {
  let muxer = match NutMuxer::new([stream], tags~) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  for pkt in packets {
    let (pts, data) = pkt
    match muxer.write_packet(0, data, pts) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(muxer.finish())
}

///|
/// Encode `DecodedAudio` as uncompressed little-endian PCM (`bits` = 16, 24,
/// or 32) inside a NUT container.
pub fn DecodedAudio::to_nut_pcm(
  self : DecodedAudio,
  bits~ : Int32 = 16,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  if bits != 16 && bits != 24 && bits != 32 {
    raise MediaError::DemuxError("to_nut_pcm: bits must be 16, 24, or 32")
  }
  let codec = match bits {
    16 => "pcm_s16le"
    24 => "pcm_s24le"
    _ => "pcm_s32le"
  }
  let cfg = NutAudioStreamConfig::new(codec, self.sample_rate, self.channels)
  let muxer = match NutMuxer::new([cfg], tags~) {
    Ok(m) => m
    Err(e) => raise MediaError::DemuxError(e)
  }
  let ch = self.channels
  let total = if self.samples.is_empty() { 0 } else { self.samples[0].length() }
  let chunk_samples = 1024
  let mut pos = 0
  while pos < total {
    let count = if pos + chunk_samples <= total {
      chunk_samples
    } else {
      total - pos
    }
    let buf : Array[Byte] = []
    for i in 0..<count {
      for c in 0..<ch {
        let s = self.samples[c][pos + i]
        let clamped = if s > 1.0 { 1.0 } else if s < -1.0 { -1.0 } else { s }
        if bits == 16 {
          let v = (clamped * 32767.0).round().to_int()
          let q = if v > 32767 {
            32767
          } else if v < -32768 {
            -32768
          } else {
            v
          }
          buf.push((q & 0xFF).to_byte())
          buf.push(((q >> 8) & 0xFF).to_byte())
        } else if bits == 24 {
          let v = (clamped * 8388607.0).round().to_int()
          let q = if v > 8388607 {
            8388607
          } else if v < -8388608 {
            -8388608
          } else {
            v
          }
          buf.push((q & 0xFF).to_byte())
          buf.push(((q >> 8) & 0xFF).to_byte())
          buf.push(((q >> 16) & 0xFF).to_byte())
        } else {
          let v = (clamped * 2147483647.0).round().to_int64()
          let q = if v > 2147483647L {
            2147483647
          } else if v < -2147483648L {
            -2147483648
          } else {
            v.to_int()
          }
          buf.push((q & 0xFF).to_byte())
          buf.push(((q >> 8) & 0xFF).to_byte())
          buf.push(((q >> 16) & 0xFF).to_byte())
          buf.push(((q >> 24) & 0xFF).to_byte())
        }
      }
    }
    match muxer.write_packet(0, Bytes::from_array(buf), pos.to_int64()) {
      Ok(_) => ()
      Err(e) => raise MediaError::DemuxError(e)
    }
    pos = pos + count
  }
  muxer.finish()
}
