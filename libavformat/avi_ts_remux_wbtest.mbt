///|
/// AVI to MPEG-TS stream-copy remux tests.

///|
test "remux: AVI H.264+AAC and H.264+MP3 to MPEG-TS keeps streams and PCM" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let avi = av_mp4_to_avi(source).unwrap()
  let ts = av_remux_to(avi, output_format="mpegts").unwrap()
  assert_eq(ts, av_avi_to_mpegts(avi).unwrap())
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "h264")
  assert_eq(demux.streams[0].stream_type, 0x1B)
  assert_eq(demux.streams[1].codec, "aac")
  assert_eq(demux.streams[1].stream_type, 0x0F)
  assert_eq(
    avi_remux_test_frame_md5s(ts),
    avi_remux_test_frame_md5s(avi),
  )
  assert_eq(
    demux.streams[0].codec_type,
    "video",
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(avi), decode_audio_file(ts))

  // Matroska H.264 + MP3 to AVI, then AVI to MPEG-TS.
  let flv = flv_test_mp3_file()
  let flv_file = av_flv_open(flv).unwrap()
  let flv_audio = flv_file.audio.unwrap()
  let mkv_mp3 = av_flv_to_matroska(flv).unwrap()
  let mp3_avi = av_matroska_to_avi(mkv_mp3).unwrap()
  let mp3_ts = av_avi_to_mpegts(mp3_avi).unwrap()
  assert_eq(
    av_remux_to(mp3_avi, output_format="mpegts").unwrap(),
    mp3_ts,
  )
  let demux3 = av_mpegts_open(mp3_ts).unwrap()
  assert_eq(demux3.streams.length(), 2)
  assert_eq(demux3.streams[0].codec, "h264")
  assert_eq(demux3.streams[1].codec, "mp3")
  let expected_mp3_type = if flv_audio.sample_rate >= 32000 {
    0x03
  } else {
    0x04
  }
  assert_eq(demux3.streams[1].stream_type, expected_mp3_type)
  mkv_mp4_test_pcm_equal(
    decode_audio_file(mp3_avi),
    decode_audio_file(mp3_ts),
  )
  assert_eq(
    avi_remux_test_frame_md5s(mp3_ts),
    avi_remux_test_frame_md5s(mp3_avi),
  )
}

///|
test "remux: video-only and audio-only AVI to MPEG-TS and rejections" {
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
  let vts = av_avi_to_mpegts(vavi).unwrap()
  assert_eq(av_remux_to(vavi, output_format="mpegts").unwrap(), vts)
  let vd = av_mpegts_open(vts).unwrap()
  assert_eq(vd.streams.length(), 1)
  assert_eq(vd.streams[0].codec, "h264")
  assert_eq(vd.streams[0].stream_type, 0x1B)
  assert_eq(vd.packets.filter(p => p.stream_index == 0).length(), 2)

  // Audio-only AAC AVI.
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let audio_source = decode_audio_file(wav.finish())
  let mp4_aac = audio_source.to_mp4_aac()
  let avi_aac = av_mp4_to_avi(mp4_aac).unwrap()
  let out_aac = av_avi_to_mpegts(avi_aac).unwrap()
  assert_eq(
    av_remux_to(avi_aac, output_format="mpegts").unwrap(),
    out_aac,
  )
  let ad = av_mpegts_open(out_aac).unwrap()
  assert_eq(ad.streams.length(), 1)
  assert_eq(ad.streams[0].codec, "aac")
  assert_eq(ad.streams[0].stream_type, 0x0F)
  assert_eq(ad.streams[0].codec_type, "audio")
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
  let out_mp3 = av_avi_to_mpegts(avi_mp3).unwrap()
  let md = av_mpegts_open(out_mp3).unwrap()
  assert_eq(md.streams.length(), 1)
  assert_eq(md.streams[0].codec, "mp3")
  assert_eq(
    md.streams[0].stream_type,
    if parsed.sample_rate >= 32000 { 0x03 } else { 0x04 },
  )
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
    av_avi_to_mpegts(mmux.finish()),
    Err("remux: MPEG-TS supports only H.264 video from AVI, found mjpeg"),
  )
  let mp2 = AviAudioStreamConfig::new("mp2", 48000, 2)
  let mp2_avi = av_avi_mux_audio(mp2, [b"\x00\x00\x00\x00"]).unwrap()
  assert_eq(
    av_avi_to_mpegts(mp2_avi),
    Err(
      "remux: MPEG-TS supports only AAC and MP3 audio from AVI, found mp2",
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
    av_avi_to_mpegts(bare_mux.finish()),
    Err("remux: AVI H.264 track has no parameter sets"),
  )
}
