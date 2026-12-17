///|
/// MP4/Matroska VP9/AV1 + Opus to Enhanced FLV stream-copy remux tests.

///|
test "remux: MP4 and Matroska VP9/AV1 + Opus to Enhanced FLV keeps streams" {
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
  let cases : Array[(String, Bytes, Array[Bytes], String, Bytes)] = [
    (
      "vp9",
      b"",
      vp9_frames,
      "vp9",
      Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0]),
    ),
    ("av1", av1c, av1_frames, "av1", av1c),
  ]
  for c in cases {
    let (codec, config, frames, flv_codec, expected_extra) = c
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
    let mkv = mux.finish()
    let mp4 = av_remux_to(mkv, output_format="mp4").unwrap()
    let mkv_frames = mp4_mkv_test_video_frames(mkv)
    let mkv_pcm = decode_audio_file(mkv)
    let containers : Array[(String, Bytes, Bytes)] = [
      ("matroska", mkv, av_matroska_to_flv(mkv).unwrap()),
      ("mp4", mp4, av_mp4_to_flv(mp4).unwrap()),
    ]
    for (label, input, direct) in containers {
      let flv = av_remux_to(input, output_format="flv").unwrap()
      assert_eq(flv, direct, msg="\{codec} \{label}")
      let file = av_flv_open(flv).unwrap()
      let video = file.video.unwrap()
      assert_eq(video.codec, flv_codec, msg="\{codec} \{label}")
      assert_eq(video.width, 64, msg="\{codec} \{label}")
      assert_eq(video.height, 48, msg="\{codec} \{label}")
      assert_eq(video.extradata, expected_extra, msg="\{codec} \{label}")
      assert_eq(
        file.packets.filter(p => p.stream == 0).length(),
        frames.length(),
        msg="\{codec} \{label}",
      )
      let audio = file.audio.unwrap()
      assert_eq(audio.codec, "opus", msg="\{codec} \{label}")
      assert_eq(audio.sample_rate, 48000, msg="\{codec} \{label}")
      assert_eq(audio.channels, 2, msg="\{codec} \{label}")
      assert_eq(audio.packets.length(), 5, msg="\{codec} \{label}")
      let flv_frames = mp4_mkv_test_video_frames(flv)
      assert_eq(flv_frames.length(), mkv_frames.length(), msg="\{codec} \{label}")
      for i in 0..<mkv_frames.length() {
        assert_eq(
          flv_frames[i],
          mkv_frames[i],
          msg="\{codec} \{label} decoded \{i}",
        )
      }
      ogg_mkv_test_audio_equal(mkv_pcm, decode_audio_file(flv))

      // FLV in-place rewrite.
      let rewritten = av_flv_remux(flv).unwrap()
      assert_eq(
        av_remux_to(flv, output_format="flv").unwrap(),
        rewritten,
        msg="\{codec} \{label} rewrite",
      )
      let rfile = av_flv_open(rewritten).unwrap()
      let rvideo = rfile.video.unwrap()
      assert_eq(rvideo.codec, flv_codec, msg="\{codec} \{label} rewrite")
      assert_eq(rvideo.extradata, expected_extra, msg="\{codec} \{label} rewrite")
      assert_eq(
        rfile.packets.filter(p => p.stream == 0).length(),
        frames.length(),
        msg="\{codec} \{label} rewrite",
      )
      assert_eq(
        rfile.audio.unwrap().packets.length(),
        5,
        msg="\{codec} \{label} rewrite",
      )
      let rframes = mp4_mkv_test_video_frames(rewritten)
      assert_eq(rframes.length(), mkv_frames.length(), msg="\{codec} rewrite")
      for i in 0..<mkv_frames.length() {
        assert_eq(rframes[i], mkv_frames[i], msg="\{codec} rewrite \{i}")
      }
      mkv_mp4_test_pcm_equal(decode_audio_file(flv), decode_audio_file(rewritten))
    }
  }
}

///|
test "remux: video-only VP9/AV1 Matroska/MP4 to Enhanced FLV keeps frames" {
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    av1_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let vp9_frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    vp9_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let cases : Array[(String, Bytes, Array[Bytes], String, Bytes)] = [
    (
      "vp9",
      b"",
      vp9_frames,
      "vp9",
      Bytes::from_array([1, 0, 0, 0, 0, 0, 0x82, 2, 2, 2, 0, 0]),
    ),
    ("av1", av1c, av1_frames, "av1", av1c),
  ]
  for c in cases {
    let (codec, config, frames, flv_codec, expected_extra) = c
    let mux = mkv_video_muxer_new(64, 48, config, video_codec=codec).unwrap()
    for i, frame in frames {
      mux.write_video(frame, (i * 100).to_int64(), 100, keyframe=i == 0)
        .unwrap()
    }
    let mkv = mux.finish()
    let mp4 = av_remux_to(mkv, output_format="mp4").unwrap()
    let mkv_frames = mp4_mkv_test_video_frames(mkv)
    let containers : Array[(String, Bytes, Bytes)] = [
      ("matroska", mkv, av_matroska_to_flv(mkv).unwrap()),
      ("mp4", mp4, av_mp4_to_flv(mp4).unwrap()),
    ]
    for (label, input, direct) in containers {
      let flv = av_remux_to(input, output_format="flv").unwrap()
      assert_eq(flv, direct, msg="\{codec} \{label}")
      let file = av_flv_open(flv).unwrap()
      let video = file.video.unwrap()
      assert_eq(video.codec, flv_codec, msg="\{codec} \{label}")
      assert_eq(video.width, 64, msg="\{codec} \{label}")
      assert_eq(video.height, 48, msg="\{codec} \{label}")
      assert_eq(video.extradata, expected_extra, msg="\{codec} \{label}")
      assert_true(file.audio is None, msg="\{codec} \{label}")
      assert_eq(
        file.packets.filter(p => p.stream == 0).length(),
        frames.length(),
        msg="\{codec} \{label}",
      )
      let flv_frames = mp4_mkv_test_video_frames(flv)
      assert_eq(flv_frames.length(), mkv_frames.length(), msg="\{codec} \{label}")
      for i in 0..<mkv_frames.length() {
        assert_eq(
          flv_frames[i],
          mkv_frames[i],
          msg="\{codec} \{label} decoded \{i}",
        )
      }
      // Video-only FLV in-place rewrite.
      let rewritten = av_flv_remux(flv).unwrap()
      let rfile = av_flv_open(rewritten).unwrap()
      assert_eq(
        rfile.video.unwrap().codec,
        flv_codec,
        msg="\{codec} \{label} rewrite",
      )
      assert_true(rfile.audio is None, msg="\{codec} \{label} rewrite")
      assert_eq(
        rfile.packets.filter(p => p.stream == 0).length(),
        frames.length(),
        msg="\{codec} \{label} rewrite",
      )
    }
  }
}
