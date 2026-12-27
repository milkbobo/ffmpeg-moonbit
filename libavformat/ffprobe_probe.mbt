// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavformat/demux.c
// (`avformat_find_stream_info`: the packet statistics that fill a
// stream's timing, frame rates and bit rate; `ff_rfps_calculate`) and
// libavcodec/h2645_sei.c / the `extract_extradata` bitstream filter
// (the parameter sets found in the first packets of a stream without
// codec private data).
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// What reading a stream's packets told about it (`FFStreamInfo`).
priv struct FfprobeProbe {
  mut count : Int64
  mut bytes : Int64
  /// The first and the last packet's timestamps, in the facade's tick
  /// rate for the stream; FFPROBE_NOPTS before the first packet.
  mut first : Int64
  mut last : Int64
  /// The last packet's duration, in ticks.
  mut last_duration : Int64
  /// The greatest common divisor of the first durations (`duration_gcd`)
  /// and how many went into it.
  mut gcd : Int64
  mut durations : Int64
}

///|
fn ffprobe_new_probe() -> FfprobeProbe {
  { count: 0, bytes: 0, first: FFPROBE_NOPTS, last: 0, last_duration: 0, gcd: 0, durations: 0 }
}

///|
/// The (type, offset, length) of the NAL units of one packet: length
/// prefixed for an `avcC`/`hvcC` stream, Annex B start codes otherwise.
fn ffprobe_nal_units(
  data : Bytes,
  extradata : Bytes?,
  hevc : Bool,
) -> Array[(Int, Int, Int)] {
  let units : Array[(Int, Int, Int)] = []
  let length_prefixed = match extradata {
    Some(config) if config.length() >= 5 && config[0].to_int() == 1 => {
      let size = (config[4].to_int() & 3) + 1
      let mut at = 0
      while at + size <= data.length() {
        let mut len = 0
        for i = 0; i < size; i = i + 1 {
          len = (len << 8) | data[at + i].to_int()
        }
        at = at + size
        if len <= 0 || at + len > data.length() {
          break
        }
        units.push((ffprobe_nal_type(data, at, hevc), at, len))
        at = at + len
      }
      true
    }
    _ => false
  }
  if !length_prefixed {
    return ffprobe_annexb_units(data, hevc)
  }
  units
}

///|
/// The NAL units behind the `00 00 01` start codes of `data`.
fn ffprobe_annexb_units(data : Bytes, hevc : Bool) -> Array[(Int, Int, Int)] {
  let units : Array[(Int, Int, Int)] = []
  let mut at = 0
  let mut start = -1
  while at + 2 < data.length() {
    if data[at].to_int() == 0 &&
      data[at + 1].to_int() == 0 &&
      data[at + 2].to_int() == 1 {
      if start >= 0 {
        units.push((ffprobe_nal_type(data, start, hevc), start, at - start))
      }
      start = at + 3
      at = at + 3
    } else {
      at = at + 1
    }
  }
  if start >= 0 {
    units.push((ffprobe_nal_type(data, start, hevc), start, data.length() - start))
  }
  units
}

///|
/// Two integers' greatest common divisor.
fn ffprobe_gcd(a : Int64, b : Int64) -> Int64 {
  let mut a = a
  let mut b = b
  while b != 0L {
    let t = a - a / b * b
    a = b
    b = t
  }
  a
}

///|
/// `avformat_find_stream_info`'s bookkeeping for one more packet.
fn FfprobeProbe::add(self : FfprobeProbe, pts : Int64, size : Int) -> Unit {
  if pts == FFPROBE_NOPTS {
    return
  }
  self.count = self.count + 1L
  self.bytes = self.bytes + size.to_int64()
  if self.first == FFPROBE_NOPTS {
    self.first = pts
  } else {
    // the gap to the previous packet is its duration
    let gap = pts - self.last
    self.last_duration = gap
    if gap > 0L && self.durations < 64L {
      self.gcd = if self.durations == 0L { gap } else { ffprobe_gcd(self.gcd, gap) }
      self.durations = self.durations + 1L
    }
  }
  self.last = pts
}

