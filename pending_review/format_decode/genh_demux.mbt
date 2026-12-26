// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/genh.c`:
/// GENeric Header (GENH) multi-codec game audio container demuxer.
/// Copyright (c) 2015 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct GenhPacket {
  data : Bytes
  pts : Int64
}

///|
pub struct GenhDemux {
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  bits_per_coded_sample : Int32
  duration : Int64
  extradata : Bytes
  packets : Array[GenhPacket]
}

///|
fn genh_le32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
/// Probe a GENH container (`genh.c: genh_probe`).
pub fn av_genh_probe(data : Bytes) -> Int32 {
  if data.length() < 8 {
    return 0
  }
  if data[0] != b'G' || data[1] != b'E' || data[2] != b'N' || data[3] != b'H' {
    return 0
  }
  let channels = genh_le32(data, 4)
  if channels == 0U || channels > 0xffffU {
    return 0
  }
  probe_score_max / 3 * 2
}

///|
/// Open and demux a GENH container (`genh.c`).
pub fn av_genh_open(data : Bytes) -> Result[GenhDemux, String] {
  let n = data.length()
  if n < 0x40 {
    return Err("genh: truncated header")
  }
  if data[0] != b'G' || data[1] != b'E' || data[2] != b'N' || data[3] != b'H' {
    return Err("genh: invalid magic")
  }
  let channels_u = genh_le32(data, 4)
  if channels_u == 0U || channels_u > 0xffffU {
    return Err("genh: invalid channel count")
  }
  let channels = channels_u.reinterpret_as_int()
  let align_u = genh_le32(data, 8)
  if align_u > (0x7fffffff / channels).reinterpret_as_uint() {
    return Err("genh: invalid interleave size")
  }
  let interleave_size = align_u.reinterpret_as_int()
  let mut block_align = interleave_size * channels
  let sr_u = genh_le32(data, 12)
  if sr_u > 0x7fffffffU {
    return Err("genh: invalid sample rate")
  }
  let sample_rate = sr_u.reinterpret_as_int()
  // offset 16: loop_start (skipped)
  let duration = genh_le32(data, 20).to_uint64().reinterpret_as_int64()
  let codec_id = genh_le32(data, 24).reinterpret_as_int()
  let mut bits_per_coded_sample = 0
  let mut extradata = b""

  let codec = match codec_id {
    0 => "adpcm_psx"
    1 | 11 => {
      if channels > 0x7fffffff / 36 {
        return Err("genh: invalid IMA WAV channels")
      }
      bits_per_coded_sample = 4
      block_align = 36 * channels
      "adpcm_ima_wav"
    }
    3 => if block_align > 0 { "pcm_s16be_planar" } else { "pcm_s16be" }
    4 => if block_align > 0 { "pcm_s16le_planar" } else { "pcm_s16le" }
    5 => if block_align > 0 { "pcm_s8_planar" } else { "pcm_s8" }
    7 => {
      extradata = b"\x03\x00"
      "adpcm_ima_ws"
    }
    12 => "adpcm_thp"
    13 => "pcm_u8"
    17 => "adpcm_ima_qt"
    _ => return Err("genh: unsupported codec " + codec_id.to_string())
  }

  let mut start_offset = genh_le32(data, 28).reinterpret_as_int()
  let header_size = genh_le32(data, 32).reinterpret_as_int()
  if start_offset < 0 || header_size < 0 || header_size > start_offset {
    return Err("genh: invalid start_offset / header_size")
  }
  if header_size == 0 {
    start_offset = 0x800
  }
  let coef0 = genh_le32(data, 36).reinterpret_as_int()
  let coef1 = genh_le32(data, 40).reinterpret_as_int()
  let dsp_int_type = genh_le32(data, 44).reinterpret_as_int()
  let coef_type = genh_le32(data, 48).reinterpret_as_int()

  if codec == "adpcm_thp" {
    if channels > 2 {
      return Err("genh: THP supports at most 2 channels")
    }
    if (coef_type & 1) != 0 {
      return Err("genh: split THP coefficients not supported")
    }
    let ed : Array[Byte] = Array(capacity=32 * channels)
    let coef_offs = [coef0, coef1]
    for ch = 0; ch < channels; ch = ch + 1 {
      let off = coef_offs[ch]
      if off < 0 || off + 32 > n {
        return Err("genh: truncated THP coefficient table")
      }
      for j = 0; j < 32; j = j + 1 {
        ed.push(data[off + j])
      }
    }
    extradata = Bytes::from_array(ed)
    if dsp_int_type == 1 {
      block_align = 8 * channels
      if interleave_size != 1 && interleave_size != 2 && interleave_size != 4 {
        return Err("genh: invalid THP type-1 interleave size")
      }
    }
  }

  if block_align <= 0 {
    return Err("genh: invalid block_align")
  }
  if start_offset > n {
    return Err("genh: start_offset beyond end of file")
  }

  let packets : Array[GenhPacket] = []
  let mut pos = start_offset
  let mut pts : Int64 = 0L

  if dsp_int_type == 1 && codec == "adpcm_thp" && channels > 1 {
    if interleave_size != 2 {
      return Err("genh: unsupported type-1 THP interleave size")
    }
    let pkt_size = 8 * channels
    while pos < n {
      let out = FixedArray::make(pkt_size, b'\x00')
      for i = 0; i < 4; i = i + 1 {
        for ch = 0; ch < channels; ch = ch + 1 {
          let b0 = if pos < n {
            let v = data[pos]
            pos += 1
            v
          } else {
            b'\x00'
          }
          let b1 = if pos < n {
            let v = data[pos]
            pos += 1
            v
          } else {
            b'\x00'
          }
          out[ch * 8 + i * 2] = b0
          out[ch * 8 + i * 2 + 1] = b1
        }
      }
      packets.push({ data: Bytes::makei(pkt_size, k => out[k]), pts, })
      pts += 14L
    }
  } else {
    while pos < n {
      let avail = n - pos
      let sz = if avail < block_align { avail } else { block_align }
      let payload = Bytes::makei(sz, i => data[pos + i])
      packets.push({ data: payload, pts, })
      let step : Int64 = match codec {
        "adpcm_psx" => (sz / (16 * channels) * 28).to_int64()
        "adpcm_thp" => sz.to_int64() * 14L / (8 * channels).to_int64()
        "pcm_s16le_planar" | "pcm_s16be_planar" | "pcm_s16le" | "pcm_s16be" =>
          (sz / (2 * channels)).to_int64()
        "pcm_s8_planar" | "pcm_s8" | "pcm_u8" => (sz / channels).to_int64()
        _ => 1L
      }
      pts += step
      pos += sz
    }
  }

  Ok({
    codec,
    sample_rate,
    channels,
    block_align,
    bits_per_coded_sample,
    duration,
    extradata,
    packets,
  })
}
