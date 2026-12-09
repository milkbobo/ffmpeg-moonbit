// HLS and MP4-to-TS video packetization moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavcodec/bsf/h264_mp4toannexb.c and hevc_mp4toannexb.c.
// Copyright (c) 2007 Benoit Fouet <benoit.fouet@free.fr>.
// Copyright (c) 2015 Anton Khirnov.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
fn hls_annexb_nal(
  out : Array[Byte],
  data : Bytes,
  start : Int32,
  len : Int32,
  zero_byte~ : Bool = false,
) -> Unit {
  if zero_byte {
    out.push(b'\x00')
  }
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x01')
  for i in 0..<len {
    out.push(data[start + i])
  }
}

///|
/// SPS/PPS records from an avcC, converted to Annex B.
fn hls_avcc_params(avcc : Bytes, zero_byte~ : Bool = false) -> Result[Bytes, String] {
  if avcc.length() < 7 {
    return Err("hls: invalid avcC")
  }
  let out : Array[Byte] = []
  let mut p = 6
  let num_sps = avcc[5].to_int() & 0x1F
  for _ in 0..<num_sps {
    if p + 2 > avcc.length() {
      return Err("hls: truncated avcC SPS length")
    }
    let len = (avcc[p].to_int() << 8) | avcc[p + 1].to_int()
    p += 2
    if len <= 0 || p + len > avcc.length() {
      return Err("hls: truncated avcC SPS")
    }
    hls_annexb_nal(out, avcc, p, len, zero_byte~)
    p += len
  }
  if p >= avcc.length() {
    return Err("hls: missing avcC PPS count")
  }
  let num_pps = avcc[p].to_int()
  p += 1
  for _ in 0..<num_pps {
    if p + 2 > avcc.length() {
      return Err("hls: truncated avcC PPS length")
    }
    let len = (avcc[p].to_int() << 8) | avcc[p + 1].to_int()
    p += 2
    if len <= 0 || p + len > avcc.length() {
      return Err("hls: truncated avcC PPS")
    }
    hls_annexb_nal(out, avcc, p, len, zero_byte~)
    p += len
  }
  Ok(Bytes::from_array(out))
}

///|
/// Convert one length-prefixed H.264 access unit to Annex B and prepend the
/// parameter sets so every TS segment is independently decodable.
pub fn hls_h264_annexb(avcc : Bytes, sample : Bytes) -> Result[Bytes, String] {
  let params = match hls_avcc_params(avcc) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out = params.to_array()
  let nalu_len = (avcc[4].to_int() & 3) + 1
  let mut p = 0
  while p < sample.length() {
    if p + nalu_len > sample.length() {
      return Err("hls: truncated H.264 NAL length")
    }
    let mut len = 0
    for k in 0..<nalu_len {
      len = (len << 8) | sample[p + k].to_int()
    }
    p += nalu_len
    if len <= 0 || p + len > sample.length() {
      return Err("hls: invalid H.264 NAL length")
    }
    hls_annexb_nal(out, sample, p, len)
    p += len
  }
  Ok(Bytes::from_array(out))
}

///|
/// Parameter-set NALs from an hvcC, converted to Annex B.
fn hls_hvcc_params(hvcc : Bytes, zero_byte~ : Bool = false) -> Result[Bytes, String] {
  if hvcc.length() < 23 {
    return Err("hls: invalid hvcC")
  }
  let out : Array[Byte] = []
  let mut has_vps = false
  let mut has_sps = false
  let mut has_pps = false
  let mut p = 23
  let arrays = hvcc[22].to_int()
  for _ in 0..<arrays {
    if p + 3 > hvcc.length() {
      return Err("hls: truncated hvcC array header")
    }
    let nal_type = hvcc[p].to_int() & 0x3F
    let count = (hvcc[p + 1].to_int() << 8) | hvcc[p + 2].to_int()
    p += 3
    for _ in 0..<count {
      if p + 2 > hvcc.length() {
        return Err("hls: truncated hvcC NAL length")
      }
      let len = (hvcc[p].to_int() << 8) | hvcc[p + 1].to_int()
      p += 2
      if len <= 0 || p + len > hvcc.length() {
        return Err("hls: invalid hvcC NAL length")
      }
      if nal_type >= 32 {
        hls_annexb_nal(out, hvcc, p, len, zero_byte~)
        if nal_type == 32 {
          has_vps = true
        }
        if nal_type == 33 {
          has_sps = true
        }
        if nal_type == 34 {
          has_pps = true
        }
      }
      p += len
    }
  }
  if !has_vps || !has_sps || !has_pps {
    return Err("hls: hvcC is missing VPS/SPS/PPS")
  }
  Ok(Bytes::from_array(out))
}

