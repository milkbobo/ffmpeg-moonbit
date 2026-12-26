// Moved to the restricted format_decode package on 2026-12-08.
///|
/// Audio container demuxers for Ensoniq Paris Audio File (EPAF),
/// Portable Voice Format (PVF), and MIDI Sample Dump Standard (SDS),
/// ported from FFmpeg 9.0.3 `libavformat/epafdec.c`, `pvfdec.c`, and `sdsdec.c`.
/// Copyright (c) 2012 Paul B Mahol
/// Copyright (c) 2017 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One decoded PCM packet from an SDS stream (`pcm_u32le`).
pub(all) struct SdsPacket {
  data : Bytes
  pos : Int64
  pts : Int64
  duration : Int32
}

///|
/// Parsed MIDI Sample Dump Standard (`.sds`) container.
pub(all) struct SdsDemux {
  bit_depth : Int32
  sample_rate : Int32
  channels : Int32
  duration : Int64
  packets : Array[SdsPacket]
}

// ---------------------------------------------------------------------------
// Ensoniq Paris Audio File (epafdec.c)
// ---------------------------------------------------------------------------

///|
/// Probe an Ensoniq Paris Audio File (`epafdec.c: epaf_probe`).
pub fn av_epaf_probe(buf : Bytes) -> Int32 {
  if buf.length() < 24 {
    return 0
  }
  let is_le = pb_match(buf, 0, "fap ") && pb_le32(buf, 8) == 1U
  let is_be = pb_match(buf, 0, " paf") && pb_le32(buf, 8) == 0U
  if (is_le || is_be) &&
    pb_le32(buf, 4) == 0U &&
    pb_le32(buf, 12) != 0U &&
    pb_le32(buf, 20) != 0U {
    probe_score_max / 4 * 3
  } else {
    0
  }
}

///|
/// Open and index an Ensoniq Paris Audio File (`.paf`/`.fap`).
pub fn av_epaf_open(data : Bytes) -> Result[RawAudioTrack, String] {
  if data.length() < 2048 || av_epaf_probe(data) == 0 {
    return Err("epaf: invalid or truncated header")
  }
  if pb_le32(data, 4) != 0U {
    return Err("epaf: unsupported version")
  }
  let le = pb_le32(data, 8)
  if le != 0U && le != 1U {
    return Err("epaf: invalid endianness flag")
  }
  let (sample_rate, codec_code, channels) = if le == 1U {
    (
      pb_le32(data, 12).reinterpret_as_int(),
      pb_le32(data, 16).reinterpret_as_int(),
      pb_le32(data, 20).reinterpret_as_int(),
    )
  } else {
    (
      pb_be32(data, 12).reinterpret_as_int(),
      pb_be32(data, 16).reinterpret_as_int(),
      pb_be32(data, 20).reinterpret_as_int(),
    )
  }
  if channels <= 0 || channels > 512 || sample_rate <= 0 {
    return Err("epaf: invalid sample rate or channel count")
  }
  let (codec, width) = match codec_code {
    0 => (if le == 1U { "pcm_s16le" } else { "pcm_s16be" }, 2)
    2 => ("pcm_s8", 1)
    _ => return Err("epaf: unsupported PCM format")
  }
  Ok(raw_pcm_track(data.length(), 2048, codec, sample_rate, channels, width))
}

// ---------------------------------------------------------------------------
// Portable Voice Format (pvfdec.c)
// ---------------------------------------------------------------------------

///|
/// Probe a Portable Voice Format container (`pvfdec.c: pvf_probe`).
pub fn av_pvf_probe(buf : Bytes) -> Int32 {
  if buf.length() >= 5 && pb_match(buf, 0, "PVF1\n") {
    probe_score_max
  } else {
    0
  }
}

///|
fn pvf_parse_uint(line : Bytes, pos : Int32, end : Int32) -> (Int32, Int32)? {
  let mut p = pos
  while p < end && (line[p] == b' ' || line[p] == b'\t') {
    p += 1
  }
  if p >= end || line[p] < b'0' || line[p] > b'9' {
    return None
  }
  let mut val = 0L
  while p < end && line[p] >= b'0' && line[p] <= b'9' {
    val = val * 10L + (line[p].to_int() - 48).to_int64()
    if val > 0x7fffffffL {
      return None
    }
    p += 1
  }
  Some((val.to_int(), p))
}

