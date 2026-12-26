///|
/// MoonBit port of FFmpeg 9.0.3 multimedia/audio container demuxers:
/// - `libavformat/nuv.c`   (MythTV / NuppelVideo: `pcm_s16le` & `mp3`)
/// - `libavformat/mvdec.c` (Silicon Graphics Movie v2/v3: `pcm_s16be` & `pcm_s8`)
/// Copyright (c) 2012 Peter Ross
/// Copyright (c) 2006 Reimar Doeffinger
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

// ---------------------------------------------------------------------------
// Shared byte helpers
// ---------------------------------------------------------------------------

///|
fn nm_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn nm_be16(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 8) | data[off + 1].to_uint()
}

///|
fn nm_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn nm_match(data : Bytes, off : Int32, s : String) -> Bool {
  let n = s.length()
  if off < 0 || off + n > data.length() {
    return false
  }
  for i = 0; i < n; i = i + 1 {
    if data[off + i].to_int() != s[i].to_int() {
      return false
    }
  }
  true
}

///|
fn nm_cstr(data : Bytes, off : Int32, max_len : Int32) -> String {
  let chars : Array[Char] = []
  let mut i = 0
  while i < max_len && off + i < data.length() {
    let b = data[off + i].to_int()
    if b == 0 {
      break
    }
    chars.push(b.unsafe_to_char())
    i += 1
  }
  String::from_array(chars)
}

///|
fn nm_parse_int(s : String) -> Int32 {
  let mut i = 0
  let n = s.length()
  while i < n && (s[i] == ' ' || s[i] == '\t') {
    i += 1
  }
  let mut neg = false
  if i < n && s[i] == '-' {
    neg = true
    i += 1
  }
  let mut acc = 0
  while i < n {
    let c = s[i].to_int()
    if c < '0'.to_int() || c > '9'.to_int() {
      break
    }
    acc = acc * 10 + (c - '0'.to_int())
    i += 1
  }
  if neg {
    -acc
  } else {
    acc
  }
}

// ---------------------------------------------------------------------------
// MythTV / NuppelVideo (`nuv.c`)
// ---------------------------------------------------------------------------

///|
pub struct NuvStream {
  index : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
  width : Int32
  height : Int32
}

///|
pub struct NuvPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  keyframe : Bool
}

///|
pub struct NuvDemux {
  is_mythtv : Bool
  streams : Array[NuvStream]
  packets : Array[NuvPacket]
}

