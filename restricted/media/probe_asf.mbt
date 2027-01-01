// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg): the packet list `ffprobe
// -show_packets` reports for an ASF file (`asf_get_packet`,
// `asf_read_frame_header`, `asf_parse_packet` in libavformat/asfdec_f.c and
// the header objects of `asf_read_header`).
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2027-01-01.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
let asf_guid_jfif_media : Bytes = b"\x00\xE1\x1B\xB6\x4E\x5B\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|
let asf_guid_command_stream : Bytes = b"\xC0\xCF\xDA\x59\xE6\x59\xD0\x11\xA3\xAC\x00\xA0\xC9\x03\x48\xF6"

///|
let asf_guid_ext_stream_embed : Bytes = b"\xE2\x65\xFB\x3A\xEF\x47\xF2\x40\xAC\x2C\x70\xA9\x0D\x71\xD3\x43"

///|
let asf_guid_ext_stream_header : Bytes = b"\xCB\xA5\xE6\x14\x72\xC6\x32\x43\x83\x99\xA9\x69\x52\x06\x5B\x5A"

///|
/// The packet index's stream index of the first WMA v1/v2 audio stream and
/// its frame length in samples, `None` when the file has none. The decoder
/// releases one frame of `frame_len` samples per packet, two packets late
/// (`AV_CODEC_CAP_DELAY`, the MDCT overlap), and one more at the flush.
pub fn probe_asf_wma_stream(bytes : Bytes) -> (Int32, Int32)? {
  // the streams of the packet index, in its order, with the facts of their
  // stream properties
  let streams = match probe_asf_header(bytes) {
    Some((streams, _, _, _, _)) => streams
    None => return None
  }
  for stream, st in streams {
    if st.kind == "audio" && (st.codec_tag == 0x160 || st.codec_tag == 0x161) {
      if st.sample_rate <= 0 {
        return None
      }
      let version = if st.codec_tag == 0x160 { 1 } else { 2 }
      let bits = @shared.wma_get_frame_len_bits(st.sample_rate, version)
      return Some((1 << bits.to_int(), stream))
    }
  }
  None
}

///|
/// The WMA v1/v2 frame length (`wma_get_frame_len_bits`: 2^9..2^12 by
/// sample rate and version) of the audio stream whose WAVE header starts
/// at `wav` with format tag `tag`; 0 for the other codecs.
fn probe_asf_wma_frame_len(
  bytes : Bytes,
  wav : Int32,
  body_end : Int32,
  tag : Int32,
) -> Int32 {
  // the audio kind reached here with its tag: the WAVE format tag is the
  // first field of the header
  if (tag != 0x160 && tag != 0x161) || wav + 8 > body_end {
    return 0
  }
  let rate = asf_u32(bytes, wav + 4)
  if rate <= 0 {
    return 0
  }
  let version = if tag == 0x160 { 1 } else { 2 }
  1 << @shared.wma_get_frame_len_bits(rate, version).to_int()
}

///|
/// Whether the stream's codec goes through a frame parser that emits at the
/// next frame's start: H.264 (`AVSTREAM_PARSE_FULL_ONCE`).
fn probe_asf_parsed(stream : ProbeAsfStream) -> Bool {
  stream.kind == "video" &&
  (
    stream.codec_tag == 0x34363248 ||
    stream.codec_tag == 0x31437661 ||
    stream.codec_tag == 0x31435641
  )
}

