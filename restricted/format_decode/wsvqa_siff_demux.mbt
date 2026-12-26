// Westwood VQA / SIFF demuxers, moved from libavformat on 2026-12-09.
// Westwood ADPCM and the containers are patent-free (FORMAT_DISTRIBUTION
// chapter 1.2/1.3).
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// MoonBit port of FFmpeg 9.0.3 classic game multimedia/audio demuxers:
/// - `libavformat/westwood_vqa.c` (Westwood Studios VQA: `SND0`/`SND1`/`SND2` + `VQFR`)
/// - `libavformat/siff.c`         (Beam Software SIFF: `SOUN` & `VBV1`, `pcm_u8`)
/// Copyright (c) 2007 Konstantin Shishkov
/// Copyright (c) 2003 Mike Melanson <melanson@pcisys.net>
/// Copyright (c) 2021 Pekka Väänänen <pekka.vaananen@iki.fi>
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

// ---------------------------------------------------------------------------
// Shared byte helpers
// ---------------------------------------------------------------------------

///|
fn ws_le16(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() | (data[off + 1].to_uint() << 8)
}

///|
fn ws_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn ws_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn ws_match4(
  data : Bytes,
  off : Int32,
  a : Byte,
  b : Byte,
  c : Byte,
  d : Byte,
) -> Bool {
  off >= 0 &&
  off + 4 <= data.length() &&
  data[off] == a &&
  data[off + 1] == b &&
  data[off + 2] == c &&
  data[off + 3] == d
}

// ---------------------------------------------------------------------------
// Westwood Studios VQA (`westwood_vqa.c`)
// ---------------------------------------------------------------------------

///|
pub struct WsVqaStream {
  index : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
  width : Int32
  height : Int32
  extradata : Bytes
}

///|
pub struct WsVqaPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  duration : Int64
}

///|
pub struct WsVqaDemux {
  version : Int32
  fps : Int32
  frames : Int32
  streams : Array[WsVqaStream]
  packets : Array[WsVqaPacket]
}

