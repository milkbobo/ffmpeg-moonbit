///|
/// White-box facade tests for the RealVideo RV10/RV20 decoder dispatch
/// (2026-12-16): synthetic packets through `VideoDecoder`, container tag
/// mappings, and the RealMedia RV20 reference sample.

///|
priv struct RvPbBits {
  bits : Array[Int]
}

///|
fn RvPbBits::new() -> RvPbBits {
  { bits: [] }
}

///|
fn RvPbBits::put1(self : RvPbBits, v : Int) -> Unit {
  self.bits.push(v & 1)
}

///|
fn RvPbBits::put(self : RvPbBits, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    self.bits.push((v >> (n - 1 - i)) & 1)
  }
}

///|
fn RvPbBits::to_bytes(self : RvPbBits) -> Bytes {
  while self.bits.length() % 8 != 0 {
    self.bits.push(0)
  }
  let out = Array::make(self.bits.length() / 8, b'\x00')
  for i in 0..<out.length() {
    let mut v = 0
    for j in 0..<8 {
      v = (v << 1) | self.bits[i * 8 + j]
    }
    out[i] = v.to_byte()
  }
  Bytes::from_array(out)
}

///|
fn rv_pb_extradata(major : Int, minor : Int, micro : Int) -> Bytes {
  let sub_id = (major << 28) | (minor << 20) | (micro << 12)
  let bytes = Array::make(8, b'\x00')
  bytes[4] = ((sub_id >> 24) & 0xFF).to_byte()
  bytes[5] = ((sub_id >> 16) & 0xFF).to_byte()
  bytes[6] = ((sub_id >> 8) & 0xFF).to_byte()
  bytes[7] = (sub_id & 0xFF).to_byte()
  Bytes::from_array(bytes)
}

///|
fn rv_pb_packet(payload : Bytes) -> Bytes {
  let out = Array::make(9 + payload.length(), b'\x00')
  out[0] = b'\x00'
  out[1] = b'\x01'
  for i in 0..<payload.length() {
    out[9 + i] = payload[i]
  }
  Bytes::from_array(out)
}

///|
test "rv video: synthetic RV10/RV20 packets dispatch through VideoDecoder" {
  // RV10 version 1 I frame
  let b10 = RvPbBits::new()
  b10.put1(1)
  b10.put1(0)
  b10.put1(0)
  b10.put(2, 5)
  b10.put(0, 3)
  b10.put1(1)
  b10.put(3, 4)
  for _ in 0..<6 {
    b10.put(128, 8)
  }
  let dec10 = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "rv10",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: Some(rv_pb_extradata(1, 0, 0)),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let f10 = dec10.decode({
    stream_index: 0,
    data: rv_pb_packet(b10.to_bytes()),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(f10.length(), 1)
  assert_eq(f10[0].width(), 16)
  assert_eq(f10[0].height(), 16)
  assert_eq(f10[0].pixel_bytes()[0].to_int(), 128)
  assert_eq(f10[0].pixel_bytes().length(), 384)

  // RV20 AIC I frame
  let b20 = RvPbBits::new()
  b20.put(0, 2)
  b20.put1(0)
  b20.put(2, 5)
  b20.put(0, 8)
  b20.put(0, 6)
  b20.put1(0)
  b20.put1(1)
  b20.put1(0)
  b20.put(3, 4)
  let dec20 = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "rv20",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: Some(rv_pb_extradata(2, 0, 0)),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let f20 = dec20.decode({
    stream_index: 0,
    data: rv_pb_packet(b20.to_bytes()),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(f20.length(), 1)
  assert_eq(f20[0].width(), 16)
  assert_eq(f20[0].pixel_bytes()[0].to_int(), 128)
}

///|
test "rv video: AVI, MOV and MKV tags map to RealVideo codecs" {
  assert_eq(avi_video_codec_name(avi_mktag(0x52, 0x56, 0x31, 0x30)), "rv10")
  assert_eq(avi_video_codec_name(avi_mktag(0x52, 0x56, 0x32, 0x30)), "rv20")
  assert_eq(mov_codec_name("rv10", ""), "rv10")
  assert_eq(mov_codec_name("rv20", ""), "rv20")
  assert_eq(playback_mov_video_codec("rv10"), "rv10")
  assert_eq(playback_mov_video_codec("RV20"), "rv20")
  assert_eq(ff_mkv_codec_id("V_REAL/RV10"), "rv10")
  assert_eq(ff_mkv_codec_id("V_REAL/RV20"), "rv20")
}

///|
test "rv video: RealMedia RV20 reference sample decodes through the facade" {
  let data = realmedia_test_unpack(realmedia_rv20_file_b64)
  let mf = MediaFile::open(data)
  let streams = mf.streams()
  let mut video = -1
  for i = 0; i < streams.length(); i = i + 1 {
    if streams[i].media_type == MediaType::Video {
      video = i
    }
  }
  assert_true(video >= 0)
  let dec = VideoDecoder::open(streams[video])
  let mut decoded = 0
  let mut min_y = 255
  let mut max_y = 0
  while true {
    // The fixture is a 24576-byte cut inside the RealMedia DATA chunk, so
    // the packet walk ends in a demuxer error after the complete packets.
    let next = mf.next_packet() catch { _ => break }
    guard next is Some(packet) else { break }
    if packet.stream_index == video {
      for frame in dec.decode(packet) {
        decoded += 1
        assert_eq(frame.width(), 320)
        assert_eq(frame.height(), 240)
        let px = frame.pixel_bytes()
        assert_eq(px.length(), 320 * 240 + 2 * 160 * 120)
        for b in px[:320 * 240] {
          let v = b.to_int()
          if v < min_y {
            min_y = v
          }
          if v > max_y {
            max_y = v
          }
        }
      }
    }
  }
  for frame in dec.finish_video() {
    decoded += 1
    assert_eq(frame.width(), 320)
    assert_eq(frame.height(), 240)
  }
  assert_eq(decoded, 16)
  assert_true(max_y > min_y)
}

///|
test "rv video: RealMedia RV10 reference sample decodes through the facade" {
  let data = realmedia_test_unpack(realmedia_sipr5k0_file_b64)
  let mf = MediaFile::open(data)
  let streams = mf.streams()
  let mut video = -1
  for i = 0; i < streams.length(); i = i + 1 {
    if streams[i].media_type == MediaType::Video {
      video = i
    }
  }
  assert_true(video >= 0)
  let dec = VideoDecoder::open(streams[video])
  let mut decoded = 0
  let mut min_y = 255
  let mut max_y = 0
  while true {
    let next = mf.next_packet() catch { _ => break }
    guard next is Some(packet) else { break }
    if packet.stream_index == video {
      for frame in dec.decode(packet) {
        decoded += 1
        assert_eq(frame.width(), 160)
        assert_eq(frame.height(), 112)
        let px = frame.pixel_bytes()
        assert_eq(px.length(), 160 * 112 + 2 * 80 * 56)
        for b in px[:160 * 112] {
          let v = b.to_int()
          if v < min_y {
            min_y = v
          }
          if v > max_y {
            max_y = v
          }
        }
      }
    }
  }
  for frame in dec.finish_video() {
    decoded += 1
    assert_eq(frame.width(), 160)
    assert_eq(frame.height(), 112)
  }
  assert_eq(decoded, 22)
  assert_true(max_y > min_y)
}