///|
/// The demuxer's state for one ASF stream (`ASFStream`): the media object
/// being reassembled and the facts of its first fragment.
priv struct ProbeAsfStream {
  /// `st->id`: the stream number the payloads state
  number : Int32
  /// "audio", "video" or "data"
  kind : String
  /// The BMP tag of a video stream (the WAVE tag is not needed): the H.264
  /// decoders delay frames, so the demuxer leaves `pts` unset for them
  codec_tag : Int32
  /// The WAVE header's sample rate, 0 for a video stream
  sample_rate : Int32
  /// The frame length in samples the stream's decoder reports
  /// (`av_get_audio_frame_duration`): WMA v1/v2 state it from their sample
  /// rate, and it is every packet's duration; 0 when none
  frame_len : Int32
  /// `payload`: the (type, size) of the payload extension systems
  extensions : Array[(Int32, Int32)]
  /// `pkt.size`, 0 when no object is open
  mut obj_size : Int32
  /// `frag_offset`: the bytes of the open object already read
  mut frag_offset : Int32
  /// The open object's `pts`/`dts`, `PROBE_NOPTS` when not set
  mut pts : Int64
  mut dts : Int64
  /// `AV_PKT_FLAG_KEY` of the open object
  mut key : Bool
  /// The ASF packet the open object started in (`asf_st->packet_pos`)
  mut pos : Int32
}

///|
/// `DO_2BITS`: the field the two code bits select.
fn probe_asf_field_width(code : Int32) -> Int32 {
  match code & 3 {
    1 => 1
    2 => 2
    3 => 4
    _ => 0
  }
}

///|
/// The field `code` selects at `p`, `fallback` when the code is 0.
fn probe_asf_field(
  bytes : Bytes,
  p : Int32,
  code : Int32,
  fallback : Int32,
) -> Int32 {
  match code & 3 {
    1 => bytes[p].to_int()
    2 => asf_u16(bytes, p)
    3 => asf_u32(bytes, p)
    _ => fallback
  }
}

