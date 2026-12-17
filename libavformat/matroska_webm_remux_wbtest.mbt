///|
/// Matroska/WebM to WebM stream-copy remux tests (2026-12-16).

///|
fn matroska_webm_test_frames_equal(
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
fn matroska_webm_test_vp9_frames() -> Array[Bytes] raise {
  let frames : Array[Bytes] = []
  for f in webm_av_vp9_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  frames
}

///|
fn matroska_webm_test_av1_frames() -> Array[Bytes] raise {
  let frames : Array[Bytes] = []
  for f in mp4_av1_real_frames_b64 {
    frames.push(@libavutil.av_base64_decode(f, 4096).unwrap())
  }
  frames
}

///|
test "remux: WebM VP9+Opus round-trips with pre-skip and discard padding" {
  let frames = matroska_webm_test_vp9_frames()
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mux = webm_av_muxer_new(
    64,
    48,
    channels=1,
    pre_skip=312,
    audio_discard_padding=648,
  ).unwrap()
  for i, frame in frames {
    mux.write_video(frame, i.to_int64() * 100L, 100, keyframe=i == 0).unwrap()
  }
  for k = 0; k < 3; k = k + 1 {
    mux.write_audio(opus_packet, k.to_int64() * 20L, 20).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let src = av_matroska_open(source).unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
  assert_eq(out.tracks[1].codec_priv, src.tracks[1].codec_priv)
  assert_eq(out.tracks[1].codec_delay, src.tracks[1].codec_delay)
  assert_true(out.tracks[1].codec_delay > 0UL)
  assert_eq(out.tracks[1].seek_preroll, 80000000UL)
  assert_eq(out.tracks[0].language, src.tracks[0].language)
  assert_eq(out.tracks[1].language, src.tracks[1].language)
  for stream_index in [0, 1] {
    let src_packets = src.packets.filter(p => p.stream_index == stream_index)
    let out_packets = out.packets.filter(p => p.stream_index == stream_index)
    assert_eq(out_packets.length(), src_packets.length())
    for i, packet in src_packets {
      let got = out_packets[i]
      assert_eq(got.data, packet.data, msg="data \{stream_index} \{i}")
      assert_eq(got.pts, packet.pts, msg="pts \{stream_index} \{i}")
      assert_eq(got.is_keyframe, packet.is_keyframe, msg="key \{stream_index} \{i}")
      assert_eq(
        got.discard_padding,
        packet.discard_padding,
        msg="discard \{stream_index} \{i}",
      )
    }
  }
  matroska_webm_test_frames_equal(source, output)
  mp4_webm_test_audio_equal(source, output, "opus")
}

///|
test "remux: WebM AV1+Opus round-trips with av1C" {
  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let frames = matroska_webm_test_av1_frames()
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mux = webm_av_muxer_new(
    64,
    48,
    channels=1,
    pre_skip=312,
    video_codec="av1",
    av1c~,
  ).unwrap()
  for i, frame in frames {
    mux.write_video(frame, i.to_int64() * 100L, 100, keyframe=i == 0).unwrap()
  }
  for k = 0; k < 3; k = k + 1 {
    mux.write_audio(opus_packet, k.to_int64() * 20L, 20).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(out.tracks[0].codec_priv, Some(av1c))
  assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
  assert_true(out.tracks[1].codec_delay > 0UL)
  assert_eq(out.tracks[1].seek_preroll, 80000000UL)
  let src = av_matroska_open(source).unwrap()
  for stream_index in [0, 1] {
    let src_packets = src.packets.filter(p => p.stream_index == stream_index)
    let out_packets = out.packets.filter(p => p.stream_index == stream_index)
    assert_eq(out_packets.length(), src_packets.length())
    for i, packet in src_packets {
      let got = out_packets[i]
      assert_eq(got.data, packet.data, msg="data \{stream_index} \{i}")
      assert_eq(got.pts, packet.pts, msg="pts \{stream_index} \{i}")
      assert_eq(got.is_keyframe, packet.is_keyframe, msg="key \{stream_index} \{i}")
    }
  }
  matroska_webm_test_frames_equal(source, output)
  mp4_webm_test_audio_equal(source, output, "opus")
}

///|
test "remux: Matroska video-only VP9 and AV1 to WebM" {
  let frames = matroska_webm_test_vp9_frames()
  let mux = webm_vp9_muxer_new(64, 48, doctype="matroska", language="spa").unwrap()
  for i, frame in frames {
    mux.write_packet(frame, duration=100, keyframe=i == 0).unwrap()
  }
  let source = mux.finish()
  assert_false(av_matroska_open(source).unwrap().is_webm)
  let output = av_remux_to(source, output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 1)
  assert_eq(out.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(out.tracks[0].language, "spa")
  assert_eq(out.packets.length(), 5)
  for i, frame in frames {
    assert_eq(out.packets[i].data, frame, msg="vp9 data \{i}")
    assert_eq(out.packets[i].is_keyframe, i == 0, msg="vp9 key \{i}")
    assert_eq(out.packets[i].pts, i.to_int64() * 100L, msg="vp9 pts \{i}")
  }
  matroska_webm_test_frames_equal(source, output)

  let av1c = @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
  let av1_frames = matroska_webm_test_av1_frames()
  let mux = webm_av1_muxer_new(64, 48, av1c, doctype="matroska").unwrap()
  for i, frame in av1_frames {
    mux.write_packet(frame, duration=100, keyframe=i == 0).unwrap()
  }
  let source = mux.finish()
  assert_false(av_matroska_open(source).unwrap().is_webm)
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
  matroska_webm_test_frames_equal(source, output)
}

///|
test "remux: Matroska/WebM audio-only Opus to WebM keeps pre-skip and trim" {
  for doctype in ["matroska", "webm"] {
    let mux = webm_opus_muxer_new(
      channels=1,
      pre_skip=312,
      input_sample_rate=48000,
      doctype~,
    ).unwrap()
    let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
    for _ in 0..<3 {
      mux.write_packet(opus_packet).unwrap()
    }
    let source = mux.finish_trimmed(2000L).unwrap()
    let output = av_remux_to(source, output_format="webm").unwrap()
    let src = av_matroska_open(source).unwrap()
    let out = av_matroska_open(output).unwrap()
    assert_true(out.is_webm)
    assert_eq(out.tracks.length(), 1)
    assert_eq(out.tracks[0].codec_id, Some("A_OPUS"))
    assert_eq(out.tracks[0].codec_priv, src.tracks[0].codec_priv)
    assert_true(out.tracks[0].codec_delay > 0UL)
    assert_eq(out.tracks[0].seek_preroll, 80000000UL)
    let src_packets = src.packets.filter(p => p.stream_index == 0)
    let out_packets = out.packets.filter(p => p.stream_index == 0)
    assert_eq(out_packets.length(), src_packets.length())
    for i, packet in src_packets {
      assert_eq(out_packets[i].data, packet.data, msg="data \{i}")
    }
    let src_pcm = decode_audio_file(source)
    let out_pcm = decode_audio_file(output)
    assert_eq(out_pcm.codec_id(), "opus")
    assert_eq(out_pcm.samples()[0].length(), 2000)
    assert_eq(out_pcm.samples()[0].length(), src_pcm.samples()[0].length())
    let a = src_pcm.samples()[0]
    let b = out_pcm.samples()[0]
    let step = (a.length() / 128).max(1)
    let mut i = 0
    while i < a.length() {
      assert_true((a[i] - b[i]).abs() < 1.0e-9, msg="pcm \{i}")
      i += step
    }
  }
}

///|
test "remux: Matroska VP9+Vorbis to WebM keeps Vorbis CodecPrivate and PCM" {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  let ogg = decode_audio_file(wav.finish()).to_ogg_vorbis()
  let vorbis = av_ogg_vorbis_open(ogg).unwrap()
  let xiph = playback_ogg_vorbis_extradata(vorbis)
  let frames = matroska_webm_test_vp9_frames()
  let mux = mkv_av_muxer_new(
    64,
    48,
    b"",
    vorbis.sample_rate,
    channels=vorbis.channels,
    audio_codec="A_VORBIS",
    audio_private=xiph,
    video_codec="vp9",
  ).unwrap()
  for i, frame in frames {
    mux.write_video(frame, i.to_int64() * 100L, 100, keyframe=i == 0).unwrap()
  }
  for i, packet in vorbis.packets {
    mux.write_audio(packet.data, (i * 20).to_int64(), 20).unwrap()
  }
  let input = mux.finish()
  assert_false(av_matroska_open(input).unwrap().is_webm)
  let output = av_remux_to(input, output_format="webm").unwrap()
  let src = av_matroska_open(input).unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(out.tracks[0].codec_priv.unwrap_or(b"").length(), 0)
  assert_eq(out.tracks[1].codec_id, Some("A_VORBIS"))
  assert_eq(out.tracks[1].codec_priv, Some(xiph))
  assert_eq(out.tracks[1].audio.channels, vorbis.channels.reinterpret_as_uint().to_uint64())
  assert_eq(out.tracks[1].audio.samplerate, vorbis.sample_rate.to_double())
  assert_eq(out.tracks[1].codec_delay, 0UL)
  for stream_index in [0, 1] {
    let src_packets = src.packets.filter(p => p.stream_index == stream_index)
    let out_packets = out.packets.filter(p => p.stream_index == stream_index)
    assert_eq(out_packets.length(), src_packets.length())
    for i, packet in src_packets {
      let got = out_packets[i]
      assert_eq(got.data, packet.data, msg="data \{stream_index} \{i}")
      assert_eq(got.pts, packet.pts, msg="pts \{stream_index} \{i}")
      assert_eq(got.is_keyframe, packet.is_keyframe, msg="key \{stream_index} \{i}")
    }
  }
  let mf = MediaFile::open(output)
  assert_eq(mf.streams()[0].codec_id, "vp9")
  assert_eq(mf.streams()[1].codec_id, "vorbis")
  assert_eq(mf.streams()[1].sample_rate, vorbis.sample_rate)
  assert_eq(mf.streams()[1].channels, vorbis.channels)
  matroska_webm_test_frames_equal(input, output)
  mkv_codec_test_audio_equal(input, output, "vorbis")

  assert_true(
    webm_av_muxer_new(64, 48, audio_codec="vorbis") is Err(_),
  )
  assert_true(
    webm_av_muxer_new(
      64,
      48,
      audio_codec="vorbis",
      audio_private=xiph,
      sample_rate=0,
    ) is Err(_),
  )
  assert_true(
    webm_av_muxer_new(
      64,
      48,
      audio_codec="vorbis",
      audio_private=xiph,
      sample_rate=8000,
      pre_skip=1,
    ) is Err(_),
  )
  assert_true(
    webm_av_muxer_new(
      64,
      48,
      audio_codec="vorbis",
      audio_private=xiph,
      sample_rate=8000,
      audio_discard_padding=1,
    ) is Err(_),
  )
  assert_true(
    webm_av_muxer_new(64, 48, audio_codec="flac") is Err(_),
  )
}

///|
test "remux: Matroska to WebM rejects unsupported codecs and non-Matroska input" {
  let hevc_aac = @libavutil.av_base64_decode(mkv_av_b64, 1000000).unwrap()
  assert_eq(
    av_matroska_to_webm(hevc_aac),
    Err("remux: WebM supports only VP9 and AV1 video, found V_MPEGH/ISO/HEVC"),
  )
  let opus_51 = @libavutil.av_base64_decode(opus_51_webm_b64, 1000000).unwrap()
  assert_eq(
    av_matroska_to_webm(opus_51),
    Err("remux: WebM supports only mono or stereo Opus audio"),
  )
  let wav = wav_muxer_new(8000, 1, 16).unwrap()
  wav.write_samples(Array::makei(80, i => i * 100)[:])
  assert_eq(
    av_remux_to(wav.finish(), output_format="webm"),
    Err("remux: WebM output supports only MP4, Matroska, Ogg or FLV input"),
  )
}
///|
test "remux: long Matroska A/V timelines span multiple WebM Clusters" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mux = webm_av_muxer_new(64, 48, channels=1, pre_skip=312).unwrap()
  for i in 0..<350 {
    mux
    .write_video(
      b"\x82\x00\x01",
      i.to_int64() * 100L,
      100,
      keyframe=i % 20 == 0,
    )
    .unwrap()
  }
  for i in 0..<1700 {
    mux.write_audio(opus_packet, i.to_int64() * 20L, 20).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="webm").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.packets.length(), 2050)
  let video : Array[MkvPacket] = out.packets.filter(p => p.stream_index == 0)
  assert_eq(video.length(), 350)
  assert_eq(video[349].pts, 34900L)
  let cues = av_matroska_parse_cues(output).unwrap()
  assert_eq(cues.cues.length(), 18)
  assert_eq(cues.cues[17].time, 34000L)
  let clusters = mkv_index_clusters_rel(output, cues.segment_data_start)
  assert_true(clusters.length() >= 2, msg="expected multiple Clusters")
  assert_true(clusters.contains(cues.cues[0].cluster_position))
  assert_true(clusters.contains(cues.cues[17].cluster_position))
  assert_true(cues.cues[17].cluster_position > cues.cues[0].cluster_position)
}