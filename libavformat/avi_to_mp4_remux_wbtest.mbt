///|
/// AVI to MP4 stream-copy remux tests.

///|
test "remux: AVI H.264+AAC and H.264+MP3 to MP4 keeps streams and PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let ai = mp4_av_bframes_find(movie, "soun")
  let avi = av_mp4_to_avi(source).unwrap()
  let avi_demux = av_avi_open(avi).unwrap()
  let out = av_remux_to(avi, output_format="mp4").unwrap()
  assert_eq(out, av_avi_to_mp4(avi).unwrap())
  let om = av_mov_open(out).unwrap()
  assert_eq(om.tracks.length(), 2)
  let ovi = mp4_av_bframes_find(om, "vide")
  let oai = mp4_av_bframes_find(om, "soun")
  let ovideo = om.tracks[ovi]
  let oaudio = om.tracks[oai]
  assert_eq(mp4_remux_video_codec(ovideo), "h264")
  assert_eq(ovideo.width, movie.tracks[vi].width)
  assert_eq(ovideo.height, movie.tracks[vi].height)
  assert_true(ovideo.extradata.unwrap().length() >= 7)
  assert_eq(
    ovideo.samples.length(),
    avi_demux.packets.filter(p => p.stream_index == 0).length(),
  )
  assert_eq(mp4_remux_audio_codec(oaudio), "aac")
  assert_eq(oaudio.sample_rate, 44100U)
  assert_eq(oaudio.channels, 1U)
  assert_eq(
    oaudio.samples.length(),
    avi_demux.packets.filter(p => p.stream_index == 1).length(),
  )
  assert_eq(
    avi_remux_test_frame_md5s(out),
    avi_remux_test_frame_md5s(avi),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(avi), decode_audio_file(out))

  // Matroska H.264 + MP3 to AVI, then AVI to MP4.
  let flv = flv_test_mp3_file()
  let flv_file = av_flv_open(flv).unwrap()
  let flv_audio = flv_file.audio.unwrap()
  let mkv_mp3 = av_flv_to_matroska(flv).unwrap()
  let mp3_avi = av_matroska_to_avi(mkv_mp3).unwrap()
  let mp3_out = av_avi_to_mp4(mp3_avi).unwrap()
  assert_eq(
    av_remux_to(mp3_avi, output_format="mp4").unwrap(),
    mp3_out,
  )
  let om3 = av_mov_open(mp3_out).unwrap()
  assert_eq(om3.tracks.length(), 2)
  let ovi3 = mp4_av_bframes_find(om3, "vide")
  let oai3 = mp4_av_bframes_find(om3, "soun")
  assert_eq(mp4_remux_video_codec(om3.tracks[ovi3]), "h264")
  assert_eq(mp4_remux_audio_codec(om3.tracks[oai3]), "mp3")
  assert_eq(om3.tracks[oai3].sample_rate, flv_audio.sample_rate.to_uint())
  assert_eq(om3.tracks[oai3].channels, flv_audio.channels.to_uint())
  let src_demux = av_avi_open(mp3_avi).unwrap()
  assert_eq(
    om3.tracks[oai3].samples.length(),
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
test "remux: video-only and audio-only AVI to MP4 and rejections" {
  // Video-only H.264 AVI.
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let au = hls_h264_annexb(avcc, b"\x00\x00\x00\x02\x65\x88").unwrap()
  let vcfg = AviVideoStreamConfig::new(
    avi_mux_tag("X264"),
    160,
    120,
    frame_rate=(1, 25),
  )
  let vmux = AviMuxer::new([], video=Some(vcfg)).unwrap()
  vmux.write_packet(0, au, is_keyframe=true).unwrap()
  vmux.write_packet(0, au, is_keyframe=false).unwrap()
  let vavi = vmux.finish()
  let vmp4 = av_avi_to_mp4(vavi).unwrap()
  assert_eq(av_remux_to(vavi, output_format="mp4").unwrap(), vmp4)
  let vm = av_mov_open(vmp4).unwrap()
  assert_eq(vm.tracks.length(), 1)
  assert_eq(mp4_remux_video_codec(vm.tracks[0]), "h264")
  assert_eq(vm.tracks[0].width, 160)
  assert_eq(vm.tracks[0].height, 120)
  assert_true(vm.tracks[0].extradata.unwrap().length() >= 7)
  assert_eq(vm.tracks[0].samples.length(), 2)
  assert_true(vm.tracks[0].samples[0].keyframe)

  // Audio-only AAC AVI.
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let audio_source = decode_audio_file(wav.finish())
  let mp4_aac = audio_source.to_mp4_aac()
  let avi_aac = av_mp4_to_avi(mp4_aac).unwrap()
  let out_aac = av_avi_to_mp4(avi_aac).unwrap()
  assert_eq(av_remux_to(avi_aac, output_format="mp4").unwrap(), out_aac)
  let am = av_mov_open(out_aac).unwrap()
  assert_eq(am.tracks.length(), 1)
  assert_eq(mp4_remux_audio_codec(am.tracks[0]), "aac")
  assert_eq(am.tracks[0].sample_rate, 44100U)
  assert_eq(am.tracks[0].channels, 1U)
  assert_eq(
    am.tracks[0].samples.length(),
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
  let out_mp3 = av_avi_to_mp4(avi_mp3).unwrap()
  let mm = av_mov_open(out_mp3).unwrap()
  assert_eq(mm.tracks.length(), 1)
  assert_eq(mp4_remux_audio_codec(mm.tracks[0]), "mp3")
  assert_eq(mm.tracks[0].sample_rate, parsed.sample_rate.to_uint())
  assert_eq(mm.tracks[0].channels, parsed.channels.to_uint())
  assert_eq(mm.tracks[0].samples.length(), parsed.frames.length())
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
    av_avi_to_mp4(mmux.finish()),
    Err("remux: MP4 supports only H.264 video from AVI, found mjpeg"),
  )
  let mp2 = AviAudioStreamConfig::new("mp2", 48000, 2)
  let mp2_avi = av_avi_mux_audio(mp2, [b"\x00\x00\x00\x00"]).unwrap()
  assert_eq(
    av_avi_to_mp4(mp2_avi),
    Err("remux: MP4 supports only AAC and MP3 audio from AVI, found mp2"),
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
    av_avi_to_mp4(bare_mux.finish()),
    Err("remux: AVI H.264 track has no parameter sets"),
  )
}
