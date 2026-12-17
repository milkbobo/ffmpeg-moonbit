///|
/// AVI to Matroska stream-copy remux tests.

///|
test "remux: AVI H.264+AAC and H.264+MP3 to Matroska keeps streams and PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let avi = av_mp4_to_avi(source).unwrap()
  let avi_demux = av_avi_open(avi).unwrap()
  let out = av_remux_to(avi, output_format="matroska").unwrap()
  assert_eq(out, av_avi_to_matroska(avi).unwrap())
  let mh = av_matroska_open(out).unwrap()
  assert_eq(mh.tracks.length(), 2)
  assert_eq(mh.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_true(mh.tracks[0].codec_priv.unwrap().length() >= 7)
  assert_eq(mh.tracks[0].video.pixel_width, movie.tracks[vi].width.to_uint64())
  assert_eq(
    mh.tracks[0].video.pixel_height,
    movie.tracks[vi].height.to_uint64(),
  )
  assert_eq(mh.tracks[1].codec_id, Some("A_AAC"))
  assert_eq(mh.tracks[1].audio.samplerate, 44100.0)
  assert_eq(mh.tracks[1].audio.channels, 1UL)
  assert_eq(
    mh.packets.filter(p => p.stream_index == 0).length(),
    avi_demux.packets.filter(p => p.stream_index == 0).length(),
  )
  assert_eq(
    mh.packets.filter(p => p.stream_index == 1).length(),
    avi_demux.packets.filter(p => p.stream_index == 1).length(),
  )
  assert_eq(
    avi_remux_test_frame_md5s(out),
    avi_remux_test_frame_md5s(avi),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(avi), decode_audio_file(out))

  // Matroska H.264 + MP3 to AVI, then AVI to Matroska.
  let flv = flv_test_mp3_file()
  let flv_file = av_flv_open(flv).unwrap()
  let flv_audio = flv_file.audio.unwrap()
  let mkv_mp3 = av_flv_to_matroska(flv).unwrap()
  let mp3_avi = av_matroska_to_avi(mkv_mp3).unwrap()
  let mp3_out = av_avi_to_matroska(mp3_avi).unwrap()
  assert_eq(
    av_remux_to(mp3_avi, output_format="matroska").unwrap(),
    mp3_out,
  )
  let mh3 = av_matroska_open(mp3_out).unwrap()
  assert_eq(mh3.tracks.length(), 2)
  assert_eq(mh3.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mh3.tracks[1].codec_id, Some("A_MPEG/L3"))
  assert_eq(mh3.tracks[1].audio.samplerate, flv_audio.sample_rate.to_double())
  assert_eq(mh3.tracks[1].audio.channels, flv_audio.channels.to_uint64())
  let src_demux = av_avi_open(mp3_avi).unwrap()
  assert_eq(
    mh3.packets.filter(p => p.stream_index == 1).length(),
    src_demux.packets.filter(p => p.stream_index == 1).length(),
  )
  mkv_mp4_test_pcm_equal(
    decode_audio_file(mp3_avi),
    decode_audio_file(mp3_out),
  )
  assert_eq(
    avi_remux_test_frame_md5s(mp3_out),
    avi_remux_test_frame_md5s(mp3_avi),
  )
}

