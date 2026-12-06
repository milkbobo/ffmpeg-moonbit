///|
/// SGI and Sun Rasterfile files through `MediaFile::open` and `VideoDecoder`
/// (the references are the ones of sgi_sunrast_realdata_wbtest.mbt).
fn sr_playback(
  name : String,
  format : String,
  codec : String,
  width : Int,
  height : Int,
  pix_fmt : String,
) -> Unit raise {
  let mf = MediaFile::open(sr_ref(name))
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
test "sgi: files open and decode through MediaFile" {
  sr_playback("enc/sgi_gray8_r1_16_12.sgi", "sgi_pipe", "sgi", 16, 12, "gray")
  sr_playback("enc/sgi_gray16be_r0_33_17.sgi", "sgi_pipe", "sgi", 33, 17, "gray16be")
  sr_playback("enc/sgi_rgb24_r1_7_5.sgi", "sgi_pipe", "sgi", 7, 5, "gbrp")
  sr_playback("enc/sgi_rgb48le_r1_16_12.sgi", "sgi_pipe", "sgi", 16, 12, "gbrp16be")
  sr_playback("enc/sgi_rgba_r0_16_12.sgi", "sgi_pipe", "sgi", 16, 12, "gbrap")
  sr_playback("enc/sgi_rgba64be_r1_16_12.sgi", "sgi_pipe", "sgi", 16, 12, "gbrap16be")
  sr_playback("hand/h_rgb_rle_shared.sgi", "sgi_pipe", "sgi", 12, 5, "gbrp")
}

///|
test "sunrast: files open and decode through MediaFile" {
  sr_playback("enc/sun_mono_r1_16_12.sun", "sunrast_pipe", "sunrast", 16, 12, "monow")
  sr_playback("enc/sun_gray_r0_33_17.sun", "sunrast_pipe", "sunrast", 33, 17, "gray")
  sr_playback("enc/sun_bgr_r1_7_5.sun", "sunrast_pipe", "sunrast", 7, 5, "bgr24")
  sr_playback("enc/sun_pal_r0_16_12.sun", "sunrast_pipe", "sunrast", 16, 12, "pal8")
  sr_playback("hand/h_rgb32.sun", "sunrast_pipe", "sunrast", 7, 3, "0rgb")
  sr_playback("hand/h_bgr32.sun", "sunrast_pipe", "sunrast", 7, 3, "0bgr")
  sr_playback("hand/h_mono4_pal.sun", "sunrast_pipe", "sunrast", 13, 3, "pal8")
}

///|
test "sgi, sunrast: a file behind a bad header is not opened" {
  // the probe takes a header with three bytes per channel, the decoder
  // refuses it (FFmpeg behaves the same way)
  let mut outcome = "opened"
  try { ignore(MediaFile::open(sr_ref("hand/x_bpc3.sgi"))) } catch {
    FormatNotFound => outcome = "FormatNotFound"
    DemuxError(_) => outcome = "DemuxError"
    e => outcome = "other error"
  }
  assert_eq(outcome, "DemuxError")
  outcome = "opened"
  try { ignore(MediaFile::open(sr_ref("hand/x_depth16.sun"))) } catch {
    DemuxError(_) => outcome = "DemuxError"
    e => outcome = "other error"
  }
  assert_eq(outcome, "DemuxError")
}
