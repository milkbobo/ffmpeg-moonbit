///|
/// MoonBit port of the FFmpeg 9.0.3 MPEG-1/2 Program Stream demuxer
/// (`libavformat/mpeg.c`, `libavformat/mpeg.h`), focused on audio streams
/// (MPEG Layer I/II/III, AAC, AC-3/E-AC-3, DTS, DVD LPCM, MLP/TrueHD).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
let mpegps_pack_start_code : Int32 = 0x1BA

///|
let mpegps_system_header_start_code : Int32 = 0x1BB

///|
let mpegps_program_stream_map : Int32 = 0x1BC

///|
let mpegps_private_stream_1 : Int32 = 0x1BD

///|
let mpegps_padding_stream : Int32 = 0x1BE

///|
let mpegps_private_stream_2 : Int32 = 0x1BF

///|
let mpegps_max_sync_size : Int32 = 100000

///|
/// One elementary stream discovered inside an MPEG-PS file.
pub struct MpegPsStream {
  index : Int32
  /// Stream startcode / sub-stream ID (`0x1c0`..`0x1df`, `0x80`..`0x87`, `0x88`..`0x8f`, `0xa0`..`0xaf`, ...).
  id : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
}

///|
/// One PES packet extracted from an MPEG-PS file.
/// `pts` and `dts` are in 90 kHz clock ticks (`av_nopts_value` when absent).
pub struct MpegPsPacket {
  stream_index : Int32
  /// Byte offset of the PES start code (`00 00 01 XX`), matching `AVPacket.pos`.
  pos : Int64
  /// Byte offset of the stripped payload inside the file buffer.
  payload_pos : Int64
  size : Int32
  pts : Int64
  dts : Int64
}

///|
/// An opened MPEG-PS file with its stream table and PES packets.
pub struct MpegPsDemux {
  streams : Array[MpegPsStream]
  packets : Array[MpegPsPacket]
}

///|
/// Extract a packet's payload bytes from the input buffer.
pub fn MpegPsDemux::packet_data(
  self : MpegPsDemux,
  data : Bytes,
  packet : MpegPsPacket,
) -> Result[Bytes, String] {
  ignore(self)
  let start = packet.payload_pos.to_int()
  let end = start + packet.size
  guard start >= 0 && packet.size >= 0 && end <= data.length() else {
    return Err("mpegps: packet extends past end of file")
  }
  Ok(data[start:end].to_owned())
}

///|
fn mpegps_u8(data : Bytes, pos : Int32) -> Int32 {
  if pos < 0 || pos >= data.length() {
    0
  } else {
    data[pos].to_int()
  }
}

///|
fn mpegps_be16(data : Bytes, pos : Int32) -> Int32 {
  (mpegps_u8(data, pos) << 8) | mpegps_u8(data, pos + 1)
}

///|
fn mpegps_be24(data : Bytes, pos : Int32) -> Int32 {
  (mpegps_u8(data, pos) << 16) |
  (mpegps_u8(data, pos + 1) << 8) |
  mpegps_u8(data, pos + 2)
}

///|
fn mpegps_be32(data : Bytes, pos : Int32) -> UInt32 {
  (mpegps_u8(data, pos).reinterpret_as_uint() << 24) |
  (mpegps_u8(data, pos + 1).reinterpret_as_uint() << 16) |
  (mpegps_u8(data, pos + 2).reinterpret_as_uint() << 8) |
  mpegps_u8(data, pos + 3).reinterpret_as_uint()
}

///|
/// `ff_parse_pes_pts` (`mpeg.h`): 33-bit timestamp packed into 5 bytes.
fn mpegps_parse_pts(data : Bytes, pos : Int32, first_byte : Int32) -> Int64 {
  if pos < 0 || pos + 4 > data.length() {
    return av_nopts_value
  }
  let b0 = first_byte
  let b12 = (data[pos].to_int() << 8) | data[pos + 1].to_int()
  let b34 = (data[pos + 2].to_int() << 8) | data[pos + 3].to_int()
  ((b0 & 0x0E).to_int64() << 29) |
  ((b12 >> 1).to_int64() << 15) |
  (b34 >> 1).to_int64()
}

///|
/// `check_pes` (`mpeg.c`).
fn mpegps_check_pes(buf : Bytes, start : Int32) -> Bool {
  let end = buf.length()
  let p3 = mpegps_u8(buf, start + 3)
  let p4 = mpegps_u8(buf, start + 4)
  let p6 = mpegps_u8(buf, start + 6)
  let pes2 = (p3 & 0xC0) == 0x80 &&
    (p4 & 0xC0) != 0x40 &&
    ((p4 & 0xC0) == 0x00 || (p4 & 0xC0) >> 2 == (p6 & 0xF0))
  let mut p = start + 3
  while p < end && buf[p].to_int() == 0xFF {
    p = p + 1
  }
  if (mpegps_u8(buf, p) & 0xC0) == 0x40 {
    p = p + 2
  }
  let b0 = mpegps_u8(buf, p)
  let pes1 = if (b0 & 0xF0) == 0x20 {
    (b0 & mpegps_u8(buf, p + 2) & mpegps_u8(buf, p + 4) & 1) != 0
  } else if (b0 & 0xF0) == 0x30 {
    (
      b0 &
      mpegps_u8(buf, p + 2) &
      mpegps_u8(buf, p + 4) &
      mpegps_u8(buf, p + 5) &
      mpegps_u8(buf, p + 7) &
      mpegps_u8(buf, p + 9) &
      1
    ) !=
    0
  } else {
    b0 == 0x0F
  }
  pes1 || pes2
}