///|
/// Probe a NuppelVideo / MythTVVideo container (`nuv.c: nuv_probe`).
pub fn av_nuv_probe(data : Bytes) -> Int32 {
  if data.length() < 12 {
    return 0
  }
  if (nm_match(data, 0, "NuppelVideo") && data[11] == b'\x00') ||
    (nm_match(data, 0, "MythTVVideo") && data[11] == b'\x00') {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a NuppelVideo / MythTVVideo container (`nuv.c`).
pub fn av_nuv_open(data : Bytes) -> Result[NuvDemux, String] {
  let n = data.length()
  if n < 72 || av_nuv_probe(data) == 0 {
    return Err("nuv: invalid NuppelVideo/MythTVVideo header")
  }
  let is_mythtv = nm_match(data, 0, "MythTVVideo")
  let width = nm_le32(data, 20).reinterpret_as_int()
  let height = nm_le32(data, 24).reinterpret_as_int()
  let v_packs = nm_le32(data, 56).reinterpret_as_int()
  let a_packs = nm_le32(data, 60).reinterpret_as_int()

  let streams : Array[NuvStream] = []
  let mut v_id = -1
  let mut a_id = -1
  if v_packs != 0 {
    v_id = streams.length()
    streams.push({
      index: v_id,
      media_type: Video,
      codec: "nuv",
      sample_rate: 0,
      channels: 0,
      width,
      height,
    })
  }
  if a_packs != 0 {
    a_id = streams.length()
    streams.push({
      index: a_id,
      media_type: Audio,
      codec: "pcm_s16le",
      sample_rate: 44100,
      channels: 2,
      width: 0,
      height: 0,
    })
  }

  let mut pos = 72
  let mut audio_codec = "pcm_s16le"
  let mut audio_sr = 44100
  let mut audio_ch = 2
  let mut video_codec = "nuv"

  // Parse leading codec data ('D' / 'X') when present (matching nuv.c:get_codec_data)
  if v_id >= 0 || is_mythtv {
    while pos + 12 <= n {
      let ft = data[pos]
      let sub = data[pos + 1]
      let sz = (nm_le32(data, pos + 8) & 0xffffffU).reinterpret_as_int()
      if ft == b'D' {
        pos += 12
        if pos + sz > n {
          return Err("nuv: truncated extradata frame")
        }
        pos += sz
        if v_id >= 0 && sub == b'R' && !is_mythtv {
          break
        }
      } else if ft == b'X' {
        pos += 12
        if sz == 128 * 4 {
          if pos + sz > n {
            return Err("nuv: truncated MythTV extended header")
          }
          let vtag = nm_le32(data, pos + 4)
          let atag = nm_le32(data, pos + 8)
          let asr = nm_le32(data, pos + 12).reinterpret_as_int()
          let abits = nm_le32(data, pos + 16).reinterpret_as_int()
          let ach = nm_le32(data, pos + 20).reinterpret_as_int()
          if v_id >= 0 {
            // 'RJPG' -> nuv
            video_codec = if vtag == 0x47504a52U { "nuv" } else { "mpeg4" }
          }
          if a_id >= 0 {
            if asr <= 0 || ach <= 0 {
              return Err("nuv: invalid extended audio parameters")
            }
            audio_sr = asr
            audio_ch = ach
            // 'LAME' = 0x454d414c, 'RAWA' = 0x41574152, WAV tags 0x55/0x01
            audio_codec = if atag == 0x454d414cU || atag == 0x55U {
              "mp3"
            } else if atag == 0x41574152U || atag == 0x01U {
              match abits {
                8 => "pcm_u8"
                24 => "pcm_s24le"
                32 => "pcm_s32le"
                _ => "pcm_s16le"
              }
            } else {
              "pcm_s16le"
            }
          }
          pos += sz
          break
        } else {
          if pos + sz > n {
            break
          }
          pos += sz
        }
      } else if ft == b'R' {
        pos += 12
      } else if ft == b'V' || ft == b'A' {
        // Reached media packets without 'X'/'D'
        break
      } else {
        pos += 12 + sz
      }
    }
  }

  if v_id >= 0 {
    streams[v_id] = { ..streams[v_id], codec: video_codec, }
  }
  if a_id >= 0 {
    streams[a_id] = {
      ..streams[a_id],
      codec: audio_codec,
      sample_rate: audio_sr,
      channels: audio_ch,
    }
  }

  let rtjpg_video = v_id >= 0 && video_codec == "nuv"
  let packets : Array[NuvPacket] = []
  let raw_mp3_bytes : Array[Byte] = []

  while pos + 12 <= n {
    let ft = data[pos]
    let pts = nm_le32(data, pos + 4).to_uint64().reinterpret_as_int64()
    let sz = (nm_le32(data, pos + 8) & 0xffffffU).reinterpret_as_int()
    let hdr_pos = pos
    pos += 12
    if ft == b'R' {
      continue
    }
    if sz < 0 || pos + sz > n {
      break
    }
    if ft == b'A' {
      if a_id >= 0 {
        if audio_codec == "mp3" {
          for i = 0; i < sz; i = i + 1 {
            raw_mp3_bytes.push(data[pos + i])
          }
        } else {
          packets.push({
            stream_index: a_id,
            data: Bytes::makei(sz, i => data[pos + i]),
            pts,
            keyframe: true,
          })
        }
      }
      pos += sz
    } else if ft == b'V' || (ft == b'D' && rtjpg_video) {
      if v_id >= 0 {
        let copy_hdr = if rtjpg_video { 12 } else { 0 }
        let start = if copy_hdr > 0 { hdr_pos } else { pos }
        packets.push({
          stream_index: v_id,
          data: Bytes::makei(copy_hdr + sz, i => data[start + i]),
          pts,
          keyframe: data[hdr_pos + 2] == b'\x00',
        })
      }
      pos += sz
    } else {
      pos += sz
    }
  }

  if a_id >= 0 && audio_codec == "mp3" && !raw_mp3_bytes.is_empty() {
    let mp3_blob = Bytes::from_array(raw_mp3_bytes)
    match av_mp3_open(mp3_blob) {
      Ok(track) =>
        for f in track.frames {
          let s = f.pos.to_int()
          packets.push({
            stream_index: a_id,
            data: Bytes::makei(f.size, i => mp3_blob[s + i]),
            pts: f.pts,
            keyframe: true,
          })
        }
      Err(_) =>
        packets.push({
          stream_index: a_id,
          data: mp3_blob,
          pts: 0L,
          keyframe: true,
        })
    }
  }

  Ok({ is_mythtv, streams, packets, })
}

// ---------------------------------------------------------------------------
// Silicon Graphics Movie (`mvdec.c`)
// ---------------------------------------------------------------------------

///|
pub struct MvStream {
  index : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
  width : Int32
  height : Int32
  nb_frames : Int32
}

///|
pub struct MvPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
}

///|
pub struct MvDemux {
  version : Int32
  streams : Array[MvStream]
  metadata : Array[(String, String)]
  packets : Array[MvPacket]
}

///|
/// Probe a Silicon Graphics Movie container (`mvdec.c: mv_probe`).
pub fn av_mv_probe(data : Bytes) -> Int32 {
  if data.length() < 6 {
    return 0
  }
  if nm_match(data, 0, "MOVI") && nm_be16(data, 4) < 3U {
    probe_score_max
  } else {
    0
  }
}

///|
fn mv_read_var_table(
  data : Bytes,
  start_pos : Int32,
) -> Result[(Array[(String, String)], Int32), String] {
  let n = data.length()
  if start_pos + 12 > n {
    return Err("mv: truncated variable table header")
  }
  let count = nm_be32(data, start_pos + 4).reinterpret_as_int()
  if count < 0 || count > 256 {
    return Err("mv: invalid variable table count")
  }
  let mut pos = start_pos + 12
  let vars : Array[(String, String)] = []
  for _i = 0; _i < count; _i = _i + 1 {
    if pos + 20 > n {
      return Err("mv: truncated variable entry")
    }
    let name = nm_cstr(data, pos, 16)
    let size = nm_be32(data, pos + 16).reinterpret_as_int()
    pos += 20
    if size < 0 || pos + size > n {
      return Err("mv: invalid variable size")
    }
    let val = nm_cstr(data, pos, size)
    pos += size
    vars.push((name, val))
  }
  Ok((vars, pos))
}

///|
/// Open and demux a Silicon Graphics Movie container v2 or v3 (`mvdec.c`).
pub fn av_mv_open(data : Bytes) -> Result[MvDemux, String] {
  let n = data.length()
  if n < 12 || av_mv_probe(data) == 0 {
    return Err("mv: invalid MOVI header")
  }
  let version = nm_be16(data, 4).reinterpret_as_int()
  let streams : Array[MvStream] = []
  let metadata : Array[(String, String)] = []
  let packets : Array[MvPacket] = []

  if version == 2 {
    // v2 fixed header: 4+2+10+8+2+2+4+4+4+4+12+24+0x80+0x100+0x80 = 0x250 bytes
    if n < 0x250 {
      return Err("mv: truncated v2 header")
    }
    let sound_flag = nm_be16(data, 24).reinterpret_as_int()
    let has_audio = if sound_flag == 1 {
      true
    } else if sound_flag == 2 {
      false
    } else {
      return Err("mv: invalid v2 sound flag")
    }
    let nb_frames = nm_be32(data, 28).reinterpret_as_int()
    let vcomp = nm_be32(data, 32).reinterpret_as_int()
    let width = nm_be32(data, 36).reinterpret_as_int()
    let height = nm_be32(data, 40).reinterpret_as_int()
    let vcodec = match vcomp {
      1 => "mvc1"
      2 => "rawvideo"
      _ => "unknown"
    }

    let mut ast_idx = -1
    let mut bytes_per_sample = 0
    let mut ach = 0
    if has_audio {
      let sr = nm_be32(data, 56).reinterpret_as_int()
      bytes_per_sample = nm_be32(data, 60).reinterpret_as_int()
      let afmt = nm_be32(data, 64).reinterpret_as_int()
      ach = nm_be32(data, 68).reinterpret_as_int()
      if sr <= 0 || bytes_per_sample <= 0 || ach <= 0 {
        return Err("mv: invalid v2 audio parameters")
      }
      let acodec = if afmt == 401 {
        match bytes_per_sample {
          1 => "pcm_s8"
          2 => "pcm_s16be"
          _ => "unknown"
        }
      } else {
        "unknown"
      }
      ast_idx = streams.length()
      streams.push({
        index: ast_idx,
        media_type: Audio,
        codec: acodec,
        sample_rate: sr,
        channels: ach,
        width: 0,
        height: 0,
        nb_frames,
      })
    }
    let vst_idx = streams.length()
    streams.push({
      index: vst_idx,
      media_type: Video,
      codec: vcodec,
      sample_rate: 0,
      channels: 0,
      width,
      height,
      nb_frames,
    })

    let title = nm_cstr(data, 80, 0x80)
    if title != "" {
      metadata.push(("title", title))
    }
    let comment = nm_cstr(data, 0x80 + 80, 0x100)
    if comment != "" {
      metadata.push(("comment", comment))
    }

    let mut pos = 0x250
    let mut ats = 0L
    for i = 0; i < nb_frames; i = i + 1 {
      if pos + 20 > n {
        return Err("mv: truncated v2 frame index")
      }
      let fpos = nm_be32(data, pos).reinterpret_as_int()
      let asize = nm_be32(data, pos + 4).reinterpret_as_int()
      let vsize = nm_be32(data, pos + 8).reinterpret_as_int()
      pos += 20
      if ast_idx >= 0 && asize > 0 {
        if fpos < 0 || fpos + asize > n {
          return Err("mv: v2 audio packet out of bounds")
        }
        packets.push({
          stream_index: ast_idx,
          data: Bytes::makei(asize, j => data[fpos + j]),
          pts: ats,
        })
        ats += (asize / (ach * bytes_per_sample)).to_int64()
      }
      if vsize > 0 {
        let voff = fpos + asize
        if voff < 0 || voff + vsize > n {
          return Err("mv: v2 video packet out of bounds")
        }
        packets.push({
          stream_index: vst_idx,
          data: Bytes::makei(vsize, j => data[voff + j]),
          pts: i.to_int64(),
        })
      }
    }
    Ok({ version: 2, streams, metadata, packets, })
  } else if version == 0 && nm_be16(data, 6) == 3U {
    let mut pos = 12
    let (gvars, next_pos) = match mv_read_var_table(data, pos) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    pos = next_pos
    let mut nb_v = 0
    let mut nb_a = 0
    for kv in gvars {
      if kv.0 == "__NUM_I_TRACKS" {
        nb_v = nm_parse_int(kv.1)
      } else if kv.0 == "__NUM_A_TRACKS" {
        nb_a = nm_parse_int(kv.1)
      } else if kv.0 == "COMMENT" || kv.0 == "TITLE" {
        metadata.push(kv)
      }
    }
    if nb_a < 0 || nb_v < 0 || (nb_a == 0 && nb_v == 0) || nb_a > 1 || nb_v > 1 {
      return Err("mv: invalid v3 stream counts")
    }

    let mut ast_idx = -1
    let mut a_frames = 0
    let mut a_ch = 0
    if nb_a == 1 {
      let (avars, p2) = match mv_read_var_table(data, pos) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      pos = p2
      let mut sr = 0
      let mut bpc = 0
      let mut acomp = 0
      let mut afmt = 0
      for kv in avars {
        if kv.0 == "__DIR_COUNT" {
          a_frames = nm_parse_int(kv.1)
        } else if kv.0 == "AUDIO_FORMAT" {
          afmt = nm_parse_int(kv.1)
        } else if kv.0 == "COMPRESSION" {
          acomp = nm_parse_int(kv.1)
        } else if kv.0 == "NUM_CHANNELS" {
          a_ch = nm_parse_int(kv.1)
        } else if kv.0 == "SAMPLE_RATE" {
          sr = nm_parse_int(kv.1)
        } else if kv.0 == "SAMPLE_WIDTH" {
          bpc = nm_parse_int(kv.1) * 8
        } else if kv.0 == "DEFAULT_VOL" {
          metadata.push(kv)
        }
      }
      if a_ch <= 0 || sr <= 0 || bpc > 16 {
        return Err("mv: invalid v3 audio parameters")
      }
      let acodec = if acomp == 100 && afmt == 401 && bpc == 16 {
        "pcm_s16be"
      } else {
        "unknown"
      }
      ast_idx = streams.length()
      streams.push({
        index: ast_idx,
        media_type: Audio,
        codec: acodec,
        sample_rate: sr,
        channels: a_ch,
        width: 0,
        height: 0,
        nb_frames: a_frames,
      })
    }

    let mut vst_idx = -1
    let mut v_frames = 0
    if nb_v == 1 {
      let (vvars, p3) = match mv_read_var_table(data, pos) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      pos = p3
      let mut w = 0
      let mut h = 0
      let mut vcodec = "unknown"
      for kv in vvars {
        if kv.0 == "__DIR_COUNT" {
          v_frames = nm_parse_int(kv.1)
        } else if kv.0 == "WIDTH" {
          w = nm_parse_int(kv.1)
        } else if kv.0 == "HEIGHT" {
          h = nm_parse_int(kv.1)
        } else if kv.0 == "COMPRESSION" {
          vcodec = match kv.1 {
            "1" => "mvc1"
            "2" => "rawvideo"
            "3" => "sgirle"
            "10" => "mjpeg"
            "MVC2" => "mvc2"
            _ => "unknown"
          }
        }
      }
      vst_idx = streams.length()
      streams.push({
        index: vst_idx,
        media_type: Video,
        codec: vcodec,
        sample_rate: 0,
        channels: 0,
        width: w,
        height: h,
        nb_frames: v_frames,
      })
    }

    if ast_idx >= 0 {
      let mut ts = 0L
      for _i = 0; _i < a_frames; _i = _i + 1 {
        if pos + 16 > n {
          break
        }
        let fpos = nm_be32(data, pos).reinterpret_as_int()
        let fsz = nm_be32(data, pos + 4).reinterpret_as_int()
        pos += 16
        if fpos >= 0 && fsz > 0 && fpos + fsz <= n {
          packets.push({
            stream_index: ast_idx,
            data: Bytes::makei(fsz, j => data[fpos + j]),
            pts: ts,
          })
          ts += (fsz / (a_ch * 2)).to_int64()
        }
      }
    }
    if vst_idx >= 0 {
      for i = 0; i < v_frames; i = i + 1 {
        if pos + 16 > n {
          break
        }
        let fpos = nm_be32(data, pos).reinterpret_as_int()
        let fsz = nm_be32(data, pos + 4).reinterpret_as_int()
        pos += 16
        if fpos >= 0 && fsz > 0 && fpos + fsz <= n {
          packets.push({
            stream_index: vst_idx,
            data: Bytes::makei(fsz, j => data[fpos + j]),
            pts: i.to_int64(),
          })
        }
      }
    }

    Ok({ version: 3, streams, metadata, packets, })
  } else {
    Err("mv: unsupported version")
  }
}
