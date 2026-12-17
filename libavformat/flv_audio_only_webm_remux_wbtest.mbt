///|
/// Audio-only Enhanced FLV Opus to WebM stream-copy remux test.

///|
test "remux: audio-only Enhanced FLV Opus to WebM keeps pre-skip and PCM" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=44100,
    serial=0x1357,
  ).unwrap()
  for _ in 0..<20 {
    mux.write_packet(packet).unwrap()
  }
  let ogg = mux.finish_trimmed(18000L).unwrap()
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 18000)
  let flv = av_remux_to(ogg, output_format="flv").unwrap()
  let flv_pcm = decode_audio_file(flv)
  // FLV has no trailing discard: the 888 end-trim samples stay.
  assert_eq(flv_pcm.samples()[0].length(), 18000 + 888)
  let webm = av_remux_to(flv, output_format="webm").unwrap()
  let mh = av_matroska_open(webm).unwrap()
  assert_eq(mh.is_webm, true)
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_OPUS"))
  let head = @libavcodec.opus_parse_head(mh.tracks[0].codec_priv.unwrap()).unwrap()
  assert_eq(head.pre_skip, 312)
  assert_eq(head.channels, 1)
  assert_eq(head.input_sample_rate, 44100U)
  assert_eq(mh.packets.length(), 20)
  for p in mh.packets {
    assert_eq(p.data, packet)
  }
  let webm_pcm = decode_audio_file(webm)
  assert_eq(webm_pcm.samples()[0].length(), 18000 + 888)
  ogg_mkv_test_audio_equal(flv_pcm, webm_pcm)

  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(256, i => i * 100)[:])
  let aac_flv = decode_audio_file(wav.finish()).to_flv_aac()
  assert_eq(
    av_flv_to_webm(aac_flv),
    Err("remux: WebM supports only Opus audio, found aac"),
  )
  assert_true(av_flv_to_webm(b"not flv") is Err(_))
}