///|
/// `check_pack_header` (`mpeg.c`).
fn mpegps_check_pack_header(buf : Bytes, start : Int32) -> Bool {
  let b1 = mpegps_u8(buf, start + 1)
  (b1 & 0xC0) == 0x40 || (b1 & 0xF0) == 0x20
}

///|
/// Return true when `buf` contains at least one valid MPEG-PS Pack Header
/// (`00 00 01 BA` followed by MPEG-1 or MPEG-2 pack bits).
fn mpegps_has_pack_header(buf : Bytes) -> Bool {
  let size = buf.length()
  let mut code : UInt32 = 0xFFFFFFFFU
  for i in 0..<size {
    code = (code << 8) + buf[i].to_int().reinterpret_as_uint()
    if code.reinterpret_as_int() == mpegps_pack_start_code &&
      mpegps_check_pack_header(buf, i) {
      return true
    }
  }
  false
}

///|
/// `mpegps_probe` (`mpeg.c`).
pub fn av_mpegps_probe(buf : Bytes) -> Int32 {
  let size = buf.length()
  let mut code : UInt32 = 0xFFFFFFFFU
  let mut sys = 0
  let mut pspack = 0
  let mut priv1 = 0
  let mut vid = 0
  let mut audio = 0
  let mut invalid = 0
  let mut score = 0
  let mut endpes = 0
  let mut i = 0
  while i < size {
    code = (code << 8) + buf[i].to_int().reinterpret_as_uint()
    if (code & 0xFFFFFF00U) == 0x100U {
      let len = (mpegps_u8(buf, i + 1) << 8) | mpegps_u8(buf, i + 2)
      let pes = endpes <= i && mpegps_check_pes(buf, i)
      let pack = mpegps_check_pack_header(buf, i)
      if len > 2147483647 - i {
        break
      }
      let c = code.reinterpret_as_int()
      if c == mpegps_system_header_start_code {
        sys = sys + 1
      } else if c == mpegps_pack_start_code && pack {
        pspack = pspack + 1
      } else if (c & 0xF0) == 0xE0 && pes {
        endpes = i + len
        vid = vid + 1
      } else if (c & 0xE0) == 0xC0 && pes {
        audio = audio + 1
        i = i + len
      } else if c == mpegps_private_stream_1 && pes {
        priv1 = priv1 + 1
        i = i + len
      } else if c == 0x1FD && pes {
        vid = vid + 1
      } else if (c & 0xF0) == 0xE0 && !pes {
        invalid = invalid + 1
      } else if (c & 0xE0) == 0xC0 && !pes {
        invalid = invalid + 1
      } else if c == mpegps_private_stream_1 && !pes {
        invalid = invalid + 1
      }
    }
    i = i + 1
  }
  if vid + audio > invalid + 1 {
    score = probe_score_extension / 2
  }
  if sys > invalid && sys * 9 <= pspack * 10 {
    return if audio > 12 || vid > 3 || pspack > 2 {
      probe_score_extension + 2
    } else {
      probe_score_extension / 2 + (if audio + vid + pspack > 1 { 1 } else { 0 })
    }
  }
  if pspack > invalid && (priv1 + vid + audio) * 10 >= pspack * 9 {
    return if pspack > 2 {
      probe_score_extension + 2
    } else {
      probe_score_extension / 2
    }
  }
  let has_vid = vid != 0
  let has_aud = audio != 0
  if has_vid != has_aud &&
    (audio > 4 || vid > 1) &&
    sys == 0 &&
    pspack == 0 &&
    size > 2048 &&
    vid + audio > invalid {
    return if audio > 12 || vid > 6 + 2 * invalid {
      probe_score_extension + 1
    } else {
      probe_score_extension / 2
    }
  }
  score
}

///|
priv struct MpegPsCtx {
  data : Bytes
  mut pos : Int32
  len : Int32
  mut header_state : Int32
  psm_es_type : FixedArray[Int32]
  mut sofdec : Int32
  mut dvd : Bool
  mut imkh_cctv : Bool
  mut raw_ac3 : Bool
}

///|
/// `find_next_start_code` (`mpeg.c`).
fn mpegps_find_next_start_code(ctx : MpegPsCtx, max_bytes : Int32) -> Int32 {
  let mut state = ctx.header_state
  let mut n = max_bytes
  let mut found = -1
  while n > 0 && ctx.pos < ctx.len {
    let v = ctx.data[ctx.pos].to_int()
    ctx.pos = ctx.pos + 1
    n = n - 1
    if state == 0x000001 {
      state = ((state << 8) | v) & 0xFFFFFF
      found = state
      break
    }
    state = ((state << 8) | v) & 0xFFFFFF
  }
  ctx.header_state = state
  found
}