///|
/// Fill what the demuxer left open from the packets read: the frame
/// rates of a video stream, the timing of a stream the container gives
/// no index for, and an audio stream's bit rate.
fn ffprobe_apply_probe(
  p : FfprobeParams,
  info : StreamInfo,
  ticks : Double,
  probe : FfprobeProbe,
  timed~ : Bool,
  duration_from_packets~ : Bool = false,
  start_from_packets~ : Bool = true,
  audio_rate_from_packets~ : Bool = false,
  avi_rate_from_index~ : Bool = false,
) -> Unit {
  if probe.count == 0L || p.time_base.1 <= 0L || ticks <= 0.0 {
    return
  }
  // rescale a tick count of the facade's rate into the stream's time base
  let rescale = fn(ts : Int64) -> Int64 {
    @libavutil.av_rescale(
      ts,
      (ticks * 1000000.0).to_int64() * p.time_base.0,
      1000000L * p.time_base.1,
    )
  }
  let span = if probe.count > 1L { probe.last + probe.last_duration - probe.first } else { 0L }
  if timed && span > 0L {
    // `update_stream_timings`: the first packet starts the stream, the
    // last one's end closes it
    if p.start_pts == FFPROBE_NOPTS && start_from_packets {
      p.start_pts = rescale(probe.first)
    }
    if p.duration_ts == 0L && duration_from_packets {
      p.duration_ts = rescale(span)
    }
  }
  if info.media_type is MediaType::Video {
    if p.r_frame_rate.0 == 0L {
      // `ff_rfps_calculate`: an exact tick divisor gives the rate
      if probe.durations > 15L && probe.gcd > 0L {
        let per_frame = rescale(probe.gcd)
        if per_frame > 0L {
          p.r_frame_rate = ffprobe_reduce(p.time_base.1, p.time_base.0 * per_frame)
        }
      }
      if p.r_frame_rate.0 == 0L && probe.count > 2L {
        // else the standard rate within 1 % of the measured average
        let measured = (probe.count - 1L).to_double() * ticks / span.to_double()
        for j = 1; j <= 60; j = j + 1 {
          let std = j.to_double()
          if (measured / std - 1.0).abs() <= 0.01 {
            p.r_frame_rate = ffprobe_reduce(j.to_int64() * 1001L, 1001L)
            break
          }
        }
      }
    }
    if p.avg_frame_rate.0 == 0L && p.r_frame_rate.0 > 0L && span > 0L {
      // frames over the seconds they span
      let seconds = span.to_double() / ticks
      p.avg_frame_rate = ffprobe_reduce(
        probe.count * 1000000L,
        (seconds * 1000000.0).to_int64(),
      )
    }
  }
  // `avi_load_index`: the indexed packets' bytes over the time between the
  // first and the last index entry
  if p.bit_rate == 0L &&
    avi_rate_from_index &&
    probe.count > 1L &&
    p.time_base.0 > 0L {
    let first = rescale(probe.first)
    let last = rescale(probe.last)
    let den = (last - first) * p.time_base.0
    if den > 0L {
      let rate = (probe.bytes * 8L * p.time_base.1 + den / 2L) / den
      if rate > 0L {
        p.bit_rate = rate
      }
    }
  }
  // the MPEG-TS and ADTS demuxers let the parser average the frame bit
  // rates: bytes over the time the packets span, rounded
  if info.media_type is MediaType::Audio &&
    p.bit_rate == 0L &&
    span > 0L &&
    audio_rate_from_packets {
    let seconds = span.to_double() / ticks
    p.bit_rate = (probe.bytes.to_double() * 8.0 / seconds + 0.5).to_int64()
  }
}

///|
/// `extract_extradata`: the parameter sets a stream without codec
/// private data carries in its first packets, as an `avcC`/`hvcC`
/// record, Annex B for HEVC ("" when none were found in the packets read).
fn ffprobe_extract_extradata(
  codec : String,
  packets : Array[Bytes],
) -> Bytes? {
  let hevc = codec == "hevc"
  if codec == "mpeg4" {
    return ffprobe_extract_mpeg4(packets)
  }
  if !(hevc || codec == "h264") {
    return None
  }
  let mut sps : Bytes? = None
  let mut pps : Bytes? = None
  let mut vps : Bytes? = None
  for data in packets {
    for unit in ffprobe_nal_units(data, None, hevc) {
      let (kind, at, len) = unit
      let bytes = data[at:at + len].to_owned()
      if hevc {
        if kind == 32 && vps is None {
          vps = Some(bytes)
        } else if kind == 33 && sps is None {
          sps = Some(bytes)
        } else if kind == 34 && pps is None {
          pps = Some(bytes)
        }
      } else if kind == 7 && sps is None {
        sps = Some(bytes)
      } else if kind == 8 && pps is None {
        pps = Some(bytes)
      }
    }
    if sps is Some(_) && pps is Some(_) && (vps is Some(_) || !hevc) {
      break
    }
  }
  guard sps is Some(sps) && pps is Some(pps) else { return None }
  if hevc {
    // Annex B: the parameter sets behind start codes, as `hvcC` would
    // hold them; the HEVC extradata reader accepts both packings
    let out : Array[Byte] = []
    for bytes in [vps, Some(sps), Some(pps)] {
      if bytes is Some(bytes) {
        for b in [0, 0, 0, 1] {
          out.push(b.to_byte())
        }
        for b in bytes {
          out.push(b)
        }
      }
    }
    Some(Bytes::from_array(out))
  } else {
    // Annex B: SPS then PPS behind four-byte start codes, as the
    // `extract_extradata` filter keeps them for an Annex B stream
    let out : Array[Byte] = []
    for bytes in [sps, pps] {
      for b in [0, 0, 0, 1] {
        out.push(b.to_byte())
      }
      for b in bytes {
        out.push(b)
      }
    }
    Some(Bytes::from_array(out))
  }
}

///|
/// `extract_extradata_mpeg4` (libavcodec/bsf/extract_extradata.c): the
/// bytes of a packet ahead of its first GOP or VOP start code
/// ("" when the packets hold neither).
fn ffprobe_extract_mpeg4(packets : Array[Bytes]) -> Bytes? {
  for data in packets {
    let n = data.length()
    for i = 0; i + 3 < n; i = i + 1 {
      let code = data[i + 3].to_int()
      if data[i] == b" "[0] &&
        data[i + 1] == b" "[0] &&
        data[i + 2] == b""[0] &&
        (code == 0xB3 || code == 0xB6) {
        if i > 1 {
          return Some(data[:i].to_owned())
        }
        return None
      }
    }
  }
  None
}
