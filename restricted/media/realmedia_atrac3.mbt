///|
/// Minimal RealMedia (`.rm`/`.RMF`) demuxer for ATRAC3 audio streams with
/// the `genr` interleaver (`.ra` version 5 header, `atrc` codec, 10-byte
/// RealMedia ATRAC3 extradata). Extracts complete genr audio groups and
/// decodes them through the restricted ATRAC3 RealMedia path.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct RmAtrac3Info {
  stream_number : Int
  sample_rate : Int
  channels : Int
  audio_framesize : Int
  sub_packet_h : Int
  sub_packet_size : Int
  extra : Bytes
  packets_start : Int
}

///|
fn rm_u16(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 8) | data[off + 1].to_int()
}

///|
fn rm_u32be(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 24) |
  (data[off + 1].to_int() << 16) |
  (data[off + 2].to_int() << 8) |
  data[off + 3].to_int()
}

///|
fn rm_u32le(data : Bytes, off : Int) -> Int {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
fn rm_tag(s : String) -> Int {
  s[0].to_int() |
  (s[1].to_int() << 8) |
  (s[2].to_int() << 16) |
  (s[3].to_int() << 24)
}

///|
fn rm_str8(data : Bytes, pos : Int) -> Int raise {
  guard pos < data.length() else { fail("restricted: truncated RealMedia string") }
  let n = data[pos].to_int()
  guard pos + 1 + n <= data.length() else {
    fail("restricted: truncated RealMedia string")
  }
  pos + 1 + n
}

///|
/// Parse the `.RMF` header chunks (PROP/MDPR/CONT/DATA) and the version-5
/// `.ra` audio stream header of an ATRAC3 (`atrc`) stream using the `genr`
/// interleaver. Returns the stream parameters and the offset of the first
/// DATA packet record.
fn rm_parse_atrac3_header(data : Bytes) -> RmAtrac3Info raise {
  guard data.length() >= 8 && data[0:4] == b".RMF"[:] else {
    fail("restricted: expected a RealMedia .RMF file")
  }
  let tag_size = rm_u32be(data, 4)
  guard tag_size >= 8 && tag_size <= data.length() else {
    fail("restricted: invalid RealMedia file header size")
  }
  let mut pos = tag_size
  let mut data_off = 0
  let mut info : RmAtrac3Info? = None
  let mut data_chunk_start = -1
  let mut data_ver = 0
  while pos + 10 <= data.length() {
    let chunk_start = pos
    let tag = rm_u32le(data, pos)
    let size = rm_u32be(data, pos + 4)
    let ver = rm_u16(data, pos + 8)
    if size < 10 || (ver != 0 && ver != 2) {
      fail("restricted: invalid RealMedia chunk header")
    }
    pos += 10
    if tag == rm_tag("PROP") {
      guard chunk_start + size <= data.length() && pos + 40 <= chunk_start + size else {
        fail("restricted: truncated RealMedia PROP chunk")
      }
      pos += 20
      pos += 4 // duration
      pos += 4 // preroll
      if ver == 0 {
        pos += 4 // index offset
      } else {
        pos += 8
      }
      data_off = rm_u32be(data, pos)
      pos += 4
      pos += 2 // number of streams
      pos += 2 // flags
      if pos < chunk_start + size {
        pos = chunk_start + size
      }
    } else if tag == rm_tag("CONT") {
      guard chunk_start + size <= data.length() else {
        fail("restricted: truncated RealMedia CONT chunk")
      }
      pos = chunk_start + size
    } else if tag == rm_tag("MDPR") {
      guard chunk_start + size <= data.length() &&
        pos + 26 <= chunk_start + size else {
        fail("restricted: truncated RealMedia MDPR chunk")
      }
      let bound = chunk_start + size
      let stream_number = rm_u16(data, pos)
      pos += 30 // stream number + bitrate/times/duration fields
      pos = rm_str8(data, pos) // title
      pos = rm_str8(data, pos) // mime type
      guard pos + 4 <= bound else {
        fail("restricted: truncated RealMedia MDPR codec data")
      }
      let codec_size = rm_u32be(data, pos)
      pos += 4
      guard codec_size >= 0 && pos + 4 <= bound else {
        fail("restricted: invalid RealMedia MDPR codec data size")
      }
      let ra_tag = rm_u32be(data, pos)
      if ra_tag == 0x2E7261FD && info is None {
        guard pos + 4 + 2 <= bound else {
          fail("restricted: truncated RealMedia audio header")
        }
        pos += 4
        let version = rm_u16(data, pos)
        pos += 2
        guard version == 5 else {
          fail("restricted: unsupported RealMedia audio header version \{version}")
        }
        guard pos + 2 + 4 + 4 + 2 + 4 + 2 + 4 + 4 + 4 + 2 + 2 + 2 + 2 + 6 + 2 + 4 + 2 + 8 <= bound else {
          fail("restricted: truncated RealMedia audio header")
        }
        pos += 2 // unused
        pos += 4 // .ra4
        pos += 4 // data size
        pos += 2 // version2
        pos += 4 // header size
        pos += 2 // flavor
        pos += 4 // coded frame size
        pos += 4
        pos += 4 // bytes per minute
        pos += 4
        let sub_packet_h = rm_u16(data, pos)
        pos += 2
        let audio_framesize = rm_u16(data, pos)
        pos += 2
        let sub_packet_size = rm_u16(data, pos)
        pos += 2
        pos += 2
        pos += 6 // version 5 extra
        let sample_rate = rm_u16(data, pos)
        pos += 2
        pos += 4
        let channels = rm_u16(data, pos)
        pos += 2
        guard data[pos:pos + 4] == b"genr"[:] else {
          fail("restricted: unsupported RealMedia interleaver")
        }
        pos += 4
        guard data[pos:pos + 4] == b"atrc"[:] else {
          fail("restricted: RealMedia stream is not ATRAC3")
        }
        pos += 4
        pos += 2
        pos += 1
        pos += 1 // version 5
        guard pos + 4 <= bound else {
          fail("restricted: truncated RealMedia ATRAC3 extradata")
        }
        let extra_len = rm_u32be(data, pos)
        pos += 4
        guard extra_len >= 0 && pos + extra_len <= bound else {
          fail("restricted: truncated RealMedia ATRAC3 extradata")
        }
        let extra = data[pos:pos + extra_len].to_owned()
        guard sub_packet_h > 0 && sub_packet_size > 0 &&
          sub_packet_size <= audio_framesize &&
          audio_framesize % sub_packet_size == 0 else {
          fail("restricted: invalid RealMedia genr interleaver parameters")
        }
        guard channels >= 1 && sample_rate > 0 else {
          fail("restricted: invalid RealMedia ATRAC3 stream parameters")
        }
        info = Some({
          stream_number,
          sample_rate,
          channels,
          audio_framesize,
          sub_packet_h,
          sub_packet_size,
          extra,
          packets_start: 0,
        })
      }
      pos = bound
    } else if tag == rm_tag("DATA") {
      data_chunk_start = chunk_start
      data_ver = ver
      break
    } else {
      guard chunk_start + size <= data.length() else {
        fail("restricted: truncated RealMedia chunk")
      }
      pos = chunk_start + size
    }
  }
  guard data_chunk_start >= 0 else {
    fail("restricted: RealMedia file has no DATA chunk")
  }
  let track = match info {
    Some(value) => value
    None => fail("restricted: RealMedia file has no ATRAC3 audio stream")
  }
  let mut p = pos
  guard p + 8 <= data.length() else {
    fail("restricted: truncated RealMedia DATA header")
  }
  p += 4 // number of packets
  let header = if data_ver == 0 { 18 } else { 30 }
  if data_ver == 2 {
    p += 12
  }
  p += 4 // next data header
  if data_off == 0 {
    data_off = p - header
  }
  let packets_start = data_off + header
  guard packets_start >= 0 && packets_start <= data.length() else {
    fail("restricted: invalid RealMedia DATA packet offset")
  }
  {
    ..track,
    packets_start,
  }
}

///|
/// Collect complete genr-interleaved audio groups into the contiguous
/// `block_align` packet stream expected by the ATRAC3 decoder.
fn rm_collect_atrac3_packets(data : Bytes, info : RmAtrac3Info) -> Bytes raise {
  let total = info.audio_framesize * info.sub_packet_h
  guard total > 0 && total <= 16 * 1024 * 1024 else {
    fail("restricted: RealMedia interleave buffer is too large")
  }
  let audio_buf = Array::make(total, b'\x00')
  let out : Array[Byte] = []
  let chunks_per_record = info.audio_framesize / info.sub_packet_size
  let half = (info.sub_packet_h + 1) / 2
  let mut pos = info.packets_start
  let mut sub_cnt = 0
  while pos < data.length() {
    let mut state : UInt = 0xFFFFFFFFU
    let mut len = -1
    while pos < data.length() {
      state = (state << 8) + data[pos].to_uint()
      pos += 1
      if state <= 0xFFFFU && state > 12U {
        len = (state - 12U).reinterpret_as_int()
        break
      }
    }
    if len < 0 || pos + 8 > data.length() {
      break
    }
    let stream_number = rm_u16(data, pos)
    pos += 2
    pos += 4 // timestamp
    pos += 1 // mlti
    let flags = data[pos].to_int()
    pos += 1
    guard len >= 0 && pos + len <= data.length() else {
      break
    }
    let payload = data[pos:pos + len]
    pos += len
    if stream_number == info.stream_number {
      if (flags & 2) != 0 {
        sub_cnt = 0
      }
      guard len >= info.audio_framesize else {
        fail("restricted: truncated RealMedia ATRAC3 record")
      }
      let y = sub_cnt
      for x in 0..<chunks_per_record {
        let dst = info.sub_packet_size *
          (info.sub_packet_h * x + half * (y & 1) + (y >> 1))
        let src = x * info.sub_packet_size
        guard dst >= 0 && dst + info.sub_packet_size <= total else {
          fail("restricted: RealMedia genr placement out of range")
        }
        for i in 0..<info.sub_packet_size {
          audio_buf[dst + i] = payload[src + i]
        }
      }
      sub_cnt += 1
      if sub_cnt >= info.sub_packet_h {
        for b in audio_buf {
          out.push(b)
        }
        sub_cnt = 0
      }
    }
  }
  guard !out.is_empty() else {
    fail("restricted: RealMedia file has no complete ATRAC3 audio group")
  }
  Bytes::from_array(out)
}

///|
/// Decode the ATRAC3 audio stream of a RealMedia `.rm`/`.RMF` file
/// (version-5 `.ra` header, `atrc` codec, `genr` interleaver) to signed
/// 16-bit WAV at the stream sample rate and channel count. Unsupported
/// interleavers, non-ATRAC3 streams, truncated headers and malformed files
/// raise `DECODE_ERROR`.
pub fn realmedia_atrac3_to_wav(data : Bytes) -> Bytes raise {
  let info = rm_parse_atrac3_header(data)
  let raw = rm_collect_atrac3_packets(data, info)
  atrac3_raw_to_wav(
    info.channels,
    info.sample_rate,
    info.sub_packet_size,
    info.extra,
    raw,
  )
}

///|
/// Decode the RealAudio 14.4 (`lpcJ`) audio stream of a RealMedia `.rm`/`.RMF`
/// file (version-4 `.ra` header) to signed 16-bit mono WAV.
pub fn realmedia_ra144_to_wav(data : Bytes) -> Bytes raise {
  guard data.length() >= 8 && data[0:4] == b".RMF"[:] else {
    fail("restricted: expected a RealMedia .RMF file")
  }
  let tag_size = rm_u32be(data, 4)
  guard tag_size >= 8 && tag_size <= data.length() else {
    fail("restricted: invalid RealMedia file header size")
  }
  let mut pos = tag_size
  let mut stream_number = -1
  let mut sample_rate = 0
  let mut channels = 0
  let mut codec_ok = false
  let mut data_start = -1
  let mut data_ver = 0
  while pos + 10 <= data.length() {
    let chunk_start = pos
    let tag = rm_u32le(data, pos)
    let size = rm_u32be(data, pos + 4)
    let ver = rm_u16(data, pos + 8)
    guard size >= 10 && (ver == 0 || ver == 2) else {
      fail("restricted: invalid RealMedia chunk header")
    }
    pos += 10
    if tag == rm_tag("MDPR") {
      let bound = chunk_start + size
      guard bound <= data.length() && pos + 30 <= bound else {
        fail("restricted: truncated RealMedia MDPR chunk")
      }
      let sn = rm_u16(data, pos)
      pos += 30
      pos = rm_str8(data, pos)
      pos = rm_str8(data, pos)
      guard pos + 4 <= bound else {
        fail("restricted: truncated RealMedia MDPR codec data")
      }
      let codec_size = rm_u32be(data, pos)
      pos += 4
      guard codec_size >= 0 && pos + 4 <= bound else {
        fail("restricted: invalid RealMedia MDPR codec data size")
      }
      if rm_u32be(data, pos) == 0x2E7261FD {
        pos += 4
        guard pos + 2 <= bound else {
          fail("restricted: truncated RealMedia audio header")
        }
        let audio_ver = rm_u16(data, pos)
        pos += 2
        guard audio_ver == 4 else {
          fail(
            "restricted: unsupported RealMedia audio header version \{audio_ver}",
          )
        }
        guard pos + 16 <= bound else {
          fail("restricted: truncated RealMedia audio header")
        }
        pos += 16
        guard pos + 2 + 4 + 4 + 4 + 4 + 2 * 4 + 2 + 4 + 2 <= bound else {
          fail("restricted: truncated RealMedia audio header")
        }
        pos += 2 // flavor
        pos += 4 // coded frame size
        pos += 4
        pos += 4 // bytes per minute
        pos += 4
        pos += 2 // sub_packet_h
        pos += 2 // block align
        pos += 2 // sub_packet_size
        pos += 2
        let rate = rm_u16(data, pos)
        pos += 2
        pos += 4
        let ch = rm_u16(data, pos)
        pos += 2
        guard pos < bound else {
          fail("restricted: truncated RealMedia audio codec name")
        }
        let deint_start = pos
        pos = rm_str8(data, pos)
        guard data[deint_start + 1:pos] == b"Int0"[:] else {
          fail("restricted: unsupported RealMedia interleaver")
        }
        let tag_start = pos
        pos = rm_str8(data, pos)
        if data[tag_start + 1:pos] == b"lpcJ"[:] {
          stream_number = sn
          sample_rate = rate
          channels = ch
          codec_ok = true
        }
        pos = bound
      } else {
        pos = bound
      }
    } else if tag == rm_tag("DATA") {
      data_start = chunk_start
      data_ver = ver
      break
    } else {
      guard chunk_start + size <= data.length() else {
        fail("restricted: truncated RealMedia chunk")
      }
      pos = chunk_start + size
    }
  }
  guard data_start >= 0 else {
    fail("restricted: RealMedia file has no DATA chunk")
  }
  guard codec_ok && stream_number >= 0 && sample_rate > 0 && channels == 1 else {
    fail("restricted: RealMedia file has no supported RealAudio 14.4 stream")
  }
  let header = if data_ver == 0 { 18 } else { 30 }
  let mut p = data_start + header
  guard p <= data.length() else {
    fail("restricted: truncated RealMedia DATA header")
  }
  let raw : Array[Byte] = []
  while p + 12 <= data.length() {
    let len = rm_u16(data, p + 2)
    guard len >= 12 && p + len <= data.length() else {
      break
    }
    let stream = rm_u16(data, p + 4)
    if stream == stream_number {
      for i in 12..<len {
        raw.push(data[p + i])
      }
    }
    p += len
  }
  guard !raw.is_empty() else {
    fail("restricted: RealMedia file has no RealAudio 14.4 packets")
  }
  ra144_to_wav(Bytes::from_array(raw), sample_rate)
}
