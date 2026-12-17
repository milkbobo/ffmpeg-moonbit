///|
/// Matroska muxer and remux codec coverage for VP9/AV1 video and Vorbis
/// audio (2026-12-16).

///|
fn mkv_codec_test_opus_head(channels : Int32, pre_skip : Int32) -> Bytes {
  let out : Array[Byte] = []
  for b in b"OpusHead" {
    out.push(b)
  }
  out.push(b'\x01')
  out.push(channels.to_byte())
  out.push((pre_skip & 0xFF).to_byte())
  out.push(((pre_skip >> 8) & 0xFF).to_byte())
  out.push(b'\x80') // 48000 LE
  out.push(b'\xbb')
  out.push(b'\x00')
  out.push(b'\x00')
  out.push(b'\x00') // output gain
  out.push(b'\x00')
  out.push(b'\x00') // mapping family 0
  Bytes::from_array(out)
}

///|
fn mkv_codec_test_audio_equal(
  source : Bytes,
  output : Bytes,
  expected_codec : String,
) -> Unit raise {
  let a = decode_audio_file(source)
  let b = decode_audio_file(output)
  assert_eq(b.codec_id(), expected_codec)
  assert_eq(b.sample_rate(), a.sample_rate())
  assert_eq(b.channels(), a.channels())
  assert_eq(b.samples().length(), a.samples().length())
  for ch in 0..<a.samples().length() {
    let x = a.samples()[ch]
    let y = b.samples()[ch]
    assert_eq(y.length(), x.length(), msg="samples ch \{ch}")
    assert_true(x.length() > 0)
    let step = (x.length() / 128).max(1)
    let mut i = 0
    while i < x.length() {
      assert_true((x[i] - y[i]).abs() < 1.0e-9, msg="pcm ch \{ch} \{i}")
      i += step
    }
  }
}

///|
fn mkv_codec_test_av1c() -> Bytes raise {
  @libavutil.av_base64_decode(mp4_av1_real_av1c_b64, 256).unwrap()
}