///|
/// `mpegps_psm_parse` (`mpeg.c`).
fn mpegps_psm_parse(ctx : MpegPsCtx) -> Unit {
  if ctx.pos + 6 > ctx.len {
    ctx.pos = ctx.len
    return
  }
  let psm_length = mpegps_be16(ctx.data, ctx.pos)
  let ps_info_length = mpegps_be16(ctx.data, ctx.pos + 4)
  ctx.pos = ctx.pos + 6 + ps_info_length
  if ctx.pos + 2 > ctx.len {
    ctx.pos = ctx.len
    return
  }
  ctx.pos = ctx.pos + 2 // skip es_map_length; trust psm_length
  let mut es_map_length = psm_length - ps_info_length - 10
  while es_map_length >= 4 && ctx.pos + 4 <= ctx.len {
    let es_type = ctx.data[ctx.pos].to_int()
    let es_id = ctx.data[ctx.pos + 1].to_int()
    let es_info_length = mpegps_be16(ctx.data, ctx.pos + 2)
    ctx.pos = ctx.pos + 4 + es_info_length
    ctx.psm_es_type[es_id] = es_type
    es_map_length = es_map_length - (4 + es_info_length)
  }
  ctx.pos = ctx.pos + 4 // crc32
  if ctx.pos > ctx.len {
    ctx.pos = ctx.len
  }
}

///|
fn mpegps_check_dvd_nav(data : Bytes, start : Int32, len : Int32) -> Bool {
  if len == 980 && mpegps_u8(data, start) == 0 {
    let startpts = mpegps_be32(data, start + 0x0D)
    let endpts = mpegps_be32(data, start + 0x11)
    let b19 = mpegps_u8(data, start + 0x19)
    let b1a = mpegps_u8(data, start + 0x1A)
    let b1b = mpegps_u8(data, start + 0x1B)
    let hours = (b19 >> 4) * 10 + (b19 & 0x0F)
    let mins = (b1a >> 4) * 10 + (b1a & 0x0F)
    let secs = (b1b >> 4) * 10 + (b1b & 0x0F)
    hours <= 23 &&
    mins <= 59 &&
    secs <= 59 &&
    (b19 & 0x0F) < 10 &&
    (b1a & 0x0F) < 10 &&
    (b1b & 0x0F) < 10 &&
    endpts >= startpts
  } else if len == 1018 && mpegps_u8(data, start) == 1 {
    let b1d = mpegps_u8(data, start + 0x1D)
    let b1e = mpegps_u8(data, start + 0x1E)
    let b1f = mpegps_u8(data, start + 0x1F)
    let hours = (b1d >> 4) * 10 + (b1d & 0x0F)
    let mins = (b1e >> 4) * 10 + (b1e & 0x0F)
    let secs = (b1f >> 4) * 10 + (b1f & 0x0F)
    hours <= 23 &&
    mins <= 59 &&
    secs <= 59 &&
    (b1d & 0x0F) < 10 &&
    (b1e & 0x0F) < 10 &&
    (b1f & 0x0F) < 10
  } else {
    false
  }
}

