///|
/// Enhanced FLV VP9/AV1 video to MP4 stream-copy remux tests.

///|
test "remux: Enhanced FLV AV1+Opus to MP4 keeps av1C, OpusHead and decoded streams" {
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(1, 312)
  let out = flv_webm_test_new_file()
  flv_test_tag(out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(out, 9, 0, flv_webm_video_body(0x90, b"av01", av1c))
  for i, frame in frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(out, 9, i * 100, flv_webm_video_body(flags, b"av01", frame))
  }
  flv_test_tag(out, 8, 0, flv_webm_enhanced_audio_body(0, b"Opus", head))
  for i in 0..<5 {
    flv_test_tag(
      out,
      8,
      i * 20,
      flv_webm_enhanced_audio_body(1, b"Opus", opus_packet),
    )
  }
  let flv = Bytes::from_array(out)
  let mp4 = av_remux_to(flv, output_format="mp4").unwrap()
  assert_eq(av_flv_to_mp4(flv).unwrap(), mp4)
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 2)
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  assert_eq(video.codec, "av01")
  assert_eq(video.width, 64)
  assert_eq(video.height, 48)
  assert_eq(video.extradata, Some(av1c))
  assert_true(movie.compatible_brands.contains("av01"))
  assert_eq(video.samples.length(), frames.length())
  assert_eq(audio.codec, "Opus")
  assert_eq(audio.skip_samples, 312)
  assert_eq(audio.samples.length(), 5)
  for i in 0..<audio.samples.length() {
    assert_eq(
      mp4_remux_sample(mp4, audio.samples[i]).unwrap(),
      opus_packet,
      msg="opus mp4 \{i}",
    )
  }
  let src_frames = mp4_mkv_test_video_frames(flv)
  let out_frames = mp4_mkv_test_video_frames(mp4)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="av1 frame \{i}")
  }
  let src_pcm = decode_audio_file(flv)
  let out_pcm = decode_audio_file(mp4)
  assert_eq(out_pcm.samples()[0].length(), 5 * 960 - 312)
  ogg_mkv_test_audio_equal(src_pcm, out_pcm)
}

///|
test "remux: Enhanced FLV VP9+Opus to MP4 keeps vpcC, OpusHead and decoded streams" {
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(2, 312)
  let out = flv_webm_test_new_file()
  flv_test_tag(out, 18, 0, flv_webm_test_meta_body(64, 48))
  flv_test_tag(out, 9, 0, flv_webm_video_body(0x90, b"vp09", vpcc))
  for i, frame in frames {
    let flags = if i == 0 { 0x91 } else { 0xA1 }
    flv_test_tag(out, 9, i * 100, flv_webm_video_body(flags, b"vp09", frame))
  }
  flv_test_tag(out, 8, 0, flv_webm_enhanced_audio_body(0, b"Opus", head))
  for i in 0..<5 {
    flv_test_tag(
      out,
      8,
      i * 20,
      flv_webm_enhanced_audio_body(1, b"Opus", opus_packet),
    )
  }
  let flv = Bytes::from_array(out)
  let mp4 = av_flv_to_mp4(flv).unwrap()
  assert_eq(av_remux_to(flv, output_format="mp4").unwrap(), mp4)
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 2)
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  assert_eq(video.codec, "vp09")
  assert_eq(video.width, 64)
  assert_eq(video.height, 48)
  assert_eq(video.extradata, Some(Bytes::from_array([1, 0, 0, 0x82])))
  assert_true(movie.compatible_brands.contains("vp09"))
  assert_eq(video.samples.length(), frames.length())
  for i in 0..<video.samples.length() {
    assert_eq(
      mp4_remux_sample(mp4, video.samples[i]).unwrap(),
      frames[i],
      msg="vp9 frame \{i}",
    )
  }
  assert_eq(audio.codec, "Opus")
  assert_eq(audio.skip_samples, 312)
  assert_eq(audio.samples.length(), 5)
  let src_frames = mp4_mkv_test_video_frames(flv)
  let out_frames = mp4_mkv_test_video_frames(mp4)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="vp9 decoded \{i}")
  }
  let src_pcm = decode_audio_file(flv)
  let out_pcm = decode_audio_file(mp4)
  assert_eq(out_pcm.samples()[0].length(), 5 * 960 - 312)
  ogg_mkv_test_audio_equal(src_pcm, out_pcm)
}
