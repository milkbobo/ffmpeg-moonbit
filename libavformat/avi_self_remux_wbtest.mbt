///|
/// In-place AVI rewrite stream-copy tests.

///|
test "remux: AVI H.264+AAC/MP3 rewrite keeps frames, PCM and tags" {
  let mp4 = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(mp4).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let source = av_mp4_to_avi(mp4).unwrap()
  let output = av_remux_to(source, output_format="avi").unwrap()
  assert_eq(output, av_avi_remux(source).unwrap())
  let mf = MediaFile::open(output)
  assert_eq(mf.format_name(), "avi")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[0].width, movie.tracks[vi].width)
  assert_eq(streams[0].height, movie.tracks[vi].height)
  assert_eq(streams[1].codec_id, "aac")
  assert_eq(streams[1].sample_rate, 44100)
  assert_eq(streams[1].channels, 1)
  let src_demux = av_avi_open(source).unwrap()
  let demux = av_avi_open(output).unwrap()
  assert_eq(demux.tracks.length(), 2)
  assert_eq(avi_fourcc_str(demux.tracks[0].codec_tag), "H264")
  assert_eq(
    demux.packets.filter(p => p.stream_index == 0).length(),
    src_demux.packets.filter(p => p.stream_index == 0).length(),
  )
  assert_eq(
    demux.packets.filter(p => p.stream_index == 1).length(),
    src_demux.packets.filter(p => p.stream_index == 1).length(),
  )
  assert_eq(demux.tags, src_demux.tags)
  flv_mux_test_pcm_slice(
    decode_audio_file(source),
    decode_audio_file(output),
    0,
    0,
  )
  assert_eq(
    avi_remux_test_frame_md5s(output),
    avi_remux_test_frame_md5s(source),
  )

  // Matroska H.264 + MP3 to AVI, then rewrite again.
  let flv = flv_test_mp3_file()
  let flv_file = av_flv_open(flv).unwrap()
  let flv_audio = flv_file.audio.unwrap()
  let mkv_mp3 = av_flv_to_matroska(flv).unwrap()
  let mp3_avi = av_matroska_to_avi(mkv_mp3).unwrap()
  let mp3_out = av_avi_remux(mp3_avi).unwrap()
  assert_eq(
    av_remux_to(mp3_avi, output_format="avi").unwrap(),
    mp3_out,
  )
  let mf3 = MediaFile::open(mp3_out)
  assert_eq(mf3.format_name(), "avi")
  assert_eq(mf3.streams()[0].codec_id, "h264")
  assert_eq(mf3.streams()[1].codec_id, "mp3")
  assert_eq(mf3.streams()[1].sample_rate, flv_audio.sample_rate)
  assert_eq(mf3.streams()[1].channels, flv_audio.channels)
  let src3 = av_avi_open(mp3_avi).unwrap()
  let d3 = av_avi_open(mp3_out).unwrap()
  assert_eq(
    d3.packets.filter(p => p.stream_index == 1).length(),
    src3.packets.filter(p => p.stream_index == 1).length(),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(mp3_avi), decode_audio_file(mp3_out))
  assert_eq(
    avi_remux_test_frame_md5s(mp3_out),
    avi_remux_test_frame_md5s(mp3_avi),
  )
}

///|
test "remux: AVI video-only/audio-only rewrite and rejections" {
  // Video-only AVI keeps fourcc, frame rate, payloads and INFO tags.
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
  let vout = av_remux_to(vavi, output_format="avi").unwrap()
  assert_eq(vout, av_avi_remux(vavi).unwrap())
  let vmf = MediaFile::open(vout)
  assert_eq(vmf.format_name(), "avi")
  assert_eq(vmf.streams().length(), 1)
  assert_eq(vmf.streams()[0].codec_id, "h264")
  let vd = av_avi_open(vout).unwrap()
  assert_eq(vd.tracks.length(), 1)
  assert_eq(avi_fourcc_str(vd.tracks[0].codec_tag), "X264")
  assert_eq(vd.tracks[0].scale, 1U)
  assert_eq(vd.tracks[0].rate, 25U)
  assert_eq(vd.tracks[0].width, 160)
  assert_eq(vd.tracks[0].height, 120)
  assert_eq(vd.tags, av_avi_open(vavi).unwrap().tags)
  assert_eq(vd.packets.length(), 2)
  for pkt in vd.packets {
    assert_eq(vd.packet_data(vout, pkt).unwrap(), au)
  }

  // Audio-only AVI AAC from MP4.
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4_aac = source.to_mp4_aac()
  let avi_aac = av_mp4_to_avi(mp4_aac).unwrap()
  let out_aac = av_avi_remux(avi_aac).unwrap()
  let amf = MediaFile::open(out_aac)
  assert_eq(amf.format_name(), "avi")
  assert_eq(amf.streams().length(), 1)
  assert_eq(amf.streams()[0].codec_id, "aac")
  mkv_mp4_test_pcm_equal(decode_audio_file(avi_aac), decode_audio_file(out_aac))
  let ad = av_avi_open(out_aac).unwrap()
  assert_eq(
    ad.packets.length(),
    av_avi_open(avi_aac).unwrap().packets.length(),
  )

  // Audio-only AVI MP3 (chunked frames are re-split by frame headers).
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
  let out_mp3 = av_avi_remux(avi_mp3).unwrap()
  let mmf = MediaFile::open(out_mp3)
  assert_eq(mmf.format_name(), "avi")
  assert_eq(mmf.streams().length(), 1)
  assert_eq(mmf.streams()[0].codec_id, "mp3")
  let md = av_avi_open(out_mp3).unwrap()
  assert_eq(md.packets.length(), parsed.frames.length())
  mkv_mp4_test_pcm_equal(decode_audio_file(avi_mp3), decode_audio_file(out_mp3))

  // Rejections: non-H.264 video, non-AAC/MP3 audio, AAC without ASC.
  let mjpeg = AviVideoStreamConfig::new(
    avi_mux_tag("MJPG"),
    16,
    16,
    frame_rate=(1, 25),
  )
  let mmux = AviMuxer::new([], video=Some(mjpeg)).unwrap()
  mmux.write_packet(0, b"\xFF\xD8\xFF\xD9").unwrap()
  assert_eq(
    av_avi_remux(mmux.finish()),
    Err("remux: AVI supports only H.264 video, found mjpeg"),
  )
  let mp2 = AviAudioStreamConfig::new("mp2", 48000, 2)
  let mp2_avi = av_avi_mux_audio(mp2, [b"\x00\x00\x00\x00"]).unwrap()
  assert_eq(
    av_avi_remux(mp2_avi),
    Err("remux: AVI supports only AAC and MP3 audio, found mp2"),
  )
  let no_asc = AviAudioStreamConfig::new(
    "aac",
    44100,
    1,
    bits_per_sample=16,
    frame_size=1024,
  )
  let no_asc_avi = av_avi_mux_audio(no_asc, [b"\x21\x10\x04\x60"]).unwrap()
  assert_eq(
    av_avi_remux(no_asc_avi),
    Err("remux: AVI AAC track has no AudioSpecificConfig"),
  )
}
