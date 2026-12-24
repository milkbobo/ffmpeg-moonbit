// FFV1 facade tests: a Matroska V_FFV1 track built with the restricted
// Matroska writer decodes through the unified playback API.

///|
fn ffv1_pb_gradient_frame(phase : Int) -> Bytes {
  // 8x6 bgra packed picture: b = x + phase, g = y, r = x + y, a = 255.
  let w = 8
  let h = 6
  let out : Array[Byte] = []
  for j = 0; j < h; j = j + 1 {
    for i = 0; i < w; i = i + 1 {
      let b = (i + phase) % 256
      let g = j
      let r = (i + j) % 256
      out.push(b.to_byte())
      out.push(g.to_byte())
      out.push(r.to_byte())
      out.push(b'\xFF')
    }
  }
  Bytes::from_array(out)
}

///|
fn ffv1_pb_pack(picture : Bytes, w : Int, h : Int) -> Array[FixedArray[Int]] {
  let packed : FixedArray[Int] = FixedArray::make(w * h, 0)
  for i = 0; i < w * h; i = i + 1 {
    packed[i] = picture[4 * i].to_int() |
      (picture[4 * i + 1].to_int() << 8) |
      (picture[4 * i + 2].to_int() << 16) |
      (picture[4 * i + 3].to_int() << 24)
  }
  [packed]
}

///|
test "ffv1 video: facade decodes Matroska V_FFV1 v3 stream" {
  let w = 8
  let h = 6
  let enc = @ffv1enc_playback.Ffv1Encoder::new(
    "bgra",
    w,
    h,
    version=3,
    gop_size=10,
  )
  let pkt = enc.encode_frame(
    @ffv1enc_playback.Ffv1Picture::{
      pix_fmt: "bgra",
      width: w,
      height: h,
      planes: ffv1_pb_pack(ffv1_pb_gradient_frame(0), w, h),
    },
    force_key=true,
  )
  let mkv = @format_encode.mkv_video_document(
    "V_FFV1",
    enc.extradata(),
    w,
    h,
    [
      { pts_ms: 0L, data: pkt, keyframe: true },
    ],
  )
  let mf = MediaFile::open(mkv)
  assert_eq(mf.streams().length(), 1)
  assert_eq(mf.streams()[0].codec_id, "ffv1")
  assert_eq(mf.streams()[0].width, w)
  assert_eq(mf.streams()[0].height, h)
  let dec = VideoDecoder::open(mf.streams()[0])
  let mut frames = 0
  while mf.next_packet() is Some(packet) {
    for frame in dec.decode(packet) {
      assert_eq(frame.width(), w)
      assert_eq(frame.height(), h)
      let px = frame.pixel_bytes()
      assert_eq(px, ffv1_pb_gradient_frame(0))
      frames += 1
    }
  }
  assert_eq(frames, 1)
}