///|
/// `mpegps_read_pes_header` (`mpeg.c`).
/// Returns `Some((pkt_pos, startcode, payload_len, pts, dts))` or `None` at EOF.
fn mpegps_read_pes_header(
  ctx : MpegPsCtx,
) -> (Int64, Int32, Int32, Int64, Int64)? {
  let mut last_sync = ctx.pos
  while ctx.pos < ctx.len {
    ctx.header_state = 0xFF
    let mut startcode = mpegps_find_next_start_code(ctx, mpegps_max_sync_size)
    last_sync = ctx.pos
    if startcode < 0 {
      if ctx.pos >= ctx.len {
        return None
      }
      continue
    }
    if startcode == mpegps_pack_start_code ||
      startcode == mpegps_system_header_start_code {
      continue
    }
    if startcode == mpegps_padding_stream {
      if ctx.pos + 2 > ctx.len {
        return None
      }
      let skip_len = mpegps_be16(ctx.data, ctx.pos)
      ctx.pos = ctx.pos + 2 + skip_len
      continue
    }
    if startcode == mpegps_private_stream_2 {
      if ctx.sofdec == 0 {
        if ctx.pos + 2 > ctx.len {
          return None
        }
        let ps2_len = mpegps_be16(ctx.data, ctx.pos)
        let ps2_start = ctx.pos + 2
        if ps2_start + ps2_len <= ctx.len {
          let mut found_sofdec = false
          if ps2_len >= 6 {
            for k in 0..<(ps2_len - 5) {
              if pb_match(ctx.data, ps2_start + k, "Sofdec") {
                found_sofdec = true
                break
              }
            }
          }
          if found_sofdec {
            ctx.sofdec = 1
          } else {
            ctx.sofdec = -1
            ctx.dvd = mpegps_check_dvd_nav(ctx.data, ps2_start, ps2_len)
          }
        }
        if !ctx.dvd {
          ctx.pos = ps2_start + ps2_len
          continue
        }
      } else if !ctx.dvd {
        if ctx.pos + 2 > ctx.len {
          return None
        }
        let ps2_len = mpegps_be16(ctx.data, ctx.pos)
        ctx.pos = ctx.pos + 2 + ps2_len
        continue
      }
    }
    if startcode == mpegps_program_stream_map {
      mpegps_psm_parse(ctx)
      continue
    }
    let valid_sc = (startcode >= 0x1C0 && startcode <= 0x1DF) ||
      (startcode >= 0x1E0 && startcode <= 0x1EF) ||
      startcode == mpegps_private_stream_1 ||
      startcode == mpegps_private_stream_2 ||
      startcode == 0x1FD
    if !valid_sc {
      continue
    }
    let pkt_pos = (ctx.pos - 4).to_int64()
    if ctx.pos + 2 > ctx.len {
      return None
    }
    let mut len = mpegps_be16(ctx.data, ctx.pos)
    ctx.pos = ctx.pos + 2
    let mut pts = av_nopts_value
    let mut dts = av_nopts_value
    let mut error_redo = false
    if startcode != mpegps_private_stream_2 {
      let mut c = 0
      while true {
        if len < 1 || ctx.pos >= ctx.len {
          error_redo = true
          break
        }
        c = ctx.data[ctx.pos].to_int()
        ctx.pos = ctx.pos + 1
        len = len - 1
        if c != 0xFF {
          break
        }
      }
      if error_redo {
        ctx.pos = last_sync
        continue
      }
      if (c & 0xC0) == 0x40 {
        if ctx.pos + 2 > ctx.len {
          return None
        }
        c = ctx.data[ctx.pos + 1].to_int()
        ctx.pos = ctx.pos + 2
        len = len - 2
      }
      if (c & 0xE0) == 0x20 {
        pts = mpegps_parse_pts(ctx.data, ctx.pos, c)
        dts = pts
        ctx.pos = ctx.pos + 4
        len = len - 4
        if (c & 0x10) != 0 {
          if ctx.pos >= ctx.len {
            return None
          }
          let d0 = ctx.data[ctx.pos].to_int()
          dts = mpegps_parse_pts(ctx.data, ctx.pos + 1, d0)
          ctx.pos = ctx.pos + 5
          len = len - 5
        }
      } else if (c & 0xC0) == 0x80 {
        if ctx.pos + 2 > ctx.len {
          return None
        }
        let mut flags = ctx.data[ctx.pos].to_int()
        let mut header_len = ctx.data[ctx.pos + 1].to_int()
        ctx.pos = ctx.pos + 2
        len = len - 2
        if header_len > len {
          ctx.pos = last_sync
          continue
        }
        len = len - header_len
        if (flags & 0x80) != 0 {
          if ctx.pos >= ctx.len {
            return None
          }
          let p0 = ctx.data[ctx.pos].to_int()
          pts = mpegps_parse_pts(ctx.data, ctx.pos + 1, p0)
          dts = pts
          ctx.pos = ctx.pos + 5
          header_len = header_len - 5
          if (flags & 0x40) != 0 {
            if ctx.pos >= ctx.len {
              return None
            }
            let d0 = ctx.data[ctx.pos].to_int()
            dts = mpegps_parse_pts(ctx.data, ctx.pos + 1, d0)
            ctx.pos = ctx.pos + 5
            header_len = header_len - 5
          }
        }
        if (flags & 0x3F) != 0 && header_len == 0 {
          flags = flags & 0xC0
        }
        if (flags & 0x01) != 0 {
          if ctx.pos >= ctx.len {
            return None
          }
          let mut pes_ext = ctx.data[ctx.pos].to_int()
          ctx.pos = ctx.pos + 1
          header_len = header_len - 1
          let mut skip = (pes_ext >> 4) & 0x0B
          skip = skip + (skip & 0x09)
          if (pes_ext & 0x40) != 0 || skip > header_len {
            pes_ext = 0
            skip = 0
          }
          ctx.pos = ctx.pos + skip
          header_len = header_len - skip
          if (pes_ext & 0x01) != 0 && ctx.pos < ctx.len {
            let ext2_len = ctx.data[ctx.pos].to_int()
            ctx.pos = ctx.pos + 1
            header_len = header_len - 1
            if (ext2_len & 0x7F) > 0 && ctx.pos < ctx.len {
              let id_ext = ctx.data[ctx.pos].to_int()
              if (id_ext & 0x80) == 0 {
                startcode = ((startcode & 0xFF) << 8) | id_ext
              }
              ctx.pos = ctx.pos + 1
              header_len = header_len - 1
            }
          }
        }
        if header_len < 0 {
          ctx.pos = last_sync
          continue
        }
        ctx.pos = ctx.pos + header_len
      } else if c != 0x0F {
        continue
      }
    }
    if startcode == mpegps_private_stream_1 {
      if ctx.pos >= ctx.len {
        return None
      }
      startcode = ctx.data[ctx.pos].to_int()
      ctx.pos = ctx.pos + 1
      ctx.raw_ac3 = false
      if startcode == 0x0B &&
        ctx.pos < ctx.len &&
        ctx.data[ctx.pos].to_int() == 0x77 {
        startcode = 0x80
        ctx.raw_ac3 = true
        ctx.pos = ctx.pos - 1
      } else {
        len = len - 1
      }
    }
    if len < 0 {
      ctx.pos = last_sync
      continue
    }
    return Some((pkt_pos, startcode, len, pts, dts))
  }
  None
}

