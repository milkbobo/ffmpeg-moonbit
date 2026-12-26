// Moved to the restricted format_decode package on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/lxfdec.c`:
/// Leitch / Harris VR native stream (LXF) broadcast container demuxer.
/// Copyright (c) 2010 Tomas Härdin
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub(all) struct LxfPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  keyframe : Bool
}

///|
pub(all) struct LxfDemux {
  video_codec : String
  video_tag : UInt32
  audio_codec : String
  sample_rate : Int32
  channels : Int32
  bits_per_coded_sample : Int32
  duration : Int64
  video_tb_num : Int32
  video_tb_den : Int32
  packets : Array[LxfPacket]
}

///|
fn lxf_le16(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn lxf_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn lxf_popcount32(x : UInt32) -> Int32 {
  let mut v = x
  let mut cnt = 0
  while v != 0U {
    cnt += (v & 1U).reinterpret_as_int()
    v = v >> 1
  }
  cnt
}

///|
fn lxf_match_ident(data : Bytes, off : Int32) -> Bool {
  if off < 0 || off + 8 > data.length() {
    return false
  }
  data[off] == b'L' &&
  data[off + 1] == b'E' &&
  data[off + 2] == b'I' &&
  data[off + 3] == b'T' &&
  data[off + 4] == b'C' &&
  data[off + 5] == b'H' &&
  data[off + 6] == b'\x00' &&
  data[off + 7] == b'\x00'
}

///|
fn lxf_find_sync(data : Bytes, start : Int32) -> Int32? {
  let limit = data.length() - 8
  let mut pos = start
  while pos <= limit {
    if lxf_match_ident(data, pos) {
      return Some(pos)
    }
    pos += 1
  }
  None
}

///|
fn lxf_video_codec(tag : UInt32) -> String {
  match tag {
    0U => "mjpeg"
    1U => "mpeg1video"
    2U | 3U | 9U => "mpeg2video"
    4U | 5U | 6U => "dvvideo"
    7U | 8U => "rawvideo"
    _ => ""
  }
}

///|
/// Probe an LXF broadcast container (`lxfdec.c: lxf_probe`).
pub fn av_lxf_probe(data : Bytes) -> Int32 {
  if lxf_match_ident(data, 0) {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux an LXF container (`lxfdec.c`).
pub fn av_lxf_open(
  data : Bytes,
  strict_video? : Bool = false,
) -> Result[LxfDemux, String] {
  let n = data.length()
  let first_sync = match lxf_find_sync(data, 0) {
    Some(p) => p
    None => return Err("lxf: missing LEITCH sync header")
  }
  if first_sync + 16 > n {
    return Err("lxf: truncated file header")
  }
  let hdr_ver = lxf_le32(data, first_sync + 8)
  let hdr_size_u = lxf_le32(data, first_sync + 12)
  let min_hdr : UInt32 = if hdr_ver != 0U { 72U } else { 60U }
  if hdr_size_u < min_hdr || hdr_size_u > 256U || (hdr_size_u & 3U) != 0U {
    return Err("lxf: invalid header size")
  }
  let hdr_size = hdr_size_u.reinterpret_as_int()
  if first_sync + hdr_size > n {
    return Err("lxf: truncated packet header")
  }
  let pkt_type = lxf_le32(data, first_sync + 16)
  if pkt_type <= 1U {
    return Err("lxf: expected metadata header packet")
  }
  let p_off = first_sync + 20 + (if hdr_ver != 0U { 20 } else { 12 })
  if p_off + 12 > first_sync + hdr_size {
    return Err("lxf: truncated metadata header fields")
  }
  let tmp = lxf_le32(data, p_off)
  let header_data_len = lxf_le32(data, p_off + 4).reinterpret_as_int()
  let extended_size = if tmp == 1U {
    lxf_le32(data, p_off + 8).reinterpret_as_int()
  } else {
    0
  }
  if header_data_len != 120 {
    return Err("lxf: expected 120-byte header data")
  }
  let hdata_off = first_sync + hdr_size
  if hdata_off + 120 > n {
    return Err("lxf: truncated 120-byte header data")
  }
  let duration = lxf_le32(data, hdata_off + 32)
    .to_uint64()
    .reinterpret_as_int64()
  let video_params = lxf_le32(data, hdata_off + 40)
  let _ = lxf_le16(data, hdata_off + 56)
  let disk_params = lxf_le32(data, hdata_off + 116)
  let video_tag = video_params & 0xfU
  let video_codec = lxf_video_codec(video_tag)
  let channels = 1 << (((disk_params >> 4) & 3U).reinterpret_as_int() + 1)

  let mut pos = hdata_off + 120 + extended_size
  if pos < 0 || pos > n {
    return Err("lxf: extended header out of bounds")
  }

  let mut audio_codec = ""
  let mut bits_per_coded_sample = 0
  let mut video_tb_num = 1
  let mut video_tb_den = 25
  let mut frame_number : Int64 = 0L
  let mut audio_pts : Int64 = 0L
  let packets : Array[LxfPacket] = []

  while pos < n {
    let sync = match lxf_find_sync(data, pos) {
      Some(p) => p
      None => break
    }
    if sync + 16 > n {
      if strict_video {
        return Err("lxf: truncated packet header")
      }
      break
    }
    let ver = lxf_le32(data, sync + 8)
    let hsize_u = lxf_le32(data, sync + 12)
    let min_h : UInt32 = if ver != 0U { 72U } else { 60U }
    if hsize_u < min_h || hsize_u > 256U || (hsize_u & 3U) != 0U {
      return Err("lxf: invalid packet header size")
    }
    let hsize = hsize_u.reinterpret_as_int()
    if sync + hsize > n {
      if strict_video {
        return Err("lxf: truncated packet header")
      }
      break
    }
    let ptype = lxf_le32(data, sync + 16)
    let mut p = sync + 20 + (if ver != 0U { 20 } else { 12 })
    let mut payload_pos = sync + hsize
    if ptype == 0U {
      if p + 24 > sync + hsize {
        return Err("lxf: truncated video packet header")
      }
      let video_format = lxf_le32(data, p)
      let pay_len = lxf_le32(data, p + 4).reinterpret_as_int()
      let vbi_skip = lxf_le32(data, p + 12).to_uint64() +
        lxf_le32(data, p + 20).to_uint64()
      if pay_len < 0 || vbi_skip > 0x7fffffffUL {
        return Err("lxf: invalid video packet size")
      }
      let payload_end = payload_pos.to_int64() + vbi_skip.to_int64() +
        pay_len.to_int64()
      if payload_end > n.to_int64() {
        if strict_video {
          return Err("lxf: truncated video packet")
        }
        break
      }
      payload_pos += vbi_skip.to_int()
      let keyframe = ((video_format >> 22) & 3U) < 2U
      let payload = data[payload_pos:payload_end.to_int()].to_owned()
      packets.push({
        stream_index: 0,
        data: payload,
        pts: frame_number,
        keyframe,
      })
      frame_number += 1L
      pos = payload_pos + pay_len
    } else if ptype == 1U {
      if ver == 0U {
        p += 8
      }
      if p + 12 > sync + hsize {
        return Err("lxf: truncated audio packet header")
      }
      let audio_format = lxf_le32(data, p)
      let ch_mask = lxf_le32(data, p + 4)
      let track_size = lxf_le32(data, p + 8).reinterpret_as_int()
      let bps = ((audio_format >> 6) & 0x3fU).reinterpret_as_int()
      if bps != (audio_format & 0x3fU).reinterpret_as_int() {
        return Err("lxf: not tightly packed PCM")
      }
      let codec = match bps {
        16 => "pcm_s16le_planar"
        20 => "pcm_lxf"
        24 => "pcm_s24le_planar"
        32 => "pcm_s32le_planar"
        _ => return Err("lxf: unsupported PCM bit depth")
      }
      if track_size < 0 {
        return Err("lxf: negative audio track size")
      }
      let active_ch = lxf_popcount32(ch_mask)
      let pay_len64 = active_ch.to_int64() * track_size.to_int64()
      if pay_len64 < 0L || pay_len64 > 0x7fffffffL {
        return Err("lxf: invalid audio payload size")
      }
      let pay_len = pay_len64.to_int()
      if payload_pos + pay_len > n {
        break
      }
      audio_codec = codec
      bits_per_coded_sample = bps
      let samples = track_size.to_int64() * 8L / bps.to_int64()
      if samples == 48000L * 5005L / 30000L {
        video_tb_num = 1001
        video_tb_den = 30000
      } else {
        video_tb_num = 1
        video_tb_den = 25
      }
      let payload = Bytes::makei(pay_len, i => data[payload_pos + i])
      packets.push({
        stream_index: 1,
        data: payload,
        pts: audio_pts,
        keyframe: true,
      })
      audio_pts += samples
      pos = payload_pos + pay_len
    } else {
      let skip_len = if p + 8 <= sync + hsize {
        lxf_le32(data, p + 4).reinterpret_as_int()
      } else {
        0
      }
      if skip_len < 0 || payload_pos + skip_len > n {
        break
      }
      pos = payload_pos + skip_len
    }
  }

  Ok({
    video_codec,
    video_tag,
    audio_codec,
    sample_rate: 48000,
    channels,
    bits_per_coded_sample,
    duration,
    video_tb_num,
    video_tb_den,
    packets,
  })
}
