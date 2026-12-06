///|
/// A QOI file through `MediaFile::open` and `VideoDecoder` (the references
/// are the ones of targa_realdata_wbtest.mbt).
fn qoi_playback(name : String, pix_fmt : String) -> Unit raise {
  let mf = MediaFile::open(targa_ref(name))
  assert_eq(mf.format_name, "qoi_pipe")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, "qoi")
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
test "targa: QOI files open through MediaFile, Targa files cannot be probed" {
  qoi_playback("enc/q_rgb24_16_12.qoi", "rgb24")
  qoi_playback("hand/h_qoi_rgba_run.qoi", "rgba")
  // a Targa file has no magic to probe for (in FFmpeg too the format has to
  // be given): it goes through `av_targa_decode` only
  for name in ["enc/e_bgr24_0.tga", "hand/h_bgra_runs.tga"] {
    try {
      let _ = MediaFile::open(targa_ref(name), filename="picture.tga")
      fail("a Targa file cannot be probed")
    } catch {
      FormatNotFound => ()
      _ => fail("expected FormatNotFound")
    }
  }
}
