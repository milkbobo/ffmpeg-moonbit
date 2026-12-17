///|
/// MP4 to WebM stream-copy remux tests (2026-12-16).

///|
fn mp4_webm_test_frames_equal(
  source : Bytes,
  output : Bytes,
) -> Unit raise {
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  assert_true(src_frames.length() > 0)
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
fn mp4_webm_test_audio_equal(
  source : Bytes,
  output : Bytes,
  expected_codec : String,
) -> Unit raise {
  let src_pcm = decode_audio_file(source)
  let out_pcm = decode_audio_file(output)
  assert_eq(out_pcm.codec_id(), expected_codec)
  assert_eq(out_pcm.sample_rate(), 48000)
  assert_eq(out_pcm.channels(), src_pcm.channels())
  assert_eq(out_pcm.samples().length(), src_pcm.samples().length())
  for ch in 0..<src_pcm.samples().length() {
    let a = src_pcm.samples()[ch]
    let b = out_pcm.samples()[ch]
    assert_eq(b.length(), a.length(), msg="samples ch \{ch}")
    assert_true(a.length() > 0)
    let step = (a.length() / 128).max(1)
    let mut i = 0
    while i < a.length() {
      assert_true((a[i] - b[i]).abs() < 1.0e-9, msg="pcm ch \{ch} \{i}")
      i += step
    }
  }
}

///|
test "remux: MP4 AV1+Opus to WebM keeps av1C, OpusHead and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_opus_src_b64, 100000).unwrap()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(out.tracks[0].codec_priv, video.extradata)
  assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
  let head = opus_head_parse(out.tracks[1].codec_priv.unwrap()).unwrap()
  let src_head = opus_head_parse(audio.extradata.unwrap()).unwrap()
  assert_eq(head.0, src_head.0)
  assert_eq(head.1, src_head.1)
  assert_true(out.tracks[1].codec_delay > 0UL)
  assert_eq(out.tracks[1].seek_preroll, 80000000UL)

  let origin = mp4_mkv_test_origin(movie)
  let src_video = mp4_ts_samples(video)
  let out_video = out.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="video data \{i}",
    )
    assert_eq(out_video[i].is_keyframe, sample.keyframe, msg="video key \{i}")
    assert_eq(
      out_video[i].pts,
      mp4_webm_ms(sample.pts, video.timescale) - origin,
      msg="video pts \{i}",
    )
  }
  let src_audio = mp4_ts_samples(audio)
  let out_audio = out.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i, sample in src_audio {
    assert_eq(
      out_audio[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="audio data \{i}",
    )
    assert_true(
      mp4_mkv_test_close(
        out_audio[i].pts,
        mp4_webm_ms(sample.pts, audio.timescale) - origin,
        1L,
      ),
      msg="audio pts \{i}",
    )
  }
  let mf = MediaFile::open(output)
  assert_eq(mf.format_name(), "matroska,webm")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "av1")
  assert_eq(streams[0].width, video.width)
  assert_eq(streams[0].height, video.height)
  assert_eq(streams[1].codec_id, "opus")
  assert_eq(streams[1].sample_rate, 48000)
  mp4_webm_test_frames_equal(source, output)
  mp4_webm_test_audio_equal(source, output, "opus")
}

