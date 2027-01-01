///|
/// The bytes of a little-endian 32-bit value.
fn probe_asf_test_u32(value : Int32) -> Array[Byte] {
  [
    (value & 0xFF).to_byte(),
    ((value >> 8) & 0xFF).to_byte(),
    ((value >> 16) & 0xFF).to_byte(),
    ((value >> 24) & 0xFF).to_byte(),
  ]
}

///|
/// The bytes of a little-endian 16-bit value.
fn probe_asf_test_u16(value : Int32) -> Array[Byte] {
  [(value & 0xFF).to_byte(), ((value >> 8) & 0xFF).to_byte()]
}

///|
/// An ASF object: its GUID, size and body.
fn probe_asf_test_object(guid : Bytes, body : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  for b in guid {
    out.push(b)
  }
  let size = 24 + body.length()
  out.append(probe_asf_test_u32(size))
  out.append(probe_asf_test_u32(0))
  out.append(body)
  out
}

///|
/// An ASF file: a video stream (number 0) and an audio stream (number 1)
/// in its header, `packet_size` byte data packets and the given preroll in
/// milliseconds, followed by the data packets.
fn probe_asf_test_file(
  packet_size : Int32,
  preroll : Int32,
  packets : Array[Bytes],
) -> Bytes {
  probe_asf_test_file_audio(packet_size, preroll, 1, 0, packets)
}

