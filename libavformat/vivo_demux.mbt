// Ported from FFmpeg libavformat/vivo.c:
// Copyright (c) 2009 Daniel Verkamp <daniel at drv.nu>
///|
/// Vivo (`.viv`) container demuxer, ported from FFmpeg 9.0.3
/// `libavformat/vivo.c` (LGPL-2.1-or-later, (c) 2009 Daniel Verkamp).
///
/// Only the audio track is parsed. Vivo version 1 carries G.723.1 audio
/// (8 kHz mono, packets report no duration in the C), version 2 carries
/// Siren; both reuse the existing decoders.
///
/// Packet layout (`vivo_get_packet_header`):
///   byte0 = (type << 4) | sequence
///   type 0: followed by a 1- or 2-byte coded length, then a text header
///   type 1: fixed 128 bytes (video)
///   type 2: coded length (video)
///   type 3: fixed 40 bytes (audio)
///   type 4: fixed 24 bytes (audio)
///
/// Consecutive audio packets with the same sequence and the same
/// audio/video parity are concatenated into one output packet
/// (`vivo_read_packet`'s `while` loop).

///|
/// Opaque parsed Vivo header; the frame table is what playback consumes.
pub struct VivoDemux {
  version : Int32
  sample_rate : Int32
  track : RawAudioTrack
}

///|
/// Coded length: up to two bytes, 7 payload bits each; the high bit of the
/// first byte means "one more byte follows".
fn vivo_coded_length(data : Bytes, pos : Int32) -> (Int32, Int32) {
  let c = data[pos].to_int()
  let mut length = c & 0x7F
  let mut p = pos + 1
  if (c & 0x80) != 0 {
    let c2 = data[p].to_int()
    length = (length << 7) | (c2 & 0x7F)
    p = p + 1
    if (c2 & 0x80) != 0 {
      return (-1, p)
    }
  }
  (length, p)
}

///|
/// `vivo_probe`: a stream must begin with a type-0 / sequence-0 text packet
/// whose payload starts with `Version:Vivo/`, version digit 0..2.
pub fn probe_vivo(pd : ProbeData) -> Int32 {
  let data = pd.buf
  guard data.length() >= 21 else { return 0 }
  guard data[0].to_int() == 0 else { return 0 } // type 0, sequence 0
  let (length, p) = vivo_coded_length(data, 1)
  guard length >= 21 && length <= 1024 else { return 0 }
  // `p` already points at the first payload byte (after the coded length).
  guard p + 14 <= data.length() else { return 0 }
  guard data[p:p + 13] == b"Version:Vivo/"[:] else { return 0 }
  let v = data[p + 13].to_int()
  guard v >= 0x30 && v <= 0x32 else { return 0 }
  probe_score_extension
}

///|
/// Split one text header into `key:value` lines and apply the fields the
/// demuxer needs. CRLF is the separator, as in `vivo_read_header`.
fn vivo_parse_text(text : Bytes, sample_rate : Int32) -> (Int32, Int32) {
  let mut rate = sample_rate
  let mut version = -1
  let mut start = 0
  while start + 2 <= text.length() {
    let mut end = start
    let mut found = false
    while end + 2 <= text.length() {
      if text[end] == 0x0D && text[end + 1] == 0x0A {
        found = true
        break
      }
      end = end + 1
    }
    guard found else { break }
    let line = text[start:end]
    start = end + 2
    let mut colon = -1
    for i in 0..<line.length() {
      if line[i] == 0x3A && colon < 0 {
        colon = i
      }
    }
    guard colon >= 0 else { continue }
    let key = line[0:colon]
    let value = line[colon + 1:line.length()]
    if key == b"Version"[:] {
      // "Vivo/2.0" -> 2
      if value.length() >= 6 && value[5] >= 0x30 && value[5] <= 0x39 {
        version = value[5].to_int() - 0x30
      }
    } else if key == b"SamplingFrequency"[:] {
      let mut n = 0
      let mut ok = value.length() > 0
      for i in 0..<value.length() {
        let c = value[i].to_int()
        if c >= 0x30 && c <= 0x39 {
          n = n * 10 + (c - 0x30)
        } else {
          ok = false
        }
      }
      if ok && n > 0 {
        rate = n
      }
    }
  }
  (version, rate)
}

