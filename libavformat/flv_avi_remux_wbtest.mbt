///|
/// FLV to AVI stream-copy remux tests.

///|
test "remux: FLV H.264+AAC and H.264+MP3 to AVI keeps streams and PCM" {
  let mp4 = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(mp4).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let flv = av_mp4_to_flv(mp4).unwrap()
  let flv_file = av_flv_open(flv).unwrap()
  let avi = av_remux_to(flv, output_format="avi").unwrap()
  assert_eq(avi, av_flv_to_avi(flv).unwrap())
  let mf = MediaFile::open(avi)
  assert_eq(mf.format_name(), "avi")
  let streams = mf.streams()
  assert_eq(streams.length(), 2)
  assert_eq(streams[0].codec_id, "h264")
  assert_eq(streams[0].width, movie.tracks[vi].width)
  assert_eq(streams[0].height, movie.tracks[vi].height)
  assert_eq(streams[1].codec_id, "aac")
  assert_eq(streams[1].sample_rate, 44100)
  assert_eq(streams[1].channels, 1)
  let demux = av_avi_open(avi).unwrap()
  assert_eq(demux.tracks.length(), 2)
  assert_eq(avi_fourcc_str(demux.tracks[0].codec_tag), "H264")
  assert_eq(
    demux.packets.filter(p => p.stream_index == 0).length(),
    flv_file.packets.filter(p => p.stream == 0).length(),
  )
  assert_eq(
    demux.packets.filter(p => p.stream_index == 1).length(),
    flv_file.packets.filter(p => p.stream == 1).length(),
  )
  assert_eq(avi_remux_test_frame_md5s(avi), avi_remux_test_frame_md5s(flv))
  mkv_mp4_test_pcm_equal(decode_audio_file(flv), decode_audio_file(avi))

  // Hand-built H.264 + MP3 FLV.
  let flv_mp3 = flv_test_mp3_file()
  let flv3 = av_flv_open(flv_mp3).unwrap()
  let flv_audio = flv3.audio.unwrap()
  let avi_mp3 = av_flv_to_avi(flv_mp3).unwrap()
  assert_eq(av_remux_to(flv_mp3, output_format="avi").unwrap(), avi_mp3)
  let mf3 = MediaFile::open(avi_mp3)
  assert_eq(mf3.format_name(), "avi")
  assert_eq(mf3.streams().length(), 2)
  assert_eq(mf3.streams()[0].codec_id, "h264")
  assert_eq(mf3.streams()[1].codec_id, "mp3")
  assert_eq(mf3.streams()[1].sample_rate, flv_audio.sample_rate)
  assert_eq(mf3.streams()[1].channels, flv_audio.channels)
  let d3 = av_avi_open(avi_mp3).unwrap()
  assert_eq(
    d3.packets.filter(p => p.stream_index == 1).length(),
    flv3.packets.filter(p => p.stream == 1).length(),
  )
  mkv_mp4_test_pcm_equal(decode_audio_file(flv_mp3), decode_audio_file(avi_mp3))
  assert_eq(
    avi_remux_test_frame_md5s(avi_mp3),
    avi_remux_test_frame_md5s(flv_mp3),
  )
}

///|
test "remux: video-only and audio-only FLV to AVI and rejections" {
  // Video-only H.264 FLV with onMetaData tags.
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let vmux = flv_av_muxer_new(
    160,
    120,
    avcc,
    frame_rate=(25, 1),
    tags=[("title", "clip")],
  ).unwrap()
  vmux.write_video(
    b"\x00\x00\x00\x02\x65\x88",
    0L,
    keyframe=true,
    duration_ms=40,
  )
    .unwrap()
  vmux.write_video(b"\x00\x00\x00\x02\x41\x9a", 40L, duration_ms=40).unwrap()
  let vflv = vmux.finish()
  let vavi = av_flv_to_avi(vflv).unwrap()
  assert_eq(av_remux_to(vflv, output_format="avi").unwrap(), vavi)
  let vd = av_avi_open(vavi).unwrap()
  assert_eq(vd.tracks.length(), 1)
  assert_eq(avi_fourcc_str(vd.tracks[0].codec_tag), "H264")
  assert_eq(vd.tracks[0].width, 160)
  assert_eq(vd.tracks[0].height, 120)
  assert_eq(vd.packets.length(), 2)
  let mut tag_ok = false
  for pair in vd.tags {
    if pair.0.to_lower() == "title" && pair.1 == "clip" {
      tag_ok = true
    }
  }
  assert_true(tag_ok)

  // Audio-only AAC FLV.
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let audio_source = decode_audio_file(wav.finish())
  let aac_flv = audio_source.to_flv_aac()
  let aac_avi = av_flv_to_avi(aac_flv).unwrap()
  assert_eq(
    av_remux_to(aac_flv, output_format="avi").unwrap(),
    aac_avi,
  )
  let ad = av_avi_open(aac_avi).unwrap()
  assert_eq(ad.tracks.length(), 1)
  assert_true(ad.tracks[0].stream_type == Audio)
  assert_eq(ad.tracks[0].codec, "aac")
  assert_true(ad.packets.length() > 0)
  mkv_mp4_test_pcm_equal(
    decode_audio_file(aac_flv),
    decode_audio_file(aac_avi),
  )

  // Audio-only MP3 FLV from an audio-only MP3 MP4.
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
  let mp3_flv = av_mp4_to_flv(pmux.finish()).unwrap()
  let mp3_avi = av_flv_to_avi(mp3_flv).unwrap()
  let md = av_avi_open(mp3_avi).unwrap()
  assert_eq(md.tracks.length(), 1)
  assert_true(md.tracks[0].stream_type == Audio)
  assert_eq(md.tracks[0].codec, "mp3")
  assert_eq(md.packets.length(), parsed.frames.length())
  mkv_mp4_test_pcm_equal(
    decode_audio_file(mp3_flv),
    decode_audio_file(mp3_avi),
  )

  // Rejections: non-H.264 video, Opus audio.
  let hvcc = @libavutil.av_base64_decode(mkv_hevc_hvcc_b64, 1024).unwrap()
  let hmux = flv_av_muxer_new(64, 48, hvcc, hevc=true).unwrap()
  hmux.write_video(b"\x00\x00\x00\x02\x26\x01", 0L, keyframe=true).unwrap()
  assert_eq(
    av_flv_to_avi(hmux.finish()),
    Err("remux: AVI supports only H.264 video from FLV, found hevc"),
  )
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let omux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=48000,
    serial=0x2468,
  ).unwrap()
  for _ in 0..<2 {
    omux.write_packet(packet).unwrap()
  }
  let ogg = omux.finish_trimmed(960L).unwrap()
  let opus_flv = av_remux_to(ogg, output_format="flv").unwrap()
  assert_eq(
    av_flv_to_avi(opus_flv),
    Err("remux: AVI supports only AAC and MP3 audio from FLV, found opus"),
  )
}
