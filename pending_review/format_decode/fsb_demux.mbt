// Moved to pending_review/format_decode on 2026-12-08.
///|
/// FMOD Sample Bank (FSB3 / FSB4) audio container demuxer ported from
/// FFmpeg 9.0.3 `libavformat/fsb.c`.
/// Copyright (c) 2015 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One demuxed packet from an FSB stream.
pub struct FsbPacket {
  data : Bytes
  pos : Int64
  pts : Int64
  duration : Int32
}

///|
/// Parsed FMOD Sample Bank (`.fsb`) container.
pub struct FsbDemux {
  version : Int32
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  bits_per_coded_sample : Int32
  duration : Int64
  extradata : Bytes
  packets : Array[FsbPacket]
}

///|
/// Probe an FMOD Sample Bank (`FSB1`..`FSB5` with single-sample count 1)
/// matching FFmpeg 9.0.3 `fsb.c: fsb_probe`.
pub fn av_fsb_probe(buf : Bytes) -> Int32 {
  if buf.length() < 8 {
    return 0
  }
  if buf[0] != b'F' || buf[1] != b'S' || buf[2] != b'B' {
    return 0
  }
  let v = buf[3].to_int() - 0x30
  if v < 1 || v > 5 {
    return 0
  }
  if pb_le32(buf, 4) != 1U {
    return 0
  }
  probe_score_max
}

///|
/// Open and demux an FMOD Sample Bank (FSB3 or FSB4) audio container.
pub fn av_fsb_open(data : Bytes) -> Result[FsbDemux, String] {
  let len = data.length()
  if len < 16 || data[0] != b'F' || data[1] != b'S' || data[2] != b'B' {
    return Err("fsb: invalid magic")
  }
  let version = data[3].to_int() - 0x30
  if version != 3 && version != 4 {
    return Err("fsb: unsupported version")
  }
  let mut cur = 8
  let offset : Int64 = if version == 3 {
    pb_le32(data, cur).to_int64() + 0x18L
  } else {
    pb_le32(data, cur).to_int64() + 0x30L
  }
  cur += 4

  let mut codec = ""
  let mut sample_rate = 0
  let mut channels = 0
  let mut block_align = 0
  let mut bits_per_coded_sample = 0
  let mut duration = 0L
  let mut extradata = b""

  if version == 3 {
    // skip 44 -> offset 56 (0x38): duration (4), skip 12 -> 0x48: format (4),
    // sample_rate (4), skip 6 -> 0x56: channels (2)
    cur += 44
    if cur + 32 > len {
      return Err("fsb: truncated FSB3 header")
    }
    duration = pb_le32(data, cur).to_int64()
    cur += 16 // duration (4) + skip (12)
    let format = pb_le32(data, cur)
    cur += 4
    sample_rate = pb_le32(data, cur).reinterpret_as_int()
    cur += 10 // sample_rate (4) + skip (6)
    if sample_rate <= 0 {
      return Err("fsb: invalid sample rate")
    }
    channels = (pb_u8(data, cur) | (pb_u8(data, cur + 1) << 8)).reinterpret_as_int()
    if channels <= 0 || channels > 14 {
      return Err("fsb: invalid channel count")
    }
    if (format & 0x00000100U) != 0U {
      codec = "pcm_s16le"
      block_align = 4096 * channels
    } else if (format & 0x00400000U) != 0U {
      codec = "adpcm_ima_wav"
      bits_per_coded_sample = 4
      block_align = 36 * channels
    } else if (format & 0x00800000U) != 0U {
      codec = "adpcm_psx"
      block_align = 16 * channels
    } else if (format & 0x02000000U) != 0U {
      codec = "adpcm_thp"
      block_align = 8 * channels
      let mut tpos = 0x68
      let ed : Array[Byte] = Array(capacity=32 * channels)
      for _c = 0; _c < channels; _c = _c + 1 {
        if tpos + 32 > len {
          return Err("fsb: truncated FSB3 THP coefficients")
        }
        for j = 0; j < 32; j = j + 1 {
          ed.push(data[tpos + j])
        }
        tpos += 46 // 32 + 14
      }
      extradata = Bytes::from_array(ed)
    } else {
      return Err("fsb: unsupported FSB3 sample format")
    }
  } else {
    // version == 4:
    // skip 80 -> offset 92 (0x5c): duration (4), format BE32 (4),
    // sample_rate LE32 (4), skip 6, channels LE16 (2)
    cur += 80
    if cur + 20 > len {
      return Err("fsb: truncated FSB4 header")
    }
    duration = pb_le32(data, cur).to_int64()
    cur += 4
    let format = pb_be32(data, cur)
    cur += 4
    codec = match format {
      0x40001001U | 0x00001005U | 0x40001081U | 0x40200001U => "xma2"
      0x40000802U => "adpcm_thp"
      _ => return Err("fsb: unsupported FSB4 sample format")
    }
    sample_rate = pb_le32(data, cur).reinterpret_as_int()
    cur += 10 // sample_rate (4) + skip (6)
    if sample_rate <= 0 {
      return Err("fsb: invalid sample rate")
    }
    channels = (pb_u8(data, cur) | (pb_u8(data, cur + 1) << 8)).reinterpret_as_int()
    if channels <= 0 || channels > 14 {
      return Err("fsb: invalid channel count")
    }
    if codec == "xma2" {
      extradata = Bytes::make(34, (0 : Byte))
      block_align = 2048
    } else {
      block_align = 8 * channels
      let mut tpos = 0x80
      let ed : Array[Byte] = Array(capacity=32 * channels)
      for _c = 0; _c < channels; _c = _c + 1 {
        if tpos + 32 > len {
          return Err("fsb: truncated FSB4 THP coefficients")
        }
        for j = 0; j < 32; j = j + 1 {
          ed.push(data[tpos + j])
        }
        tpos += 46 // 32 + 14
      }
      extradata = Bytes::from_array(ed)
    }
  }

  if offset < 0L || offset > len.to_int64() {
    return Err("fsb: invalid audio data offset")
  }
  let mut pos = offset.to_int()
  let packets : Array[FsbPacket] = []
  let mut pts = 0L
  while pos < len {
    let pkt_pos = pos.to_int64()
    if codec == "adpcm_thp" && channels > 1 {
      let avail = len - pos
      if avail < block_align {
        break
      }
      let out = Array::make(block_align, (0 : Byte))
      for i = 0; i < 4; i = i + 1 {
        for ch = 0; ch < channels; ch = ch + 1 {
          out[ch * 8 + i * 2] = data[pos]
          out[ch * 8 + i * 2 + 1] = data[pos + 1]
          pos += 2
        }
      }
      packets.push({
        data: Bytes::from_array(out),
        pos: pkt_pos,
        pts,
        duration: 14,
      })
      pts += 14L
    } else {
      let take = (len - pos).min(block_align)
      if take <= 0 {
        break
      }
      let pkt_data = data[pos:pos + take].to_owned()
      pos += take
      let pkt_dur = match codec {
        "pcm_s16le" => take / (2 * channels)
        "adpcm_ima_wav" =>
          if take >= 4 * channels {
            1 + (take - 4 * channels) * 2 / channels
          } else {
            0
          }
        "adpcm_psx" => take / (16 * channels) * 28
        "adpcm_thp" => take * 14 / (8 * channels)
        "xma2" => (pkt_data[0].to_int() >> 2) * 512
        _ => 0
      }
      packets.push({ data: pkt_data, pos: pkt_pos, pts, duration: pkt_dur, })
      pts += pkt_dur.to_int64()
    }
  }

  Ok({
    version,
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