///|
/// Probe a Westwood Studios VQA container (`westwood_vqa.c: wsvqa_probe`).
pub fn av_wsvqa_probe(data : Bytes) -> Int32 {
  if data.length() < 12 {
    return 0
  }
  if ws_match4(data, 0, b'F', b'O', b'R', b'M') &&
    ws_match4(data, 8, b'W', b'V', b'Q', b'A') {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Westwood Studios VQA container (`westwood_vqa.c`).
pub fn av_wsvqa_open(data : Bytes) -> Result[WsVqaDemux, String] {
  let n = data.length()
  if n < 62 || av_wsvqa_probe(data) == 0 {
    return Err("wsvqa: invalid FORM/WVQA header")
  }
  let hdr_off = 20
  let vqa_hdr = Bytes::makei(0x2a, i => data[hdr_off + i])
  let version = ws_le16(vqa_hdr, 0).reinterpret_as_int()
  let frames = ws_le16(vqa_hdr, 4).reinterpret_as_int()
  let width = ws_le16(vqa_hdr, 6).reinterpret_as_int()
  let height = ws_le16(vqa_hdr, 8).reinterpret_as_int()
  let fps = vqa_hdr[12].to_int()
  if fps < 1 || fps > 30 {
    return Err("wsvqa: invalid fps")
  }
  let mut sample_rate = ws_le16(vqa_hdr, 24).reinterpret_as_int()
  let mut channels = vqa_hdr[26].to_int()
  let mut bps = vqa_hdr[27].to_int()

  let streams : Array[WsVqaStream] = [
    {
      index: 0,
      media_type: Video,
      codec: "ws_vqa",
      sample_rate: 0,
      channels: 0,
      width,
      height,
      extradata: vqa_hdr,
    },
  ]

  // Skip pre-FINF chunks until FINF has been skipped
  let mut pos = hdr_off + 0x2a
  let mut found_finf = false
  while pos + 8 <= n {
    let tag_is_finf = ws_match4(data, pos, b'F', b'I', b'N', b'F')
    let csize = ws_be32(data, pos + 4).reinterpret_as_int()
    pos += 8
    if csize < 0 || pos + csize > n {
      return Err("wsvqa: truncated header chunk")
    }
    pos += csize
    if tag_is_finf {
      found_finf = true
      break
    }
  }
  if !found_finf {
    return Err("wsvqa: missing FINF chunk")
  }

  let mut audio_idx = -1
  let mut v_pts = 0L
  let mut a_pts = 0L
  let mut vqfl_pos = -1
  let mut vqfl_size = 0
  let packets : Array[WsVqaPacket] = []

  while pos + 8 <= n {
    let is_vqfl = ws_match4(data, pos, b'V', b'Q', b'F', b'L')
    let is_vqfr = ws_match4(data, pos, b'V', b'Q', b'F', b'R')
    let is_snd0 = ws_match4(data, pos, b'S', b'N', b'D', b'0')
    let is_snd1 = ws_match4(data, pos, b'S', b'N', b'D', b'1')
    let is_snd2 = ws_match4(data, pos, b'S', b'N', b'D', b'2')
    let csize = ws_be32(data, pos + 4).reinterpret_as_int()
    pos += 8
    if csize < 0 || pos + csize > n {
      break
    }
    let skip_byte = csize & 1

    if is_vqfl {
      vqfl_pos = pos
      vqfl_size = csize
      pos += csize + skip_byte
      continue
    }

    if is_snd0 || is_snd1 || is_snd2 {
      if audio_idx < 0 {
        if sample_rate == 0 {
          sample_rate = 22050
        }
        if channels == 0 {
          channels = 1
        }
        if bps == 0 {
          bps = 8
        }
        let (acodec, extradata) = if is_snd0 {
          (if bps == 16 { "pcm_s16le" } else { "pcm_u8" }, b"")
        } else if is_snd1 {
          ("ws_snd1", b"")
        } else {
          let ed = Bytes::from_array([
            (version & 0xff).to_byte(),
            ((version >> 8) & 0xff).to_byte(),
          ])
          ("adpcm_ima_ws", ed)
        }
        audio_idx = streams.length()
        streams.push({
          index: audio_idx,
          media_type: Audio,
          codec: acodec,
          sample_rate,
          channels,
          width: 0,
          height: 0,
          extradata,
        })
      }
      let payload = Bytes::makei(csize, i => data[pos + i])
      let dur = if is_snd1 && csize >= 2 {
        (ws_le16(payload, 0).reinterpret_as_int() / channels).to_int64()
      } else if is_snd2 {
        csize.to_int64() * 2L / channels.to_int64()
      } else {
        let bytes_per_sample = if bps == 16 { 2 } else { 1 }
        (csize / (channels * bytes_per_sample)).to_int64()
      }
      packets.push({
        stream_index: audio_idx,
        data: payload,
        pts: a_pts,
        duration: dur,
      })
      a_pts += dur
      pos += csize + skip_byte
    } else if is_vqfr {
      let payload = if vqfl_pos >= 0 && vqfl_size > 0 {
        let pad_vqfl = if (vqfl_size & 1) == 1 {
          vqfl_size + 1
        } else {
          vqfl_size
        }
        let combined : Array[Byte] = Array(capacity=csize + pad_vqfl)
        for i = 0; i < csize; i = i + 1 {
          combined.push(data[pos + i])
        }
        for i = 0; i < pad_vqfl && vqfl_pos + i < n; i = i + 1 {
          combined.push(data[vqfl_pos + i])
        }
        vqfl_pos = -1
        vqfl_size = 0
        Bytes::from_array(combined)
      } else {
        Bytes::makei(csize, i => data[pos + i])
      }
      packets.push({ stream_index: 0, data: payload, pts: v_pts, duration: 1L, })
      v_pts += 1L
      pos += csize + skip_byte
    } else {
      pos += csize + skip_byte
    }
  }

  Ok({ version, fps, frames, streams, packets, })
}

// ---------------------------------------------------------------------------
// Beam Software SIFF (`siff.c`)
// ---------------------------------------------------------------------------

///|
pub struct SiffStream {
  index : Int32
  media_type : MediaType
  codec : String
  sample_rate : Int32
  channels : Int32
  width : Int32
  height : Int32
}

///|
pub struct SiffPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  keyframe : Bool
}

///|
pub struct SiffDemux {
  is_sound_only : Bool
  streams : Array[SiffStream]
  packets : Array[SiffPacket]
}

///|
/// Probe a Beam Software SIFF container (`siff.c: siff_probe`).
pub fn av_siff_probe(data : Bytes) -> Int32 {
  if data.length() < 12 {
    return 0
  }
  if ws_match4(data, 0, b'S', b'I', b'F', b'F') &&
    (
      ws_match4(data, 8, b'S', b'O', b'U', b'N') ||
      ws_match4(data, 8, b'V', b'B', b'V', b'1')
    ) {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Beam Software SIFF container (`siff.c`).
pub fn av_siff_open(data : Bytes) -> Result[SiffDemux, String] {
  let n = data.length()
  if n < 28 || av_siff_probe(data) == 0 {
    return Err("siff: invalid SIFF header")
  }
  let is_soun = ws_match4(data, 8, b'S', b'O', b'U', b'N')
  let streams : Array[SiffStream] = []
  let packets : Array[SiffPacket] = []

  if is_soun {
    if !ws_match4(data, 12, b'S', b'H', b'D', b'R') || ws_be32(data, 16) != 8U {
      return Err("siff: invalid SHDR chunk")
    }
    let rate = ws_le16(data, 24).reinterpret_as_int()
    let bits = ws_le16(data, 26).reinterpret_as_int()
    if rate <= 0 || bits < 8 {
      return Err("siff: invalid audio parameters")
    }
    let block_align = rate * (bits >> 3)
    if !ws_match4(data, 28, b'B', b'O', b'D', b'Y') || n < 36 {
      return Err("siff: missing BODY chunk")
    }
    streams.push({
      index: 0,
      media_type: Audio,
      codec: "pcm_u8",
      sample_rate: rate,
      channels: 1,
      width: 0,
      height: 0,
    })
    let mut pos = 36
    let mut pts = 0L
    while pos < n {
      let avail = n - pos
      let sz = if avail < block_align { avail } else { block_align }
      packets.push({
        stream_index: 0,
        data: Bytes::makei(sz, i => data[pos + i]),
        pts,
        keyframe: true,
      })
      pts += sz.to_int64()
      pos += sz
    }
    Ok({ is_sound_only: true, streams, packets, })
  } else {
    // VBV1 video + optional audio
    if n < 60 ||
      !ws_match4(data, 12, b'V', b'B', b'H', b'D') ||
      ws_be32(data, 16) != 32U ||
      ws_le16(data, 20) != 1U {
      return Err("siff: invalid VBHD chunk")
    }
    let width = ws_le16(data, 22).reinterpret_as_int()
    let height = ws_le16(data, 24).reinterpret_as_int()
    let frames = ws_le16(data, 30).reinterpret_as_int()
    let rate = ws_le16(data, 34).reinterpret_as_int()
    if frames <= 0 {
      return Err("siff: zero frames in VBV1")
    }
    if !ws_match4(data, 52, b'B', b'O', b'D', b'Y') {
      return Err("siff: missing BODY chunk")
    }
    streams.push({
      index: 0,
      media_type: Video,
      codec: "vb",
      sample_rate: 0,
      channels: 0,
      width,
      height,
    })
    let has_audio = rate > 0
    if has_audio {
      streams.push({
        index: 1,
        media_type: Audio,
        codec: "pcm_u8",
        sample_rate: rate,
        channels: 1,
        width: 0,
        height: 0,
      })
    }

    let mut pos = 60
    let mut a_pts = 0L
    for f = 0; f < frames; f = f + 1 {
      if pos + 6 > n {
        return Err("siff: truncated VBV1 frame header")
      }
      let raw_pktsize = ws_le32(data, pos).reinterpret_as_int()
      if raw_pktsize < 4 {
        return Err("siff: invalid VBV1 packet size")
      }
      let pktsize = raw_pktsize - 4
      let flags = ws_le16(data, pos + 4).reinterpret_as_int()
      pos += 6
      let gmcsize = if (flags & 0x01) != 0 { 4 } else { 0 }
      if pos + gmcsize > n {
        return Err("siff: truncated GMC field")
      }
      let gmc_off = pos
      pos += gmcsize
      let mut sndsize = 0
      if (flags & 0x04) != 0 {
        if !has_audio || pos + 4 > n {
          return Err("siff: invalid audio flag in VBV1")
        }
        sndsize = ws_le32(data, pos).reinterpret_as_int()
        pos += 4
        if sndsize < 4 || pos + sndsize - 4 > n {
          return Err("siff: truncated VBV1 audio payload")
        }
        let alen = sndsize - 4
        packets.push({
          stream_index: 1,
          data: Bytes::makei(alen, i => data[pos + i]),
          pts: a_pts,
          keyframe: true,
        })
        a_pts += alen.to_int64()
        pos += alen
      }
      if pktsize < 2 + sndsize + gmcsize {
        return Err("siff: invalid VBV1 video size")
      }
      let vsize = pktsize - sndsize - gmcsize - 2
      if pos + vsize > n {
        return Err("siff: truncated VBV1 video payload")
      }
      let vbuf : Array[Byte] = Array(capacity=2 + gmcsize + vsize)
      vbuf.push((flags & 0xff).to_byte())
      vbuf.push(((flags >> 8) & 0xff).to_byte())
      for i = 0; i < gmcsize; i = i + 1 {
        vbuf.push(data[gmc_off + i])
      }
      for i = 0; i < vsize; i = i + 1 {
        vbuf.push(data[pos + i])
      }
      packets.push({
        stream_index: 0,
        data: Bytes::from_array(vbuf),
        pts: f.to_int64(),
        keyframe: f == 0,
      })
      pos += vsize
    }

    Ok({ is_sound_only: false, streams, packets, })
  }
}
