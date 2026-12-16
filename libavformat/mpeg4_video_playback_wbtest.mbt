///|
/// White-box facade tests for the MPEG-4 Part 2 video decoder dispatch
/// (2026-12-16).
priv struct Mpeg4PbBits {
  data : Array[Byte]
  mut cur : Int
  mut count : Int
}

///|
fn Mpeg4PbBits::new() -> Mpeg4PbBits {
  { data: [], cur: 0, count: 0 }
}

///|
fn Mpeg4PbBits::put(self : Mpeg4PbBits, value : Int, n : Int) -> Unit {
  for i in 0..<n {
    let bit = (value >> (n - 1 - i)) & 1
    self.cur = (self.cur << 1) | bit
    self.count += 1
    if self.count == 8 {
      self.data.push(self.cur.to_byte())
      self.cur = 0
      self.count = 0
    }
  }
}

///|
fn Mpeg4PbBits::finish(self : Mpeg4PbBits) -> Array[Byte] {
  while self.count != 0 {
    self.put(0, 1)
  }
  self.data.copy()
}

///|
fn mpeg4_pb_start(out : Array[Byte], code : Int) -> Unit {
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x01')
  out.push(code.to_byte())
}

///|
fn mpeg4_pb_vol_payload(vol_control : Bool, low_delay : Bool) -> Array[Byte] {
  let b = Mpeg4PbBits::new()
  b.put(0, 1) // random_accessible_vol
  b.put(1, 8) // SIMPLE_VO_TYPE
  b.put(0, 1) // vo_ver_id = 1
  b.put(1, 4) // aspect ratio
  if vol_control {
    b.put(1, 1)
    b.put(1, 2) // 4:2:0
    let ld = if low_delay {
      1
    } else {
      0
    }
    b.put(ld, 1)
    b.put(0, 1) // no vbv
  } else {
    b.put(0, 1)
  }
  b.put(0, 2) // RECT
  b.put(1, 1) // marker
  b.put(16, 16) // time_increment_resolution
  b.put(1, 1) // marker
  b.put(0, 1) // fixed_vop_rate = 0
  b.put(1, 1)
  b.put(16, 13) // width
  b.put(1, 1)
  b.put(16, 13) // height
  b.put(1, 1)
  b.put(0, 1) // progressive
  b.put(1, 1) // obmc_disable
  b.put(0, 1) // sprite
  b.put(0, 1) // not_8_bit
  b.put(0, 1) // H.263 quant
  b.put(1, 1) // complexity_estimation_disable
  b.put(1, 1) // resync_marker_disabled
  b.put(0, 1) // data_partitioning
  b.put(0, 1) // scalability
  b.finish()
}

///|
fn mpeg4_pb_i_vop_payload() -> Array[Byte] {
  let b = Mpeg4PbBits::new()
  b.put(0, 2) // I
  b.put(0, 1)
  b.put(1, 1)
  b.put(0, 4) // time_increment
  b.put(1, 1)
  b.put(1, 1) // vop_coded
  b.put(0, 3) // intra_dc_threshold
  b.put(1, 5) // qscale = 1
  b.put(1, 1) // intra MCBPC symbol 0
  b.put(0, 1) // ac_pred
  b.put(3, 4) // cbpy symbol 0
  for _i in 0..<4 {
    b.put(3, 3)
  }
  for _i in 0..<2 {
    b.put(3, 2)
  }
  b.finish()
}

///|
fn mpeg4_pb_p_skip_vop_payload(time_increment : Int) -> Array[Byte] {
  let b = Mpeg4PbBits::new()
  b.put(1, 2) // P
  b.put(0, 1)
  b.put(1, 1)
  b.put(time_increment, 4)
  b.put(1, 1)
  b.put(1, 1) // vop_coded
  b.put(0, 1) // no_rounding
  b.put(0, 3) // intra_dc_threshold
  b.put(1, 5) // qscale = 1
  b.put(1, 3) // f_code = 1
  b.put(1, 1) // skipped MB
  b.finish()
}

///|
fn mpeg4_pb_packet(payload : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  mpeg4_pb_start(out, 0xB6)
  for b in payload {
    out.push(b)
  }
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
fn mpeg4_pb_extradata(vol_control : Bool, low_delay : Bool) -> Bytes {
  let out : Array[Byte] = []
  mpeg4_pb_start(out, 0x20)
  for b in mpeg4_pb_vol_payload(vol_control, low_delay) {
    out.push(b)
  }
  out.push(b'\x00')
  Bytes::from_array(out)
}

///|
test "mpeg4 video: facade decodes a synthetic I-VOP from VOL extradata" {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "mpeg4",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: Some(mpeg4_pb_extradata(false, true)),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let frames = dec.decode({
    stream_index: 0,
    data: mpeg4_pb_packet(mpeg4_pb_i_vop_payload()),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 16)
  assert_eq(frames[0].height(), 16)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  let px = frames[0].pixel_bytes()
  assert_eq(px.length(), 16 * 16 + 2 * 8 * 8)
  assert_eq(px[0].to_int(), 128)
  assert_eq(px[px.length() - 1].to_int(), 128)
}

///|
test "mpeg4 video: facade flushes a delayed reference frame" {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "mpeg4",
    sample_rate: 0,
    channels: 0,
    width: 16,
    height: 16,
    extradata: Some(mpeg4_pb_extradata(true, false)),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let fi = dec.decode({
    stream_index: 0,
    data: mpeg4_pb_packet(mpeg4_pb_i_vop_payload()),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(fi.length(), 0)
  let fp = dec.decode({
    stream_index: 0,
    data: mpeg4_pb_packet(mpeg4_pb_p_skip_vop_payload(8)),
    pts: 1L,
    keyframe: false,
  })
  assert_eq(fp.length(), 1)
  assert_eq(fp[0].width(), 16)
  let delayed = dec.finish_video()
  assert_eq(delayed.length(), 1)
  assert_eq(delayed[0].pixel_bytes()[0].to_int(), 128)
}

///|
test "mpeg4 video: MOV/AVI tags map to the ported decoder name" {
  assert_eq(mov_codec_name("mp4v", ""), "mpeg4")
  assert_eq(playback_mov_video_codec("mp4v"), "mpeg4")
  assert_eq(
    avi_video_codec_name(avi_mktag(0x58, 0x56, 0x49, 0x44)),
    "mpeg4",
  )
}