///|
/// Open a Vivo stream and build the audio frame table. Returns an error for
/// probes that fail and for truncated headers.
pub fn av_vivo_open(data : Bytes) -> Result[VivoDemux, String] {
  if probe_vivo(ProbeData::new(data)) == 0 {
    return Err("vivo: invalid header")
  }

  // The first packet is always the type-0/seq-0 text header.
  let hl = vivo_coded_length(data, 1)
  let header_len = hl.0
  let mut p = hl.1
  guard p + header_len <= data.length() else {
    return Err("vivo: truncated text header")
  }
  let vr = vivo_parse_text(data[p:p + header_len].to_owned(), 8000)
  let mut version = vr.0
  let mut rate = vr.1
  p = p + header_len
  guard version >= 0 else { return Err("vivo: missing Version") }

  // Version 1 is G.723.1 (8 kHz mono, 6400 b/s); version 2 is Siren. The C
  // leaves `vivo->duration` at 0 for version 1, so those packets carry no
  // duration and no advancing pts.
  let siren = version >= 2
  let frame_duration = if siren { 320 } else { 0 }
  let frame_size = if siren { 320 } else { 240 }

  // Remaining type-0/seq-0 packets are continuation text headers; skip them.
  while p < data.length() {
    let b = data[p].to_int()
    if b != 0 {
      break
    }
    let nq = vivo_coded_length(data, p + 1)
    let n = nq.0
    let q = nq.1
    guard n >= 0 && q + n <= data.length() else {
      return Err("vivo: truncated continuation header")
    }
    let vr2 = vivo_parse_text(data[q:q + n].to_owned(), rate)
    let v = vr2.0
    let r = vr2.1
    if v >= 0 {
      version = v
    }
    if r > 0 {
      rate = r
    }
    p = q + n
  }

  // Parse the remaining packets. Type 3 is fixed 40 bytes; type 4 is 24.
  // Consecutive packets with the same sequence and the same audio/video
  // parity (`(type - 1) >> 1`) are merged, as in `vivo_read_packet`.
  let frames : Array[RawAudioFrame] = []
  let mut pts = 0L
  let mut old_type = -1
  let mut old_seq = -1
  let mut pending_pos = 0L
  let mut pending_size = 0

  let flush = fn() -> Unit {
    if pending_size > 0 {
      frames.push({
        pos: pending_pos,
        size: pending_size,
        pts,
        duration: frame_duration,
        is_keyframe: true,
      })
      pts = pts + frame_duration.to_int64()
      pending_size = 0
    }
  }

  while p < data.length() {
    let b = data[p].to_int()
    let typ = b >> 4
    let seq = b & 0x0F
    p = p + 1
    let mut size = 0
    if typ == 0 || typ == 2 {
      let nq = vivo_coded_length(data, p)
      let n = nq.0
      let q = nq.1
      guard n >= 0 && q + n <= data.length() else {
        return Err("vivo: truncated packet")
      }
      size = n
      p = q
    } else if typ == 1 {
      size = 128
    } else if typ == 3 {
      size = 40
    } else if typ == 4 {
      size = 24
    } else {
      return Err("vivo: unknown packet type \{typ}")
    }
    guard p + size <= data.length() else {
      return Err("vivo: truncated packet payload")
    }

    if typ == 0 || typ == 1 || typ == 2 {
      flush()
      p = p + size
      old_type = -1
      old_seq = -1
      continue
    }

    // Audio: merge with the previous packet when sequence and parity match.
    if seq == old_seq &&
      (typ - 1) >> 1 == (old_type - 1) >> 1 &&
      pending_size > 0 {
      pending_size = pending_size + size
    } else {
      flush()
      pending_pos = p.to_int64()
      pending_size = size
    }
    old_type = typ
    old_seq = seq
    p = p + size
  }
  flush()

  let total = pts
  Ok({
    version,
    sample_rate: rate,
    track: {
      codec: if siren {
        "siren"
      } else {
        "g723_1"
      },
      profile: "",
      sample_rate: rate,
      channels: 1,
      frame_size,
      frames,
      total_samples: total,
      bit_rate: 6400,
      id3v2_size: 0,
      info_frame_size: 0,
    },
  })
}
