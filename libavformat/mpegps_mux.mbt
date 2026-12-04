///|
/// MoonBit port of the FFmpeg 9.0.3 MPEG-2 Program Stream / VOB audio muxer
/// (`libavformat/mpegenc.c`): writes Pack Header (`0x000001BA`), System Header
/// (`0x000001BB`), MPEG-2 PES packets with 33-bit 90 kHz PTS, DVD Private
/// Stream 1 sub-headers (AC-3 `0x80`, DTS `0x88`, DVD LPCM `0xA0`), standard
/// MPEG audio streams (`0xC0–0xDF`), and `PROGRAM_END_CODE` (`0x000001B9`).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Configuration for the optional video stream written by `MpegPsMuxer`.
pub struct MpegPsVideoConfig {
  codec : String
  bit_rate : Int32
}

///|
/// Create an `MpegPsVideoConfig`. Supported codecs: `"mpeg1video"`,
/// `"mpeg2video"`, `"h264"`, `"hevc"`.
pub fn MpegPsVideoConfig::new(
  codec : String,
  bit_rate~ : Int32 = 0,
) -> MpegPsVideoConfig {
  { codec, bit_rate, }
}

///|
/// Configuration for one audio stream written by `MpegPsMuxer`.
pub struct MpegPsStreamConfig {
  codec : String
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
  bit_rate : Int32
}

///|
/// Create an `MpegPsStreamConfig`. Supported codecs: `"mp1"`, `"mp2"`,
/// `"mp3"`, `"ac3"`, `"dts"`, `"pcm_dvd"`, `"pcm_s16be"`.
pub fn MpegPsStreamConfig::new(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  bits_per_sample~ : Int32 = 16,
  bit_rate~ : Int32 = 0,
) -> MpegPsStreamConfig {
  { codec, sample_rate, channels, bits_per_sample, bit_rate, }
}

///|
fn mps_mux_be16(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push((v & 0xFFU).to_byte())
}

///|
fn mps_mux_be32(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 24) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push((v & 0xFFU).to_byte())
}

///|
/// Encode a 33-bit 90 kHz timestamp into 5 PES bytes (`put_timestamp` in
/// `mpegenc.c`).
fn mps_mux_put_pts(
  out : Array[Byte],
  prefix_nibble : Int32,
  ts : Int64,
) -> Unit {
  let u = ts.reinterpret_as_uint64()
  let b0 = ((prefix_nibble & 0x0F) << 4) | (((u >> 30) & 7UL).to_int() << 1) | 1
  let b1 = ((u >> 22) & 0xFFUL).to_int()
  let b2 = (((u >> 15) & 0x7FUL).to_int() << 1) | 1
  let b3 = ((u >> 7) & 0xFFUL).to_int()
  let b4 = ((u & 0x7FUL).to_int() << 1) | 1
  out.push(b0.to_byte())
  out.push(b1.to_byte())
  out.push(b2.to_byte())
  out.push(b3.to_byte())
  out.push(b4.to_byte())
}

///|
/// Write a 14-byte MPEG-2 Pack Header (`put_pack_header` in `mpegenc.c`).
fn mps_mux_put_pack_header(
  out : Array[Byte],
  scr : Int64,
  mux_rate : UInt32,
) -> Unit {
  mps_mux_be32(out, 0x000001BAU)
  let s = (if scr < 0L { 0L } else { scr }).reinterpret_as_uint64()
  // 01 | scr[32..30] | 1 | scr[29..28]
  let b0 = 0x40 |
    (((s >> 30) & 7UL).to_int() << 3) |
    0x04 |
    ((s >> 28) & 3UL).to_int()
  // scr[27..20]
  let b1 = ((s >> 20) & 0xFFUL).to_int()
  // scr[19..15] | 1 | scr[14..13]
  let b2 = (((s >> 15) & 0x1FUL).to_int() << 3) |
    0x04 |
    ((s >> 13) & 3UL).to_int()
  // scr[12..5]
  let b3 = ((s >> 5) & 0xFFUL).to_int()
  // scr[4..0] | 1 | scr_ext[8..7] (=0)
  let b4 = ((s & 0x1FUL).to_int() << 3) | 0x04
  // scr_ext[6..0] (=0) | 1
  let b5 = 0x01
  out.push(b0.to_byte())
  out.push(b1.to_byte())
  out.push(b2.to_byte())
  out.push(b3.to_byte())
  out.push(b4.to_byte())
  out.push(b5.to_byte())
  // 22-bit mux_rate + 2 marker bits (11)
  let mr = mux_rate & 0x3FFFFFU
  out.push(((mr >> 14) & 0xFFU).to_byte())
  out.push(((mr >> 6) & 0xFFU).to_byte())
  out.push((((mr & 0x3FU) << 2) | 3U).to_byte())
  // 5 reserved '1' bits + 3-bit stuffing_length (0)
  out.push(b'\xF8')
}

