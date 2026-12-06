///|
/// JPEG-LS files through `MediaFile::open` and `VideoDecoder` (the references
/// are the ones of jpegls_realdata_wbtest.mbt).
fn jpegls_playback(
  name : String,
  format : String,
  codec : String,
  width : Int,
  height : Int,
  pix_fmt : String,
) -> Unit raise {
  let mf = MediaFile::open(jls_ref(name))
  assert_eq(mf.format_name, format)
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, codec)
  let dec = VideoDecoder::open(mf.streams[0])
  let mut seen = 0
  while mf.next_packet() is Some(packet) {
    for frame in dec.decode(packet) {
      assert_eq(frame.image_pixel_format(), Some(pix_fmt))
      assert_eq(frame.width(), width)
      assert_eq(frame.height(), height)
      seen = seen + 1
    }
  }
  assert_eq(seen, 1)
}

///|
test "jpegls: JPEG-LS files open and decode through MediaFile" {
  // SOI followed by SOF55: the `jpegls_pipe` demuxer
  jpegls_playback("enc/g_16_12.jls", "jpegls_pipe", "jpegls", 16, 12, "gray")
  jpegls_playback("enc/c_16_12.jls", "jpegls_pipe", "jpegls", 16, 12, "rgb24")
  jpegls_playback("enc/w_16_12.jls", "jpegls_pipe", "jpegls", 16, 12, "gray16le")
  jpegls_playback("hand/h_g4.jls", "jpegls_pipe", "jpegls", 19, 11, "gray")
}

///|
test "jpegls: a file behind an application segment is not detected" {
  // FFmpeg's `jpeg_pipe` probe scores it below the threshold as well
  let mut outcome = "opened"
  try { ignore(MediaFile::open(jls_ref("hand/h_xfrm1.jls"))) } catch {
    FormatNotFound => outcome = "FormatNotFound"
    e => outcome = "other error"
  }
  assert_eq(outcome, "FormatNotFound")
}