///|
/// Convert one length-prefixed HEVC access unit to Annex B and prepend the
/// parameter sets so every TS segment is independently decodable.
pub fn hls_hevc_annexb(hvcc : Bytes, sample : Bytes) -> Result[Bytes, String] {
  let params = match hls_hvcc_params(hvcc) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let out = params.to_array()
  let nalu_len = (hvcc[21].to_int() & 3) + 1
  let mut p = 0
  while p < sample.length() {
    if p + nalu_len > sample.length() {
      return Err("hls: truncated HEVC NAL length")
    }
    let mut len = 0
    for k in 0..<nalu_len {
      len = (len << 8) | sample[p + k].to_int()
    }
    p += nalu_len
    if len <= 0 || p + len > sample.length() {
      return Err("hls: invalid HEVC NAL length")
    }
    let nal_type = (sample[p].to_int() >> 1) & 0x3F
    if nal_type < 32 {
      hls_annexb_nal(out, sample, p, len)
    }
    p += len
  }
  Ok(Bytes::from_array(out))
}

///|
pub struct Mp4TsVideoConfig {
  hevc : Bool
  length_size : Int32
  parameter_sets : Bytes
}

///|
/// Prepare H.264 or HEVC packetization from the MP4 decoder configuration.
pub fn mp4_ts_video_config(codec : String, extradata : Bytes?) -> Result[Mp4TsVideoConfig, String] {
  let hevc = match codec {
    "h264" => false
    "hevc" => true
    _ => return Err("remux: MP4 to MPEG-TS requires H.264 or HEVC video")
  }
  guard extradata is Some(extra) &&
    extra.length() > 0 &&
    extra[0] == b'\x01' else {
    return Err("remux: MP4 video has no valid avcC or hvcC")
  }
  let parameter_sets = match
    (if hevc {
      hls_hvcc_params(extra, zero_byte=true)
    } else {
      hls_avcc_params(extra, zero_byte=true)
    }) {
    Ok(sets) => sets
    Err(error) => return Err(error)
  }
  let length_size = (extra[if hevc { 21 } else { 4 }].to_int() & 3) + 1
  Ok({ hevc, length_size, parameter_sets, })
}

///|
pub fn Mp4TsVideoConfig::annexb(
  self : Mp4TsVideoConfig,
  data : Bytes,
  random_access : Bool,
) -> Result[Bytes, String] {
  let nals : Array[(Int32, Int32)] = []
  let mut aud : (Int32, Int32)? = None
  let mut parameter_mask = 0
  let mut before_vcl = true
  let mut offset = 0
  while offset < data.length() {
    guard self.length_size <= data.length() - offset else {
      return Err("remux: truncated MP4 video NAL length")
    }
    let mut length = 0U
    for i in 0..<self.length_size {
      length = (length << 8) | data[offset + i].to_uint()
    }
    offset += self.length_size
    let header_size = if self.hevc { 2U } else { 1U }
    guard length >= header_size &&
      length <= (data.length() - offset).reinterpret_as_uint() else {
      return Err("remux: invalid MP4 video NAL length")
    }
    let size = length.reinterpret_as_int()
    let header = data[offset].to_int()
    let kind = if self.hevc { (header >> 1) & 63 } else { header & 31 }
    let aud_kind = if self.hevc { 35 } else { 9 }
    if kind == aud_kind && aud is None {
      aud = Some((offset, size))
    } else {
      nals.push((offset, size))
    }
    if before_vcl {
      if self.hevc {
        if kind >= 32 && kind <= 34 {
          parameter_mask = parameter_mask | (1 << (kind - 32))
        }
        before_vcl = kind >= 32
      } else {
        if kind == 7 || kind == 8 {
          parameter_mask = parameter_mask | (1 << (kind - 7))
        }
        before_vcl = kind < 1 || kind > 5
      }
    }
    offset += size
  }
  guard !nals.is_empty() else { return Err("remux: empty video access unit") }
  // Annex B access units start with an AUD. Keep any in-band parameter sets
  // and SEI, and fill in configuration at random-access points if necessary.
  let out : Array[Byte] = []
  match aud {
    Some((start, size)) =>
      hls_annexb_nal(out, data, start, size, zero_byte=true)
    None =>
      if self.hevc {
        hls_annexb_nal(out, b"\x46\x01\x50", 0, 3, zero_byte=true)
      } else {
        hls_annexb_nal(out, b"\x09\xf0", 0, 2, zero_byte=true)
      }
  }
  if random_access && parameter_mask != (if self.hevc { 7 } else { 3 }) {
    out.append(self.parameter_sets.to_array()[:])
  }
  for nal in nals {
    let (start, size) = nal
    hls_annexb_nal(out, data, start, size, zero_byte=true)
  }
  Ok(Bytes::from_array(out))
}
