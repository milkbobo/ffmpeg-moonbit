///|
/// Minimal ASF (Advanced Systems Format) demuxer and WMA v1/v2 decoder entry
/// for the restricted package. Parses File Properties, WAVEFORMATEX audio
/// Stream Properties and Data Object packets (EC correction flags, payload
/// fragments, replicated/multi-payload headers), assembling each media object
/// into one WMA packet.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
let asf_guid_header : Bytes = b"\x30\x26\xB2\x75\x8E\x66\xCF\x11\xA6\xD9\x00\xAA\x00\x62\xCE\x6C"

///|
let asf_guid_file_header : Bytes = b"\xA1\xDC\xAB\x8C\x47\xA9\xCF\x11\x8E\xE4\x00\xC0\x0C\x20\x53\x65"

///|
let asf_guid_stream_header : Bytes = b"\x91\x07\xDC\xB7\xB7\xA9\xCF\x11\x8E\xE6\x00\xC0\x0C\x20\x53\x65"

///|
let asf_guid_data_header : Bytes = b"\x36\x26\xB2\x75\x8E\x66\xCF\x11\xA6\xD9\x00\xAA\x00\x62\xCE\x6C"

///|
let asf_guid_audio_stream : Bytes = b"\x40\x9E\x69\xF8\x4D\x5B\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|
let asf_guid_video_stream : Bytes = b"\xC0\xEF\x19\xBC\x4D\x5B\xCF\x11\xA8\xFD\x00\x80\x5F\x5C\x44\x2B"

