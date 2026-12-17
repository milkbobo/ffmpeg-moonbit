///|
/// AVI to FLV stream-copy remux tests.

///|
test "remux: AVI H.264+AAC and H.264+MP3 to FLV keeps streams and PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let avi = av_mp4_to_avi(source).unwrap()
  let avi_demux = av_avi_open(avi).unwrap()
  let out = av_remux_to(avi, output_format="flv").unwrap()
  assert_eq(out, av_avi_to_flv(avi).unwrap())
  let file = av_flv_open(out).unwrap()
  let video = file.video.unwrap()
  assert_eq(video.codec, "h264")
  assert_eq(video.width, movie.tracks[vi].width)
  assert_eq(video.height, movie.tracks[vi].height)
  assert_true(video.extradata.length() >= 7)
  assert_eq(
    file.packets.filter(p => p.stream == 0).length(),
    avi_demux.packets.filter(p => p.stream_index == 0).length(),
  )
  let audio = file.audio.unwrap()
  assert_eq(audio.codec, "aac")
  assert_eq(audio.sample_rate, 44100)
  assert_eq(audio.channels, 1)
  assert_eq(
    audio.packets.length(),
    avi_demux.packets.filter(p => p.stream_index == 1).length(),
  )
  assert_eq(avi_remux_test_frame_md5s(out), avi_remux_test_frame_md5s(avi))
  mkv_mp4_test_pcm_equal(decode_audio_file(avi), decode_audio_file(out))

  // Matroska H.264 + MP3 to AVI, then AVI to FLV.
  let flv_in = flv_test_mp3_file()
  let flv_file = av_flv_open(flv_in).unwrap()
  let flv_audio = flv_file.audio.unwrap()
  let mkv_mp3 = av_flv_to_matroska(flv_in).unwrap()
  let mp3_avi = av_matroska_to_avi(mkv_mp3).unwrap()
  let mp3_out = av_avi_to_flv(mp3_avi).unwrap()
  assert_eq(
    av_remux_to(mp3_avi, output_format="flv").unwrap(),
    mp3_out,
  )
  let f3 = av_flv_open(mp3_out).unwrap()
  assert_eq(f3.video.unwrap().codec, "h264")
  let a3 = f3.audio.unwrap()
  assert_eq(a3.codec, "mp3")
  assert_eq(a3.sample_rate, flv_audio.sample_rate)
  assert_eq(a3.channels, flv_audio.channels)
  let src_demux = av_avi_open(mp3_avi).unwrap()
  assert_eq(
    a3.packets.length(),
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
test "remux: video-only and audio-only AVI to FLV and rejections" {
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
  let vflv = av_avi_to_flv(vavi).unwrap()
  assert_eq(av_remux_to(vavi, output_format="flv").unwrap(), vflv)
  let vf = av_flv_open(vflv).unwrap()
  let vvideo = vf.video.unwrap()
  assert_eq(vvideo.codec, "h264")
  assert_eq(vvideo.width, 160)
  assert_eq(vvideo.height, 120)
  assert_true(vvideo.extradata.length() >= 7)
  assert_eq(vf.packets.filter(p => p.stream == 0).length(), 2)
  assert_true(vf.audio is None)
  let mut tag_ok = false
  for pair in vf.metadata {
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
  let out_aac = av_avi_to_flv(avi_aac).unwrap()
  assert_eq(
    av_remux_to(avi_aac, output_format="flv").unwrap(),
    out_aac,
  )
  assert_true(av_flv_open(out_aac) is Err("flv: no video track"))
  let fa = av_flv_audio_open(out_aac).unwrap()
  assert_eq(fa.codec, "aac")
  assert_eq(fa.sample_rate, 44100)
  assert_eq(fa.channels, 1)
  assert_eq(
    fa.packets.length(),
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
  let out_mp3 = av_avi_to_flv(avi_mp3).unwrap()
  assert_true(av_flv_open(out_mp3) is Err("flv: no video track"))
  let fm = av_flv_audio_open(out_mp3).unwrap()
  assert_eq(fm.codec, "mp3")
  assert_eq(fm.sample_rate, parsed.sample_rate)
  assert_eq(fm.channels, parsed.channels)
  assert_eq(fm.packets.length(), parsed.frames.length())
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
    av_avi_to_flv(mmux.finish()),
    Err("remux: FLV supports only H.264 video from AVI, found mjpeg"),
  )
  let mp2 = AviAudioStreamConfig::new("mp2", 48000, 2)
  let mp2_avi = av_avi_mux_audio(mp2, [b"\x00\x00\x00\x00"]).unwrap()
  assert_eq(
    av_avi_to_flv(mp2_avi),
    Err("remux: FLV supports only AAC and MP3 audio from AVI, found mp2"),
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
    av_avi_to_flv(bare_mux.finish()),
    Err("remux: AVI H.264 track has no parameter sets"),
  )
}
