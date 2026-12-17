///|
/// MPEG-TS to Matroska stream-copy remux tests.

///|
test "remux: MPEG-TS H.264+AAC to Matroska keeps samples and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="mkv").unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_false(mkv.is_webm)
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mkv.tracks[1].codec_id, Some("A_AAC"))
  assert_true(mkv.tracks[0].codec_priv.unwrap().length() >= 7)
  assert_eq(mkv.tracks[1].codec_priv.unwrap().length(), 2)
  let mf = MediaFile::open(output)
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[0].width, movie.tracks[vi].width)
  assert_eq(streams[0].height, movie.tracks[vi].height)
  assert_eq(streams[1].codec_id, "aac")
  assert_eq(streams[1].sample_rate, 44100)
  assert_eq(streams[1].channels, 1)
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let src_audio = mp4_ts_samples(audio_track)
  let out_video = mkv.packets.filter(p => p.stream_index == 0)
  let out_audio = mkv.packets.filter(p => p.stream_index == 1)
  assert_eq(out_video.length(), src_video.length())
  assert_eq(out_audio.length(), src_audio.length())
  assert_true(out_video[0].is_keyframe)
  let cues = av_matroska_parse_cues(output).unwrap()
  assert_true(cues.cues.length() > 0)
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
test "remux: MPEG-TS HEVC+AAC to Matroska keeps samples and decoded streams" {
  let source = @libavutil.av_base64_decode(mp4_av_hevc_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let audio_track = movie.tracks[ai]
  let ts = av_mp4_to_mpegts(source).unwrap()
  let output = av_remux_to(ts, output_format="matroska").unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEGH/ISO/HEVC"))
  assert_eq(mkv.tracks[1].codec_id, Some("A_AAC"))
  let hvcc = mkv.tracks[0].codec_priv.unwrap()
  assert_true(hvcc.length() >= 23)
  assert_eq(hvcc[0].to_int(), 1)
  let mf = MediaFile::open(output)
  assert_eq(mf.streams()[0].width, movie.tracks[vi].width)
  assert_eq(mf.streams()[0].height, movie.tracks[vi].height)
  let src_video = mp4_ts_samples(movie.tracks[vi])
  let out_video = mkv.packets.filter(p => p.stream_index == 0)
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
test "remux: MPEG-TS MP3 and AC-3/E-AC-3 to Matroska" {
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
  let output = av_remux_to(ts, output_format="mkv").unwrap()
  let mkv = av_matroska_open(output).unwrap()
  assert_eq(mkv.tracks.length(), 2)
  assert_eq(mkv.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mkv.tracks[1].codec_id, Some("A_MPEG/L3"))
  let out_audio = mkv.packets.filter(p => p.stream_index == 1)
  assert_eq(out_audio.length(), mp3_frames.length())
  for i, frame in mp3_frames {
    assert_eq(out_audio[i].data, frame, msg="mp3 frame \{i}")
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
    let ts = mux.finish()
    let output = av_mpegts_to_matroska(ts).unwrap()
    let mkv = av_matroska_open(output).unwrap()
    assert_eq(mkv.tracks.length(), 2)
    assert_eq(mkv.tracks[1].codec_id, Some(if eac3 { "A_EAC3" } else { "A_AC3" }))
    let out_audio = mkv.packets.filter(p => p.stream_index == 1)
    assert_eq(out_audio.length(), frames.length())
    for i, frame in frames {
      assert_eq(out_audio[i].data, frame, msg="ac3 frame \{i}")
    }
  }
  assert_true(av_mpegts_to_matroska(b"not ts") is Err(_))
  let ogg_packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ots = av_ts_mux_opus([ogg_packet], 1, 0, 960L).unwrap()
  let audio_only = av_mpegts_to_matroska(ots).unwrap()
  let mkv_audio = av_matroska_open(audio_only).unwrap()
  assert_eq(mkv_audio.tracks.length(), 1)
  assert_eq(mkv_audio.tracks[0].codec_id, Some("A_OPUS"))
  assert_eq(mkv_audio.packets.length(), 1)
  assert_eq(mkv_audio.packets[0].data, ogg_packet)
  mkv_mp4_test_pcm_equal(decode_audio_file(ots), decode_audio_file(audio_only))
}