///|
/// Open an in-memory MPEG-1/2 Program Stream (`.mpg`/`.mpeg`/`.vob`) and
/// demux all PES packets.
pub fn av_mpegps_open(data : Bytes) -> Result[MpegPsDemux, String] {
  if data.length() < 4 {
    return Err("mpegps: file too short")
  }
  let ctx : MpegPsCtx = {
    data,
    pos: 0,
    len: data.length(),
    header_state: 0xFF,
    psm_es_type: FixedArray::make(256, 0),
    sofdec: 0,
    dvd: false,
    imkh_cctv: false,
    raw_ac3: false,
  }
  if pb_match(data, 0, "IMKH") {
    ctx.imkh_cctv = true
    ctx.pos = if data.length() >= 6 { 6 } else { data.length() }
  } else if pb_match(data, 0, "Sofdec") {
    ctx.sofdec = 1
    ctx.pos = if data.length() >= 6 { 6 } else { data.length() }
  }

  let streams : Array[MpegPsStream] = []
  let packets : Array[MpegPsPacket] = []

  while true {
    guard mpegps_read_pes_header(ctx)
      is Some((pkt_pos, startcode, raw_len, pts, dts)) else {
      break
    }
    let mut len = raw_len
    let mut pcm_dvd = false
    if startcode >= 0x80 && startcode <= 0xCF {
      if len < 4 {
        ctx.pos = ctx.pos + len
        continue
      }
      if !ctx.raw_ac3 {
        ctx.pos = ctx.pos + 3
        len = len - 3
        if startcode >= 0xB0 && startcode <= 0xBF {
          ctx.pos = ctx.pos + 1
          len = len - 1
        } else if startcode >= 0xA0 && startcode <= 0xAF {
          pcm_dvd = (mpegps_be24(data, ctx.pos) & 0xFF) == 0x80
        }
      }
    }

    let mut sidx = -1
    for i, st in streams {
      if st.id == startcode {
        sidx = i
        break
      }
    }
    if sidx < 0 {
      let es_type = ctx.psm_es_type[startcode & 0xFF]
      let (found_type, media_type, codec, sr, ch) : (
        Bool,
        MediaType,
        String,
        Int32,
        Int32,
      ) = match es_type {
        0x01 | 0x02 => (true, Video, "mpeg2video", 0, 0)
        0x03 | 0x04 => (true, Audio, "mp3", 0, 0)
        0x0F => (true, Audio, "aac", 0, 0)
        0x10 => (true, Video, "mpeg4", 0, 0)
        0x1B => (true, Video, "h264", 0, 0)
        0x24 => (true, Video, "hevc", 0, 0)
        0x33 => (true, Video, "vvc", 0, 0)
        0x81 => (true, Audio, "ac3", 0, 0)
        0x90 => (true, Audio, "pcm_alaw", 8000, 1)
        0x91 if ctx.imkh_cctv => (true, Audio, "pcm_mulaw", 8000, 1)
        _ =>
          if startcode >= 0x1E0 && startcode <= 0x1EF {
            (true, Video, "mpeg2video", 0, 0)
          } else if startcode == mpegps_private_stream_2 {
            (true, Subtitle, "dvd_nav_packet", 0, 0)
          } else if startcode >= 0x1C0 && startcode <= 0x1DF {
            if ctx.sofdec > 0 {
              (true, Audio, "adpcm_adx", 0, 0)
            } else if ctx.imkh_cctv && startcode == 0x1C0 && len > 80 {
              (true, Audio, "pcm_alaw", 8000, 1)
            } else {
              (true, Audio, "mp2", 0, 0)
            }
          } else if startcode >= 0x80 && startcode <= 0x87 {
            (true, Audio, "ac3", 0, 0)
          } else if (startcode >= 0x88 && startcode <= 0x8F) ||
            (startcode >= 0x98 && startcode <= 0x9F) {
            (true, Audio, "dts", 0, 0)
          } else if startcode >= 0xA0 && startcode <= 0xAF {
            if pcm_dvd {
              (true, Audio, "pcm_dvd", 0, 0)
            } else {
              (true, Audio, "mlp", 0, 0)
            }
          } else if startcode >= 0xB0 && startcode <= 0xBF {
            (true, Audio, "truehd", 0, 0)
          } else if startcode >= 0xC0 && startcode <= 0xCF {
            (true, Audio, "ac3", 0, 0)
          } else if startcode >= 0x20 && startcode <= 0x3F {
            (true, Subtitle, "dvd_subtitle", 0, 0)
          } else if startcode >= 0xFD55 && startcode <= 0xFD5F {
            (true, Video, "vc1", 0, 0)
          } else {
            (false, Subtitle, "", 0, 0)
          }
      }
      if !found_type {
        ctx.pos = ctx.pos + len
        continue
      }
      sidx = streams.length()
      streams.push({
        index: sidx,
        id: startcode,
        media_type,
        codec,
        sample_rate: sr,
        channels: ch,
      })
    }

    if startcode >= 0xA0 && startcode <= 0xAF && streams[sidx].codec == "mlp" {
      if len < 6 {
        ctx.pos = ctx.pos + len
        continue
      }
      ctx.pos = ctx.pos + 6
      len = len - 6
    }

    if ctx.pos >= ctx.len {
      break
    }
    let avail = ctx.len - ctx.pos
    let take = if len < avail { len } else { avail }
    if take > 0 {
      packets.push({
        stream_index: sidx,
        pos: pkt_pos,
        payload_pos: ctx.pos.to_int64(),
        size: take,
        pts,
        dts,
      })
      ctx.pos = ctx.pos + take
    }
  }

  // Without a Program Stream Map the video type is unknown: identify H.264
  // and HEVC from the first PES payloads, as FFmpeg's stream probing does.
  for i, st in streams {
    if (st.id < 0x1E0 || st.id > 0x1EF) ||
      ctx.psm_es_type[st.id & 0xFF] != 0 {
      continue
    }
    let es : Array[Byte] = []
    for pkt in packets {
      if pkt.stream_index == st.index && es.length() < 2048 {
        for v in data[pkt.payload_pos.to_int():(pkt.payload_pos + pkt.size.to_int64()).to_int()] {
          es.push(v)
        }
      }
    }
    if es.is_empty() {
      continue
    }
    let pd = ProbeData::new(Bytes::from_array(es))
    if probe_h264(pd) > 0 {
      streams[i] = { ..st, codec: "h264" }
    } else if probe_hevc(pd) > 0 {
      streams[i] = { ..st, codec: "hevc" }
    }
  }

  if streams.is_empty() {
    return Err("mpegps: no elementary streams found")
  }
  Ok({ streams, packets, })
}

