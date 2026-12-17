///|
/// Video-only Enhanced FLV to MP4 stream-copy remux tests.

///|
test "remux: Enhanced FLV video-only AV1 and VP9 to MP4 keeps frames" {
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    av1_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let av1_flv_out = flv_webm_test_new_file()
  flv_test_tag(av1_flv_out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(av1_flv_out, 9, 0, flv_webm_video_body(0x90, b"av01", av1c))
  for i, frame in av1_frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(
      av1_flv_out,
      9,
      i * 100,
      flv_webm_video_body(flags, b"av01", frame),
    )
  }
  let av1_flv = Bytes::from_array(av1_flv_out)
  assert_true(av_flv_open(av1_flv).unwrap().audio is None)
  let av1_mp4 = av_flv_to_mp4(av1_flv).unwrap()
  assert_eq(av_remux_to(av1_flv, output_format="mp4").unwrap(), av1_mp4)
  let movie = av_mov_open(av1_mp4).unwrap()
  assert_eq(movie.tracks.length(), 1)
  let video = movie.tracks[0]
  assert_eq(video.codec, "av01")
  assert_eq(video.width, 64)
  assert_eq(video.height, 48)
  assert_eq(video.extradata, Some(av1c))
  assert_true(movie.compatible_brands.contains("av01"))
  assert_eq(video.samples.length(), av1_frames.length())
  for i in 0..<video.samples.length() {
    let sample = video.samples[i]
    assert_eq(
      mp4_remux_sample(av1_mp4, sample).unwrap(),
      av1_frames[i],
      msg="av1 frame \{i}",
    )
    assert_eq(sample.keyframe, i == 0, msg="av1 key \{i}")
    assert_eq(sample.duration, 9000U, msg="av1 duration \{i}")
  }
  let src_frames = mp4_mkv_test_video_frames(av1_flv)
  let out_frames = mp4_mkv_test_video_frames(av1_mp4)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="av1 decoded \{i}")
  }

  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let vp9_frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    vp9_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let vp9_flv_out = flv_webm_test_new_file()
  flv_test_tag(vp9_flv_out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(vp9_flv_out, 9, 0, flv_webm_video_body(0x90, b"vp09", vpcc))
  for i, frame in vp9_frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(
      vp9_flv_out,
      9,
      i * 100,
      flv_webm_video_body(flags, b"vp09", frame),
    )
  }
  let vp9_flv = Bytes::from_array(vp9_flv_out)
  assert_true(av_flv_open(vp9_flv).unwrap().audio is None)
  let vp9_mp4 = av_flv_to_mp4(vp9_flv).unwrap()
  assert_eq(av_remux_to(vp9_flv, output_format="mp4").unwrap(), vp9_mp4)
  let movie9 = av_mov_open(vp9_mp4).unwrap()
  assert_eq(movie9.tracks.length(), 1)
  let video9 = movie9.tracks[0]
  assert_eq(video9.codec, "vp09")
  assert_eq(video9.width, 64)
  assert_eq(video9.height, 48)
  assert_eq(video9.extradata, Some(Bytes::from_array([1, 0, 0, 0x82])))
  assert_true(movie9.compatible_brands.contains("vp09"))
  assert_eq(video9.samples.length(), vp9_frames.length())
  for i in 0..<video9.samples.length() {
    let sample = video9.samples[i]
    assert_eq(
      mp4_remux_sample(vp9_mp4, sample).unwrap(),
      vp9_frames[i],
      msg="vp9 frame \{i}",
    )
    assert_eq(sample.keyframe, i == 0, msg="vp9 key \{i}")
    assert_eq(sample.duration, 9000U, msg="vp9 duration \{i}")
  }
  let src_frames9 = mp4_mkv_test_video_frames(vp9_flv)
  let out_frames9 = mp4_mkv_test_video_frames(vp9_mp4)
  assert_eq(out_frames9.length(), src_frames9.length())
  for i, frame in src_frames9 {
    assert_eq(out_frames9[i], frame, msg="vp9 decoded \{i}")
  }
}