///|
test "remux: video-only and audio-only AVI to Matroska and rejections" {
  // Video-only H.264 AVI with INFO tags.
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let au = hls_h264_annexb(avcc, b"\x00\x00\x00\x02\x65\x88").unwrap()
  let vcfg = AviVideoStreamConfig::new(
    avi_mux_tag("X264"),
    160,
    120,
    frame_rate=(1, 25),
  )
  let vmux = AviMuxer::new([], tags=[("title", "clip")], video=Some(vcfg)).unwrap()
  vmux.write_packet(0, au, is_keyframe=true).unwrap()
  vmux.write_packet(0, au, is_keyframe=false).unwrap()
  let vavi = vmux.finish()
  let vmkv = av_avi_to_matroska(vavi).unwrap()
  assert_eq(av_remux_to(vavi, output_format="matroska").unwrap(), vmkv)
  let vmh = av_matroska_open(vmkv).unwrap()
  assert_eq(vmh.tracks.length(), 1)
  assert_eq(vmh.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_true(vmh.tracks[0].codec_priv.unwrap().length() >= 7)
  assert_eq(vmh.tracks[0].video.pixel_width, 160UL)
  assert_eq(vmh.tracks[0].video.pixel_height, 120UL)
  assert_eq(vmh.packets.length(), 2)
  assert_eq(vmh.packets[0].pts, 0L)
  assert_eq(vmh.packets[1].pts, 40L)
  let mut tag_ok = false
  for pair in vmh.metadata {
    if pair.0.to_lower() == "title" && pair.1 == "clip" {
      tag_ok = true
    }
  }
  assert_true(tag_ok)

  // Audio-only AAC AVI.
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let audio_source = decode_audio_file(wav.finish())
  let mp4_aac = audio_source.to_mp4_aac()
  let avi_aac = av_mp4_to_avi(mp4_aac).unwrap()
  let out_aac = av_avi_to_matroska(avi_aac).unwrap()
  assert_eq(
    av_remux_to(avi_aac, output_format="matroska").unwrap(),
    out_aac,
  )
  let amh = av_matroska_open(out_aac).unwrap()
  assert_eq(amh.tracks.length(), 1)
  assert_eq(amh.tracks[0].codec_id, Some("A_AAC"))
  assert_true(amh.tracks[0].codec_priv.unwrap().length() >= 2)
  assert_eq(amh.tracks[0].audio.samplerate, 44100.0)
  assert_eq(amh.tracks[0].audio.channels, 1UL)
  assert_eq(
    amh.packets.length(),
    av_avi_open(avi_aac).unwrap().packets.length(),
  )
  mkv_mp4_test_pcm_equal(
    decode_audio_file(avi_aac),
    decode_audio_file(out_aac),
  )

  // Audio-only MP3 AVI.
  let wav2 = wav_muxer_new(44100, 2, 16).unwrap()
  wav2.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let mp3 = decode_audio_file(wav2.finish()).to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let pmux = mp4_mp3_muxer_new(
    parsed.sample_rate,
    channels=parsed.channels,
    language="und",
  ).unwrap()
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    pmux.write_packet(
      mp3[start:start + frame.size].to_owned(),
      duration=frame.duration,
    )
      .unwrap()
  }
  let avi_mp3 = av_mp4_to_avi(pmux.finish()).unwrap()
  let out_mp3 = av_avi_to_matroska(avi_mp3).unwrap()
  let mmh = av_matroska_open(out_mp3).unwrap()
  assert_eq(mmh.tracks.length(), 1)
  assert_eq(mmh.tracks[0].codec_id, Some("A_MPEG/L3"))
  assert_eq(mmh.tracks[0].audio.samplerate, parsed.sample_rate.to_double())
  assert_eq(mmh.tracks[0].audio.channels, parsed.channels.to_uint64())
  assert_eq(mmh.packets.length(), parsed.frames.length())
  mkv_mp4_test_pcm_equal(
    decode_audio_file(avi_mp3),
    decode_audio_file(out_mp3),
  )

  // Rejections: non-H.264 video, non-AAC/MP3 audio, H.264 without parameter
  // sets.
  let mjpeg = AviVideoStreamConfig::new(
    avi_mux_tag("MJPG"),
    16,
    16,
    frame_rate=(1, 25),
  )
  let mmux = AviMuxer::new([], video=Some(mjpeg)).unwrap()
  mmux.write_packet(0, b"\xFF\xD8\xFF\xD9").unwrap()
  assert_eq(
    av_avi_to_matroska(mmux.finish()),
    Err("remux: Matroska supports only H.264 video from AVI, found mjpeg"),
  )
  let mp2 = AviAudioStreamConfig::new("mp2", 48000, 2)
  let mp2_avi = av_avi_mux_audio(mp2, [b"\x00\x00\x00\x00"]).unwrap()
  assert_eq(
    av_avi_to_matroska(mp2_avi),
    Err(
      "remux: Matroska supports only AAC and MP3 audio from AVI, found mp2",
    ),
  )
  let bare = AviVideoStreamConfig::new(
    avi_mux_tag("H264"),
    16,
    16,
    frame_rate=(1, 25),
  )
  let bare_mux = AviMuxer::new([], video=Some(bare)).unwrap()
  bare_mux.write_packet(0, b"\x00\x00\x01\x65\x88").unwrap()
  assert_eq(
    av_avi_to_matroska(bare_mux.finish()),
    Err("remux: AVI H.264 track has no parameter sets"),
  )
}
