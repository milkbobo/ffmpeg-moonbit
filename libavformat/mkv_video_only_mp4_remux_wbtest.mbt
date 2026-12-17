///|
/// Video-only Matroska/WebM to MP4 stream-copy remux tests.

///|
test "remux: video-only Matroska H.264/HEVC/VP9/AV1 to MP4 keeps samples" {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let hevc_fixture = @libavutil.av_base64_decode(
    mp4_av_hevc_src_b64,
    100000,
  ).unwrap()
  let hevc_movie = av_mov_open(hevc_fixture).unwrap()
  let hevc_vi = mp4_av_bframes_find(hevc_movie, "vide")
  let hvcc = hevc_movie.tracks[hevc_vi].extradata.unwrap()
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let normalized_vp9 = Bytes::from_array([1, 0, 0, 0x82])
  let cases : Array[(String, Bytes, String, String, Bytes)] = [
    ("h264", avcc, "h264", "avc1", avcc),
    ("hevc", hvcc, "hevc", "hvc1", hvcc),
    ("vp9", b"", "vp9", "vp09", normalized_vp9),
    ("av1", av1c, "av1", "av01", av1c),
  ]
  for c in cases {
    let (codec, config, mp4_codec, brand, expected_extra) = c
    let mux = mkv_video_muxer_new(64, 48, config, video_codec=codec).unwrap()
    mux.write_video(b"v0", 0L, 40, keyframe=true).unwrap()
    mux.write_video(b"v1", 40L, 40, keyframe=false).unwrap()
    let source = mux.finish()
    let output = av_matroska_to_mp4(source).unwrap()
    assert_eq(av_remux_to(source, output_format="mp4").unwrap(), output)
    let movie = av_mov_open(output).unwrap()
    assert_eq(movie.tracks.length(), 1, msg=codec)
    let video = movie.tracks[0]
    assert_eq(mp4_remux_video_codec(video), mp4_codec, msg=codec)
    assert_true(movie.compatible_brands.contains(brand), msg=codec)
    assert_eq(video.width, 64, msg=codec)
    assert_eq(video.height, 48, msg=codec)
    assert_eq(video.extradata, Some(expected_extra), msg=codec)
    assert_eq(video.samples.length(), 2, msg=codec)
    for i in 0..<2 {
      let sample = video.samples[i]
      let expected = if i == 0 { b"v0" } else { b"v1" }
      assert_eq(
        mp4_remux_sample(output, sample).unwrap(),
        expected,
        msg="\{codec} frame \{i}",
      )
      assert_eq(sample.keyframe, i == 0, msg="\{codec} key \{i}")
      assert_eq(sample.duration, 3600U, msg="\{codec} duration \{i}")
    }
  }
}
