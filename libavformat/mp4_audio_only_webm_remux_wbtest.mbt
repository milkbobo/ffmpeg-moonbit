///|
/// Audio-only Opus MP4 to WebM stream-copy remux tests.

///|
test "remux: audio-only Opus MP4 to WebM keeps OpusHead, packets and PCM" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ogg_mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=44100,
    serial=0x1357,
  ).unwrap()
  for _ in 0..<20 {
    ogg_mux.write_packet(packet).unwrap()
  }
  let ogg = ogg_mux.finish_trimmed(18000L).unwrap()
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 18000)
  let mp4 = av_remux_to(ogg, output_format="mp4").unwrap()
  let output = av_remux_to(mp4, output_format="webm").unwrap()
  assert_eq(av_mp4_to_webm(mp4).unwrap(), output)
  let out = av_matroska_open(output).unwrap()
  assert_true(out.is_webm)
  assert_eq(out.tracks.length(), 1)
  assert_eq(out.tracks[0].codec_id, Some("A_OPUS"))
  let head = @libavcodec.opus_parse_head(
    out.tracks[0].codec_priv.unwrap(),
  ).unwrap()
  assert_eq(head.channels, 1)
  assert_eq(head.pre_skip, 312)
  assert_eq(head.input_sample_rate, 44100U)
  assert_true(out.tracks[0].codec_delay > 0UL)
  assert_eq(out.tracks[0].seek_preroll, 80000000UL)
  let packets = out.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), 20)
  for i, p in packets {
    assert_eq(p.data, packet, msg="opus webm \{i}")
  }
  let decoded = decode_audio_file(output)
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)
}

///|
test "remux: audio-only non-Opus MP4 to WebM is rejected" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4_aac = source.to_mp4_aac()
  assert_eq(
    av_mp4_to_webm(mp4_aac),
    Err("remux: WebM supports only Opus audio"),
  )
  assert_true(av_mp4_to_webm(b"not mp4") is Err(_))
}
