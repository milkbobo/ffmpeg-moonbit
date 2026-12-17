///|
/// Matroska VP9/AV1 + Opus to MP4 stream-copy remux tests.

///|
test "remux: Matroska VP9/AV1 + Opus to MP4 keeps streams and decoded PCM" {
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    av1_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let vp9_frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    vp9_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(2, 312)
  let cases : Array[(String, Bytes, Array[Bytes], String, String, Bytes)] = [
    (
      "vp9",
      b"",
      vp9_frames,
      "vp9",
      "vp09",
      Bytes::from_array([1, 0, 0, 0x82]),
    ),
    ("av1", av1c, av1_frames, "av1", "av01", av1c),
  ]
  for c in cases {
    let (codec, config, frames, mp4_codec, brand, expected_extra) = c
    let mux = mkv_av_muxer_new(
      64,
      48,
      config,
      48000,
      channels=2,
      audio_codec="A_OPUS",
      audio_private=head,
      audio_priming=312,
      video_codec=codec,
    ).unwrap()
    for i, frame in frames {
      mux.write_video(frame, (i * 100).to_int64(), 100, keyframe=i == 0)
        .unwrap()
    }
    for i in 0..<5 {
      mux.write_audio(opus_packet, (i * 20).to_int64(), 20).unwrap()
    }
    let source = mux.finish()
    let output = av_remux_to(source, output_format="mp4").unwrap()
    assert_eq(av_matroska_to_mp4(source).unwrap(), output)
    let movie = av_mov_open(output).unwrap()
    assert_eq(movie.tracks.length(), 2, msg=codec)
    let vi = mp4_av_bframes_find(movie, "vide")
    let ai = mp4_av_bframes_find(movie, "soun")
    let video = movie.tracks[vi]
    let audio = movie.tracks[ai]
    assert_eq(mp4_remux_video_codec(video), mp4_codec, msg=codec)
    assert_true(movie.compatible_brands.contains(brand), msg=codec)
    assert_eq(video.extradata, Some(expected_extra), msg=codec)
    assert_eq(video.width, 64, msg=codec)
    assert_eq(video.height, 48, msg=codec)
    assert_eq(video.samples.length(), frames.length(), msg=codec)
    for i, sample in video.samples {
      assert_eq(
        mp4_remux_sample(output, sample).unwrap(),
        frames[i],
        msg="\{codec} video \{i}",
      )
      assert_eq(sample.keyframe, i == 0, msg="\{codec} key \{i}")
    }
    assert_eq(audio.codec, "Opus", msg=codec)
    assert_eq(audio.skip_samples, 312, msg=codec)
    assert_eq(audio.samples.length(), 5, msg=codec)
    for i, sample in audio.samples {
      assert_eq(
        mp4_remux_sample(output, sample).unwrap(),
        opus_packet,
        msg="\{codec} opus \{i}",
      )
    }
    let src_frames = mp4_mkv_test_video_frames(source)
    let out_frames = mp4_mkv_test_video_frames(output)
    assert_eq(out_frames.length(), src_frames.length(), msg=codec)
    for i in 0..<src_frames.length() {
      assert_eq(out_frames[i], src_frames[i], msg="\{codec} decoded \{i}")
    }
    mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  }
}
