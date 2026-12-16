///|
/// White-box facade tests for the MSMPEG4 / WMV video decoder dispatch
/// (2026-12-16), using synthetic bitstreams plus the ASF WMV2 reference
/// container for a real packet smoke test.

///|
priv struct WmvPbBits {
  bits : Array[Int]
}

///|
fn WmvPbBits::new() -> WmvPbBits {
  { bits: [] }
}

///|
fn WmvPbBits::put1(self : WmvPbBits, v : Int) -> Unit {
  self.bits.push(v & 1)
}

///|
fn WmvPbBits::put(self : WmvPbBits, v : Int, n : Int) -> Unit {
  for i in 0..<n {
    self.bits.push((v >> (n - 1 - i)) & 1)
  }
}

///|
fn WmvPbBits::encode012(self : WmvPbBits, v : Int) -> Unit {
  if v == 0 {
    self.put1(0)
  } else {
    self.put1(1)
    self.put1(if v == 2 { 1 } else { 0 })
  }
}

///|
fn WmvPbBits::to_bytes(self : WmvPbBits) -> Bytes {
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
fn wmv_pb_i_packet(version : Int) -> Bytes {
  let b = WmvPbBits::new()
  b.put(0, 2) // I
  b.put(2, 5) // qscale
  b.put(0x17, 5) // one slice
  if version == 4 {
    // WMV1 ext header inside the picture header
    b.put(0, 5)
    b.put(0, 11)
    b.put1(0)
    b.encode012(2)
    b.encode012(2)
    b.put1(0)
  } else if version == 3 {
    b.encode012(2)
    b.encode012(2)
    b.put1(0)
  } else if version == 2 {
    // V2 I MCBPC symbol 0, ac_pred 0, CBPY symbol 0
    b.put1(1)
    b.put1(0)
    b.put(3, 4)
    for _ in 0..<4 {
      b.put(4, 3)
    }
    for _ in 0..<2 {
      b.put(0, 2)
    }
    return b.to_bytes()
  }
  b.put1(1) // intra code 0
  b.put1(0) // ac_pred
  for _ in 0..<4 {
    b.put1(1)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  b.to_bytes()
}

///|
test "wmv video: WMV1, MSMPEG4v2/v3 dispatch through VideoDecoder" {
  for (codec, version) in [("wmv1", 4), ("msmpeg4v3", 3), ("msmpeg4v2", 2)] {
    let dec = VideoDecoder::open({
      index: 0,
      media_type: MediaType::Video,
      codec_id: codec,
      sample_rate: 0,
      channels: 0,
      width: 16,
      height: 16,
      extradata: None,
      bits_per_coded_sample: 0,
      palette: None,
    })
    let frames = dec.decode({
      stream_index: 0,
      data: wmv_pb_i_packet(version),
      pts: 0L,
      keyframe: true,
    })
    assert_eq(frames.length(), 1)
    let frame = frames[0]
    assert_eq(frame.width(), 16)
    assert_eq(frame.height(), 16)
    assert_eq(frame.pixel_bytes()[0].to_int(), 128)
    assert_eq(frame.pixel_bytes().length(), 384)
  }
}

///|
test "wmv video: WMV2 facade decodes with 4-byte extradata" {
  let ext = WmvPbBits::new()
  ext.put(0, 5)
  ext.put(0, 11)
  ext.put1(0) // mspel_bit
  ext.put1(0) // loop_filter
  ext.put1(0) // abt_flag
  ext.put1(0) // j_type_bit
  ext.put1(0) // top_left_mv_flag
  ext.put1(0) // per_mb_rl_bit
  ext.put(1, 3)
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "wmv2",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: Some(ext.to_bytes()),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let b = WmvPbBits::new()
  b.put1(0) // I
  b.put(0, 7)
  b.put(2, 5)
  b.encode012(2)
  b.encode012(2)
  b.put1(0)
  b.put1(1)
  b.put1(0)
  for _ in 0..<4 {
    b.put1(1)
  }
  for _ in 0..<2 {
    b.put(0, 2)
  }
  for _ in 0..<8 {
    b.put1(0)
  }
  let frames = dec.decode({
    stream_index: 0,
    data: b.to_bytes(),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  let frame = frames[0]
  assert_eq(frame.width(), 16)
  assert_eq(frame.height(), 16)
  assert_eq(frame.pixel_bytes()[0].to_int(), 128)
}

///|
test "wmv video: AVI, MOV and MKV tags map to MSMPEG4/WMV codecs" {
  assert_eq(avi_video_codec_name(avi_mktag(0x57, 0x4D, 0x56, 0x31)), "wmv1")
  assert_eq(avi_video_codec_name(avi_mktag(0x57, 0x4D, 0x56, 0x32)), "wmv2")
  assert_eq(avi_video_codec_name(avi_mktag(0x47, 0x58, 0x56, 0x45)), "wmv2")
  assert_eq(avi_video_codec_name(avi_mktag(0x4D, 0x50, 0x34, 0x33)), "msmpeg4v3")
  assert_eq(avi_video_codec_name(avi_mktag(0x44, 0x49, 0x56, 0x33)), "msmpeg4v3")
  assert_eq(avi_video_codec_name(avi_mktag(0x4D, 0x50, 0x34, 0x32)), "msmpeg4v2")
  assert_eq(avi_video_codec_name(avi_mktag(0x4D, 0x50, 0x47, 0x34)), "msmpeg4v1")
  assert_eq(avi_video_codec_name(avi_mktag(0x4D, 0x50, 0x34, 0x31)), "msmpeg4v1")
  assert_eq(mov_codec_name("3IVD", ""), "msmpeg4v3")
  assert_eq(playback_mov_video_codec("WMV2"), "wmv2")
  assert_eq(ff_mkv_codec_id("V_MPEG4/MS/V3"), "msmpeg4v3")
  assert_eq(matroska_vfw_codec(0x32564D57U), "wmv2")
  assert_eq(matroska_vfw_codec(0x31564D57U), "wmv1")
  assert_eq(matroska_vfw_codec(0x3334504DU), "msmpeg4v3")
}

///|
test "wmv video: ASF WMV2 reference packets decode as yuv420p frames" {
  let data = asf_ref_bytes(asf_ref_wmv2_wma)
  let mf = MediaFile::open(data)
  let dec = VideoDecoder::open(mf.streams()[0])
  let mut decoded = 0
  let mut min_y = 255
  let mut max_y = 0
  while mf.next_packet() is Some(packet) {
    if packet.stream_index == 0 {
      for frame in dec.decode(packet) {
        decoded += 1
        assert_eq(frame.width(), 160)
        assert_eq(frame.height(), 120)
        let px = frame.pixel_bytes()
        assert_eq(px.length(), 160 * 120 + 2 * 80 * 60)
        for b in px[:160 * 120] {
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
    assert_eq(frame.height(), 120)
  }
  assert_eq(decoded, 10)
  assert_true(max_y > min_y)
}