///|
fn mkv_codec_test_mkv_with_opus(video_codec : String) -> Bytes raise {
  let av1c = if video_codec == "av1" { mkv_codec_test_av1c() } else { b"" }
  let frames = if video_codec == "vp9" {
    matroska_webm_test_vp9_frames()
  } else {
    matroska_webm_test_av1_frames()
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(1, 312)
  let mux = mkv_av_muxer_new(
    64,
    48,
    av1c,
    48000,
    channels=1,
    audio_codec="A_OPUS",
    audio_private=head,
    audio_priming=312,
    video_codec~,
  ).unwrap()
  for i, frame in frames {
    mux.write_video(frame, i.to_int64() * 100L, 100, keyframe=i == 0).unwrap()
  }
  for k = 0; k < 3; k = k + 1 {
    mux.write_audio(opus_packet, k.to_int64() * 20L, 20).unwrap()
  }
  mux.finish()
}

///|
fn mkv_codec_test_webm_with_opus(video_codec : String) -> Bytes raise {
  let av1c = if video_codec == "av1" { mkv_codec_test_av1c() } else { b"" }
  let frames = if video_codec == "vp9" {
    matroska_webm_test_vp9_frames()
  } else {
    matroska_webm_test_av1_frames()
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mux = webm_av_muxer_new(
    64,
    48,
    channels=1,
    pre_skip=312,
    video_codec~,
    av1c~,
  ).unwrap()
  for i, frame in frames {
    mux.write_video(frame, i.to_int64() * 100L, 100, keyframe=i == 0).unwrap()
  }
  for k = 0; k < 3; k = k + 1 {
    mux.write_audio(opus_packet, k.to_int64() * 20L, 20).unwrap()
  }
  mux.finish()
}

///|
test "mkv muxer: VP9 and AV1 video with Opus decode like WebM" {
  for video_codec in ["vp9", "av1"] {
    let mkv = mkv_codec_test_mkv_with_opus(video_codec)
    let webm = mkv_codec_test_webm_with_opus(video_codec)
    let out = av_matroska_open(mkv).unwrap()
    assert_false(out.is_webm)
    assert_eq(out.tracks.length(), 2)
    assert_eq(
      out.tracks[0].codec_id,
      Some(if video_codec == "av1" { "V_AV1" } else { "V_VP9" }),
    )
    if video_codec == "av1" {
      assert_eq(out.tracks[0].codec_priv, Some(mkv_codec_test_av1c()))
    } else {
      assert_eq(out.tracks[0].codec_priv.unwrap_or(b"").length(), 0)
    }
    assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
    assert_eq(out.tracks[1].codec_priv, Some(mkv_codec_test_opus_head(1, 312)))
    assert_true(out.tracks[1].codec_delay > 0UL)
    assert_eq(out.tracks[1].seek_preroll, 80000000UL)
    assert_eq(out.packets.length(), 8)
    let mf = MediaFile::open(mkv)
    assert_eq(mf.streams()[0].codec_id, video_codec)
    assert_eq(mf.streams()[0].width, 64)
    assert_eq(mf.streams()[0].height, 48)
    assert_eq(mf.streams()[1].codec_id, "opus")
    mp4_webm_test_frames_equal(mkv, webm)
    mkv_codec_test_audio_equal(mkv, webm, "opus")
  }
  assert_true(
    mkv_av_muxer_new(64, 48, b"", 48000, channels=1, video_codec="mjpeg") is Err(_),
  )
  assert_true(mkv_video_muxer_new(64, 48, b"", video_codec="av1") is Err(_))
}

///|
test "remux: MP4 VP9+Opus to Matroska keeps packets and decodes identically" {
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
  let frames = matroska_webm_test_vp9_frames()
  for i, frame in frames {
    mux.write_video(frame, duration=9000, keyframe=i == 0).unwrap()
  }
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  for _ in 0..<10 {
    mux.write_audio(opus_packet, duration=960).unwrap()
  }
  let source = mux.finish()
  let output = av_remux_to(source, output_format="matroska").unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_false(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_VP9"))
  assert_eq(out.tracks[0].codec_priv.unwrap_or(b"").length(), 0)
  assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
  let head = opus_head_parse(out.tracks[1].codec_priv.unwrap()).unwrap()
  assert_eq(head.0, 1)
  assert_eq(head.1, 312)
  assert_true(out.tracks[1].codec_delay > 0UL)
  assert_eq(out.tracks[1].seek_preroll, 80000000UL)
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let origin = mp4_mkv_test_origin(movie)
  let out_video = out.packets.filter(p => p.stream_index == 0)
  assert_eq(out_video.length(), 5)
  let src_video = mp4_ts_samples(video)
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="video data \{i}",
    )
    assert_eq(out_video[i].is_keyframe, sample.keyframe, msg="video key \{i}")
    assert_eq(
      out_video[i].pts,
      mp4_mkv_ms(sample.pts, video.timescale) - origin,
      msg="video pts \{i}",
    )
  }
  let out_audio = out.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), 10)
  let src_audio = mp4_ts_samples(audio)
  for i, sample in src_audio {
    assert_eq(
      out_audio[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="audio data \{i}",
    )
    assert_true(
      mp4_mkv_test_close(
        out_audio[i].pts,
        mp4_mkv_ms(sample.pts, audio.timescale) - origin,
        1L,
      ),
      msg="audio pts \{i}",
    )
  }
  mp4_webm_test_frames_equal(source, output)
  mkv_codec_test_audio_equal(source, output, "opus")
}

///|
test "remux: MP4 AV1+AAC to Matroska preserves av1C and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_av1_src_b64, 100000).unwrap()
  let output = av_remux_to(source, output_format="matroska").unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video = movie.tracks[vi]
  let audio = movie.tracks[ai]
  let out = av_matroska_open(output).unwrap()
  assert_false(out.is_webm)
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_AV1"))
  assert_eq(out.tracks[0].codec_priv, video.extradata)
  assert_eq(out.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(out.tracks[1].codec_priv, audio.extradata)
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
      mp4_mkv_ms(sample.pts, video.timescale) - origin,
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
        mp4_mkv_ms(sample.pts, audio.timescale) - origin,
        1L,
      ),
      msg="audio pts \{i}",
    )
  }
  mp4_webm_test_frames_equal(source, output)
  mkv_codec_test_audio_equal(source, output, "aac")
}

