///|
/// Audio-only Opus remux into Ogg Opus tests.

///|
test "remux: MP4, Matroska, FLV, MPEG-TS and Ogg Opus to Ogg Opus keeps pre-skip and PCM" {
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
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 18000)
  let mp4 = av_remux_to(ogg, output_format="mp4").unwrap()
  let mkv = av_remux_to(ogg, output_format="matroska").unwrap()
  let padded = av_matroska_open(mkv).unwrap()
  assert_true(padded.packets.length() > 1)
  padded.packets[0] = { ..padded.packets[0], discard_padding: 1000000L }
  assert_eq(
    matroska_to_ogg_opus(padded),
    Err("remux: Ogg Opus output cannot preserve non-final DiscardPadding"),
  )
  let flv = av_remux_to(ogg, output_format="flv").unwrap()
  let ts = av_remux_to(ogg, output_format="mpegts").unwrap()
  let inputs : Array[(String, Bytes, Bytes, Int32)] = [
    ("mp4", mp4, av_mp4_to_ogg_opus(mp4).unwrap(), 18000),
    ("matroska", mkv, av_matroska_to_ogg_opus(mkv).unwrap(), 18000),
    ("flv", flv, av_flv_to_ogg_opus(flv).unwrap(), 18888),
    ("mpegts", ts, av_mpegts_to_ogg_opus(ts).unwrap(), 18000),
    ("ogg", ogg, av_ogg_opus_remux(ogg).unwrap(), 18000),
  ]
  for (label, input, direct, expected_len) in inputs {
    let out = av_remux_to(input, output_format="ogg").unwrap()
    assert_eq(out, direct, msg=label)
    let demux = av_ogg_opus_open(out).unwrap()
    assert_eq(demux.channels, 1, msg=label)
    assert_eq(demux.pre_skip, 312, msg=label)
    assert_eq(demux.input_sample_rate, 48000, msg=label)
    assert_eq(demux.packets.length(), 20, msg=label)
    for i, p in demux.packets {
      assert_eq(p.data, packet, msg="\{label} packet \{i}")
    }
    let decoded = decode_audio_file(out)
    assert_eq(decoded.codec_id(), "opus", msg=label)
    assert_eq(decoded.samples()[0].length(), expected_len, msg=label)
    if label == "flv" {
      ogg_mkv_test_audio_equal(decode_audio_file(flv), decoded)
    } else {
      ogg_mkv_test_audio_equal(source, decoded)
    }
  }
}

///|
test "remux: Ogg Opus output rejects unsupported audio and input" {
  let wav = wav_muxer_new(44100, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let wav_bytes = wav.finish()
  assert_eq(
    av_remux_to(wav_bytes, output_format="ogg"),
    Err(
      "remux: Ogg output supports only MP4, Matroska, FLV, MPEG-TS, Ogg or FLAC input",
    ),
  )
  let source = decode_audio_file(wav_bytes)
  let vorbis = source.to_ogg_vorbis()
  assert_true(av_remux_to(vorbis, output_format="ogg") is Ok(_))
  let aac_mp4 = source.to_mp4_aac()
  assert_eq(
    av_remux_to(aac_mp4, output_format="ogg"),
    Err("remux: Ogg Opus output supports only Opus audio, found aac"),
  )
  let aac_mkv = source.to_mkv_aac()
  assert_eq(
    av_remux_to(aac_mkv, output_format="ogg"),
    Err(
      "remux: Ogg output supports only Opus, Vorbis and FLAC audio, found A_AAC",
    ),
  )
  let aac_flv = source.to_flv_aac()
  assert_eq(
    av_remux_to(aac_flv, output_format="ogg"),
    Err("remux: Ogg Opus output supports only Opus audio, found aac"),
  )
  let aac_ts = source.to_ts_aac()
  assert_eq(
    av_remux_to(aac_ts, output_format="ogg"),
    Err("remux: Ogg Opus output supports only Opus audio, found aac"),
  )
  let av_flv = flv_test_mp3_file()
  assert_eq(
    av_remux_to(av_flv, output_format="ogg"),
    Err("remux: Ogg Opus output supports only audio-only FLV input"),
  )
}