///|
/// ASF: the media objects the data packets reassemble, in completion order,
/// timed on the millisecond time base (`asf_parse_packet`). Every ASF
/// packet yields the objects whose last fragment it carries; `pos` is the
/// start of that ASF packet (`asf->packet_pos`, 0 for the objects of the
/// file's first packet, as upstream). `pts` equals `dts` unless the codec's
/// decoder delays frames (H.264) or a payload extension states a
/// presentation time. `None` for a file without a Data Object or a packet
/// size.
// the header objects: the streams of the stream properties in file order,
// the preroll, the minimum data packet size and the data packet size of the
// file properties, and the end of the header
fn probe_asf_header(
  bytes : Bytes,
) -> (Array[ProbeAsfStream], Int32, Int32, Int32, Int32)? {
  let n = bytes.length()
  if n < 30 || !asf_guid_is(bytes, 0, asf_guid_header) {
    return None
  }
  let header_size = asf_u64(bytes, 16)
  if header_size < 30L || header_size > n.to_int64() {
    return None
  }
  let header_end = header_size.to_int()
  let count = asf_u32(bytes, 24)
  let mut preroll = 0
  let mut min_packet = 0
  let mut packet_size = 0
  let streams : Array[ProbeAsfStream] = []
  // payload extension systems per stream number, read by the Extended
  // Stream Properties of that number
  let extensions : Array[Array[(Int32, Int32)]] = Array::makei(128, _ => {
    Array::new()
  })
  let mut pos = 30
  for _ in 0..<count {
    if pos + 24 > header_end {
      break
    }
    let size = asf_u64(bytes, pos + 16)
    if size < 24L || pos.to_int64() + size > header_size {
      return None
    }
    let body = pos + 24
    let body_end = pos + size.to_int()
    if asf_guid_is(bytes, pos, asf_guid_file_header) {
      if body_end - body < 76 {
        return None
      }
      preroll = asf_u32(bytes, body + 56)
      min_packet = asf_u32(bytes, body + 68)
      packet_size = asf_u32(bytes, body + 72)
    } else if asf_guid_is(bytes, pos, asf_guid_stream_header) {
      // Stream Properties: type GUID, error correction GUID, time span (8),
      // type-specific data length (4), error correction data length (4),
      // stream number flags (2)
      if body_end - body < 16 + 16 + 8 + 8 + 2 {
        return None
      }
      let number = asf_u16(bytes, body + 16 + 16 + 8 + 8) & 0x7F
      let wav = body + 16 + 16 + 8 + 8 + 2 + 4
      let kind = if asf_guid_is(bytes, body, asf_guid_audio_stream) {
        "audio"
      } else if asf_guid_is(bytes, body, asf_guid_video_stream) ||
        asf_guid_is(bytes, body, asf_guid_jfif_media) {
        "video"
      } else if asf_guid_is(bytes, body, asf_guid_command_stream) ||
        asf_guid_is(bytes, body, asf_guid_ext_stream_embed) {
        "data"
      } else {
        // an unknown stream type makes no stream
        pos = body_end
        continue
      }
      // the video media object header: width, height, panes (2), depth (2),
      // then the BMP tag
      // a video stream's BMP tag, an audio stream's WAVE format tag
      let tag = if kind == "video" && wav + 16 <= body_end {
        asf_u32(bytes, wav + 27)
      } else if kind == "audio" && wav + 2 <= body_end {
        asf_u16(bytes, wav)
      } else {
        -1
      }
      streams.push({
        number,
        kind,
        codec_tag: tag,
        sample_rate: if kind == "audio" && wav + 8 <= body_end {
          asf_u32(bytes, wav + 4)
        } else {
          0
        },
        frame_len: probe_asf_wma_frame_len(bytes, wav, body_end, tag),
        extensions: extensions[number].copy(),
        obj_size: 0,
        frag_offset: 0,
        pts: PROBE_NOPTS,
        dts: PROBE_NOPTS,
        key: false,
        pos: 0,
      })
    } else if asf_guid_is(bytes, pos, asf_guid_ext_stream_header) {
      // start and end time, eight 4-byte fields, stream number (2), language
      // index (2), average frame time (8), name count (2), extension count
      if body_end - body < 64 {
        return None
      }
      let number = asf_u16(bytes, body + 48)
      let mut names = asf_u16(bytes, body + 60)
      let ext_count = asf_u16(bytes, body + 62)
      let mut q = body + 64
      while names > 0 && q + 4 <= body_end {
        q = q + 4 + asf_u16(bytes, q + 2)
        names = names - 1
      }
      let list : Array[(Int32, Int32)] = []
      for _ in 0..<ext_count {
        // GUID, data length (2), data length (4)
        if q + 22 > body_end {
          break
        }
        list.push((bytes[q].to_int(), asf_u16(bytes, q + 16)))
        q = q + 22 + asf_u32(bytes, q + 18)
      }
      if number < 128 {
        extensions[number] = list
      }
    }
    pos = body_end
  }
  Some((streams, preroll, min_packet, packet_size, header_end))
}