///|
fn asf_u16(data : Bytes, off : Int) -> Int {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn asf_u32(data : Bytes, off : Int) -> Int {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
fn asf_u64(data : Bytes, off : Int) -> Int64 {
  asf_u32(data, off).to_int64() | (asf_u32(data, off + 4).to_int64() << 32)
}

///|
fn asf_guid_is(data : Bytes, off : Int, guid : Bytes) -> Bool {
  for i in 0..<16 {
    if data[off + i] != guid[i] {
      return false
    }
  }
  true
}

///|
priv struct AsfWmaTrack {
  stream_number : Int
  codec : String
  codec_tag : Int
  is_video : Bool
  width : Int
  height : Int
  sample_rate : Int
  channels : Int
  bit_rate : Int
  block_align : Int
  extradata : Bytes
}

///|
/// One complete assembled media object for a matched WMA track.
priv struct AsfWmaPacket {
  stream_index : Int
  data : Bytes
}

///|
/// Parse an audio (WMA v1/v2) or video (WMV1/WMV2) Stream Properties object.
fn asf_parse_stream_properties(
  data : Bytes,
  body : Int,
  size : Int,
) -> AsfWmaTrack? {
  if size < 16 + 16 + 8 + 8 + 2 + 4 {
    return None
  }
  let type_specific_size = asf_u32(data, body + 16 + 16 + 8)
  let flags = asf_u16(data, body + 16 + 16 + 8 + 8)
  let stream_number = flags & 0x7F
  let wav = body + 16 + 16 + 8 + 8 + 2 + 4
  if asf_guid_is(data, body, asf_guid_video_stream) {
    if size < 54 + 51 || wav + 51 > body + size {
      return None
    }
    let tag_bytes = data[wav + 27:wav + 31]
    let codec = if tag_bytes == b"WMV1"[:] {
      "wmv1"
    } else if tag_bytes == b"WMV2"[:] {
      "wmv2"
    } else if tag_bytes == b"MP42"[:] || tag_bytes == b"DIV2"[:] {
      "msmpeg4v2"
    } else if tag_bytes == b"MP43"[:] ||
      tag_bytes == b"DIV3"[:] ||
      tag_bytes == b"DIV4"[:] ||
      tag_bytes == b"DIV5"[:] ||
      tag_bytes == b"DIV6"[:] {
      "msmpeg4v3"
    } else {
      return None
    }
    let size_x = asf_u32(data, wav + 11)
    let extra = if size_x > 40 &&
      body.to_int64() + size.to_int64() >=
      wav.to_int64() + 51 + (size_x - 40).to_int64() {
      data[wav + 51:wav + 51 + size_x - 40].to_owned()
    } else {
      Bytes::from_array([])
    }
    return Some({
      stream_number,
      codec,
      codec_tag: asf_u32(data, wav + 27),
      is_video: true,
      width: asf_u32(data, wav + 15),
      height: asf_u32(data, wav + 19),
      sample_rate: 0,
      channels: 0,
      bit_rate: 0,
      block_align: 0,
      extradata: extra,
    })
  }
  if !asf_guid_is(data, body, asf_guid_audio_stream) {
    return None
  }
  if size < 16 + 16 + 8 + 8 + 2 + 4 + 16 {
    return None
  }
  if type_specific_size < 16 || wav + type_specific_size > body + size {
    return None
  }
  let format_tag = asf_u16(data, wav)
  if format_tag != 0x160 && format_tag != 0x161 && format_tag != 0x000A &&
    format_tag != 0x0162 && format_tag != 0x0163 {
    return None
  }
  let codec = if format_tag == 0x160 {
    "wmav1"
  } else if format_tag == 0x161 {
    "wmav2"
  } else if format_tag == 0x000A {
    "wmavoice"
  } else if format_tag == 0x0162 {
    "wmapro"
  } else {
    "wmalossless"
  }
  let channels = asf_u16(data, wav + 2)
  let sample_rate = asf_u32(data, wav + 4)
  let avg_bytes = asf_u32(data, wav + 8)
  let block_align = asf_u16(data, wav + 12)
  let mut extra_start = wav + 16
  if type_specific_size >= 18 {
    let cb_size = asf_u16(data, wav + 16)
    extra_start = wav + 18
    if cb_size + 18 > type_specific_size {
      extra_start = wav + 16
    }
  }
  let extra_end = if extra_start < wav + type_specific_size {
    wav + type_specific_size
  } else {
    extra_start
  }
  Some({
    stream_number,
    codec,
    codec_tag: format_tag,
    is_video: false,
    width: 0,
    height: 0,
    sample_rate,
    channels,
    bit_rate: avg_bytes * 8,
    block_align,
    extradata: data[extra_start:extra_end].to_owned(),
  })
}

///|
priv struct AsfCursor {
  mut pos : Int
}

///|
fn asf_read_field(
  data : Bytes,
  cur : AsfCursor,
  code : Int,
  value : Int,
  limit : Int,
) -> Int raise {
  let width = match code & 3 {
    1 => 1
    2 => 2
    3 => 4
    _ => 0
  }
  guard cur.pos + width <= limit else {
    fail("restricted: truncated ASF field")
  }
  let p = cur.pos
  let v = match code & 3 {
    1 => data[p].to_int()
    2 => asf_u16(data, p)
    3 => asf_u32(data, p)
    _ => value
  }
  cur.pos += width
  v
}

///|
fn asf_parse_one_packet(
  data : Bytes,
  start : Int,
  packet_size : Int,
  data_end : Int,
  tracks : Array[AsfWmaTrack],
  packets : Array[AsfWmaPacket],
  pending : Array[Array[Byte]?],
  pending_off : Array[Int],
  pending_filled : Array[Array[Bool]],
) -> Unit raise {
  let limit = (start + packet_size).min(data_end).min(data.length())
  let cur = AsfCursor::{ pos: start }
  guard cur.pos + 8 <= limit else { fail("restricted: truncated ASF packet") }
  let c = data[cur.pos].to_int()
  cur.pos += 1
  let mut packet_flags = 0
  let mut packet_property = 0
  if (c & 0x80) != 0 {
    if c == 0x82 {
      guard cur.pos + 2 <= limit else { fail("restricted: truncated ASF ECC") }
      guard data[cur.pos].to_int() == 0 && data[cur.pos + 1].to_int() == 0 else {
        fail("restricted: unsupported ASF ECC")
      }
      cur.pos += 2
    } else {
      fail("restricted: unsupported ASF ECC")
    }
    guard cur.pos + 2 <= limit else { fail("restricted: truncated ASF packet flags") }
    packet_flags = data[cur.pos].to_int()
    packet_property = data[cur.pos + 1].to_int()
    cur.pos += 2
  } else {
    packet_flags = c
    guard cur.pos + 1 <= limit else { fail("restricted: truncated ASF packet flags") }
    packet_property = data[cur.pos].to_int()
    cur.pos += 1
  }
  let length_type = (packet_flags >> 5) & 3
  let seq_type = (packet_flags >> 1) & 3
  let pad_type = (packet_flags >> 3) & 3
  let packet_length = asf_read_field(
    data, cur, length_type, packet_size, limit,
  )
  let _ = asf_read_field(data, cur, seq_type, 0, limit)
  let padding = asf_read_field(data, cur, pad_type, 0, limit)
  guard packet_length > 0 && packet_length <= packet_size &&
    padding < packet_length else {
    fail("restricted: invalid ASF packet length")
  }
  guard cur.pos + 6 <= limit else { fail("restricted: truncated ASF header") }
  cur.pos += 6
  let mut segments = 1
  let mut segsizetype = 0x80
  if (packet_flags & 0x01) != 0 {
    guard cur.pos < limit else { fail("restricted: truncated ASF segments") }
    segsizetype = data[cur.pos].to_int()
    cur.pos += 1
    segments = segsizetype & 0x3F
  }
  let header_end = cur.pos
  let packet_end = (start + packet_length - padding).min(limit)
  let mut left = packet_end - header_end
  guard left >= 0 else { fail("restricted: invalid ASF packet header") }
  let mut multi_size = 0
  while segments > 0 && left >= 3 && cur.pos < limit {
    segments -= 1
    if cur.pos + 2 > packet_end {
      break
    }
    let stream_byte = data[cur.pos].to_int()
    cur.pos += 1
    let stream_number = stream_byte & 0x7F
    let _ = asf_read_field(
      data, cur, (packet_property >> 4) & 3, 0, packet_end,
    )
    let frag_offset = asf_read_field(
      data, cur, (packet_property >> 2) & 3, 0, packet_end,
    )
    let replic_size = asf_read_field(
      data, cur, packet_property & 3, 0, packet_end,
    )
    let mut obj_size = 0
    if replic_size >= 8 {
      guard cur.pos + 8 <= packet_end else {
        fail("restricted: truncated ASF replicated data")
      }
      obj_size = asf_u32(data, cur.pos)
      let rep_end = cur.pos + replic_size
      guard rep_end <= packet_end else {
        fail("restricted: truncated ASF replicated data")
      }
      cur.pos = rep_end
    } else if replic_size == 1 {
      guard cur.pos < packet_end else {
        fail("restricted: truncated ASF multi-payload header")
      }
      cur.pos += 1
    } else if replic_size != 0 {
      fail("restricted: unsupported ASF replicated data size")
    }
    guard cur.pos <= packet_end else {
      fail("restricted: ASF payload header overflow")
    }
    let mut frag_size = left - (cur.pos - header_end)
    if (packet_flags & 0x01) != 0 {
      frag_size = asf_read_field(
        data, cur, segsizetype >> 6, 0, packet_end,
      )
    }
    if replic_size == 1 {
      multi_size = frag_size
      if cur.pos >= packet_end {
        break
      }
      let mut multi_left = multi_size
      while multi_left > 0 && cur.pos < packet_end {
        let sub_len = data[cur.pos].to_int()
        cur.pos += 1
        multi_left -= 1
        if sub_len > multi_left || cur.pos + sub_len > packet_end {
          cur.pos += multi_left
          break
        }
        let sub = data[cur.pos:cur.pos + sub_len].to_owned()
        cur.pos += sub_len
        multi_left -= sub_len
        let mut stream_index = -1
        for t in 0..<tracks.length() {
          if tracks[t].stream_number == stream_number {
            stream_index = t
          }
        }
        if stream_index >= 0 {
          packets.push({ stream_index, data: sub })
        }
      }
      left = packet_end - cur.pos
      continue
    }
    guard obj_size > 0 && obj_size <= (1 << 24) else {
      fail("restricted: invalid ASF media object size")
    }
    guard frag_offset >= 0 && frag_size >= 0 &&
      frag_offset + frag_size <= obj_size else {
      fail("restricted: invalid ASF fragment position")
    }
    guard cur.pos + frag_size <= packet_end else {
      fail("restricted: ASF fragment exceeds packet")
    }
    let mut stream_index = -1
    for t in 0..<tracks.length() {
      if tracks[t].stream_number == stream_number {
        stream_index = t
      }
    }
    if stream_index >= 0 {
      let current = pending[stream_index]
      let need_new = match current {
        None => true
        Some(buf) => buf.length() != obj_size
      }
      let target = if need_new {
        let buf : Array[Byte] = Array::make(obj_size, b'\x00')
        pending[stream_index] = Some(buf)
        pending_filled[stream_index] = Array::make(obj_size, false)
        pending_off[stream_index] = 0
        buf
      } else {
        match pending[stream_index] {
          Some(buf) => buf
          None => fail("restricted: missing ASF fragment buffer")
        }
      }
      if frag_offset > pending_off[stream_index] {
        let filled = pending_filled[stream_index]
        let mut gap = pending_off[stream_index]
        while gap < frag_offset {
          if !filled[gap] {
            target[gap] = b'\x00'
            filled[gap] = true
          }
          gap += 1
        }
      }
      let filled = pending_filled[stream_index]
      let mut i = 0
      while i < frag_size {
        target[frag_offset + i] = data[cur.pos + i]
        filled[frag_offset + i] = true
        i += 1
      }
      cur.pos += frag_size
      pending_off[stream_index] = frag_offset + frag_size
      if pending_off[stream_index] == obj_size {
        packets.push({
          stream_index,
          data: Bytes::from_array(target),
        })
        pending[stream_index] = None
        pending_filled[stream_index] = []
        pending_off[stream_index] = 0
      } else if start + packet_size > data_end &&
        pending_off[stream_index] > 0 {
        let keep = pending_off[stream_index]
        packets.push({
          stream_index,
          data: Bytes::from_array(target[:keep]),
        })
        pending[stream_index] = None
        pending_filled[stream_index] = []
        pending_off[stream_index] = 0
      }
    } else {
      cur.pos += frag_size
    }
    left = packet_end - cur.pos
  }
}

///|
fn asf_decode_float_samples(
  frame : Array[Array[Double]],
  channels : Int,
  out : Array[Int32],
) -> Unit {
  if frame.length() < channels {
    return
  }
  let mut n = 0
  if channels > 0 {
    n = frame[0].length()
  }
  for i in 0..<n {
    for c in 0..<channels {
      let v = if i < frame[c].length() { frame[c][i] } else { 0.0 }
      let q = if v >= 1.0 {
        32767
      } else if v <= -1.0 {
        -32768
      } else {
        (v * 32768.0).round().to_int()
      }
      out.push(q)
    }
  }
}

///|
///|
priv struct AsfFile {
  packet_size : Int
  tracks : Array[AsfWmaTrack]
  data_start : Int
  data_size : Int64
  duration : Double
}

///|
/// Parse an ASF file's header objects and locate the Data Object.
fn asf_parse_file(data : Bytes) -> AsfFile raise {
  guard data.length() >= 30 && asf_guid_is(data, 0, asf_guid_header) else {
    fail("restricted: not an ASF file")
  }
  let header_size = asf_u64(data, 16)
  guard header_size >= 30L && header_size <= data.length().to_int64() else {
    fail("restricted: invalid ASF header size")
  }
  let num_objects = asf_u32(data, 24)
  let mut packet_size = 0
  let mut duration = 0.0
  let tracks : Array[AsfWmaTrack] = []
  let mut pos = 30
  for _ in 0..<num_objects {
    if pos.to_int64() + 24L > header_size {
      break
    }
    let guid = data[pos:pos + 16]
    let size = asf_u64(data, pos + 16)
    guard size >= 24L && pos.to_int64() + size <= data.length().to_int64() else {
      fail("restricted: invalid ASF header object size")
    }
    let body = pos + 24
    let body_size = size.to_int() - 24
    if guid == asf_guid_file_header[:] {
      if body_size >= 76 {
        let min_pkt = asf_u32(data, body + 68)
        let max_pkt = asf_u32(data, body + 72)
        packet_size = if max_pkt > 0 { max_pkt } else { min_pkt }
      }
      if body_size >= 80 && (asf_u32(data, body + 64) & 1) == 0 {
        let play_duration = asf_u64(data, body + 40)
        let preroll = asf_u64(data, body + 56)
        if play_duration > 0L {
          let seconds = play_duration.to_double() / 10000000.0 -
            preroll.to_double() / 1000.0
          if seconds > 0.0 {
            duration = seconds
          }
        }
      }
    } else if guid == asf_guid_stream_header[:] {
      match asf_parse_stream_properties(data, body, body_size) {
        Some(track) => tracks.push(track)
        None => ()
      }
    }
    pos += size.to_int()
  }
  let mut obj = header_size.to_int()
  let mut data_start = -1
  let mut data_size = 0L
  while obj + 24 <= data.length() {
    let guid = data[obj:obj + 16]
    let size = asf_u64(data, obj + 16)
    if size < 24L {
      break
    }
    if guid == asf_guid_data_header[:] {
      data_start = obj
      data_size = size
      break
    }
    if obj.to_int64() + size > data.length().to_int64() {
      break
    }
    obj += size.to_int()
  }
  guard data_start >= 0 && packet_size > 0 else {
    fail("restricted: ASF file has no data object or packet size")
  }
  { packet_size, tracks, data_start, data_size, duration }
}

///|
/// Assemble complete media objects for the selected tracks.
fn asf_collect_packets(
  data : Bytes,
  file : AsfFile,
  tracks : Array[AsfWmaTrack],
) -> Array[AsfWmaPacket] raise {
  guard !tracks.is_empty() else {
    fail("restricted: ASF track selection is empty")
  }
  let packets_start = file.data_start + 50
  let packets_end = if file.data_start.to_int64() + file.data_size >
    data.length().to_int64() {
    data.length()
  } else {
    (file.data_start.to_int64() + file.data_size).to_int()
  }
  guard packets_start <= packets_end else {
    fail("restricted: truncated ASF data object")
  }
  let packets : Array[AsfWmaPacket] = []
  let pending : Array[Array[Byte]?] = Array::makei(tracks.length(), _ => None)
  let pending_off = Array::make(tracks.length(), 0)
  let pending_filled : Array[Array[Bool]] = Array::makei(
    tracks.length(), _ => [],
  )
  let mut p = packets_start
  while p < packets_end {
    asf_parse_one_packet(
      data, p, file.packet_size, packets_end, tracks, packets,
      pending, pending_off, pending_filled,
    ) catch {
      _ => ()
    }
    p += file.packet_size
  }
  packets
}

///|
/// Decode an ASF file containing WMA v1 or WMA v2 audio to a 16-bit WAV.
/// Supports File/Stream Properties, Data Object packet fragments,
/// multi-payload packets and the WMA decoder's two-frame delay plus EOF
/// flush semantics. Other ASF stream types or codecs are ignored; an ASF
/// without a supported WMA audio stream is rejected.
pub fn wma_to_wav(data : Bytes) -> Bytes raise {
  let file = asf_parse_file(data)
  let audio_tracks : Array[AsfWmaTrack] = []
  for t in file.tracks {
    if !t.is_video && (t.codec == "wmav1" || t.codec == "wmav2") {
      audio_tracks.push(t)
    }
  }
  guard !audio_tracks.is_empty() else {
    fail("restricted: ASF file has no WMA v1/v2 audio stream")
  }
  let packets = asf_collect_packets(data, file, audio_tracks)
  let track = audio_tracks[0]
  guard track.channels > 0 && track.sample_rate > 0 &&
    track.block_align > 0 else {
    fail("restricted: ASF WMA stream has invalid parameters")
  }
  let version = if track.codec_tag == 0x160 { 1 } else { 2 }
  let extra = track.extradata
  let min_extra = if version == 1 { 4 } else { 6 }
  guard extra.length() >= min_extra else {
    fail("restricted: ASF WMA extradata is too short")
  }
  let flags2 = if version == 1 {
    extra[2].to_int() | (extra[3].to_int() << 8)
  } else {
    extra[4].to_int() | (extra[5].to_int() << 8)
  }
  let decoder = require(
    @audio_decode.wma_decoder_new(
      version, track.sample_rate, track.channels, track.bit_rate,
      track.block_align, flags2,
    ),
  )
  let frames : Array[Array[Array[Double]]] = []
  for pkt in packets {
    if pkt.stream_index == 0 {
      let decoded = require(decoder.decode_packet(pkt.data))
      frames.push(decoded)
    }
  }
  frames.push(require(decoder.decode_flush()))
  let samples : Array[Int32] = []
  let flen = frames.length()
  for fi in 2..<flen {
    asf_decode_float_samples(frames[fi], track.channels, samples)
  }
  guard !samples.is_empty() else {
    fail("restricted: ASF WMA stream has no audio samples")
  }
  acw_wav_from_samples(
    samples, 16, track.sample_rate, track.channels,
  )
}
