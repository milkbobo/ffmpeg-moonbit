// Moved to patented/format_decode on 2026-12-08.
///|
/// Raw DTS-HD Master Audio container demuxer ported from FFmpeg 9.0.3
/// `libavformat/dtshddec.c`.
/// Copyright (c) 2012 Paul B Mahol
/// Copyright (C) 2004 Gildas Bazin
/// Copyright (C) 2004 Benjamin Zores
/// Copyright (C) 2006 Benjamin Larsson
/// Copyright (C) 2007 Konstantin Shishkov
/// Copyright (C) 2016 foo86
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Parsed raw DTS-HD (`.dtshd`) container.
pub(all) struct DtshdDemux {
  sample_rate : Int32
  channels : Int32
  duration : Int64
  orig_nb_samples : Int64
  initial_padding : Int32
  trailing_padding : Int32
  data_start : Int64
  data_size : Int64
  metadata : Array[(String, String)]
  frames : Array[RawAudioFrame]
}

///|
fn dtshd_popcount32(v : UInt32) -> Int32 {
  let mut x = v
  let mut count = 0
  while x != 0U {
    count += (x & 1U).reinterpret_as_int()
    x = x >> 1
  }
  count
}

///|
/// `ff_dca_count_chs_for_mask` (`libavcodec/dca.h`).
fn dtshd_count_chs_for_mask(mask : UInt32) -> Int32 {
  dtshd_popcount32((mask & 0xffffU) | ((mask & 0xae66U) << 16))
}

///|
/// Probe a raw DTS-HD container (`dtshddec.c: dtshd_probe`).
pub fn av_dtshd_probe(buf : Bytes) -> Int32 {
  if buf.length() >= 8 && pb_match(buf, 0, "DTSHDHDR") {
    probe_score_max
  } else {
    0
  }
}

///|
fn dtshd_cstr_ascii(data : Bytes, start : Int32, len : Int32) -> String {
  let buf = StringBuilder()
  for i = 0; i < len; i = i + 1 {
    let b = data[start + i].to_int()
    if b == 0 {
      break
    }
    buf.write_char(b.unsafe_to_char())
  }
  buf.to_string()
}

///|
/// Open and demux a raw DTS-HD (`.dtshd`) container.
///
/// Frame offsets in `frames` address the original `data` buffer directly so the
/// playback layer can feed DTS core frames straight into `DcaCoreDecoder`.
pub fn av_dtshd_open(data : Bytes) -> Result[DtshdDemux, String] {
  let len = data.length().to_int64()
  if len < 16L || av_dtshd_probe(data) == 0 {
    return Err("dtshd: invalid or truncated header")
  }
  let mut pos = 0L
  let mut data_start = -1L
  let mut data_end = 0L
  let mut sample_rate = 0
  let mut channels = 0
  let mut duration = 0L
  let mut orig_nb_samples = 0L
  let mut initial_padding = 0
  let mut trailing_padding = 0
  let metadata : Array[(String, String)] = []

  while pos + 16L <= len {
    let chunk_type = pb_be64(data, pos.to_int())
    let chunk_size = pb_be64(data, (pos + 8L).to_int())
    pos += 16L

    if chunk_size < 4UL {
      return Err("dtshd: chunk size too small")
    }
    if chunk_size > 1UL << 61 {
      return Err("dtshd: chunk size too big")
    }
    let size64 = chunk_size.reinterpret_as_int64()
    if pos + size64 > len {
      return Err("dtshd: truncated chunk")
    }

    if chunk_type == 0x5354524D44415441UL {
      // STRMDATA
      data_start = pos
      data_end = pos + size64
      pos += size64
    } else if chunk_type == 0x415550522D484452UL {
      // AUPR_HDR
      if size64 < 21L {
        return Err("dtshd: AUPR_HDR chunk too small")
      }
      let p = pos.to_int()
      sample_rate = pb_be24(data, p + 3).reinterpret_as_int()
      if sample_rate == 0 {
        return Err("dtshd: zero sample rate in AUPR_HDR")
      }
      let num_frames = pb_be32(data, p + 6).to_int64()
      let samples_per_frame = pb_be16(data, p + 10).to_int64()
      duration = num_frames * samples_per_frame
      orig_nb_samples = (pb_be32(data, p + 12).to_int64() << 8) |
        pb_u8(data, p + 16).to_int64()
      let ch_mask = pb_be16(data, p + 17)
      channels = dtshd_count_chs_for_mask(ch_mask)
      initial_padding = pb_be16(data, p + 19).reinterpret_as_int()
      let trail = duration - orig_nb_samples - initial_padding.to_int64()
      trailing_padding = if trail > 0L { trail.to_int() } else { 0 }
      pos += size64
    } else if chunk_type == 0x46494C45494E464FUL {
      // FILEINFO
      if size64 <= 0x7fffffffL {
        let s = dtshd_cstr_ascii(data, pos.to_int(), size64.to_int())
        metadata.push(("fileinfo", s))
      }
      pos += size64
    } else {
      pos += size64
    }
  }

  if data_start < 0L || data_end <= data_start {
    return Err("dtshd: missing STRMDATA chunk")
  }
  let ds = data_start.to_int()
  let de = data_end.to_int()
  let frames : Array[RawAudioFrame] = []
  match dts_open(data[ds:de]) {
    Ok(track) => {
      if sample_rate == 0 {
        sample_rate = track.sample_rate
      }
      if channels == 0 {
        channels = track.channels
      }
      if duration == 0L {
        duration = track.total_samples
      }
      for f in track.frames {
        frames.push({
          pos: data_start + f.pos,
          size: f.size,
          pts: f.pts,
          duration: f.duration,
          is_keyframe: f.is_keyframe,
        })
      }
    }
    Err(_) => {
      // Fallback to raw 1024-byte chunks (same packetization as dtshddec.c)
      // when STRMDATA carries extension substreams not handled by core framing.
      let mut off = ds
      while off < de {
        let take = (de - off).min(1024)
        frames.push({
          pos: off.to_int64(),
          size: take,
          pts: 0L,
          duration: 0,
          is_keyframe: true,
        })
        off += take
      }
    }
  }

  Ok({
    sample_rate,
    channels,
    duration,
    orig_nb_samples,
    initial_padding,
    trailing_padding,
    data_start,
    data_size: data_end - data_start,
    metadata,
    frames,
  })
}
