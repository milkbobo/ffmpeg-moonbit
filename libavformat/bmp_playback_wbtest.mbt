///|
/// BMP files through `MediaFile::open` and `VideoDecoder`: the picture is
/// FFmpeg's raw frame (the references are made by scratch/bmp_ref/gen.sh).
fn bmp_playback(name : String, pix_fmt : String) -> Unit raise {
  let mf = MediaFile::open(bmp_ref(name + ".bmp"))
  assert_eq(mf.format_name, "bmp_pipe")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, "bmp")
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
test "bmp: a BMP file opens and decodes through MediaFile" {
  bmp_playback("s_bgra", "bgra")
  bmp_playback("s_bgr24", "bgr24")
  bmp_playback("s_rgb565le", "rgb565le")
  bmp_playback("s_pal8", "pal8")
  // the probe scores of `bmp_probe`: the four bytes after the file size
  // (both reserved fields) are zero in a normal file
  assert_eq(av_bmp_probe(bmp_ref("s_bgra.bmp")), probe_score_extension + 1)
  let marked = bmp_ref("s_bgra.bmp")[0:6].to_owned() +
    b"\x00\x00\x01\x00" +
    bmp_ref("s_bgra.bmp")[10:].to_owned()
  assert_eq(av_bmp_probe(marked), probe_score_extension / 4)
  assert_eq(av_bmp_probe(b"GIF89a"), 0)
}