///|
priv struct MpsMuxStream {
  stream_id : Int32
  use_private1 : Bool
  lpcm_header : Bytes
  max_buffer_size : Int32
  is_video : Bool
  mut packet_number : Int32
}

///|
/// Write a System Header (`0x000001BB`, `put_system_header` in `mpegenc.c`).
fn mps_mux_put_system_header(
  out : Array[Byte],
  streams : Array[MpsMuxStream],
  mux_rate : UInt32,
) -> Unit {
  let bound_ids : Array[(Int32, Int32)] = []
  let mut priv_coded = false
  for st in streams {
    let id = if st.use_private1 {
      if priv_coded {
        continue
      }
      priv_coded = true
      0xBD
    } else {
      st.stream_id
    }
    bound_ids.push((id, st.max_buffer_size))
  }
  let hdr_len = 6 + bound_ids.length() * 3
  mps_mux_be32(out, 0x000001BBU)
  mps_mux_be16(out, hdr_len.reinterpret_as_uint())
  let mr = mux_rate & 0x3FFFFFU
  // 1 | rate_bound (22) | 1
  out.push((0x80U | ((mr >> 15) & 0x7FU)).to_byte())
  out.push(((mr >> 7) & 0xFFU).to_byte())
  out.push((((mr & 0x7FU) << 1) | 1U).to_byte())
  // audio_bound (6) | fixed_flag (0) | CSPS_flag (0)
  let mut audio_bound = 0
  for st in streams {
    if !st.is_video {
      audio_bound = audio_bound + 1
    }
  }
  audio_bound = audio_bound.min(32)
  out.push(((audio_bound & 0x3F) << 2).to_byte())
  // system_audio_lock (0) | system_video_lock (0) | marker (1) | video_bound
  out.push((0x20 | (streams.length() - audio_bound).min(32)).to_byte())
  // packet_rate_restriction_flag (1) | reserved (0x7F)
  out.push(b'\xFF')
  for entry in bound_ids {
    let (id, buf_sz) = entry
    out.push((id & 0xFF).to_byte())
    // 11 | P-STD_buffer_bound_scale (1 for video: size/1024, else 0) | size
    let (scale, unit) = if id >= 0xE0 { (0x2000, 1024) } else { (0, 128) }
    let sz_units = (buf_sz / unit).min(8191)
    let w = 0xC000U | scale.reinterpret_as_uint() |
      sz_units.reinterpret_as_uint()
    mps_mux_be16(out, w)
  }
}

///|
fn mps_lpcm_header_bytes(
  sample_rate : Int32,
  channels : Int32,
  bits : Int32,
) -> Result[Bytes, String] {
  let freq = match sample_rate {
    48000 => 0
    96000 => 1
    44100 => 2
    32000 => 3
    _ =>
      return Err(
        "mpegps mux: DVD LPCM sample rate must be 48000, 96000, 44100, or 32000",
      )
  }
  if channels < 1 || channels > 8 {
    return Err("mpegps mux: DVD LPCM supports 1..8 channels")
  }
  let quant = match bits {
    16 => 0
    20 => 1
    24 => 2
    _ => return Err("mpegps mux: DVD LPCM bits must be 16, 20, or 24")
  }
  let b0 = 0x0C
  let b1 = (quant << 6) | (freq << 4) | (channels - 1)
  let b2 = 0x80
  Ok(Bytes::from_array([b0.to_byte(), b1.to_byte(), b2.to_byte()]))
}

///|
/// Streaming MPEG-2 Program Stream / VOB muxer (`mpegenc.c`).
pub struct MpegPsMuxer {
  priv buf : Array[Byte]
  priv streams : Array[MpsMuxStream]
  priv mux_rate : UInt32
  priv mut pack_count : Int32
}