///|
fn mpegps_slice_mlp_frames(
  es : Bytes,
  truehd : Bool,
) -> (Array[(Int32, Int32, Int32)], Int32, Int32)? {
  let sync_b3 : Byte = if truehd { b'\xBA' } else { b'\xBB' }
  let mut first = -1
  for i in 0..<(es.length() - 7) {
    if es[i + 4] == b'\xF8' &&
      es[i + 5] == b'\x72' &&
      es[i + 6] == b'\x6F' &&
      es[i + 7] == sync_b3 {
      let sz = @libavcodec.mlp_access_unit_size(es[i:])
      if sz >= 8 && sz <= es.length() - i {
        first = i
        break
      }
    }
  }
  if first < 0 {
    return None
  }
  let sz0 = @libavcodec.mlp_access_unit_size(es[first:])
  let dec = @libavcodec.MlpDecoder::new(truehd)
  guard dec.decode_packet(es[first:first + sz0].to_owned()) is Ok(Some(info)) else {
    return None
  }
  let spf = info.samples.length() / info.channels
  let frames : Array[(Int32, Int32, Int32)] = []
  let mut pos = first
  while pos < es.length() {
    let sz = @libavcodec.mlp_access_unit_size(es[pos:])
    if sz < 4 || sz > es.length() - pos {
      break
    }
    frames.push((pos, sz, spf))
    pos = pos + sz
  }
  Some((frames, info.sample_rate, info.channels))
}

///|
/// Raw ranges (`start code + NAL`) of an Annex B stream.
fn mpegps_annexb_ranges(es : Bytes) -> Array[(Int32, Int32)] {
  let ranges : Array[(Int32, Int32)] = []
  let mut start = -1
  let mut i = 0
  while i + 2 < es.length() {
    if es[i] == b'\x00' && es[i + 1] == b'\x00' && es[i + 2] == b'\x01' {
      // Leading zero bytes belong to this start code, not to the previous NAL.
      let mut s = i
      while s > 0 && es[s - 1] == b'\x00' {
        s = s - 1
      }
      if start >= 0 {
        ranges.push((start, s))
      }
      start = s
      i = i + 2
    }
    i = i + 1
  }
  if start >= 0 {
    ranges.push((start, es.length()))
  }
  ranges
}

///|
/// Split an Annex B HEVC stream into `(byte offset, data, keyframe)` access
/// units, taking the grouping from `ff_hevc_split_access_units` and the
/// bytes from the raw NAL ranges.
fn mpegps_hevc_units(
  es : Bytes,
) -> Result[Array[(Int64, Bytes, Bool)], String] {
  let aus = match @libavcodec.ff_hevc_split_access_units(es, false, 0) {
    Ok(v) => v
    Err(e) => return Err("mpegps: " + e)
  }
  let ranges = mpegps_annexb_ranges(es)
  let out : Array[(Int64, Bytes, Bool)] = []
  for au in aus {
    let last = au.first_nal + au.nal_count - 1
    guard last < ranges.length() else {
      return Err("mpegps: HEVC access unit past end of stream")
    }
    let start = ranges[au.first_nal].0
    out.push((start.to_int64(), es[start:ranges[last].1].to_owned(), au.is_keyframe))
  }
  Ok(out)
}

///|
/// Split an MPEG-1/2 elementary stream into pictures, the way the mpegvideo
/// parser does: a picture runs from its sequence / group start code up to the
/// next one. An I picture (with the group header in front of it) is a
/// keyframe.
fn mpegps_m12_units(es : Bytes) -> Array[(Int64, Bytes, Bool)] {
  let out : Array[(Int64, Bytes, Bool)] = []
  let n = es.length()
  let mut start = -1
  let mut keyframe = false
  let mut have_picture = false
  for i in 0..<(n - 5) {
    if es[i].to_int() == 0 &&
      es[i + 1].to_int() == 0 &&
      es[i + 2].to_int() == 1 {
      let code = es[i + 3].to_int()
      if code == 0x00 {
        // picture_coding_type is in the second byte after the start code
        let intra = ((es[i + 5].to_int() >> 3) & 7) == 1
        if have_picture {
          out.push((start.to_int64(), es[start:i].to_owned(), keyframe))
          start = i
        } else if start < 0 {
          start = i
        }
        keyframe = intra
        have_picture = true
      } else if code == 0xB3 || code == 0xB8 {
        if have_picture {
          out.push((start.to_int64(), es[start:i].to_owned(), keyframe))
          start = i
          have_picture = false
        } else if start < 0 {
          start = i
        }
      }
    }
  }
  if start >= 0 && have_picture {
    out.push((start.to_int64(), es[start:].to_owned(), keyframe))
  }
  out
}

