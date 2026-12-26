// Moved to pending_review/format_decode on 2026-12-08.
///|
/// Sony PlayStation MSF and VAG audio container demuxers ported from
/// FFmpeg 9.0.3 `libavformat/msf.c` and `libavformat/vag.c`.
/// Copyright (c) 2015 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One demuxed packet from a Sony MSF or VAG stream.
pub struct PsAudioPacket {
  data : Bytes
  pos : Int64
  pts : Int64
  duration : Int32
}

///|
/// Parsed Sony PS3 MSF (`.msf`) container.
pub struct MsfDemux {
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  packet_size : Int32
  duration : Int64
  extradata : Bytes
  packets : Array[PsAudioPacket]
}

///|
/// Parsed Sony PS2 VAG (`.vag`) container.
pub struct VagDemux {
  codec : String
  sample_rate : Int32
  channels : Int32
  block_align : Int32
  duration : Int64
  packets : Array[PsAudioPacket]
}

///|
/// Probe a Sony PS3 MSF container (`msf.c: msf_probe`).
pub fn av_msf_probe(buf : Bytes) -> Int32 {
  if buf.length() < 20 {
    return 0
  }
  if buf[0] != b'M' || buf[1] != b'S' || buf[2] != b'F' {
    return 0
  }
  if pb_be32(buf, 8).reinterpret_as_int() <= 0 {
    return 0
  }
  if pb_be32(buf, 16).reinterpret_as_int() <= 0 {
    return 0
  }
  if pb_be32(buf, 4) > 16U {
    return probe_score_max / 5
  }
  probe_score_max / 3 * 2
}

///|
/// Probe a Sony PS2 VAG container (`vag.c: vag_probe`).
pub fn av_vag_probe(buf : Bytes) -> Int32 {
  if buf.length() < 7 {
    return 0
  }
  if buf[0] == b'V' &&
    buf[1] == b'A' &&
    buf[2] == b'G' &&
    buf[3] == b'p' &&
    buf[4] == 0 &&
    buf[5] == 0 &&
    buf[6] == 0 {
    probe_score_max
  } else {
    0
  }
}

///|
/// Open and demux a Sony PS3 MSF (`.msf`) container.
pub fn av_msf_open(data : Bytes) -> Result[MsfDemux, String] {
  let len = data.length()
  if len < 0x40 || data[0] != b'M' || data[1] != b'S' || data[2] != b'F' {
    return Err("msf: invalid or truncated header")
  }
  let codec_id = pb_be32(data, 4)
  let channels = pb_be32(data, 8).reinterpret_as_int()
  if channels <= 0 || channels >= 0x7fffffff / 1024 {
    return Err("msf: invalid channel count")
  }
  let data_size = pb_be32(data, 12).to_int64()
  let sample_rate = pb_be32(data, 16).reinterpret_as_int()
  if sample_rate <= 0 {
    return Err("msf: invalid sample rate")
  }
  let mut codec = ""
  let mut block_align = 0
  let mut extradata = b""
  match codec_id {
    0U => codec = "pcm_s16be"
    1U => codec = "pcm_s16le"
    3U => {
      codec = "adpcm_psx"
      block_align = 16 * channels
    }
    4U | 5U | 6U => {
      if channels > 65535 / 2048 {
        return Err("msf: channel count overflow for ATRAC3")
      }
      codec = "atrac3"
      let unit = if codec_id == 4U {
        96
      } else if codec_id == 5U {
        152
      } else {
        192
      }
      block_align = unit * channels
      let ed = Array::make(14, (0 : Byte))
      ed[0] = 1
      let blk_field = 2048 * channels
      ed[2] = (blk_field & 0xff).to_byte()
      ed[3] = ((blk_field >> 8) & 0xff).to_byte()
      let js = if codec_id == 4U { (1 : Byte) } else { (0 : Byte) }
      ed[6] = js
      ed[8] = js
      ed[10] = 1
      extradata = Bytes::from_array(ed)
    }
    7U => codec = "mp3"
    _ => return Err("msf: unsupported codec")
  }
  let packet_size = if block_align > 0 { block_align } else { 1024 * channels }
  let packets : Array[PsAudioPacket] = []
  let mut duration : Int64 = match codec {
    "pcm_s16be" | "pcm_s16le" => data_size / (2 * channels).to_int64()
    "adpcm_psx" => data_size / (16 * channels).to_int64() * 28L
    _ => 0L
  }
  let mut mp3_parsed = false
  if codec == "mp3" && len > 0x40 {
    let raw_mp3 = data[0x40:].to_owned()
    match av_mp3_open(raw_mp3) {
      Ok(track) if !track.frames.is_empty() => {
        mp3_parsed = true
        for f in track.frames {
          let start = f.pos.to_int()
          packets.push({
            data: raw_mp3[start:start + f.size].to_owned(),
            pos: 0x40L + f.pos,
            pts: f.pts,
            duration: f.duration,
          })
        }
        if duration == 0L {
          duration = track.total_samples
        }
      }
      _ => ()
    }
  }
  if !mp3_parsed {
    let mut pos = 0x40
    let mut pts = 0L
    while pos < len {
      let take = (len - pos).min(packet_size)
      if take <= 0 {
        break
      }
      let pkt_data = data[pos:pos + take].to_owned()
      let pkt_dur = match codec {
        "pcm_s16be" | "pcm_s16le" => take / (2 * channels)
        "adpcm_psx" => take / (16 * channels) * 28
        _ => 0
      }
      packets.push({
        data: pkt_data,
        pos: pos.to_int64(),
        pts,
        duration: pkt_dur,
      })
      pos += take
      pts += pkt_dur.to_int64()
    }
  }

  Ok({
    codec,
    sample_rate,
    channels,
    block_align,
    packet_size,
    duration,
    extradata,
    packets,
  })
}

///|
/// Open and demux a Sony PS2 VAG (`.vag`) container (`vag.c`).
pub fn av_vag_open(data : Bytes) -> Result[VagDemux, String] {
  let len = data.length()
  if len < 0x30 || av_vag_probe(data) == 0 {
    return Err("vag: invalid or truncated header")
  }
  let version = pb_be32(data, 4)
  let channels = 1 + (if version == 0x00000004U { 1 } else { 0 })
  let raw_dur = pb_be32(data, 12).to_int64()
  let mut duration = if channels > 1 { raw_dur } else { raw_dur / 16L * 28L }
  let sample_rate = pb_be32(data, 16).reinterpret_as_int()
  if sample_rate <= 0 {
    return Err("vag: invalid sample rate")
  }
  let has_interleaved_vagp = len >= 0x1004 && pb_match(data, 0x1000, "VAGp")
  let block_align : Int32 = if has_interleaved_vagp {
    duration = duration / 16L * 28L
    0x1000 * channels
  } else {
    16 * channels
  }
  let mut pos : Int32 = if has_interleaved_vagp {
    0
  } else if channels > 1 {
    0x80
  } else {
    0x30
  }
  if pos > len {
    return Err("vag: data starts past EOF")
  }
  let packets : Array[PsAudioPacket] = []
  let mut pts = 0L
  while pos < len {
    let take = (len - pos).min(block_align)
    if take <= 0 {
      break
    }
    let pkt_dur = take / (16 * channels) * 28
    packets.push({
      data: data[pos:pos + take].to_owned(),
      pos: pos.to_int64(),
      pts,
      duration: pkt_dur,
    })
    pos += take
    pts += pkt_dur.to_int64()
  }

  Ok({
    codec: "adpcm_psx",
    sample_rate,
    channels,
    block_align,
    duration,
    packets,
  })
}
