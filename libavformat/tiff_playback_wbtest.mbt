///|
/// TIFF files through `MediaFile::open` and `VideoDecoder` (the references
/// are the ones of tiff_realdata_wbtest.mbt).
fn tiff_playback(name : String, pix_fmt : String) -> Unit raise {
  let mf = MediaFile::open(tiff_ref(name))
  assert_eq(mf.format_name, "tiff_pipe")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, "tiff")
  let dec = VideoDecoder::open(mf.streams[0])
  let mut seen = 0
  while mf.next_packet() is Some(packet) {
    for frame in dec.decode(packet) {
      assert_eq(frame.image_pixel_format(), Some(pix_fmt))
      seen = seen + 1
    }
  }
  assert_eq(seen, 1)
}

///|
test "tiff: TIFF files open and decode through MediaFile" {
  tiff_playback("enc/e_gray_raw.tif", "gray8")
  tiff_playback("enc/e_rgb48le_lzw.tif", "rgb48")
  tiff_playback("enc/e_yuv422p_raw.tif", "yuv422p")
  tiff_playback("enc/e_monob_packbits.tif", "monoblack")
  tiff_playback("hand/h_pal4_raw.tif", "pal8")
  tiff_playback("hand/h_gray8_be.tif", "gray8")
}
