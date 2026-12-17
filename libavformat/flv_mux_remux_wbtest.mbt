///|
/// MP4/Matroska to FLV stream-copy remux tests.

///|
fn flv_mux_test_pcm_slice(
  source : DecodedAudio,
  output : DecodedAudio,
  skip : Int32,
  tail : Int32,
) -> Unit raise {
  assert_eq(output.samples().length(), source.samples().length())
  assert_eq(source.samples().length(), 1)
  let a = source.samples()[0]
  let b = output.samples()[0]
  assert_eq(b.length(), a.length() + skip + tail)
  for i in 0..<a.length() {
    assert_true(
      (a[i] - b[i + skip]).abs() < 1.0e-12,
      msg="pcm \{i}",
    )
  }
}

///|
test "remux: MP4 H.264+AAC to FLV round-trips packets, PCM, frames and tags" {
  let source_flv = flv_ref_bytes(flv_ref_h264_aac)
  let source = av_flv_to_mp4(source_flv).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video_track = movie.tracks[vi]
  let audio_track = movie.tracks[ai]
  let output = av_remux_to(source, output_format="flv").unwrap()
  let file = av_flv_open(output).unwrap()
  let video = file.video.unwrap()
  let audio = file.audio.unwrap()
  assert_eq(video.codec, "h264")
  assert_eq(video.width, 160)
  assert_eq(video.height, 120)
  assert_eq(video.extradata, video_track.extradata.unwrap())
  assert_eq(audio.codec, "aac")
  assert_eq(audio.sample_rate, 44100)
  assert_eq(audio.channels, 1)
  assert_eq(audio.extradata, audio_track.extradata)
  let src_video = mp4_ts_samples(video_track)
  let src_audio = mp4_ts_samples(audio_track)
  let out_video = file.packets.filter(p => p.stream == 0)
  let out_audio = file.packets.filter(p => p.stream == 1)
  assert_eq(out_video.length(), src_video.length())
  assert_eq(out_audio.length(), src_audio.length())
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="video data \{i}",
    )
    assert_eq(out_video[i].keyframe, sample.keyframe, msg="video key \{i}")
  }
  for i, sample in src_audio {
    assert_eq(
      out_audio[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="audio data \{i}",
    )
  }
  assert_true(
    mkv_mp4_test_has_tag(file.metadata, "encoder", "Lavf63.1.102"),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(source), decode_audio_file(output))
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  assert_true(src_frames.length() > 0)
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: MP4 H.264 B-frames + AAC to FLV keeps CTS and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video_track = movie.tracks[vi]
  let audio_track = movie.tracks[ai]
  let output = av_remux_to(source, output_format="flv").unwrap()
  let file = av_flv_open(output).unwrap()
  let src_video = mp4_ts_samples(video_track)
  let out_video = file.packets.filter(p => p.stream == 0)
  assert_eq(out_video.length(), src_video.length())
  let scale = video_track.timescale.to_int64()
  let audio_scale = audio_track.timescale.to_int64()
  let mut origin = 0L
  for sample in src_video {
    let d = @libavutil.av_rescale(sample.dts, 1000L, scale)
    let p = @libavutil.av_rescale(sample.pts, 1000L, scale)
    if d < origin {
      origin = d
    }
    if p < origin {
      origin = p
    }
  }
  for sample in mp4_ts_samples(audio_track) {
    let p = @libavutil.av_rescale(sample.pts, 1000L, audio_scale)
    if p < origin {
      origin = p
    }
  }
  let mut reordered = false
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="video data \{i}",
    )
    assert_eq(out_video[i].keyframe, sample.keyframe, msg="video key \{i}")
    assert_eq(
      out_video[i].dts,
      @libavutil.av_rescale(sample.dts, 1000L, scale) - origin,
      msg="video dts \{i}",
    )
    assert_eq(
      out_video[i].pts,
      @libavutil.av_rescale(sample.pts, 1000L, scale) - origin,
      msg="video pts \{i}",
    )
    if sample.pts != sample.dts {
      reordered = true
    }
  }
  assert_true(reordered)
  let src_audio = mp4_ts_samples(audio_track)
  let out_audio = file.packets.filter(p => p.stream == 1)
  assert_eq(out_audio.length(), src_audio.length())
  for i, sample in src_audio {
    assert_eq(
      out_audio[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="audio data \{i}",
    )
  }
  // FLV has no edit list: the 1024 priming and 956 tail samples stay.
  let skip = audio_track.skip_samples
  let tail = mov_audio_tail_discard(movie, audio_track)
  assert_eq(skip, 1024)
  assert_eq(tail, 956)
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    skip,
    tail,
  )
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: HEVC MP4 and H.264 Matroska to FLV preserve decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let video_track = movie.tracks[vi]
  let audio_track = movie.tracks[ai]
  let output = av_remux_to(source, output_format="flv").unwrap()
  let file = av_flv_open(output).unwrap()
  let video = file.video.unwrap()
  assert_eq(video.codec, "hevc")
  assert_eq(video.width, video_track.width)
  assert_eq(video.height, video_track.height)
  assert_eq(video.extradata, video_track.extradata.unwrap())
  let src_video = mp4_ts_samples(video_track)
  let out_video = file.packets.filter(p => p.stream == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, sample in src_video {
    assert_eq(
      out_video[i].data,
      mp4_remux_sample(source, sample).unwrap(),
      msg="hevc data \{i}",
    )
  }
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    audio_track.skip_samples,
    mov_audio_tail_discard(movie, audio_track),
  )
  let src_frames = mp4_mkv_test_video_frames(source)
  let out_frames = mp4_mkv_test_video_frames(output)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="hevc frame \{i}")
  }

  // FLV -> MP4 -> Matroska -> FLV keeps the decoded streams intact.
  let source_flv = flv_ref_bytes(flv_ref_h264_aac)
  let mp4 = av_flv_to_mp4(source_flv).unwrap()
  let mkv = av_mp4_to_matroska(mp4).unwrap()
  let remuxed = av_remux_to(mkv, output_format="flv").unwrap()
  let out = av_flv_open(remuxed).unwrap()
  assert_eq(out.video.unwrap().codec, "h264")
  assert_eq(out.audio.unwrap().codec, "aac")
  assert_eq(out.audio.unwrap().channels, 1)
  mkv_mp4_test_pcm_equal(decode_audio_file(source_flv), decode_audio_file(remuxed))
  let src_frames = mp4_mkv_test_video_frames(source_flv)
  let out_frames = mp4_mkv_test_video_frames(remuxed)
  assert_eq(out_frames.length(), src_frames.length())
  for i, frame in src_frames {
    assert_eq(out_frames[i], frame, msg="mkv flv frame \{i}")
  }
}