///|
fn probe_packets_asf(bytes : Bytes) -> ProbePackets? {
  let n = bytes.length()
  let (streams, preroll, min_packet, packet_size, header_end) = match
    probe_asf_header(bytes) {
    Some(header) => header
    None => return None
  }
  // the Data Object follows the header objects
  let mut data_start = -1
  let mut data_end = n
  let mut obj = header_end
  while obj + 26 <= n {
    let size = asf_u64(bytes, obj + 16)
    if asf_guid_is(bytes, obj, asf_guid_data_header) {
      // the 50 bytes of the Data Object header precede the first packet
      data_start = obj + 50
      let declared = obj.to_int64() + size
      if declared < n.to_int64() {
        data_end = declared.to_int()
      }
      break
    }
    if size < 24L || obj.to_int64() + size > n.to_int64() {
      break
    }
    obj = obj + size.to_int()
  }
  if data_start < 0 ||
    data_start > data_end ||
    packet_size <= 0 ||
    packet_size >= 1 << 29 {
    return None
  }
  let packets : Array[ProbePacket] = []
  // `asf_reset_header`
  let mut ts_is_pts = false
  let mut packet_pos = data_start
  let mut frag_timestamp = 0L
  // The parser of a codec releases a frame only at the start of the next
  // one (AVSTREAM_PARSE_FULL_ONCE), so the demuxer's packet comes out after
  // the packets read up to the next one of its stream: hold it back until
  // then
  let held : Array[ProbePacket?] = Array::makei(streams.length(), _ => None)
  let demuxed : Array[ProbePacket] = []
  let mut p = data_start
  while p < data_end {
    let state = probe_asf_one_packet(
      bytes, p, data_end, packet_size, min_packet, preroll, streams, demuxed, ts_is_pts,
      packet_pos, frag_timestamp,
    )
    ts_is_pts = state.0
    packet_pos = state.1
    frag_timestamp = state.2
    p = p + packet_size
  }
  for packet in demuxed {
    let stream = packet.stream_index
    if probe_asf_parsed(streams[stream]) {
      let previous = held[stream]
      held[stream] = Some(packet)
      match previous {
        Some(kept) => packets.push(kept)
        None => ()
      }
    } else {
      packets.push(packet)
    }
  }
  for h in held {
    match h {
      Some(packet) => packets.push(packet)
      None => ()
    }
  }
  Some({
    time_bases: [
      for _ in streams => (1L, 1000L)
    ],
    packets,
    bit_rates: [
      for _ in streams => 0L
    ],
    extradata_sizes: [
      for _ in streams => 0
    ],
    codec_types: [
      for s in streams => s.kind
    ],
    chapters: None,
  })
}