///|
test "remux: Matroska VP9/AV1 and Vorbis remux preserves codecs and packets" {
  for video_codec in ["vp9", "av1"] {
    let input = mkv_codec_test_mkv_with_opus(video_codec)
    let output = av_matroska_remux(input).unwrap()
    let src = av_matroska_open(input).unwrap()
    let out = av_matroska_open(output).unwrap()
    assert_eq(out.tracks.length(), 2)
    assert_eq(out.tracks[0].codec_id, src.tracks[0].codec_id)
    assert_eq(out.tracks[0].codec_priv, src.tracks[0].codec_priv)
    assert_eq(out.tracks[1].codec_id, Some("A_OPUS"))
    assert_eq(out.tracks[1].codec_priv, src.tracks[1].codec_priv)
    assert_eq(out.tracks[1].codec_delay, src.tracks[1].codec_delay)
    assert_eq(out.packets.length(), src.packets.length())
    for i, packet in src.packets {
      let got = out.packets[i]
      assert_eq(got.data, packet.data, msg="data \{i}")
      assert_eq(got.pts, packet.pts, msg="pts \{i}")
      assert_eq(got.is_keyframe, packet.is_keyframe, msg="key \{i}")
    }
    mp4_webm_test_frames_equal(input, output)
    mkv_codec_test_audio_equal(input, output, "opus")
  }

  // Vorbis audio in Matroska: Xiph CodecPrivate, decode and Matroska remux.
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  let ogg = decode_audio_file(wav.finish()).to_ogg_vorbis()
  let vorbis = av_ogg_vorbis_open(ogg).unwrap()
  let xiph = playback_ogg_vorbis_extradata(vorbis)
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let mux = mkv_av_muxer_new(
    64,
    48,
    avcc,
    vorbis.sample_rate,
    channels=vorbis.channels,
    audio_codec="A_VORBIS",
    audio_private=xiph,
  ).unwrap()
  mux.write_video(b"\x00\x00\x00\x02\x65\x88", 0L, 40, keyframe=true).unwrap()
  mux.write_video(b"\x00\x00\x00\x02\x41\x9a", 40L, 40).unwrap()
  for i, packet in vorbis.packets {
    mux.write_audio(packet.data, (i * 20).to_int64(), 20).unwrap()
  }
  let input = mux.finish()
  let mf = MediaFile::open(input)
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[1].codec_id, "vorbis")
  assert_eq(streams[1].sample_rate, vorbis.sample_rate)
  assert_eq(streams[1].channels, vorbis.channels)
  let decoded = decode_audio_file(input)
  assert_eq(decoded.codec_id(), "vorbis")
  assert_eq(decoded.sample_rate(), vorbis.sample_rate)
  assert_eq(decoded.channels(), vorbis.channels)
  let ogg_decoded = decode_audio_file(ogg)
  let a = ogg_decoded.samples()
  let b = decoded.samples()
  assert_eq(a.length(), b.length())
  assert_true(a[0].length() > 0)
  let n = a[0].length().min(b[0].length())
  for ch in 0..<a.length() {
    for i in 0..<n {
      assert_true((a[ch][i] - b[ch][i]).abs() < 1.0e-9, msg="vorbis \{ch} \{i}")
    }
  }
  let source = av_matroska_open(input).unwrap()
  assert_eq(source.tracks.length(), 2)
  assert_eq(source.tracks[1].codec_id, Some("A_VORBIS"))
  assert_eq(source.tracks[1].codec_priv, Some(xiph))
  let output = av_matroska_remux(input).unwrap()
  let out = av_matroska_open(output).unwrap()
  assert_eq(out.tracks.length(), 2)
  assert_eq(out.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(out.tracks[1].codec_id, Some("A_VORBIS"))
  assert_eq(out.tracks[1].codec_priv, Some(xiph))
  assert_eq(out.packets.length(), source.packets.length())
  for i, packet in source.packets {
    let got = out.packets[i]
    assert_eq(got.data, packet.data, msg="vorbis remux data \{i}")
    assert_eq(got.pts, packet.pts, msg="vorbis remux pts \{i}")
    assert_eq(got.is_keyframe, packet.is_keyframe, msg="vorbis remux key \{i}")
  }
  let remuxed_decoded = decode_audio_file(output)
  assert_eq(remuxed_decoded.samples()[0].length(), decoded.samples()[0].length())
  for i in 0..<decoded.samples()[0].length() {
    assert_true(
      (decoded.samples()[0][i] - remuxed_decoded.samples()[0][i]).abs() < 1.0e-9,
      msg="vorbis remux pcm \{i}",
    )
  }
}
