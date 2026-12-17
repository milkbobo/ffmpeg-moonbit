///|
/// MPEG-TS DVB Opus stream-copy remux tests.

///|
/// H.264 + Opus Matroska source with the given priming and trailing discard
/// in 48 kHz samples.
fn ts_opus_test_mkv(priming : Int32, discard : Int32) -> Bytes {
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let head = mkv_codec_test_opus_head(1, priming)
  let mux = mkv_av_muxer_new(
    64,
    48,
    avcc,
    48000,
    channels=1,
    audio_codec="A_OPUS",
    audio_private=head,
    audio_priming=priming,
    audio_discard_padding=discard,
  ).unwrap()
  mux.write_video(b"\x00\x00\x00\x02\x65\x88", 0L, 40, keyframe=true).unwrap()
  for k = 0; k < 10; k = k + 1 {
    mux.write_audio(opus_packet, k.to_int64() * 20L, 20).unwrap()
  }
  mux.finish()
}

///|
test "remux: MPEG-TS H.264+Opus to Matroska and MP4 keeps pre-skip, trim and PCM" {
  let source = ts_opus_test_mkv(312, 216)
  let ts = av_remux_to(source, output_format="ts").unwrap()
  let src_audio = decode_audio_file(source)
  assert_eq(src_audio.samples()[0].length(), 9072)
  let demux = av_mpegts_open(ts).unwrap()
  let oaudio = demux.packets.filter(p => p.stream_index == 1)
  assert_eq(oaudio.length(), 10)
  let first = ts_opus_control(oaudio[0].payload[:]).unwrap()
  assert_eq(first.trim_start, 312)
  let last = ts_opus_control(oaudio[9].payload[:]).unwrap()
  assert_eq(last.trim_end, 216)
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let expected_delay = @libavutil.av_rescale(312L, 1000000000L, 48000L)
  let expected_discard = @libavutil.av_rescale(216L, 1000000000L, 48000L)

  let out_mkv = av_remux_to(ts, output_format="mkv").unwrap()
  let mh = av_matroska_open(out_mkv).unwrap()
  assert_eq(mh.tracks.length(), 2)
  assert_eq(mh.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mh.tracks[1].codec_id, Some("A_OPUS"))
  let head = @libavcodec.opus_parse_head(mh.tracks[1].codec_priv.unwrap()).unwrap()
  assert_eq(head.channels, 1)
  assert_eq(head.pre_skip, 312)
  assert_eq(
    mh.tracks[1].codec_delay.reinterpret_as_int64(),
    expected_delay,
  )
  let mkv_audio = mh.packets.filter(p => p.stream_index == 1)
  assert_eq(mkv_audio.length(), 10)
  for i, p in mkv_audio {
    assert_eq(p.data, opus_packet, msg="mkv opus \{i}")
    assert_eq(
      p.discard_padding,
      if i == 9 {
        expected_discard
      } else {
        0L
      },
      msg="mkv padding \{i}",
    )
  }
  ogg_mkv_test_audio_equal(src_audio, decode_audio_file(out_mkv))

  let out_mp4 = av_remux_to(ts, output_format="mp4").unwrap()
  let movie = av_mov_open(out_mp4).unwrap()
  assert_eq(movie.tracks.length(), 2)
  assert_eq(movie.tracks[0].codec, "avc1")
  assert_eq(movie.tracks[1].codec, "Opus")
  let mhead = @libavcodec.opus_parse_head(
    movie.tracks[1].extradata.unwrap(),
  ).unwrap()
  assert_eq(mhead.pre_skip, 312)
  assert_eq(movie.tracks[1].skip_samples, 312)
  assert_eq(mov_audio_tail_discard(movie, movie.tracks[1]), 216)
  assert_eq(movie.tracks[1].samples.length(), 10)
  ogg_mkv_test_audio_equal(src_audio, decode_audio_file(out_mp4))
}

