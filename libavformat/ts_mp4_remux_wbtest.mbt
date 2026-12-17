///|
/// MPEG-TS to MP4 stream-copy remux tests.

///|
test "remux: MPEG-TS H.264+AAC to MP4 keeps B-frame CTS and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="mp4").unwrap()
  let mp4 = av_mov_open(output).unwrap()
  assert_eq(mp4.tracks.length(), 2)
  assert_eq(mp4.tracks[0].codec, "avc1")
  assert_eq(mp4.tracks[0].width, movie.tracks[vi].width)
  assert_eq(mp4.tracks[0].height, movie.tracks[vi].height)
  assert_eq(mp4.tracks[1].codec, "mp4a")
  assert_eq(mp4.tracks[1].sample_rate, 44100U)
  assert_eq(mp4.tracks[1].channels, 1U)
  let mf = MediaFile::open(output)
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[1].codec_id, "aac")
  let mut reordered = false
  for sample in mp4.tracks[0].samples {
    if sample.pts != sample.dts {
      reordered = true
    }
  }
  assert_true(reordered)
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let src_audio = mp4_ts_samples(audio_track)
  assert_eq(mp4.tracks[0].samples.length(), src_video.length())
  assert_eq(mp4.tracks[1].samples.length(), src_audio.length())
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
    assert_eq(out_frames[i], frame, msg="video frame \{i}")
  }
}

///|
test "remux: MPEG-TS HEVC+AAC to MP4 keeps samples and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="mp4").unwrap()
  let mp4 = av_mov_open(output).unwrap()
  assert_eq(mp4.tracks.length(), 2)
  assert_eq(mp4.tracks[0].codec, "hvc1")
  assert_eq(mp4.tracks[0].width, movie.tracks[vi].width)
  assert_eq(mp4.tracks[0].height, movie.tracks[vi].height)
  assert_eq(mp4.tracks[1].codec, "mp4a")
  let mf = MediaFile::open(output)
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "hevc")
  assert_eq(streams[1].codec_id, "aac")
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let src_audio = mp4_ts_samples(audio_track)
  assert_eq(mp4.tracks[0].samples.length(), src_video.length())
  assert_eq(mp4.tracks[1].samples.length(), src_audio.length())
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
}

///|
test "remux: MPEG-TS MP3 and AC-3/E-AC-3 to MP4" {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let h264_au = hls_h264_annexb(avcc, b"\x00\x00\x00\x02\x65\x88").unwrap()

  // MP3 transport stream.
  let mp3_frames : Array[Bytes] = []
  for b in ts_mp3_frame_b64 {
    mp3_frames.push(@libavutil.av_base64_decode(b, 512).unwrap())
  }
  let mux = ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x03)
  mux.write_video(0L, h264_au, dts=0L)
  for i, frame in mp3_frames {
    mux.write_audio(i.to_int64() * 2351L, frame)
  }
  let ts = mux.finish()
  let output = av_remux_to(ts, output_format="mp4").unwrap()
  let movie = av_mov_open(output).unwrap()
  assert_eq(movie.tracks.length(), 2)
  assert_eq(movie.tracks[0].codec, "avc1")
  assert_eq(movie.tracks[1].samples.length(), mp3_frames.length())
  for i, sample in movie.tracks[1].samples {
    assert_eq(sample.duration, 1152U, msg="mp3 duration \{i}")
    assert_eq(
      mp4_remux_sample(output, sample).unwrap(),
      mp3_frames[i],
      msg="mp3 frame \{i}",
    )
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(ts), decode_audio_file(output))

  // AC-3 and E-AC-3 transport streams.
  for eac3 in [false, true] {
    let frames : Array[Bytes] = if eac3 {
      fmp4_cont_split(@libavutil.av_base64_decode(fmp4_eac3_b64, 100000).unwrap())
    } else {
      fmp4_cont_split(@libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap())
    }
    let mux = ts_muxer_new(
      video_stream_type=0x1B,
      audio_stream_type=if eac3 { 0x87 } else { 0x81 },
    )
    mux.write_video(0L, h264_au, dts=0L)
    for i, frame in frames {
      mux.write_audio(i.to_int64() * 2880L, frame)
    }
    let output = av_mpegts_to_mp4(mux.finish()).unwrap()
    let movie = av_mov_open(output).unwrap()
    assert_eq(movie.tracks.length(), 2)
    assert_eq(movie.tracks[1].codec, if eac3 { "ec-3" } else { "ac-3" })
    assert_eq(movie.tracks[1].samples.length(), frames.length())
    for i, sample in movie.tracks[1].samples {
      assert_eq(
        mp4_remux_sample(output, sample).unwrap(),
        frames[i],
        msg="ac3 frame \{i}",
      )
    }
  }

  assert_true(av_mpegts_to_mp4(b"not ts") is Err(_))
  let ogg_packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ots = av_ts_mux_opus([ogg_packet], 1, 0, 960L).unwrap()
  let audio_only = av_mpegts_to_mp4(ots).unwrap()
  let mp4_audio = av_mov_open(audio_only).unwrap()
  assert_eq(mp4_audio.tracks.length(), 1)
  assert_eq(mp4_audio.tracks[0].codec, "Opus")
  assert_eq(mp4_audio.tracks[0].samples.length(), 1)
  mkv_mp4_test_pcm_equal(decode_audio_file(ots), decode_audio_file(audio_only))
  let vmux = ts_muxer_new(video_stream_type=0x1B, audio=false)
  vmux.write_video(0L, h264_au, dts=0L)
  let video_only = av_mpegts_to_mp4(vmux.finish()).unwrap()
  let mp4_video = av_mov_open(video_only).unwrap()
  assert_eq(mp4_video.tracks.length(), 1)
  assert_eq(mp4_video.tracks[0].codec, "avc1")
  assert_eq(mp4_video.tracks[0].samples.length(), 1)
}
