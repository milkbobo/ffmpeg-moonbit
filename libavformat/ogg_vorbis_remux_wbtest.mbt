///|
/// Audio-only Vorbis remux into Ogg Vorbis tests.

///|
test "remux: Ogg Vorbis to Ogg Vorbis keeps headers, packets, tags and PCM" {
  let base = ogg_mkv_test_vorbis_file()
  let original = av_ogg_vorbis_open(base).unwrap()
  let tagged_mux = ogg_vorbis_muxer_new(
    original.id_header,
    original.comment_header,
    original.setup_header,
    tags=[("TITLE", "Vorbis remux")],
  ).unwrap()
  for i, packet in original.packets {
    tagged_mux.write_packet(
      packet.data,
      if i == 0 {
        0
      } else {
        packet.duration
      },
    )
  }
  let ogg = tagged_mux.finish()
  let source = av_ogg_vorbis_open(ogg).unwrap()
  assert_eq(source.tags.length(), 1)
  assert_eq(source.tags[0].0, "TITLE")
  assert_eq(source.tags[0].1, "Vorbis remux")
  let source_pcm = decode_audio_file(ogg)
  let direct = av_ogg_vorbis_remux(ogg).unwrap()
  for format in ["ogg", "oga"] {
    let out = av_remux_to(ogg, output_format=format).unwrap()
    assert_eq(out, direct, msg=format)
    let demux = av_ogg_vorbis_open(out).unwrap()
    assert_eq(demux.id_header, source.id_header, msg=format)
    assert_eq(demux.comment_header, source.comment_header, msg=format)
    assert_eq(demux.setup_header, source.setup_header, msg=format)
    assert_eq(demux.tags, source.tags, msg=format)
    assert_eq(demux.channels, source.channels, msg=format)
    assert_eq(demux.sample_rate, source.sample_rate, msg=format)
    assert_eq(demux.total_samples, source.total_samples, msg=format)
    assert_eq(demux.packets.length(), source.packets.length(), msg=format)
    for i, packet in source.packets {
      assert_eq(demux.packets[i].data, packet.data, msg="packet \{i}")
      assert_eq(demux.packets[i].duration, packet.duration, msg="duration \{i}")
    }
    let decoded = decode_audio_file(out)
    assert_eq(decoded.codec_id(), "vorbis")
    ogg_mkv_test_audio_equal(source_pcm, decoded)
  }
}

///|
test "remux: Matroska audio-only Vorbis to Ogg Vorbis keeps headers and PCM" {
  let ogg = ogg_mkv_test_vorbis_file()
  let source = av_ogg_vorbis_open(ogg).unwrap()
  let source_pcm = decode_audio_file(ogg)
  let mkv = av_remux_to(ogg, output_format="matroska").unwrap()
  let padded = av_matroska_open(mkv).unwrap()
  assert_true(padded.packets.length() > 1)
  padded.packets[0] = { ..padded.packets[0], discard_padding: 1000000L }
  assert_eq(
    matroska_to_ogg_vorbis(padded),
    Err("remux: Ogg Vorbis output cannot preserve non-final DiscardPadding"),
  )
  let direct = av_matroska_to_ogg_vorbis(mkv).unwrap()
  let out = av_remux_to(mkv, output_format="ogg").unwrap()
  assert_eq(out, direct)
  let demux = av_ogg_vorbis_open(out).unwrap()
  assert_eq(demux.id_header, source.id_header)
  assert_eq(demux.comment_header, source.comment_header)
  assert_eq(demux.setup_header, source.setup_header)
  assert_eq(demux.channels, source.channels)
  assert_eq(demux.sample_rate, source.sample_rate)
  assert_eq(demux.total_samples, source.total_samples)
  assert_eq(demux.packets.length(), source.packets.length())
  for i, packet in source.packets {
    assert_eq(demux.packets[i].data, packet.data, msg="packet \{i}")
    assert_eq(demux.packets[i].duration, packet.duration, msg="duration \{i}")
  }
  let decoded = decode_audio_file(out)
  assert_eq(decoded.codec_id(), "vorbis")
  ogg_mkv_test_audio_equal(source_pcm, decoded)
  let webm = av_remux_to(ogg, output_format="webm").unwrap()
  let webm_out = av_matroska_to_ogg(webm).unwrap()
  let webm_demux = av_ogg_vorbis_open(webm_out).unwrap()
  assert_eq(webm_demux.total_samples, source.total_samples)
  ogg_mkv_test_audio_equal(source_pcm, decode_audio_file(webm_out))
}

///|
test "remux: Ogg Vorbis output rejects non-Vorbis and unsupported input" {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let aac_mkv = source.to_mkv_aac()
  assert_eq(
    av_matroska_to_ogg_vorbis(aac_mkv),
    Err("remux: Ogg Vorbis output supports only Vorbis audio, found A_AAC"),
  )
  assert_eq(
    av_remux_to(aac_mkv, output_format="ogg"),
    Err(
      "remux: Ogg output supports only Opus, Vorbis and FLAC audio, found A_AAC",
    ),
  )
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let opus_mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=48000,
    serial=0x2468,
  ).unwrap()
  opus_mux.write_packet(packet).unwrap()
  let opus_ogg = opus_mux.finish_trimmed(648L).unwrap()
  assert_eq(
    av_ogg_vorbis_remux(opus_ogg),
    Err("remux: Ogg Vorbis output supports only Vorbis audio"),
  )
  let opus_out = av_remux_to(opus_ogg, output_format="ogg").unwrap()
  assert_eq(av_ogg_opus_open(opus_out).unwrap().packets.length(), 1)
}
