///|
/// Radiance HDR files through `MediaFile::open` and `VideoDecoder` (the
/// references are the ones of hdr_realdata_wbtest.mbt).
fn hdr_playback(name : String, filename : String, width : Int, height : Int) -> Unit raise {
  let mf = MediaFile::open(hdr_ref(name), filename~)
  assert_eq(mf.format_name, "hdr_pipe")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, "hdr")
  let dec = VideoDecoder::open(mf.streams[0])
  let mut seen = 0
  while mf.next_packet() is Some(packet) {
    for frame in dec.decode(packet) {
      assert_eq(frame.image_pixel_format(), Some("gbrpf32le"))
      assert_eq(frame.width(), width)
      assert_eq(frame.height(), height)
      seen = seen + 1
    }
  }
  assert_eq(seen, 1)
}

///|
test "hdr: HDR files open and decode through MediaFile" {
  hdr_playback("enc/a_16_12.hdr", "a.hdr", 16, 12)
  hdr_playback("hand/h_rgbe_magic.hdr", "", 16, 12)
  hdr_playback("hand/h_narrow.hdr", "narrow.hdr", 5, 3)
}