///|
/// Stamp access units with the timestamp of the PES packet they start in.
fn mpegps_stamp_units(
  units : Array[(Int64, Bytes, Bool)],
  pes_marks : Array[(Int32, Int64)],
  stream_index : Int32,
) -> Array[(Int64, MediaPacket)] {
  let out : Array[(Int64, MediaPacket)] = []
  let mut pi = 0
  let mut cur_pts = 0L
  for unit in units {
    let (pos, bytes, keyframe) = unit
    while pi + 1 < pes_marks.length() && pes_marks[pi + 1].0.to_int64() <= pos {
      pi = pi + 1
    }
    let ts = pes_marks[pi].1
    if ts != av_nopts_value {
      cur_pts = ts
    }
    out.push((pos, { stream_index, data: bytes, pts: cur_pts, keyframe }))
  }
  out
}

///|
/// Build playback `MediaFile` for an MPEG-PS container: audio elementary
/// streams carried in PES packets (`mp1`/`mp2`/`mp3`/`ac3`/`eac3`/`dts`/
/// `aac`/`mlp`/`truehd`) are re-framed to single access units with 90 kHz
/// timestamps, while `pcm_dvd` / G.711 keep their PES packets directly. H.264
/// and HEVC are reassembled and split into access units.
fn mpegps_playback_open(
  data : Bytes,
  format_name : String,
) -> MediaFile raise MediaError {
  let demux = match av_mpegps_open(data) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  let streams : Array[StreamInfo] = []
  let framed : Map[Int32, Array[MediaPacket]] = Map([])
  // Video access units (byte offset in the elementary stream + packet), the
  // PES byte marks they are stamped from and the next unit to emit per stream.
  let framed_video : Map[Int32, Array[(Int64, MediaPacket)]] = Map([])
  let video_marks : Map[Int32, Array[(Int32, Int64)]] = Map([])
  // Per video stream: the PES packet being visited and the next unit to emit.
  let video_cursor : Map[Int32, Int32] = Map([])
  let video_unit : Map[Int32, Int32] = Map([])

  for st in demux.streams {
    if st.media_type != MediaType::Audio {
      let mut extradata : Bytes? = None
      if st.media_type == MediaType::Video &&
        (st.codec == "h264" ||
        st.codec == "hevc" ||
        st.codec == "mpeg1video" ||
        st.codec == "mpeg2video") {
        // The Program Stream packetises video at pack boundaries, not per
        // picture, and carries no avcC/hvcc: reassemble the elementary stream,
        // split it into access units (as FFmpeg's full-stream parser does)
        // and, for H.264, hand the first PES (an IDR with the parameter set
        // NALs in front) to the decoder as Annex B extradata, the path MPEG-TS
        // takes.
        let es_bytes : Array[Byte] = []
        let pes_marks : Array[(Int32, Int64)] = []
        for pkt in demux.packets {
          if pkt.stream_index == st.index && pkt.size > 0 {
            let payload = match demux.packet_data(data, pkt) {
              Ok(b) => b
              Err(e) => raise DemuxError(e)
            }
            if extradata is None && st.codec != "mpeg1video" &&
              st.codec != "mpeg2video" {
              extradata = Some(payload)
            }
            let ts = if pkt.pts != av_nopts_value { pkt.pts } else { pkt.dts }
            pes_marks.push((es_bytes.length(), ts))
            for b in payload {
              es_bytes.push(b)
            }
          }
        }
        if !es_bytes.is_empty() {
          let es = Bytes::from_array(es_bytes)
          let units : Array[(Int64, Bytes, Bool)] = match st.codec {
            "mpeg1video" | "mpeg2video" => mpegps_m12_units(es)
            "h264" =>
              match @libavcodec.ff_h264_split_access_units(es) {
                Ok(list) => list.map(au => (au.pos, au.data, au.is_keyframe))
                Err(e) => raise DemuxError("mpegps: " + e)
              }
            _ =>
              match mpegps_hevc_units(es) {
                Ok(list) => list
                Err(e) => raise DemuxError(e)
              }
          }
          let stamped = mpegps_stamp_units(units, pes_marks, st.index)
          if !stamped.is_empty() {
            framed_video[st.index] = stamped
            video_marks[st.index] = pes_marks
            video_cursor[st.index] = 0
            video_unit[st.index] = 0
          }
        }
      }
      streams.push({
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: 0,
        channels: 0,
        width: 0,
        height: 0,
        extradata,
      })
      continue
    }
    if st.codec == "pcm_dvd" {
      let mut sr = 48000
      let mut ch = 2
      for pkt in demux.packets {
        if pkt.stream_index == st.index && pkt.size >= 3 {
          let payload = match demux.packet_data(data, pkt) {
            Ok(b) => b
            Err(e) => raise DemuxError(e)
          }
          if @libavcodec.parse_pcm_dvd_header(payload) is Ok(hdr) {
            sr = hdr.sample_rate
            ch = hdr.channels
            break
          }
        }
      }
      streams.push({
        index: st.index,
        media_type: Audio,
        codec_id: "pcm_dvd",
        sample_rate: sr,
        channels: ch,
        width: 0,
        height: 0,
        extradata: None,
      })
      continue
    }
    if st.codec == "pcm_alaw" || st.codec == "pcm_mulaw" {
      streams.push({
        index: st.index,
        media_type: Audio,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: 0,
        height: 0,
        extradata: None,
      })
      continue
    }

    // Assemble elementary stream bytes and PES timestamp boundaries.
    let es_bytes : Array[Byte] = []
    let pes_marks : Array[(Int32, Int64)] = []
    for pkt in demux.packets {
      if pkt.stream_index == st.index && pkt.size > 0 {
        let ts = if pkt.pts != av_nopts_value { pkt.pts } else { pkt.dts }
        pes_marks.push((es_bytes.length(), ts))
        let start = pkt.payload_pos.to_int()
        let end = start + pkt.size
        if end <= data.length() {
          for i in start..<end {
            es_bytes.push(data[i])
          }
        }
      }
    }
    if es_bytes.is_empty() {
      streams.push({
        index: st.index,
        media_type: Audio,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: 0,
        height: 0,
        extradata: None,
      })
      framed[st.index] = []
      continue
    }
    let es = Bytes::from_array(es_bytes)
    let mut codec_id = st.codec
    let mut sr = st.sample_rate
    let mut ch = st.channels
    let mut extra : Bytes? = None
    // Each entry: (start_byte, byte_len, samples)
    let units : Array[(Int32, Int32, Int32)] = []
    match st.codec {
      "mp1" | "mp2" | "mp3" =>
        match mpa_open(es, for_transport=true) {
          Ok(t) => {
            codec_id = t.codec
            sr = t.sample_rate
            ch = t.channels
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "ac3" | "eac3" =>
        match ac3_open(es, fixed_format=true) {
          Ok(t) => {
            codec_id = t.codec
            sr = t.sample_rate
            ch = t.channels
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "dts" =>
        match av_dts_open(es) {
          Ok(t) => {
            sr = t.sample_rate
            ch = t.channels
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "aac" =>
        match adts_open(es, for_playback=true) {
          Ok(t) => {
            if !t.frames.is_empty() {
              let (asc, mult, c) = playback_adts_config(es, t.frames[0])
              extra = Some(asc)
              sr = t.sample_rate * mult
              ch = c
            }
            for f in t.frames {
              units.push((f.pos.to_int(), f.size, f.duration))
            }
          }
          Err(e) => raise DemuxError("mpegps: " + e)
        }
      "mlp" | "truehd" =>
        match mpegps_slice_mlp_frames(es, st.codec == "truehd") {
          Some((u, r, c)) => {
            sr = r
            ch = c
            for item in u {
              units.push(item)
            }
          }
          None => raise DemuxError("mpegps: no valid MLP/TrueHD sync found")
        }
      _ => ()
    }

    let out : Array[MediaPacket] = []
    let mut pi = 0
    let mut last_pi = -1
    let mut cur_pts = 0L
    for u in units {
      let (start, sz, samples) = u
      while pi + 1 < pes_marks.length() && pes_marks[pi + 1].0 <= start {
        pi = pi + 1
      }
      if pi != last_pi {
        let ts = pes_marks[pi].1
        if ts != av_nopts_value {
          cur_pts = ts
        }
        last_pi = pi
      }
      out.push({
        stream_index: st.index,
        data: es[start:start + sz].to_owned(),
        pts: cur_pts,
        keyframe: true,
      })
      if sr > 0 && samples > 0 {
        cur_pts = cur_pts +
          @libavutil.av_rescale_q(
            samples.to_int64(),
            @libavutil.av_make_q(1, sr),
            @libavutil.av_make_q(1, 90000),
          )
      }
    }
    streams.push({
      index: st.index,
      media_type: Audio,
      codec_id,
      sample_rate: sr,
      channels: ch,
      width: 0,
      height: 0,
      extradata: extra,
    })
    framed[st.index] = out
  }

  let merged : Array[MediaPacket] = []
  let emitted : Map[Int32, Bool] = Map([])
  for pkt in demux.packets {
    if framed_video.get(pkt.stream_index) is Some(list) {
      // Emit the access units that start inside this PES packet.
      let s = pkt.stream_index
      let marks = video_marks.get(s).unwrap()
      let pes = video_cursor.get(s).unwrap()
      let unit = video_unit.get(s).unwrap()
      // The last PES of a stream takes every remaining unit.
      let limit = if pes + 1 < marks.length() {
        marks[pes + 1].0.to_int64()
      } else {
        -0x7fffffffffffffffL
      }
      video_cursor[s] = pes + 1
      let mut next = unit
      while next < list.length() &&
        (limit == -0x7fffffffffffffffL || list[next].0 < limit) {
        merged.push(list[next].1)
        next = next + 1
      }
      video_unit[s] = next
      continue
    }
    match framed.get(pkt.stream_index) {
      Some(list) =>
        if !(emitted.get(pkt.stream_index) is Some(true)) {
          for fp in list {
            merged.push(fp)
          }
          emitted[pkt.stream_index] = true
        }
      None => {
        let payload = match demux.packet_data(data, pkt) {
          Ok(b) => b
          Err(e) => raise DemuxError(e)
        }
        let ts = if pkt.pts != av_nopts_value { pkt.pts } else { pkt.dts }
        merged.push({
          stream_index: pkt.stream_index,
          data: payload,
          pts: ts,
          keyframe: true,
        })
      }
    }
  }
  { format_name, streams, source: MpegPs(demux, merged), cursor: [0], }
}