///|
test "remux: MP4 VP9+Opus to WebM keeps packets and decodes identically" {
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let mux = mp4_av_muxer_new(
    64,
    48,
    vpcc,
    48000,
    1,
    aac_priming=312,
    audio_codec="opus",
    video_codec="vp9",
  ).unwrap()
  for i, f in webm_av_vp9_frames_b64 {
    let frame = @libavutil.av_base64_decode(f, 4096).unwrap()
    mux.write_video(frame, duration=9000, keyframe=i == 0).unwrap()
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  for _ in 0..<10 {
    mux.write_audio(opus_packet, duration=960).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(out.tracks[0].codec_priv.unwrap_or(b"").length(), 0)
  assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
  let head = opus_head_parse(out.tracks[1].codec_priv.unwrap()).unwrap()
  assert_eq(head.0, 1)
  assert_eq(head.1, 312)
  assert_true(out.tracks[1].codec_delay > 0UL)
  assert_eq(out.tracks[1].seek_preroll, 80000000UL)

  let origin = mp4_mkv_test_origin(movie)
  let src_video = mp4_ts_samples(video)
  let out_video = out.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), 5)
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="video data \{i}",
    )
    assert_eq(out_video[i].is_keyframe, sample.keyframe, msg="video key \{i}")
    assert_eq(
      out_video[i].pts,
      mp4_webm_ms(sample.pts, video.timescale) - origin,
      msg="video pts \{i}",
    )
  }
  let src_audio = mp4_ts_samples(audio)
  let out_audio = out.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), 10)
  for i, sample in src_audio {
    assert_eq(
      out_audio[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="audio data \{i}",
    )
    assert_true(
      mp4_mkv_test_close(
        out_audio[i].pts,
        mp4_webm_ms(sample.pts, audio.timescale) - origin,
        1L,
      ),
      msg="audio pts \{i}",
    )
  }
  let mf = MediaFile::open(output)
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "vp9")
  assert_eq(streams[0].width, 64)
  assert_eq(streams[0].height, 48)
  assert_eq(streams[1].codec_id, "opus")
  mp4_webm_test_frames_equal(source, output)
  mp4_webm_test_audio_equal(source, output, "opus")
}

