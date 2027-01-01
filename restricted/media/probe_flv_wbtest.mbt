///|
/// An FLV file body: the 9-byte header, `PreviousTagSize0`, then one tag per
/// `(type, dts, payload)` triple, each followed by its size.
fn probe_packets_test_flv(tags : Array[(Int32, Int32, Bytes)]) -> Bytes {
  let bytes : Array[Byte] = []
  let push24 = fn(value : Int32) -> Unit {
    bytes.push(((value >> 16) & 0xFF).to_byte())
    bytes.push(((value >> 8) & 0xFF).to_byte())
    bytes.push((value & 0xFF).to_byte())
  }
  for c in "FLV" {
    bytes.push(c.to_int().to_byte())
  }
  bytes.push(1)
  bytes.push(5)
  push24(0)
  bytes.push(9)
  push24(0)
  bytes.push(0)
  for tag in tags {
    let (kind, dts, payload) = tag
    bytes.push(kind.to_byte())
    push24(payload.length())
    push24(dts & 0xFFFFFF)
    bytes.push(((dts >> 24) & 0xFF).to_byte())
    push24(0)
    for b in payload {
      bytes.push(b)
    }
    // PreviousTagSize: 32 bits
    push24(0)
    bytes.push(payload.length().to_byte())
  }
  Bytes::from_array(bytes)
}

///|
test "packets: FLV tags on the millisecond time base, streams in tag order" {
  // the leading `onMetaData` script tag
  let meta : Array[Byte] = []
  meta.push(2)
  meta.push(0)
  meta.push(10)
  for c in "onMetaData" {
    meta.push(c.to_int().to_byte())
  }
  meta.push(0)
  meta.push(0)
  meta.push(9)
  // an AVC sequence header (keyframe, H.264, packet type 0): extradata
  let avc_header : Bytes = [0x17, 0, 0, 0, 0, 1, 2, 3]
  // an AAC sequence header: extradata
  let aac_header : Bytes = [0xAF, 0, 0x12, 0x10]
  // an AVC coded frame (inter frame) with composition offset -2
  let avc_frame : Bytes = [0x27, 1, 0xFF, 0xFF, 0xFE, 0xAA, 0xBB]
  // an AAC raw frame
  let aac_frame : Bytes = [0xAF, 1, 0x21, 0x00, 0x03]
  // a video info/command frame (frame type 5): no picture
  let info : Bytes = [0x57, 0, 0]
  let file = probe_packets_test_flv([
    (18, 0, Bytes::from_array(meta)),
    (9, 0, avc_header),
    (8, 0, aac_header),
    (9, 1000, avc_frame),
    (8, 1023, aac_frame),
    (9, 2000, info),
    (0, 0, b"\x00"),
  ])
  let index = probe_packets(file).unwrap()
  assert_eq(index.time_bases, [(1L, 1000L), (1L, 1000L)])
  assert_eq(index.codec_types, ["video", "audio"])
  assert_eq(index.packets.length(), 2)
  let video = index.packets[0]
  // the video stream is the first tag's, although its first tag is extradata
  assert_eq(video.stream_index, 0)
  assert_eq(video.dts, 1000L)
  assert_eq(video.pts, 998L)
  assert_eq(video.duration, PROBE_NOPTS)
  assert_eq(video.size, 2)
  // 9 header bytes + 4, then the script tag (11 + 16 + 4), the video
  // header tag (11 + 8 + 4) and the audio header tag (11 + 4 + 4)
  assert_eq(video.pos, (13 + 31 + 23 + 19).to_int64())
  assert_false(video.keyframe)
  let audio = index.packets[1]
  assert_eq(audio.stream_index, 1)
  assert_eq(audio.pts, 1023L)
  assert_eq(audio.size, 3)
  assert_true(audio.keyframe)
}

///|
test "packets: FLV stream matching follows the demuxer's codec rules" {
  // Nellymoser at 8 kHz (4) and at the flags' rate (6) share a stream;
  // MPEG-4 (9) states no tag, so every tag gets its own stream
  let file = probe_packets_test_flv([
    (8, 0, Bytes::from_array([4 << 4, 0x11, 0x22])),
    (8, 10, Bytes::from_array([6 << 4, 0x11, 0x22])),
    (9, 20, Bytes::from_array([0x29, 1, 0, 0, 0, 0x11, 0x22])),
    (9, 30, Bytes::from_array([0x29, 1, 0, 0, 2, 0x11, 0x22])),
  ])
  let index = probe_packets(file).unwrap()
  assert_eq(index.codec_types, ["audio", "video", "video"])
  let streams = [ for p in index.packets => p.stream_index ]
  assert_eq(streams, [0, 0, 1, 2])
  // the composition offset of the second MPEG-4 frame
  assert_eq(index.packets[3].pts, 32L)
}

///|
test "packets: FLV tags this index does not read" {
  // enhanced audio (ExHeader: codec id 9)
  let enhanced : Bytes = [0x9F, 0x66, 0x4C, 0x61, 0x43, 1, 0x11]
  assert_true(probe_packets(probe_packets_test_flv([(8, 0, enhanced)])) is None)
  // a script tag that is not the leading `onMetaData`
  let script : Bytes = [
    2, 0, 5, 0x68, 0x65, 0x6C, 0x6C, 0x6F, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  ]
  assert_true(probe_packets(probe_packets_test_flv([(18, 50, script)])) is None)
  // a body cut inside its only tag indexes nothing
  let file = probe_packets_test_flv([(8, 0, b"\x2F\x11\x22")])
  let cut = file[:file.length() - 5].to_owned()
  assert_true(probe_packets(cut) is None)
  // not an FLV header at all
  assert_true(probe_packets(b"FLV\x02\x00\x00\x00\x00\x00") is None)
}
