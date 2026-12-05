///|
/// PNM files through `MediaFile::open` and `VideoDecoder`: the picture is
/// FFmpeg's raw frame (the references are made by scratch/pnm_ref/gen.sh).
fn pnm_playback(name : String, codec : String, pix_fmt : String) -> Unit raise {
  let mf = MediaFile::open(pnm_ref(name))
  assert_eq(mf.format_name, "pnm_pipe")
  assert_eq(mf.streams.length(), 1)
  assert_eq(mf.streams[0].codec_id, codec)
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
test "pnm: PNM files open and decode through MediaFile" {
  pnm_playback("d_gray8.pgm", "pgm", "gray8")
  pnm_playback("d_rgb24.ppm", "ppm", "rgb24")
  pnm_playback("d_monowhite.pbm", "pbm", "monowhite")
  // a P7 header starts with a keyword, which `pnm_probe` does not know (in
  // FFmpeg too such a file needs the format given): PAM goes through
  // `av_pnm_decode` only
  assert_eq(av_pnm_probe(pnm_ref("p_rgba.pam")), 0)
  // the probe score of `pnm_probe`
  assert_eq(av_pnm_probe(b"P6\n16 12\n"), probe_score_extension + 2)
  assert_eq(av_pnm_probe(b"P5\r\r\n# c\n"), probe_score_extension + 2)
  assert_eq(av_pnm_probe(b"P6 16"), 0)
  assert_eq(av_pnm_probe(b"P"), 0)
  assert_eq(av_pnm_probe(b"PF\n1.0\n"), 0)
}
