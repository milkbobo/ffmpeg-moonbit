///|
/// MPEG-TS to FLV stream-copy remux tests.

///|
test "remux: MPEG-TS H.264+AAC to FLV keeps CTS and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="flv").unwrap()
  let file = av_flv_open(output).unwrap()
  let video = file.video.unwrap()
  let audio = file.audio.unwrap()
  assert_eq(video.codec, "h264")
  assert_eq(video.width, movie.tracks[vi].width)
  assert_eq(video.height, movie.tracks[vi].height)
  assert_eq(audio.codec, "aac")
  assert_eq(audio.sample_rate, 44100)
  assert_eq(audio.channels, 1)
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let src_audio = mp4_ts_samples(audio_track)
  let out_video = file.packets.filter(p => p.stream == 0)
  let out_audio = file.packets.filter(p => p.stream == 1)
  assert_eq(out_video.length(), src_video.length())
  assert_eq(out_audio.length(), src_audio.length())
  assert_true(out_video[0].keyframe)
  let mut reordered = false
  for p in out_video {
    if p.pts != p.dts {
      reordered = true
    }
  }
  assert_true(reordered)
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
test "remux: MPEG-TS HEVC+AAC to FLV keeps samples and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="flv").unwrap()
  let file = av_flv_open(output).unwrap()
  let video = file.video.unwrap()
  assert_eq(video.codec, "hevc")
  assert_eq(video.width, movie.tracks[vi].width)
  assert_eq(video.height, movie.tracks[vi].height)
  assert_eq(file.audio.unwrap().codec, "aac")
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let out_video = file.packets.filter(p => p.stream == 0)
  assert_eq(out_video.length(), src_video.length())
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
test "remux: MPEG-TS MP3 to FLV and invalid TS rejection" {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let h264_au = hls_h264_annexb(avcc, b"\x00\x00\x00\x02\x65\x88").unwrap()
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
  let output = av_remux_to(ts, output_format="flv").unwrap()
  let file = av_flv_open(output).unwrap()
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "mp3")
  let out_audio = file.packets.filter(p => p.stream == 1)
  assert_eq(out_audio.length(), mp3_frames.length())
  for i, frame in mp3_frames {
    assert_eq(out_audio[i].data, frame, msg="mp3 frame \{i}")
  }
  mkv_mp4_test_pcm_equal(decode_audio_file(ts), decode_audio_file(output))
  let out_video = file.packets.filter(p => p.stream == 0)
  assert_eq(out_video.length(), 1)
  assert_eq(out_video[0].data, b"\x00\x00\x00\x02\x65\x88")

  // AC-3 audio is rejected by the FLV remux.
  let ac3 = fmp4_cont_split(
    @libavutil.av_base64_decode(fmp4_ac3_b64, 100000).unwrap(),
  )[0]
  let mux = ts_muxer_new(video_stream_type=0x1B, audio_stream_type=0x81)
  mux.write_video(0L, h264_au, dts=0L)
  mux.write_audio(0L, ac3)
  assert_eq(
    av_mpegts_to_flv(mux.finish()),
    Err("remux: FLV supports only AAC, MP3 and Opus audio from MPEG-TS, found ac3"),
  )
  let ogg_packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ots = av_ts_mux_opus([ogg_packet], 1, 0, 960L).unwrap()
  let audio_only = av_mpegts_to_flv(ots).unwrap()
  assert_true(av_flv_open(audio_only) is Err("flv: no video track"))
  let flv_audio = av_flv_audio_open(audio_only).unwrap()
  assert_eq(flv_audio.codec, "opus")
  assert_eq(flv_audio.sample_rate, 48000)
  assert_eq(flv_audio.channels, 1)
  assert_eq(flv_audio.priming, 0)
  assert_eq(flv_audio.packets.length(), 1)
  let p0 = flv_audio.packets[0]
  assert_eq(audio_only[p0.pos:p0.pos + p0.size].to_owned(), ogg_packet)
  mkv_mp4_test_pcm_equal(decode_audio_file(ots), decode_audio_file(audio_only))
  assert_true(av_mpegts_to_flv(b"not ts") is Err(_))
}
