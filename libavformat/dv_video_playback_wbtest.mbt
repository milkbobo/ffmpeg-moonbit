///|
/// White-box facade tests for the DV/DVCPRO video decoder dispatch
/// (2026-12-16).

///|
fn dv_pb_make_frame(dsf : Int, difseg_size : Int, frame_size : Int) -> Bytes {
  let buf : Array[Byte] = Array::make(frame_size, b'\x00')
  buf[3] = ((dsf << 7)).to_byte()
  if dsf == 1 {
    buf[80 * 5 + 48 + 3] = b'\x20' // PAL flag, video_stype 0
  }
  let mut p = 0
  for _s in 0..<difseg_size {
    p += 6
    for j in 0..<27 {
      if j % 3 == 0 {
        p += 1
      }
      for mb in 0..<5 {
        let mb_byte = p * 80 + mb * 80
        let mut slot = mb_byte + 4
        for b in 0..<6 {
          buf[slot + 1] = b'\x06' // DC=0, dct_mode=0, class=0, EOB
          let bits = if b < 4 {
            112
          } else {
            80
          }
          slot += bits / 8
        }
      }
      p += 5
    }
  }
  Bytes::from_array(buf)
}

///|
test "DV video: facade decodes synthetic PAL 4:2:0 and NTSC 4:1:1 frames" {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "dvvideo",
    sample_rate: 0,
    channels: 0,
    width: 720,
    height: 576,
    extradata: None,
    bits_per_coded_sample: 0,
    palette: None,
  })
  let frames = dec.decode({
    stream_index: 0,
    data: dv_pb_make_frame(1, 12, 144000),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].width(), 720)
  assert_eq(frames[0].height(), 576)
  assert_eq(frames[0].image_pixel_format(), Some("yuv420p"))
  let px = frames[0].pixel_bytes()
  assert_eq(px.length(), 720 * 576 + 2 * 360 * 288)
  assert_eq(px[0].to_int(), 128)
  assert_eq(px[px.length() - 1].to_int(), 128)

  let dec2 = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: "dvvideo",
    sample_rate: 0,
    channels: 0,
    width: 720,
    height: 480,
    extradata: None,
    bits_per_coded_sample: 0,
    palette: None,
  })
  let f2 = dec2.decode({
    stream_index: 0,
    data: dv_pb_make_frame(0, 10, 120000),
    pts: 0L,
    keyframe: true,
  })
  assert_eq(f2.length(), 1)
  assert_eq(f2[0].width(), 720)
  assert_eq(f2[0].height(), 480)
  assert_eq(f2[0].image_pixel_format(), Some("yuv411p"))
  assert_eq(f2[0].pixel_bytes().length(), 720 * 480 + 2 * 180 * 480)
}

///|
test "DV video: MOV and AVI tags map to the ported decoder name" {
  assert_eq(mov_codec_name("dvcp", ""), "dvvideo")
  assert_eq(mov_codec_name("dv5n", ""), "dvvideo")
  assert_eq(playback_mov_video_codec("dvcp"), "dvvideo")
  assert_eq(playback_mov_video_codec("dv5p"), "dvvideo")
  assert_eq(
    avi_video_codec_name(avi_mktag(0x64, 0x76, 0x73, 0x64)),
    "dvvideo",
  )
  assert_eq(
    avi_video_codec_name(avi_mktag(0x64, 0x76, 0x32, 0x35)),
    "dvvideo",
  )
}