///|
test "remux: video-only VP9 and AV1 MP4 to WebM" {
  let frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let mux = mp4_vp9_muxer_new(64, 48, vpcc).unwrap()
  for i, frame in frames {
    mux.write_packet(frame, duration=9000, keyframe=i == 0).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 1)
  assert_eq(out.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(out.packets.length(), 5)
  for i, frame in frames {
    assert_eq(out.packets[i].data, frame, msg="vp9 data \{i}")
    assert_eq(out.packets[i].is_keyframe, i == 0, msg="vp9 key \{i}")
    assert_eq(out.packets[i].pts, i.to_int64() * 100L, msg="vp9 pts \{i}")
  }
  mp4_webm_test_frames_equal(source, output)

  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    av1_frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  let mux = mp4_av1_muxer_new(64, 48, av1c).unwrap()
  for i, frame in av1_frames {
    mux.write_packet(frame, duration=9000, keyframe=i == 0).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 1)
  assert_eq(out.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(out.tracks[0].codec_priv, Some(av1c))
  assert_eq(out.packets.length(), 5)
  for i, frame in av1_frames {
    assert_eq(out.packets[i].data, frame, msg="av1 data \{i}")
    assert_eq(out.packets[i].is_keyframe, i == 0, msg="av1 key \{i}")
    assert_eq(out.packets[i].pts, i.to_int64() * 100L, msg="av1 pts \{i}")
  }
  mp4_webm_test_frames_equal(source, output)
}

///|
test "remux: WebM rejects unsupported MP4 tracks and non-MP4 input" {
  let h264_opus = remux_mp4_audio_source("opus", 48000, 312, 960)
  assert_true(av_mp4_to_webm(h264_opus) is Err(_))
  let av1_aac = @libavutil.av_base64_decode(mp4_av_av1_src_b64, 100000).unwrap()
  assert_true(av_mp4_to_webm(av1_aac) is Err(_))
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let mux = mp4_av_muxer_new(64, 48, vpcc, 44100, 2, video_codec="vp9").unwrap()
  mux.write_video(b"\x82\x00\x01", duration=3000, keyframe=true).unwrap()
  mux.write_audio(b"\x11\x22\x33", duration=1024).unwrap()
  assert_true(av_mp4_to_webm(mux.finish()) is Err(_))
  assert_true(
    webm_av_muxer_new(64, 48, video_codec="av1", av1c=b"") is Err(_),
  )
  assert_true(webm_av_muxer_new(64, 48, video_codec="h264") is Err(_))
  let mkv_source = @libavutil.av_base64_decode(mkv_av_b64, 1000000).unwrap()
  assert_true(av_remux_to(mkv_source, output_format="webm") is Err(_))
  let wav = wav_muxer_new(8000, 1, 16).unwrap()
  wav.write_samples(Array::makei(80, i => i * 100)[:])
  assert_eq(
    av_remux_to(wav.finish(), output_format="webm"),
    Err("remux: WebM output supports only MP4, Matroska, Ogg or FLV input"),
  )
}
///|
test "remux: long MP4 timelines span multiple WebM Clusters" {
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let mux = mp4_av_muxer_new(
    64,
    48,
    vpcc,
    48000,
    1,
    audio_codec="opus",
    video_codec="vp9",
  ).unwrap()
  for i in 0..<350 {
    mux
    .write_video(b"\x82\x00\x01", duration=9000, keyframe=i % 20 == 0)
    .unwrap()
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  for _ in 0..<1700 {
    mux.write_audio(opus_packet, duration=960).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.packets.length(), 2050)
  let video : Array[MkvPacket] = out.packets.filter(p => p.stream_index == 0)
  let audio : Array[MkvPacket] = out.packets.filter(p => p.stream_index == 1)
  assert_eq(video.length(), 350)
  assert_eq(audio.length(), 1700)
  assert_eq(video[349].pts, 34900L)
  let cues = av_matroska_parse_cues(output).unwrap()
  assert_eq(cues.cues.length(), 18)
  assert_eq(cues.cues[17].time, 34000L)
  let clusters = mkv_index_clusters_rel(output, cues.segment_data_start)
  assert_true(clusters.length() >= 2, msg="expected multiple Clusters")
  assert_true(clusters.contains(cues.cues[0].cluster_position))
  assert_true(clusters.contains(cues.cues[17].cluster_position))
  assert_true(cues.cues[17].cluster_position > cues.cues[0].cluster_position)
  let key_pts : Array[Int64] = []
  for p in video {
    if p.is_keyframe {
      key_pts.push(p.pts)
    }
  }
  assert_eq(key_pts.length(), cues.cues.length())
  for i, cue in cues.cues {
    assert_eq(cue.time, key_pts[i], msg="cue time \{i}")
  }
}

///|
test "remux: long video-only VP9 and AV1 MP4 timelines span multiple WebM Clusters" {
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let mux = mp4_vp9_muxer_new(64, 48, vpcc).unwrap()
  for i in 0..<350 {
    mux
    .write_packet(b"\x82\x00\x01", duration=9000, keyframe=i % 20 == 0)
    .unwrap()
  }
  let output = av_remux_to(mux.finish(), output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.packets.length(), 350)
  assert_eq(out.packets[349].pts, 34900L)
  let cues = av_matroska_parse_cues(output).unwrap()
  assert_eq(cues.cues.length(), 18)
  assert_eq(cues.cues[17].time, 34000L)
  let clusters = mkv_index_clusters_rel(output, cues.segment_data_start)
  assert_true(clusters.length() >= 2)
  assert_true(clusters.contains(cues.cues[17].cluster_position))
  assert_true(cues.cues[17].cluster_position > cues.cues[0].cluster_position)

  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1 = mp4_av1_muxer_new(64, 48, av1c).unwrap()
  for i in 0..<350 {
    av1
    .write_packet(b"\x12\x00", duration=9000, keyframe=i % 20 == 0)
    .unwrap()
  }
  let output = av_remux_to(av1.finish(), output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(out.tracks[0].codec_priv, Some(av1c))
  assert_eq(out.packets.length(), 350)
  assert_eq(out.packets[349].pts, 34900L)
  let cues = av_matroska_parse_cues(output).unwrap()
  assert_eq(cues.cues.length(), 18)
  assert_eq(cues.cues[17].time, 34000L)
  let clusters = mkv_index_clusters_rel(output, cues.segment_data_start)
  assert_true(clusters.length() >= 2)
  assert_true(clusters.contains(cues.cues[17].cluster_position))
}