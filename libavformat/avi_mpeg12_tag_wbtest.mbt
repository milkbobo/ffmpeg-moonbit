///|
/// Headerless MPEG pictures carried with the dimensions and codec tag in AVI.
test "AVI playback opens VCR2 and BW10 without MPEG sequence headers" {
  let cases : Array[(String, Bytes, Bytes, String)] = [
    ("VCR2", b"\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\xb5\x8f\xff\xf3\x41\x80\x00\x00\x01\x01\x23\xf9\x45\x29\x4b\xf7\x0b\xcd\x80", b"\x00\x00\x01\x00\x00\x57\xff\xfb\x80\x00\x00\x01\xb5\x81\x1f\xf3\x41\x80\x00\x00\x01\x01\x22\x70", "3862f8a9c82fde4baabf596983e375bd"),
    ("BW10", b"\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\x01\x23\xf9\x45\x29\x4b\xf7\x0b\xcd\x80", b"\x00\x00\x01\x00\x00\x57\xff\xf8\x80\x00\x00\x01\x01\x22\x70", "449f1aa73405fb30c333533ce279a095"),
  ]
  for (tag, first, second, expected) in cases {
    let cfg = AviVideoStreamConfig::new(avi_mux_tag(tag), 16, 16, frame_rate=(1, 25))
    let mux = AviMuxer::new([], video=Some(cfg)).unwrap()
    mux.write_packet(0, first, is_keyframe=true).unwrap()
    mux.write_packet(0, second, is_keyframe=false).unwrap()
    let mf = MediaFile::open(mux.finish())
    assert_eq(mf.streams[0].codec_id, tag)
    assert_eq((mf.streams[0].width, mf.streams[0].height), (16, 16))
    let dec = VideoDecoder::open(mf.streams[0])
    let frames : Array[VideoFrame] = []
    while mf.next_packet() is Some(packet) {
      for frame in dec.decode(packet) { frames.push(frame) }
    }
    for frame in dec.finish_video() { frames.push(frame) }
    assert_eq(frames.length(), 2)
    for frame in frames { assert_eq(avi_frame_md5(frame), expected) }
  }
}

///|
/// FFmpeg MPEG-2 I picture with the SLIF first-slice marker cleared.
test "AVI playback decodes the SLIF first-slice marker" {
  let packet = b"\x00\x00\x01\xb3\x01\x00\x10\x12\xff\xff\xe0\x18\x00\x00\x01\xb5\x14\x8a\x00\x01\x00\x17\x00\x00\x01\xb8\x00\x08\x00\x40\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\xb5\x8f\xff\xf3\x41\x80\x00\x00\x01\x01\x11\xf9\x45\x29\x4b\xf7\x0b\xcd\x80"
  let cfg = AviVideoStreamConfig::new(avi_mux_tag("SLIF"), 16, 16, frame_rate=(1, 1))
  let mux = AviMuxer::new([], video=Some(cfg)).unwrap()
  mux.write_packet(0, packet, is_keyframe=true).unwrap()
  let mf = MediaFile::open(mux.finish())
  assert_eq(mf.streams[0].codec_id, "SLIF")
  let dec = VideoDecoder::open(mf.streams[0])
  let frames : Array[VideoFrame] = []
  while mf.next_packet() is Some(p) {
    for frame in dec.decode(p) { frames.push(frame) }
  }
  for frame in dec.finish_video() { frames.push(frame) }
  assert_eq(frames.length(), 1)
  assert_eq(avi_frame_md5(frames[0]), "449f1aa73405fb30c333533ce279a095")
}