///|
/// One ASF data packet (`asf_get_packet` then `asf_parse_packet` until the
/// packet is spent): the media objects it completes go to `packets`. A
/// malformed packet is abandoned, as the demuxer does with its error paths;
/// the remaining state is `(ts_is_pts, packet_pos, frag_timestamp)`.
fn probe_asf_one_packet(
  bytes : Bytes,
  start : Int32,
  data_end : Int32,
  packet_size : Int32,
  min_packet : Int32,
  preroll : Int32,
  streams : Array[ProbeAsfStream],
  packets : Array[ProbePacket],
  ts_is_pts : Bool,
  packet_pos : Int32,
  frag_timestamp : Int64,
) -> (Bool, Int32, Int64) {
  let n = bytes.length()
  if start + 11 > data_end || start + 11 > n {
    // nothing left to read from
    return (ts_is_pts, start, frag_timestamp)
  }
  let mut cur = start
  let mut ts_is_pts = ts_is_pts
  let mut packet_pos = packet_pos
  let mut frag_timestamp = frag_timestamp
  // asf_get_packet
  let mut rsize = 8
  let c = bytes[cur].to_int()
  cur = cur + 1
  if (c & 0x80) != 0 {
    // the optional ECC field: its length nibble counts the two ECC bytes,
    // which upstream reads and seeks back over
    rsize = rsize + 1 + (c & 0xF)
    cur = cur + (c & 0xF)
  }
  if cur + 2 > data_end || cur + 2 > n {
    return (ts_is_pts, start, frag_timestamp)
  }
  let flags = bytes[cur].to_int()
  let property = bytes[cur + 1].to_int()
  cur = cur + 2
  let length_type = (flags >> 5) & 3
  let pad_type = (flags >> 3) & 3
  let packet_length = probe_asf_field(bytes, cur, length_type, packet_size)
  cur = cur + probe_asf_field_width(length_type)
  // the sequence field is ignored
  cur = cur + probe_asf_field_width((flags >> 1) & 3)
  let mut padding = probe_asf_field(bytes, cur, pad_type, 0)
  cur = cur + probe_asf_field_width(pad_type)
  rsize = rsize +
    probe_asf_field_width(length_type) +
    probe_asf_field_width((flags >> 1) & 3) +
    probe_asf_field_width(pad_type)
  if packet_length == 0 || packet_length >= 1 << 29 || padding >= packet_length {
    return (ts_is_pts, start, frag_timestamp)
  }
  let packet_timestamp = asf_u32(bytes, cur).to_int64()
  cur = cur + 6
  let mut segments = 1
  let mut segsizetype = 0x80
  if (flags & 0x01) != 0 {
    segsizetype = bytes[cur].to_int()
    cur = cur + 1
    rsize = rsize + 1
    segments = segsizetype & 0x3F
  }
  if rsize > packet_length - padding {
    return (ts_is_pts, start, frag_timestamp)
  }
  let mut size_left = packet_length - padding - rsize
  if packet_length < min_packet {
    padding = padding + min_packet - packet_length
  }
  // asf_parse_packet
  let mut time_start = 0
  let mut time_delta = 0
  let mut multi_size = 0
  // the facts of the frame header in force (`asf->packet_*`)
  let mut stream = -1
  let mut key_frame = 0
  let mut replic = 0
  let mut frag_offset = 0
  let mut frag_size = 0
  let mut obj_size = 0
  for ;; {
    if size_left < 6 || (segments < 1 && time_start == 0) {
      // skip the rest and the padding: the next packet starts here
      cur = cur + size_left + padding
      packet_pos = cur
      return (ts_is_pts, packet_pos, frag_timestamp)
    }
    if time_start == 0 {
      // asf_read_frame_header
      segments = segments - 1
      let num = bytes[cur].to_int()
      cur = cur + 1
      key_frame = num >> 7
      stream = -1
      for i, s in streams {
        if s.number == (num & 0x7F) {
          stream = i
        }
      }
      // the sequence field is ignored
      cur = cur + probe_asf_field_width((property >> 4) & 3)
      frag_offset = probe_asf_field(bytes, cur, (property >> 2) & 3, 0)
      cur = cur + probe_asf_field_width((property >> 2) & 3)
      replic = probe_asf_field(bytes, cur, property & 3, 0)
      cur = cur + probe_asf_field_width(property & 3)
      rsize = 1 +
        probe_asf_field_width((property >> 4) & 3) +
        probe_asf_field_width((property >> 2) & 3) +
        probe_asf_field_width(property & 3)
      let mut header_ok = rsize + replic <= size_left
      if header_ok && replic >= 8 {
        // the replicated data: object size, timestamp, the payload
        // extensions of the stream
        let end = cur + replic
        frag_timestamp = asf_u32(bytes, cur + 4).to_int64()
        obj_size = asf_u32(bytes, cur)
        header_ok = obj_size < 1 << 24
        cur = cur + 8
        if header_ok && stream >= 0 {
          for ext in streams[stream].extensions {
            let mut size = ext.1
            if size == 0xFFFF {
              size = asf_u16(bytes, cur)
              cur = cur + 2
            }
            let payend = cur + size
            if payend > end {
              break
            }
            // extension 0x2A carries the presentation time in 100 ns units
            // (all bits set when unset); from then on a fragment timestamp
            // is a presentation time
            if ext.0 == 0x2A && size >= 24 {
              let ts0 = asf_u64(bytes, cur + 8)
              frag_timestamp = if ts0 == -1L {
                PROBE_NOPTS
              } else {
                ts0 / 10000L
              }
              ts_is_pts = true
            }
            cur = payend
          }
        }
        cur = end
        rsize = rsize + replic
      } else if header_ok && replic == 1 {
        // several payloads: the fragment offset field is their start time
        time_start = frag_offset
        frag_offset = 0
        frag_timestamp = packet_timestamp
        time_delta = bytes[cur].to_int()
        cur = cur + 1
        rsize = rsize + 1
      } else if header_ok {
        header_ok = replic == 0
      }
      if header_ok {
        if (flags & 0x01) != 0 {
          frag_size = probe_asf_field(bytes, cur, segsizetype >> 6, 0)
          cur = cur + probe_asf_field_width(segsizetype >> 6)
          rsize = rsize + probe_asf_field_width(segsizetype >> 6)
          if rsize > size_left {
            header_ok = false
          } else if frag_size > size_left - rsize {
            // the last payload may run into the padding
            if frag_size > size_left - rsize + padding {
              header_ok = false
            } else {
              let diff = frag_size - (size_left - rsize)
              size_left = size_left + diff
              padding = padding - diff
            }
          }
        } else {
          frag_size = size_left - rsize
        }
      }
      if header_ok && replic == 1 {
        multi_size = frag_size
        header_ok = multi_size <= size_left
      }
      if !header_ok {
        time_start = 0
        segments = 0
        continue
      }
      size_left = size_left - rsize
      if stream < 0 {
        // a payload of a stream without stream properties
        time_start = 0
        cur = cur + frag_size
        size_left = size_left - frag_size
        continue
      }
    }
    let st = streams[stream]
    if st.frag_offset == 0 && frag_offset != 0 {
      // a fragment without its start is dropped
      time_start = 0
      cur = cur + multi_size.max(0)
      size_left = size_left - multi_size.max(0)
      continue
    }
    if replic == 1 {
      // one length-prefixed payload
      frag_timestamp = time_start.to_int64()
      time_start = time_start + time_delta
      obj_size = bytes[cur].to_int()
      frag_size = obj_size
      cur = cur + 1
      size_left = size_left - 1
      multi_size = multi_size - 1
      if multi_size < obj_size {
        time_start = 0
        cur = cur + multi_size
        size_left = size_left - multi_size
        continue
      }
      multi_size = multi_size - obj_size
    }
    if st.obj_size != obj_size || st.frag_offset + frag_size > st.obj_size {
      // a new media object takes the facts of its first fragment
      st.obj_size = obj_size
      st.frag_offset = 0
      st.pts = PROBE_NOPTS
      st.dts = PROBE_NOPTS
      if frag_timestamp != PROBE_NOPTS {
        let stamp = frag_timestamp - preroll.to_int64()
        if ts_is_pts {
          st.pts = stamp
        } else {
          st.dts = stamp
        }
      }
      st.key = key_frame == 1 || st.kind == "audio"
      st.pos = packet_pos
    }
    size_left = size_left - frag_size
    if size_left < 0 {
      continue
    }
    if frag_offset >= st.obj_size || frag_size > st.obj_size - frag_offset {
      continue
    }
    // a fragment cut by the end of the file completes a shorter object
    let available = (data_end - cur).min(n - cur)
    let read = if frag_size < available { frag_size } else { available }
    st.frag_offset = st.frag_offset + read
    cur = cur + frag_size
    if st.frag_offset == st.obj_size {
      // `compute_pkt_fields`: a stream without a parser presents at its
      // decoding time; one with a parser (H.264) keeps the presentation
      // time the parser leaves, i.e. none until it has seen the next frame
      let mut pts = st.pts
      let mut dts = st.dts
      if dts == PROBE_NOPTS && pts != PROBE_NOPTS {
        dts = pts
      }
      if pts == PROBE_NOPTS && !probe_asf_parsed(st) {
        pts = dts
      }
      packets.push({
        stream_index: stream,
        pts,
        dts,
        // `compute_frame_duration`: the decoder's frame length on the
        // sample rate, in the stream's time base
        duration: if st.frame_len > 0 && st.sample_rate > 0 {
          st.frame_len.to_int64() * 1000L / st.sample_rate.to_int64()
        } else {
          PROBE_NOPTS
        },
        size: st.obj_size,
        pos: st.pos.to_int64(),
        keyframe: st.key,
        discard_padding: 0L,
        skip_samples: 0L,
        strings_metadata: false,
        discard: false,
      })
      st.obj_size = 0
      st.frag_offset = 0
    }
  }
}
