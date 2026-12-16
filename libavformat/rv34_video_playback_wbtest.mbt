///|
/// White-box facade tests for the RealVideo RV30/RV40 decoder dispatch
/// (2026-12-16): synthetic packets through `VideoDecoder` and container
/// tag mappings.

///|
priv struct Rv34PbBits {
  bits : Array[Int]
}

///|
fn Rv34PbBits::new() -> Rv34PbBits {
  { bits: [] }
}

///|
fn Rv34PbBits::put1(self : Rv34PbBits, v : Int) -> Unit {
  self.bits.push(v & 1)
}

///|
fn Rv34PbBits::put(self : Rv34PbBits, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    self.bits.push((v >> (n - 1 - i)) & 1)
  }
}

///|
fn Rv34PbBits::to_bytes(self : Rv34PbBits) -> Bytes {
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
fn rv34_pb_packet(payload : Bytes) -> Bytes {
  let out = Array::make(9 + payload.length(), b'\x00')
  for i in 0..<payload.length() {
    out[9 + i] = payload[i]
  }
  Bytes::from_array(out)
}

///|
/// Build a 16x16 RV40 I16x16 slice with no residual (all 128). The
/// cbppattern and first_pattern codewords for symbol 0 are (0, 2) in
/// VLC set 0.
fn rv34_pb_rv40_slice() -> Bytes {
  let b = Rv34PbBits::new()
  b.put1(0)
  b.put(0, 2)
  b.put(2, 5)
  b.put(0, 2)
  b.put(0, 2)
  b.put1(0)
  b.put(0, 13)
  b.put(7, 3)
  b.put(4, 8)
  b.put(7, 3)
  b.put1(1)
  b.put(4, 8)
  b.put(0, 6)
  b.put1(1)
  b.put(0, 2)
  b.put(0, 2)
  b.put(0, 2)
  b.to_bytes()
}

///|
fn rv34_pb_rv30_slice() -> Bytes {
  let b = Rv34PbBits::new()
  b.put(0, 3)
  b.put(0, 2)
  b.put1(0)
  b.put(2, 5)
  b.put1(0)
  b.put(0, 13)
  b.put1(0)
  b.put(0, 6)
  b.put1(0)
  b.put1(1)
  b.put(0, 2)
  b.put(0, 2)
  b.put(0, 2)
  b.to_bytes()
}

///|
test "rv34 video: synthetic RV30/RV40 packets dispatch through VideoDecoder" {
  let dec40 = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "rv40",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: None,
    bits_per_coded_sample: 0,
    palette: None,
  })
  let p40 : MediaPacket = {
    stream_index: 0,
    data: rv34_pb_packet(rv34_pb_rv40_slice()),
    pts: 0L,
    keyframe: true,
  }
  assert_eq(dec40.decode(p40).length(), 0)
  let f40 = dec40.finish_video()
  assert_eq(f40.length(), 1)
  assert_eq(f40[0].width(), 16)
  assert_eq(f40[0].height(), 16)
  assert_eq(f40[0].pixel_bytes().length(), 384)
  assert_eq(f40[0].pixel_bytes()[0].to_int(), 128)
  let extra = Bytes::from_array(Array::make(8, b'\x00'))
  let dec30 = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "rv30",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: Some(extra),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let p30 : MediaPacket = {
    stream_index: 0,
    data: rv34_pb_packet(rv34_pb_rv30_slice()),
    pts: 0L,
    keyframe: true,
  }
  assert_eq(dec30.decode(p30).length(), 0)
  let f30 = dec30.finish_video()
  assert_eq(f30.length(), 1)
  assert_eq(f30[0].width(), 16)
  assert_eq(f30[0].height(), 16)
  assert_eq(f30[0].pixel_bytes()[0].to_int(), 128)
}

///|
test "rv34 video: AVI, MOV and MKV tags map to RV30/RV40" {
  assert_eq(avi_video_codec_name(avi_mktag(0x52, 0x56, 0x33, 0x30)), "rv30")
  assert_eq(avi_video_codec_name(avi_mktag(0x52, 0x56, 0x34, 0x30)), "rv40")
  assert_eq(mov_codec_name("rv30", ""), "rv30")
  assert_eq(mov_codec_name("rv40", ""), "rv40")
  assert_eq(playback_mov_video_codec("rv30"), "rv30")
  assert_eq(playback_mov_video_codec("RV40"), "rv40")
  assert_eq(ff_mkv_codec_id("V_REAL/RV30"), "rv30")
  assert_eq(ff_mkv_codec_id("V_REAL/RV40"), "rv40")
}