///|
/// Create an MPEG-2 Program Stream / VOB muxer. With `video` the video
/// stream is stream 0 (`0xE0`) and the audio streams follow as 1...
pub fn MpegPsMuxer::new(
  configs : Array[MpegPsStreamConfig],
  video~ : MpegPsVideoConfig? = None,
) -> Result[MpegPsMuxer, String] {
  if configs.length() > 32 || (configs.is_empty() && video is None) {
    return Err("mpegps mux: expected 1..32 audio streams")
  }
  let streams : Array[MpsMuxStream] = []
  let mut mpa_id = 0xC0
  let mut ac3_id = 0x80
  let mut dts_id = 0x88
  let mut lpcm_id = 0xA0
  let mut total_bitrate = 0L

  for cfg in configs {
    if cfg.sample_rate <= 0 || cfg.channels <= 0 {
      return Err("mpegps mux: invalid sample rate or channels")
    }
    let br = if cfg.bit_rate > 0 {
      cfg.bit_rate
    } else if cfg.codec == "pcm_dvd" || cfg.codec == "pcm_s16be" {
      cfg.sample_rate * cfg.channels * cfg.bits_per_sample
    } else {
      192000
    }
    total_bitrate = total_bitrate + br.to_int64()
    match cfg.codec {
      "mp1" | "mp2" | "mp3" => {
        if mpa_id > 0xDF {
          return Err("mpegps mux: too many MPEG audio streams")
        }
        streams.push({
          stream_id: mpa_id,
          use_private1: false,
          lpcm_header: b"",
          max_buffer_size: 4096,
          is_video: false,
          packet_number: 0,
        })
        mpa_id = mpa_id + 1
      }
      "ac3" => {
        if ac3_id > 0x87 {
          return Err("mpegps mux: too many AC-3 streams")
        }
        streams.push({
          stream_id: ac3_id,
          use_private1: true,
          lpcm_header: b"",
          max_buffer_size: 4096,
          is_video: false,
          packet_number: 0,
        })
        ac3_id = ac3_id + 1
      }
      "dts" => {
        if dts_id > 0x8F {
          return Err("mpegps mux: too many DTS streams")
        }
        streams.push({
          stream_id: dts_id,
          use_private1: true,
          lpcm_header: b"",
          max_buffer_size: 4096,
          is_video: false,
          packet_number: 0,
        })
        dts_id = dts_id + 1
      }
      "pcm_dvd" | "pcm_s16be" => {
        if lpcm_id > 0xA7 {
          return Err("mpegps mux: too many LPCM streams")
        }
        let bits = if cfg.codec == "pcm_s16be" {
          16
        } else {
          cfg.bits_per_sample
        }
        let hdr = match
          mps_lpcm_header_bytes(cfg.sample_rate, cfg.channels, bits) {
          Ok(h) => h
          Err(e) => return Err(e)
        }
        streams.push({
          stream_id: lpcm_id,
          use_private1: true,
          lpcm_header: hdr,
          max_buffer_size: 4096,
          is_video: false,
          packet_number: 0,
        })
        lpcm_id = lpcm_id + 1
      }
      _ => return Err("mpegps mux: unsupported audio codec '\{cfg.codec}'")
    }
  }
  if video is Some(cfg) {
    match cfg.codec {
      "mpeg1video" | "mpeg2video" | "h264" | "hevc" => ()
      _ => return Err("mpegps mux: unsupported video codec '\{cfg.codec}'")
    }
    // Default P-STD video buffer size of `mpegenc.c`; H.264 takes the
    // dedicated stream id `H264_ID`.
    streams.insert(0, {
      stream_id: if cfg.codec == "h264" { 0x1E2 } else { 0x1E0 },
      use_private1: false,
      lpcm_header: b"",
      max_buffer_size: 230 * 1024,
      is_video: true,
      packet_number: 0,
    })
    total_bitrate = total_bitrate + cfg.bit_rate.to_int64()
  }
  // mux_rate in units of 50 bytes/sec (400 bits/sec), with +5% overhead
  let rate_units = ((total_bitrate * 105L / 100L + 399L) / 400L)
    .max(2520L)
    .min(25200L)
  Ok({
    buf: [],
    streams,
    mux_rate: rate_units.to_int().reinterpret_as_uint(),
    pack_count: 0,
  })
}