///|
/// Open and index a Portable Voice Format (`.pvf`) container.
pub fn av_pvf_open(data : Bytes) -> Result[RawAudioTrack, String] {
  if data.length() < 6 || av_pvf_probe(data) == 0 {
    return Err("pvf: invalid or truncated header")
  }
  // Read second line up to '\n' (max 31 bytes like ff_get_line(..., 32)).
  let mut nl = 5
  let limit = data.length().min(5 + 31)
  while nl < limit && data[nl] != b'\n' {
    nl += 1
  }
  if nl >= data.length() || data[nl] != b'\n' {
    return Err("pvf: missing parameter line terminator")
  }
  let line_end = if nl > 5 && data[nl - 1] == b'\r' { nl - 1 } else { nl }
  let (channels, p1) = match pvf_parse_uint(data, 5, line_end) {
    Some(v) => v
    None => return Err("pvf: invalid channel count")
  }
  let (sample_rate, p2) = match pvf_parse_uint(data, p1, line_end) {
    Some(v) => v
    None => return Err("pvf: invalid sample rate")
  }
  let (bps, _) = match pvf_parse_uint(data, p2, line_end) {
    Some(v) => v
    None => return Err("pvf: invalid bit depth")
  }
  if channels <= 0 || channels > 512 || sample_rate <= 0 {
    return Err("pvf: invalid audio parameters")
  }
  let (codec, width) = match bps {
    8 => ("pcm_s8", 1)
    16 => ("pcm_s16be", 2)
    32 => ("pcm_s32be", 4)
    _ => return Err("pvf: unsupported bit depth")
  }
  let data_start = nl + 1
  Ok(
    raw_pcm_track(
      data.length(),
      data_start,
      codec,
      sample_rate,
      channels,
      width,
    ),
  )
}

// ---------------------------------------------------------------------------
// MIDI Sample Dump Standard (sdsdec.c)
// ---------------------------------------------------------------------------

///|
/// Probe a MIDI Sample Dump Standard file (`sdsdec.c: sds_probe`).
pub fn av_sds_probe(buf : Bytes) -> Int32 {
  if buf.length() >= 21 &&
    pb_be32(buf, 0) == 0xF07E0001U &&
    buf[20] == b'\xF7' &&
    buf[6].to_int() >= 8 &&
    buf[6].to_int() <= 28 {
    probe_score_extension
  } else {
    0
  }
}

///|
fn sds_push_u32le(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xffU).to_byte())
  out.push(((v >> 8) & 0xffU).to_byte())
  out.push(((v >> 16) & 0xffU).to_byte())
  out.push(((v >> 24) & 0xffU).to_byte())
}

///|
/// Open and demux a MIDI Sample Dump Standard (`.sds`) file into `pcm_u32le`
/// packets, matching FFmpeg 9.0.3 `sdsdec.c`.
pub fn av_sds_open(data : Bytes) -> Result[SdsDemux, String] {
  let len = data.length()
  if len < 21 || pb_be32(data, 0) != 0xF07E0001U || data[20] != b'\xF7' {
    return Err("sds: invalid or truncated header")
  }
  let bit_depth = data[6].to_int()
  if bit_depth < 8 || bit_depth > 28 {
    return Err("sds: bit depth out of range (8..28)")
  }
  let raw_period = pb_u8(data, 7) |
    (pb_u8(data, 8) << 8) |
    (pb_u8(data, 9) << 16)
  let sample_period = (raw_period & 0x7FU) |
    ((raw_period & 0x7F00U) >> 1) |
    ((raw_period & 0x7F0000U) >> 2)
  let sample_rate = if sample_period != 0U {
    (1000000000U / sample_period).reinterpret_as_int()
  } else {
    16000
  }
  let samples_per_block = if bit_depth < 14 {
    60
  } else if bit_depth < 21 {
    40
  } else {
    30
  }

  let packets : Array[SdsPacket] = []
  let mut pos = 21
  let mut pts = 0L
  while pos < len {
    if pos + 127 > len {
      return Err("sds: truncated data packet")
    }
    if pb_be16(data, pos) != 0xF07EU || data[pos + 126] != b'\xF7' {
      return Err("sds: invalid data packet framing")
    }
    let src = pos + 5
    let pcm : Array[Byte] = Array(capacity=samples_per_block * 4)
    if bit_depth < 14 {
      for i = 0; i < 120; i = i + 2 {
        let s = (data[src + i].to_uint() << 25) +
          (data[src + i + 1].to_uint() << 18)
        sds_push_u32le(pcm, s)
      }
    } else if bit_depth < 21 {
      for i = 0; i < 120; i = i + 3 {
        let s = (data[src + i].to_uint() << 25) |
          (data[src + i + 1].to_uint() << 18) |
          (data[src + i + 2].to_uint() << 11)
        sds_push_u32le(pcm, s)
      }
    } else {
      for i = 0; i < 120; i = i + 4 {
        let s = (data[src + i].to_uint() << 25) |
          (data[src + i + 1].to_uint() << 18) |
          (data[src + i + 2].to_uint() << 11) |
          (data[src + i + 3].to_uint() << 4)
        sds_push_u32le(pcm, s)
      }
    }
    packets.push({
      data: Bytes::from_array(pcm),
      pos: pos.to_int64(),
      pts,
      duration: samples_per_block,
    })
    pts += samples_per_block.to_int64()
    pos += 127
  }

  Ok({ bit_depth, sample_rate, channels: 1, duration: pts, packets, })
}