///|
test "remux: FLV rejects unsupported tracks and non-MP4/Matroska input" {
  let h264_ac3 = remux_mp4_ac3_source(false, "h264")
  assert_eq(
    av_mp4_to_flv(h264_ac3),
    Err("remux: FLV supports only AAC, MP3 and Opus audio, found ac3"),
  )
  let vpcc : Bytes = b"\x01\x00\x00\x00\x00\x00\x82\x02\x02\x02\x00\x00"
  let vp9 = mp4_av_muxer_new(64, 48, vpcc, 48000, 1, video_codec="vp9").unwrap()
  vp9.write_video(b"\x82\x00\x01", duration=3000, keyframe=true).unwrap()
  vp9.write_audio(b"\x11\x22\x33", duration=1024).unwrap()
  let vp9_flv = av_flv_open(av_mp4_to_flv(vp9.finish()).unwrap()).unwrap()
  assert_eq(vp9_flv.video.unwrap().codec, "vp9")
  let vp9_mkv = mkv_codec_test_mkv_with_opus("vp9")
  let vp9_mkv_flv = av_flv_open(av_matroska_to_flv(vp9_mkv).unwrap()).unwrap()
  assert_eq(vp9_mkv_flv.video.unwrap().codec, "vp9")
  let wav = wav_muxer_new(8000, 1, 16).unwrap()
  wav.write_samples(Array::makei(80, i => i * 100)[:])
  assert_eq(
    av_remux_to(wav.finish(), output_format="flv"),
    Err(
      "remux: FLV output supports only MP4, Matroska, MPEG-TS, Ogg, FLV or AVI input",
    ),
  )
}
///|
test "remux: MP4 and Matroska H.264+MP3 to FLV keeps MP3 frames and PCM" {
  let orig = flv_test_mp3_file()
  let mp4 = av_flv_to_mp4(orig).unwrap()
  let flv = av_remux_to(mp4, output_format="flv").unwrap()
  let src = av_flv_open(orig).unwrap()
  let out = av_flv_open(flv).unwrap()
  let src_audio = src.audio.unwrap()
  let out_audio = out.audio.unwrap()
  assert_eq(out_audio.codec, "mp3")
  assert_eq(out_audio.sample_rate, src_audio.sample_rate)
  assert_eq(out_audio.channels, src_audio.channels)
  let src_audio_packets = src.packets.filter(p => p.stream == 1)
  let out_audio_packets = out.packets.filter(p => p.stream == 1)
  assert_eq(out_audio_packets.length(), src_audio_packets.length())
  for i, p in src_audio_packets {
    assert_eq(out_audio_packets[i].data, p.data, msg="mp3 data \{i}")
  }
  let src_video = src.packets.filter(p => p.stream == 0)
  let out_video = out.packets.filter(p => p.stream == 0)
  assert_eq(out_video.length(), src_video.length())
  for i, p in src_video {
    assert_eq(out_video[i].data, p.data, msg="video data \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(orig), decode_audio_file(flv))

  let mkv = av_mp4_to_matroska(mp4).unwrap()
  let from_mkv = av_remux_to(mkv, output_format="flv").unwrap()
  let mout = av_flv_open(from_mkv).unwrap()
  assert_eq(mout.audio.unwrap().codec, "mp3")
  assert_eq(mout.audio.unwrap().sample_rate, src_audio.sample_rate)
  let m_audio = mout.packets.filter(p => p.stream == 1)
  assert_eq(m_audio.length(), src_audio_packets.length())
  for i, p in src_audio_packets {
    assert_eq(m_audio[i].data, p.data, msg="mkv mp3 data \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(orig), decode_audio_file(from_mkv))
}