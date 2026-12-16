///|
/// White-box facade tests for the legacy QuickTime video decoder dispatch
/// (2026-12-16).
fn legacy_playback_push_u8(out : Array[Byte], v : Int) -> Unit {
  out.push(v.to_byte())
}

///|
fn legacy_playback_push_be16(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn legacy_playback_push_be24(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
fn legacy_playback_push_be32(out : Array[Byte], v : UInt64) -> Unit {
  out.push(((v >> 24) & 0xFFUL).to_int().to_byte())
  out.push(((v >> 16) & 0xFFUL).to_int().to_byte())
  out.push(((v >> 8) & 0xFFUL).to_int().to_byte())
  out.push((v & 0xFFUL).to_int().to_byte())
}

///|
fn legacy_playback_frame(codec : String, pkt : Bytes) -> VideoFrame raise {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: codec,
    sample_rate: 0,
    channels: 0,
    width: if codec == "qtrle" { 4 } else { 4 },
    height: if codec == "qtrle" { 1 } else { 4 },
    extradata: None,
    bits_per_coded_sample: 0,
    palette: None,
  })
  let frames = dec.decode({
    stream_index: 0,
    data: pkt,
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  frames[0]
}

///|
fn legacy_playback_cinepak_packet() -> Bytes {
  let cb : Array[Byte] = []
  legacy_playback_push_be32(cb, 0x80000000UL)
  for v in [10, 20, 30, 40, 0, 0] {
    legacy_playback_push_u8(cb, v)
  }
  for _i in 0..<7 {
    legacy_playback_push_be32(cb, 0UL)
  }
  let strip : Array[Byte] = []
  legacy_playback_push_u8(strip, 0x23)
  legacy_playback_push_be24(strip, 4 + cb.length())
  for b in cb {
    strip.push(b)
  }
  legacy_playback_push_u8(strip, 0x30)
  legacy_playback_push_be24(strip, 9)
  for _i in 0..<5 {
    legacy_playback_push_u8(strip, 0)
  }
  let out : Array[Byte] = []
  let total = 10 + 12 + strip.length()
  legacy_playback_push_u8(out, 0)
  legacy_playback_push_be24(out, total)
  for _i in 0..<4 {
    legacy_playback_push_u8(out, 0)
  }
  legacy_playback_push_be16(out, 1)
  legacy_playback_push_u8(out, 0x10)
  legacy_playback_push_be24(out, 12 + strip.length())
  legacy_playback_push_be16(out, 0)
  legacy_playback_push_be16(out, 0)
  legacy_playback_push_be16(out, 4)
  legacy_playback_push_be16(out, 4)
  for b in strip {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "legacy video: Cinepak, QTRLE, RPZA and SMC dispatch through VideoDecoder" {
  let cp = legacy_playback_cinepak_packet()
  let cf = legacy_playback_frame("cinepak", cp)
  assert_eq(cf.width(), 4)
  assert_eq(cf.height(), 4)
  assert_eq(cf.image_pixel_format(), Some("rgb24"))
  assert_eq(cf.pixel_bytes()[0].to_int(), 10)

  let qtrle : Array[Byte] = []
  legacy_playback_push_be32(qtrle, 12UL)
  legacy_playback_push_be16(qtrle, 0)
  for v in [1, 0xFC, 0x11, 0x22, 0x33, 0xFF] {
    legacy_playback_push_u8(qtrle, v)
  }
  let qf = legacy_playback_frame("qtrle", Bytes::from_array(qtrle))
  assert_eq(qf.width(), 4)
  assert_eq(qf.height(), 1)
  assert_eq(qf.pixel_bytes()[0].to_int(), 0x11)
  assert_eq(qf.pixel_bytes()[1].to_int(), 0x22)

  let rpza : Array[Byte] = [
    0xE1, 0, 0, 7, 0xA0, 0x7C, 0x00,
  ]
  let rf = legacy_playback_frame("rpza", Bytes::from_array(rpza))
  assert_eq(rf.pixel_bytes()[0].to_int(), 255)
  assert_eq(rf.pixel_bytes()[1].to_int(), 0)

  let smc : Array[Byte] = [0, 0, 0, 0, 0x60, 200]
  let sf = legacy_playback_frame("smc", Bytes::from_array(smc))
  assert_eq(sf.pixel_bytes()[0].to_int(), 200)
  assert_eq(sf.pixel_bytes()[1].to_int(), 200)
}

///|
test "legacy video: MOV, AVI and MKV fourcc tags map to decoder names" {
  assert_eq(mov_codec_name("cvid", ""), "cinepak")
  assert_eq(mov_codec_name("rle ", ""), "qtrle")
  assert_eq(mov_codec_name("rpza", ""), "rpza")
  assert_eq(mov_codec_name("smc ", ""), "smc")
  assert_eq(playback_mov_video_codec("cvid"), "cinepak")
  assert_eq(playback_mov_video_codec("rle "), "qtrle")
  assert_eq(playback_mov_video_codec("rpza"), "rpza")
  assert_eq(playback_mov_video_codec("smc "), "smc")
  assert_eq(avi_video_codec_name(avi_mktag(0x43, 0x56, 0x49, 0x44)), "cinepak")
  assert_eq(avi_video_codec_name(avi_mktag(0x52, 0x4C, 0x45, 0x20)), "qtrle")
  assert_eq(avi_video_codec_name(avi_mktag(0x52, 0x50, 0x5A, 0x41)), "rpza")
  assert_eq(avi_video_codec_name(avi_mktag(0x53, 0x4D, 0x43, 0x20)), "smc")
}
///|
fn legacy_playback_adler32(data : Array[Byte]) -> UInt {
  let mut a : UInt = 1U
  let mut b : UInt = 0U
  for byte in data {
    a = (a + byte.to_uint()) % 65521U
    b = (b + a) % 65521U
  }
  (b << 16) | a
}

///|
fn legacy_playback_zlib_stored(raw : Array[Byte]) -> Bytes {
  let out : Array[Byte] = []
  out.push(0x78)
  out.push(0x01)
  out.push(0x01)
  let len = raw.length()
  out.push((len & 0xFF).to_byte())
  out.push(((len >> 8) & 0xFF).to_byte())
  let nlen = len ^ 0xFFFF
  out.push((nlen & 0xFF).to_byte())
  out.push(((nlen >> 8) & 0xFF).to_byte())
  for b in raw {
    out.push(b)
  }
  let ad = legacy_playback_adler32(raw)
  out.push((((ad >> 24) & 0xFFU).reinterpret_as_int()).to_byte())
  out.push((((ad >> 16) & 0xFFU).reinterpret_as_int()).to_byte())
  out.push((((ad >> 8) & 0xFFU).reinterpret_as_int()).to_byte())
  out.push(((ad & 0xFFU).reinterpret_as_int()).to_byte())
  Bytes::from_array(out)
}

///|
fn legacy_playback_frame_wh(
  codec : String,
  width : Int32,
  height : Int32,
  pkt : Bytes,
) -> VideoFrame raise {
  let dec = VideoDecoder::open({
    index: 0,
    media_type: MediaType::Video,
    codec_id: codec,
    sample_rate: 0,
    channels: 0,
    width,
    height,
    extradata: None,
    bits_per_coded_sample: 0,
    palette: None,
  })
  let frames = dec.decode({
    stream_index: 0,
    data: pkt,
    pts: 0L,
    keyframe: true,
  })
  assert_eq(frames.length(), 1)
  frames[0]
}

///|
test "legacy video: MSRLE, MSVideo1, TSCC and 8BPS dispatch" {
  let msrle : Array[Byte] = [4, 1, 0, 0, 4, 2, 0, 0, 0, 1]
  let mf = legacy_playback_frame_wh(
    "msrle",
    4,
    2,
    Bytes::from_array(msrle),
  )
  assert_eq(mf.width(), 4)
  assert_eq(mf.height(), 2)
  assert_eq(mf.image_pixel_format(), Some("rgb24"))
  assert_eq(mf.pixel_bytes()[0].to_int(), 2)

  let msv = legacy_playback_frame_wh(
    "msvideo1",
    4,
    4,
    Bytes::from_array([5, 0x80]),
  )
  assert_eq(msv.width(), 4)
  assert_eq(msv.pixel_bytes()[0].to_int(), 5)

  let raw : Array[Byte] = [
    4, 1, 0, 0, 4, 1, 0, 0, 4, 1, 0, 0, 4, 1, 0, 0, 0, 1,
  ]
  let ts = legacy_playback_frame_wh(
    "camtasia",
    4,
    4,
    legacy_playback_zlib_stored(raw),
  )
  assert_eq(ts.width(), 4)
  assert_eq(ts.pixel_bytes()[0].to_int(), 1)

  let bps : Array[Byte] = []
  for _p in 0..<3 {
    legacy_playback_push_be16(bps, 3)
    legacy_playback_push_be16(bps, 3)
  }
  let planes : Array[Array[Int]] = [
    [10, 20, 30, 40],
    [50, 60, 70, 80],
    [90, 100, 110, 120],
  ]
  for p in 0..<3 {
    for row in 0..<2 {
      bps.push(1)
      bps.push(planes[p][row * 2].to_byte())
      bps.push(planes[p][row * 2 + 1].to_byte())
    }
  }
  let ef = legacy_playback_frame_wh(
    "8bps",
    2,
    2,
    Bytes::from_array(bps),
  )
  assert_eq(ef.width(), 2)
  let px = ef.pixel_bytes()
  assert_eq(px[0].to_int(), 10)
  assert_eq(px[1].to_int(), 50)
  assert_eq(px[2].to_int(), 90)
  assert_eq(px[px.length() - 1].to_int(), 120)
}

///|
test "legacy video: MSRLE, MSVideo1, TSCC and 8BPS tags map" {
  assert_eq(
    avi_video_codec_name(avi_mktag(0x6D, 0x72, 0x6C, 0x65)),
    "msrle",
  )
  assert_eq(avi_video_codec_name(1U), "msrle")
  assert_eq(avi_video_codec_name(2U), "msrle")
  assert_eq(
    avi_video_codec_name(avi_mktag(0x6D, 0x73, 0x76, 0x63)),
    "msvideo1",
  )
  assert_eq(
    avi_video_codec_name(avi_mktag(0x43, 0x52, 0x41, 0x4D)),
    "msvideo1",
  )
  assert_eq(
    avi_video_codec_name(avi_mktag(0x74, 0x73, 0x63, 0x63)),
    "camtasia",
  )
  assert_eq(
    avi_video_codec_name(avi_mktag(0x38, 0x42, 0x50, 0x53)),
    "8bps",
  )
  assert_eq(mov_codec_name("8BPS", ""), "8bps")
  assert_eq(matroska_vfw_codec(0x53504238U), "8bps")
  assert_eq(matroska_vfw_codec(0x63637374U), "camtasia")
  assert_eq(matroska_vfw_codec(0x656C726DU), "msrle")
  assert_eq(matroska_vfw_codec(0x4356534DU), "msvideo1")
}