///|
test "remux: audio-only MPEG-TS Opus to Matroska and MP4 preserves trims" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=48000,
    serial=0x2468,
  ).unwrap()
  for _ in 0..<20 {
    mux.write_packet(packet).unwrap()
  }
  let ogg = mux.finish_trimmed(18000L).unwrap()
  let ts = av_remux_to(ogg, output_format="ts").unwrap()
  let src = decode_audio_file(ogg)
  assert_eq(src.samples()[0].length(), 18000)

  let mkv_out = av_remux_to(ts, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv_out).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_OPUS"))
  let head = @libavcodec.opus_parse_head(mh.tracks[0].codec_priv.unwrap()).unwrap()
  assert_eq(head.channels, 1)
  assert_eq(head.pre_skip, 312)
  assert_eq(mh.packets.length(), 20)
  assert_eq(mh.packets[0].data, packet)
  assert_eq(
    mh.packets[19].discard_padding,
    @libavutil.av_rescale(888L, 1000000000L, 48000L),
  )
  ogg_mkv_test_audio_equal(src, decode_audio_file(mkv_out))

  let mp4_out = av_remux_to(ts, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4_out).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(movie.tracks[0].codec, "Opus")
  let mhead = @libavcodec.opus_parse_head(
    movie.tracks[0].extradata.unwrap(),
  ).unwrap()
  assert_eq(mhead.pre_skip, 312)
  assert_eq(movie.tracks[0].samples.length(), 20)
  ogg_mkv_test_audio_equal(src, decode_audio_file(mp4_out))
}

///|
test "remux: MPEG-TS Opus rejects bad trims and unsupported configs" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let avcc = @libavutil.av_base64_decode(mp4_h264_avcc_b64, 1024).unwrap()
  let h264_au = hls_h264_annexb(avcc, b"\x00\x00\x00\x02\x65\x88").unwrap()

  // Trim on a middle access unit.
  let base = ts_muxer_new(
    video_stream_type=0x1B,
    audio_stream_type=0x06,
    audio_registration=b"Opus",
  )
  let mux = { ..base, audio_opus_config: Some(1) }
  mux.write_video(0L, h264_au, dts=0L)
  mux.write_audio(0L, ts_opus_access_unit(opus_packet, 0, 0))
  mux.write_audio(1800L, ts_opus_access_unit(opus_packet, 100, 0))
  let mid_trim = mux.finish()
  assert_eq(
    av_mpegts_to_matroska(mid_trim),
    Err("remux: MPEG-TS Opus has a mid-stream trim"),
  )
  assert_eq(
    av_mpegts_to_mp4(mid_trim),
    Err("remux: MPEG-TS Opus has a mid-stream trim"),
  )

  // Missing DVB Opus channel configuration descriptor.
  let mux = ts_muxer_new(
    video_stream_type=0x1B,
    audio_stream_type=0x06,
    audio_registration=b"Opus",
  )
  mux.write_video(0L, h264_au, dts=0L)
  mux.write_audio(0L, ts_opus_access_unit(opus_packet, 0, 0))
  let no_config = mux.finish()
  assert_eq(
    av_mpegts_to_matroska(no_config),
    Err("remux: TS Opus stream has no DVB channel configuration"),
  )
  assert_eq(
    av_mpegts_to_mp4(no_config),
    Err("remux: TS Opus stream has no DVB channel configuration"),
  )

  // 5.1 channel configuration is outside the mono/stereo remux paths.
  let base = ts_muxer_new(
    video_stream_type=0x1B,
    audio_stream_type=0x06,
    audio_registration=b"Opus",
  )
  let mux = { ..base, audio_opus_config: Some(6) }
  mux.write_video(0L, h264_au, dts=0L)
  mux.write_audio(0L, ts_opus_access_unit(opus_packet, 0, 0))
  let surround = mux.finish()
  assert_eq(
    av_mpegts_to_matroska(surround),
    Err("remux: MPEG-TS Opus supports only mono or stereo audio"),
  )
  assert_eq(
    av_mpegts_to_mp4(surround),
    Err("remux: MPEG-TS Opus supports only mono or stereo audio"),
  )
}