///|
/// Write one packet into an MPEG-2 Program Stream pack + PES packet.
/// `pts` and `dts` are in 90 kHz ticks (pass `< 0` to omit). A `dts` that
/// differs from `pts` writes both timestamps.
pub fn MpegPsMuxer::write_packet(
  self : MpegPsMuxer,
  stream_index : Int32,
  data : Bytes,
  pts~ : Int64 = -1L,
  dts~ : Int64 = -1L,
) -> Result[Unit, String] {
  if stream_index < 0 || stream_index >= self.streams.length() {
    return Err("mpegps mux: invalid stream index")
  }
  if data.is_empty() {
    return Ok(())
  }
  let st = self.streams[stream_index]
  let subhdr_len = if st.use_private1 {
    if st.stream_id >= 0xA0 {
      7
    } else {
      4
    }
  } else {
    0
  }
  let max_payload = 65000 - subhdr_len
  let mut offset = 0
  while offset < data.length() {
    let chunk_len = (data.length() - offset).min(max_payload)
    let is_first_chunk = offset == 0
    let pkt_pts = if is_first_chunk && pts >= 0L { pts } else { -1L }
    let pkt_dts = if is_first_chunk && dts >= 0L { dts } else { -1L }
    let both = pkt_pts >= 0L && pkt_dts >= 0L && pkt_dts != pkt_pts
    let scr = if pkt_pts >= 0L { pkt_pts } else { 0L }
    mps_mux_put_pack_header(self.buf, scr, self.mux_rate)
    if self.pack_count == 0 {
      mps_mux_put_system_header(self.buf, self.streams, self.mux_rate)
    }
    let startcode = if st.use_private1 {
      0x000001BDU
    } else {
      0x00000100U | st.stream_id.reinterpret_as_uint()
    }
    let has_pts = pkt_pts >= 0L
    let has_pstd = st.packet_number == 0
    let pes_flags = (if has_pts { 0x80 } else { 0 }) |
      (if both { 0x40 } else { 0 }) |
      (if has_pstd { 0x01 } else { 0 })
    // +1 for the mandatory 0xFF stuffing byte matching mpegenc.c line 921
    let opt_hdr_len = (if has_pts { 5 } else { 0 }) +
      (if both { 5 } else { 0 }) +
      (if has_pstd { 3 } else { 0 }) +
      1
    let pes_len = 3 + opt_hdr_len + subhdr_len + chunk_len
    mps_mux_be32(self.buf, startcode)
    mps_mux_be16(self.buf, pes_len.reinterpret_as_uint())
    self.buf.push(b'\x80')
    self.buf.push(pes_flags.to_byte())
    self.buf.push(opt_hdr_len.to_byte())
    if has_pts {
      mps_mux_put_pts(self.buf, if both { 0x03 } else { 0x02 }, pkt_pts)
    }
    if both {
      mps_mux_put_pts(self.buf, 0x01, pkt_dts)
    }
    if has_pstd {
      self.buf.push(b'\x10')
      // P-STD_buffer_scale is 1 for video (size in 1024-byte units)
      let pstd = if st.is_video {
        0x6000U | (st.max_buffer_size / 1024).reinterpret_as_uint()
      } else {
        0x4000U | (st.max_buffer_size / 128).reinterpret_as_uint()
      }
      mps_mux_be16(self.buf, pstd)
    }
    self.buf.push(b'\xFF')
    if st.use_private1 {
      self.buf.push(st.stream_id.to_byte())
      if st.stream_id >= 0xA0 {
        self.buf.push(b'\x07')
        mps_mux_be16(self.buf, 4U)
        self.buf.push(st.lpcm_header[0])
        self.buf.push(st.lpcm_header[1])
        self.buf.push(st.lpcm_header[2])
      } else {
        self.buf.push(b'\x01') // nb_frames = 1
        mps_mux_be16(self.buf, 1U) // first access unit pointer = 1
      }
    }
    for i in 0..<chunk_len {
      self.buf.push(data[offset + i])
    }
    st.packet_number = st.packet_number + 1
    self.pack_count = self.pack_count + 1
    offset = offset + chunk_len
  }
  Ok(())
}

