///|
/// White-box facade tests for the Theora/VP3 video decoder dispatch
/// (2026-12-16), using synthetic Xiph-packed extradata and keyframe
/// packets; no external FFmpeg reference vectors were available here.

///|
priv struct TheoraPbBits {
  data : Array[Byte]
  mut cur : Int
  mut count : Int
}

///|
fn TheoraPbBits::new() -> TheoraPbBits {
  { data: [], cur: 0, count: 0 }
}

///|
fn TheoraPbBits::put(self : TheoraPbBits, value : Int, n : Int) -> Unit {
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
fn TheoraPbBits::ascii(self : TheoraPbBits, text : String) -> Unit {
  for i in 0..<text.length() {
    self.put(text[i].to_int(), 8)
  }
}

///|
fn TheoraPbBits::finish(self : TheoraPbBits) -> Bytes {
  if self.count > 0 {
    self.cur = self.cur << (8 - self.count)
    self.data.push(self.cur.to_byte())
    self.cur = 0
    self.count = 0
  }
  Bytes::from_array(self.data)
}

///|
fn theora_pb_extradata() -> Bytes {
  let ident = TheoraPbBits::new()
  ident.put(0x80, 8)
  ident.ascii("theora")
  ident.put(0x030201, 24)
  ident.put(2, 16) // coded width 32
  ident.put(2, 16) // coded height 32
  ident.put(32, 24)
  ident.put(32, 24)
  ident.put(0, 8)
  ident.put(0, 8)
  ident.put(30000, 32)
  ident.put(1000, 32)
  ident.put(1, 24)
  ident.put(1, 24)
  ident.put(0, 8)
  ident.put(0, 24)
  ident.put(0, 6)
  ident.put(0, 5)
  ident.put(0, 2) // yuv420p
  ident.put(0, 3)
  let h0 = ident.finish()

  let comment = TheoraPbBits::new()
  comment.put(0x81, 8)
  comment.ascii("theora")
  let h1 = comment.finish()

  let setup = TheoraPbBits::new()
  setup.put(0x82, 8)
  setup.ascii("theora")
  setup.put(0, 3) // no loop filter limit table
  setup.put(7, 4)
  for _ in 0..<64 {
    setup.put(100, 8)
  }
  setup.put(7, 4)
  for _ in 0..<64 {
    setup.put(100, 8)
  }
  setup.put(2, 9) // three base matrices
  for _ in 0..<3 {
    for _ in 0..<64 {
      setup.put(16, 8)
    }
  }
  // qr 0, inter 0 plane 0
  setup.put(0, 2)
  setup.put(62, 6)
  setup.put(1, 2)
  // copy the remaining five tables
  setup.put(0, 1)
  setup.put(0, 1)
  setup.put(0, 1)
  setup.put(0, 1)
  setup.put(0, 1)
  setup.put(0, 1)
  setup.put(0, 1)
  setup.put(0, 1)
  // 80 Huffman trees: two 1-bit leaves, both token 6 (EOB run)
  for _ in 0..<80 {
    setup.put(0, 1)
    setup.put(1, 1)
    setup.put(6, 5)
    setup.put(1, 1)
    setup.put(6, 5)
  }
  let h2 = setup.finish()

  let out : Array[Byte] = [
    b'\x02',
    h0.length().to_byte(),
    h1.length().to_byte(),
  ]
  for i in 0..<h0.length() {
    out.push(h0[i])
  }
  for i in 0..<h1.length() {
    out.push(h1[i])
  }
  for i in 0..<h2.length() {
    out.push(h2[i])
  }
  Bytes::from_array(out)
}

///|
fn theora_pb_keyframe() -> Bytes {
  let p = TheoraPbBits::new()
  p.put(0, 1) // data frame
  p.put(0, 1) // keyframe
  p.put(10, 6) // q index
  p.put(0, 1) // no second q index
  p.put(0, 1) // keyframe coding type flag
  p.put(0, 2) // reserved
  p.put(0, 4) // dc y table
  p.put(0, 4) // dc c table
  p.put(0, 1) // token 6 (1-bit code 0)
  p.put(0, 12) // EOB run extra bits = 0
  p.put(0, 16) // ac table indices and padding
  p.finish()
}

///|
fn theora_pb_vp3_keyframe() -> Bytes {
  let p = TheoraPbBits::new()
  p.put(0, 1) // keyframe
  p.put(0, 1) // skipped
  p.put(10, 6) // q index
  p.put(0, 4) // width code
  p.put(0, 4) // height code
  p.put(1, 5) // VP3 version 1
  p.put(0, 1) // keyframe coding type flag
  p.put(0, 2) // reserved
  p.put(0, 4) // dc y table 0
  p.put(0, 4) // dc c table 0
  // Canonical VLC code 637 (11 bits, 0x27D) is token 6 in fixed table 0.
  p.put(0x27D, 11)
  p.put(0, 12) // EOB run extra = 0
  p.put(0, 16) // ac indices and padding
  p.finish()
}

///|
test "theora video: facade decodes synthetic Xiph extradata keyframe" {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "theora",
    sample_rate: 0,
    channels: 0,
    width: 32,
    height: 32,
    extradata: Some(theora_pb_extradata()),
    bits_per_coded_sample: 0,
    palette: None,
  })
  let frames = dec.decode({
    stream_index: 0,
    data: theora_pb_keyframe(),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 32)
  assert_eq(frames[0].height(), 32)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  let px = frames[0].pixel_bytes()
  assert_eq(px.length(), 1536)
  assert_eq(px[0].to_int(), 128)
  assert_eq(px[px.length() - 1].to_int(), 128)
}

///|
test "theora video: facade decodes synthetic VP3 keyframe" {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "vp3",
    sample_rate: 0,
    channels: 0,
    width: 32,
    height: 32,
    extradata: None,
    bits_per_coded_sample: 0,
    palette: None,
  })
  let frames = dec.decode({
    stream_index: 0,
    data: theora_pb_vp3_keyframe(),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 32)
  assert_eq(frames[0].height(), 32)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  assert_eq(frames[0].pixel_bytes().length(), 1536)
  assert_eq(frames[0].pixel_bytes()[0].to_int(), 128)
}

///|
test "theora video: MKV and AVI tags map to the ported decoder names" {
  assert_eq(ff_mkv_codec_id("V_THEORA"), "theora")
  assert_eq(ff_mkv_codec_id("V_VP3"), "vp3")
  assert_eq(
    avi_video_codec_name(avi_mktag(0x56, 0x50, 0x33, 0x31)),
    "vp3",
  )
  assert_eq(
    avi_video_codec_name(avi_mktag(0x56, 0x50, 0x33, 0x30)),
    "vp3",
  )
  assert_eq(
    avi_video_codec_name(avi_mktag(0x74, 0x68, 0x65, 0x6F)),
    "theora",
  )
}