///|
/// `probe_asf_test_file` with the audio stream's WAVE format `tag` and
/// sample `rate` (0: a zero rate).
fn probe_asf_test_file_audio(
  packet_size : Int32,
  preroll : Int32,
  tag : Int32,
  rate : Int32,
  packets : Array[Bytes],
) -> Bytes {
  let out : Array[Byte] = []
  // File Properties: file id, file size, creation date, packet count, play
  // and send duration, preroll, flags, minimum and maximum packet size
  let file_props : Array[Byte] = []
  for _ in 0..<56 {
    file_props.push(0)
  }
  file_props.append(probe_asf_test_u32(preroll))
  for _ in 0..<8 {
    file_props.push(0)
  }
  file_props.append(probe_asf_test_u32(packet_size))
  file_props.append(probe_asf_test_u32(packet_size))
  file_props.append(probe_asf_test_u32(0))
  // Stream Properties: type GUID, error correction GUID, time offset, data
  // lengths, the stream number; a video one carries the BMP header with
  // its tag, an audio one the WAVE format tag
  let stream_props = fn(audio : Bool, number : Int32) -> Array[Byte] {
    let _ = rate
    let body : Array[Byte] = []
    body.append(
      (if audio { asf_guid_audio_stream } else { asf_guid_video_stream }).to_array(),
    )
    for _ in 0..<16 {
      body.push(0)
    }
    for _ in 0..<8 {
      body.push(0)
    }
    let wav = if audio { 18 } else { 51 }
    body.append(probe_asf_test_u32(wav))
    body.append(probe_asf_test_u32(0))
    body.append(probe_asf_test_u16(number))
    body.append(probe_asf_test_u32(0))
    if audio {
      body.append(probe_asf_test_u16(tag))
      body.append(probe_asf_test_u16(1))
      body.append(probe_asf_test_u32(rate))
      for _ in 0..<10 {
        body.push(0)
      }
    } else {
      for _ in 0..<27 {
        body.push(0)
      }
      // the BMP tag "H264" keeps the presentation time for the decoder
      body.append(b"H264".to_array())
      for _ in 0..<20 {
        body.push(0)
      }
    }
    probe_asf_test_object(asf_guid_stream_header, body)
  }
  let header : Array[Byte] = []
  header.append(probe_asf_test_u32(3))
  header.append([0x01, 0x02])
  header.append(probe_asf_test_object(asf_guid_file_header, file_props))
  header.append(stream_props(false, 0))
  header.append(stream_props(true, 1))
  let header_object = probe_asf_test_object(asf_guid_header, header)
  out.append(header_object)
  // the Data Object: its GUID, size, packet count and reserved fields
  let mut data_size = 50
  for p in packets {
    data_size = data_size + p.length()
  }
  out.append(asf_guid_data_header.to_array())
  out.append(probe_asf_test_u32(data_size))
  out.append(probe_asf_test_u32(0))
  out.append(probe_asf_test_u32(packets.length()))
  out.append(probe_asf_test_u32(0))
  for _ in 0..<18 {
    out.push(0)
  }
  for p in packets {
    for b in p {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
/// One ASF data packet of `packet_size` bytes with the given payloads
/// `(number, key, object size, timestamp, fragment offset, data)`: the ECC
/// field, flags with a segment size type, property 0x5D (a sequence byte, a
/// 32-bit fragment offset, an 8-byte replicated data record), then each
/// payload's frame header and `data` bytes.
fn probe_asf_test_packet(
  packet_size : Int32,
  packet_timestamp : Int32,
  payloads : Array[(Int32, Bool, Int32, Int32, Int32, Bytes)],
) -> Bytes {
  let out : Array[Byte] = [0x82, 0, 0, 0x01, 0x5D]
  out.append(probe_asf_test_u32(packet_timestamp))
  out.append(probe_asf_test_u16(0))
  // segment size type 2 (16 bits), then the segment count
  out.push((0x80 | payloads.length()).to_byte())
  for payload in payloads {
    let (number, key, obj_size, timestamp, frag_offset, data) = payload
    out.push((number | (if key { 0x80 } else { 0 })).to_byte())
    out.push(0)
    out.append(probe_asf_test_u32(frag_offset))
    out.push(8)
    out.append(probe_asf_test_u32(obj_size))
    out.append(probe_asf_test_u32(timestamp))
    out.append(probe_asf_test_u16(data.length()))
    for b in data {
      out.push(b)
    }
  }
  let mut used = out.length()
  while used < packet_size {
    out.push(0)
    used = used + 1
  }
  Bytes::from_array(out)
}

///|
test "packets: ASF media objects on the millisecond time base" {
  // one packet with an audio object (key, ts = preroll) and a video object
  // of 4 bytes; then a packet with a 2-byte one
  let first = probe_asf_test_packet(96, 100, [
    (1, true, 4, 100, 0, Bytes::from_array([1, 2, 3, 4])),
    (0, false, 2, 140, 0, Bytes::from_array([5, 6])),
  ])
  let second = probe_asf_test_packet(96, 180, [
    (0, false, 2, 180, 0, Bytes::from_array([9, 9])),
  ])
  let file = probe_asf_test_file(96, 100, [first, second])
  let index = probe_packets(file).unwrap()
  assert_eq(index.codec_types, ["video", "audio"])
  assert_eq(index.time_bases, [(1L, 1000L), (1L, 1000L)])
  assert_eq(index.packets.length(), 3)
  let audio = index.packets[0]
  assert_eq(audio.stream_index, 1)
  // the timestamp less the preroll
  assert_eq(audio.dts, 0L)
  assert_eq(audio.pts, 0L)
  assert_eq(audio.size, 4)
  assert_eq(audio.duration, PROBE_NOPTS)
  assert_true(audio.keyframe)
  // the data packets start after the header and the 50-byte data object
  // header; `pos` is the start of the ASF packet the object began in
  let data_start = (file.length() - 192).to_int64()
  assert_eq(audio.pos, data_start)
  let video = index.packets[1]
  assert_eq(video.stream_index, 0)
  // an H.264 stream goes through a parser: it keeps the parsing time and
  // presents no time of its own
  assert_eq(video.pts, PROBE_NOPTS)
  assert_eq(video.dts, 40L)
  assert_false(video.keyframe)
  // the H.264 packet comes out when the next one of its stream arrives
  let last = index.packets[2]
  assert_eq(last.dts, 80L)
  assert_eq(last.pos, data_start + 96L)
}

///|
test "packets: ASF fragments of one media object across data packets" {
  let first = probe_asf_test_packet(96, 500, [
    (0, true, 10, 500, 0, Bytes::from_array([1, 2, 3, 4])),
  ])
  // the second fragment: offset 4, the remaining 6 bytes
  let second = probe_asf_test_packet(96, 540, [
    (0, true, 10, 540, 4, Bytes::from_array([5, 6, 7, 8, 9, 10])),
  ])
  let file = probe_asf_test_file(96, 400, [first, second])
  let index = probe_packets(file).unwrap()
  assert_eq(index.packets.length(), 1)
  let video = index.packets[0]
  assert_eq(video.size, 10)
  // the first fragment states the time and the packet
  assert_eq(video.dts, 100L)
  assert_eq(video.pos, (file.length() - 192).to_int64())
  assert_true(video.keyframe)
}

///|
test "packets: ASF input this index rejects" {
  // an ASF header whose size is not a header
  let broken : Array[Byte] = []
  for b in asf_guid_header {
    broken.push(b)
  }
  for _ in 0..<14 {
    broken.push(0)
  }
  assert_true(probe_packets(Bytes::from_array(broken)) is None)
}

///|
test "packets: an ASF WMA stream states its frame length and packet duration" {
  let packet = probe_asf_test_packet(96, 100, [
    (1, true, 4, 100, 0, Bytes::from_array([1, 2, 3, 4])),
  ])
  // the PCM audio stream of the plain test file states no frame length
  let pcm = probe_asf_test_file(96, 100, [packet])
  assert_true(probe_asf_wma_stream(pcm) is None)
  // a WMA v2 stream (WAVE tag 0x161) at 44100 Hz: 2048 samples a frame
  let wma = probe_asf_test_file_audio(96, 100, 0x161, 44100, [packet])
  let (frame_len, stream) = probe_asf_wma_stream(wma).unwrap()
  assert_eq(frame_len, 2048)
  // the video stream is the first, the audio one the second
  assert_eq(stream, 1)
  assert_eq(probe_packets(wma).unwrap().packets[0].duration, 46L)
  // WMA v1 at 22050 Hz: 2048 as well; at 16000 Hz 512
  assert_eq(
    probe_asf_wma_stream(
      probe_asf_test_file_audio(96, 100, 0x160, 16000, [packet]),
    ).unwrap().0,
    512,
  )
}