///|
/// Append `PROGRAM_END_CODE` (`0x000001B9`) and return the finished `.mpg`/`.vob`
/// container bytes.
pub fn MpegPsMuxer::finish(self : MpegPsMuxer) -> Bytes {
  mps_mux_be32(self.buf, 0x000001B9U)
  Bytes::from_array(self.buf)
}

///|
/// Convenience helper to mux one audio stream's `(payload, pts_90k)` packets
/// into an MPEG-2 Program Stream / VOB file.
pub fn av_mpegps_mux_audio(
  stream : MpegPsStreamConfig,
  packets : Array[(Bytes, Int64)],
) -> Result[Bytes, String] {
  let mux = match MpegPsMuxer::new([stream]) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  for item in packets {
    match mux.write_packet(0, item.0, pts=item.1) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// Export `DecodedAudio` as a DVD VOB / MPEG-2 Program Stream containing
/// 16-bit or 24-bit DVD LPCM (`pcm_dvd`, 48/96/44.1/32 kHz, 1–8 channels).
pub fn DecodedAudio::to_mpegps_lpcm(
  self : DecodedAudio,
  bits~ : Int32 = 16,
) -> Bytes raise MediaError {
  guard bits == 16 || bits == 24 else {
    raise DecodeError("mpegps mux: DVD LPCM export supports 16 or 24 bits")
  }
  guard self.channels >= 1 && self.channels <= 8 else {
    raise DecodeError("mpegps mux: DVD LPCM supports 1..8 channels")
  }
  guard self.samples.length() >= self.channels else {
    raise DecodeError("mpegps mux: missing channel planes")
  }
  let n = self.samples[0].length()
  let ch = self.channels
  let cfg = MpegPsStreamConfig::new(
    "pcm_dvd",
    self.sample_rate,
    ch,
    bits_per_sample=bits,
  )
  let mux = match MpegPsMuxer::new([cfg]) {
    Ok(m) => m
    Err(e) => raise DemuxError(e)
  }
  // DVD LPCM packs 24-bit samples in 2-sample groups per channel (4 samples for
  // stereo), so align chunk sizes to even sample counts.
  let chunk_samples = 240
  let mut pos = 0
  while pos < n {
    let mut take = (n - pos).min(chunk_samples)
    if bits == 24 && (take & 1) != 0 && pos + take < n {
      take = take - 1
    }
    let pts = pos.to_int64() * 90000L / self.sample_rate.to_int64()
    if bits == 16 {
      let raw : Array[Byte] = Array::make(take * ch * 2, b'\x00')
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
          raw[off] = ((u >> 8) & 0xFFU).to_byte()
          raw[off + 1] = (u & 0xFFU).to_byte()
          off = off + 2
        }
      }
      match mux.write_packet(0, Bytes::from_array(raw), pts~) {
        Ok(_) => ()
        Err(e) => raise DemuxError(e)
      }
    } else {
      // 24-bit DVD LPCM: for each pair of sample frames (2 * ch samples),
      // emit the upper 16 bits BE of all 2*ch samples followed by the lower
      // 8 bits of all 2*ch samples (matching libavcodec/pcm-dvd.c).
      let pairs = take / 2
      let raw : Array[Byte] = []
      for p in 0..<pairs {
        let s0 = pos + p * 2
        let vals : Array[Int32] = []
        for k in 0..<2 {
          for c in 0..<ch {
            let scaled = self.samples[c][s0 + k] * 8388608.0
            let mut v = if scaled >= 0.0 {
              (scaled + 0.5).to_int()
            } else {
              (scaled - 0.5).to_int()
            }
            if v < -8388608 {
              v = -8388608
            } else if v > 8388607 {
              v = 8388607
            }
            vals.push(v)
          }
        }
        for v in vals {
          let u = v.reinterpret_as_uint()
          raw.push(((u >> 16) & 0xFFU).to_byte())
          raw.push(((u >> 8) & 0xFFU).to_byte())
        }
        for v in vals {
          let u = v.reinterpret_as_uint()
          raw.push((u & 0xFFU).to_byte())
        }
      }
      if !raw.is_empty() {
        match mux.write_packet(0, Bytes::from_array(raw), pts~) {
          Ok(_) => ()
          Err(e) => raise DemuxError(e)
        }
      }
    }
    pos = pos + take
  }
  mux.finish()
}
