///|
/// Audio-only remux tests: Ogg Opus/Vorbis into WebM and Matroska, and
/// Matroska/WebM audio-only Vorbis into WebM.

///|
fn ogg_mkv_test_audio_equal(a : DecodedAudio, b : DecodedAudio) -> Unit raise {
  assert_eq(a.codec_id(), b.codec_id())
  assert_eq(a.sample_rate(), b.sample_rate())
  assert_eq(a.channels(), b.channels())
  assert_eq(a.samples().length(), b.samples().length())
  for ch in 0..<a.samples().length() {
    assert_eq(a.samples()[ch].length(), b.samples()[ch].length())
    for i in 0..<a.samples()[ch].length() {
      assert_true(
        (a.samples()[ch][i] - b.samples()[ch][i]).abs() < 1.0e-9,
        msg="pcm \{ch} \{i}",
      )
    }
  }
}

///|
fn ogg_mkv_test_vorbis_file() -> Bytes raise {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  decode_audio_file(wav.finish()).to_ogg_vorbis()
}

///|
test "remux: Ogg Opus to WebM and Matroska keeps pre-skip, trim and PCM" {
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
  assert_eq(source.codec_id(), "opus")
  assert_eq(source.samples()[0].length(), 18000)
  for doctype in ["webm", "matroska"] {
    let output = av_remux_to(ogg, output_format=doctype).unwrap()
    let mh = av_matroska_open(output).unwrap()
    assert_eq(mh.is_webm, doctype == "webm")
    assert_eq(mh.tracks.length(), 1)
    let track = mh.tracks[0]
    assert_eq(track.codec_id, Some("A_OPUS"))
    let head = @libavcodec.opus_parse_head(track.codec_priv.unwrap()).unwrap()
    assert_eq(head.pre_skip, 312)
    assert_eq(head.channels, 1)
    assert_eq(track.seek_preroll, 80000000UL)
    assert_eq(mh.packets.length(), 20)
    for p in mh.packets {
      assert_eq(p.data, packet)
    }
    // 20 packets decode to 19200 samples; presentation ends at 18312
    // (18000 + pre-skip), so 888 samples are discarded at the end.
    let last = mh.packets[mh.packets.length() - 1]
    assert_eq(
      last.discard_padding,
      @libavutil.av_rescale(888L, 1000000000L, 48000L),
    )
    let decoded = decode_audio_file(output)
    assert_eq(decoded.codec_id(), "opus")
    assert_eq(decoded.samples()[0].length(), 18000)
    ogg_mkv_test_audio_equal(source, decoded)
  }
}

///|
test "remux: Ogg Vorbis to WebM and Matroska keeps CodecPrivate, packets and PCM" {
  let ogg = ogg_mkv_test_vorbis_file()
  let demux = av_ogg_vorbis_open(ogg).unwrap()
  let xiph = playback_ogg_vorbis_extradata(demux)
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 8000)
  for doctype in ["webm", "matroska"] {
    let output = av_remux_to(ogg, output_format=doctype).unwrap()
    let mh = av_matroska_open(output).unwrap()
    assert_eq(mh.is_webm, doctype == "webm")
    assert_eq(mh.tracks.length(), 1)
    let track = mh.tracks[0]
    assert_eq(track.codec_id, Some("A_VORBIS"))
    assert_eq(track.codec_priv, Some(xiph))
    assert_eq(track.audio.channels, 2UL)
    assert_eq(track.audio.samplerate, 8000.0)
    assert_eq(track.codec_delay, 0UL)
    assert_eq(mh.packets.length(), demux.packets.length())
    for i, p in mh.packets {
      assert_eq(p.data, demux.packets[i].data, msg="data \{i}")
      let start = if demux.packets[i].pts >= 0L {
        demux.packets[i].pts
      } else {
        0L
      }
      assert_eq(
        p.pts,
        @libavutil.av_rescale(start, 1000L, 8000L),
        msg="pts \{i}",
      )
    }
    let last = mh.packets[mh.packets.length() - 1]
    assert_eq(last.discard_padding, 24000000L)
    let decoded = decode_audio_file(output)
    assert_eq(decoded.codec_id(), "vorbis")
    assert_eq(decoded.samples()[0].length(), 8000)
    ogg_mkv_test_audio_equal(source, decoded)
  }
}

///|
test "remux: Matroska audio-only Vorbis to WebM keeps Xiph headers and PCM" {
  let ogg = ogg_mkv_test_vorbis_file()
  let demux = av_ogg_vorbis_open(ogg).unwrap()
  let xiph = playback_ogg_vorbis_extradata(demux)
  let mux = mkv_vorbis_muxer_new(xiph, language="jpn").unwrap()
  for i, packet in demux.packets {
    mux.write_packet(packet.data, (i * 20).to_int64(), 20).unwrap()
  }
  let input = mux.finish()
  let source = av_matroska_open(input).unwrap()
  assert_false(source.is_webm)
  assert_eq(source.tracks.length(), 1)
  assert_eq(source.tracks[0].codec_id, Some("A_VORBIS"))
  let output = av_remux_to(input, output_format="webm").unwrap()
  let mh = av_matroska_open(output).unwrap()
  assert_true(mh.is_webm)
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_VORBIS"))
  assert_eq(mh.tracks[0].codec_priv, Some(xiph))
  assert_eq(mh.tracks[0].language, "jpn")
  assert_eq(mh.tracks[0].codec_delay, 0UL)
  assert_eq(mh.packets.length(), source.packets.length())
  for i, packet in source.packets {
    assert_eq(mh.packets[i].data, packet.data, msg="data \{i}")
    assert_eq(mh.packets[i].pts, packet.pts, msg="pts \{i}")
  }
  let webm_pcm = decode_audio_file(output)
  assert_eq(webm_pcm.codec_id(), "vorbis")
  let ogg_pcm = decode_audio_file(ogg)
  let a = ogg_pcm.samples()[0]
  let b = webm_pcm.samples()[0]
  assert_true(b.length() >= a.length())
  for i in 0..<a.length() {
    assert_true((a[i] - b[i]).abs() < 1.0e-9, msg="pcm \{i}")
  }

  // Vorbis DiscardPadding cannot be carried into the WebM audio track.
  let audio : Array[Byte] = []
  webm_float_elem(audio, 0xB5, 1, 8000.0)
  webm_uint_elem(audio, 0x9F, 1, 2UL)
  let events : Array[MkvAudioEvent] = []
  for i, packet in demux.packets {
    events.push({
      pts_ms: (i * 20).to_int64(),
      data: packet.data,
      duration_ms: 20,
    })
  }
  let padded = mkv_audio_document(
    "A_VORBIS",
    xiph,
    audio,
    events,
    discard_padding=1000000L,
  )
  assert_eq(
    av_remux_to(padded, output_format="webm"),
    Err("remux: WebM Vorbis audio cannot preserve DiscardPadding"),
  )
  assert_true(mkv_vorbis_muxer_new(b"") is Err(_))
  assert_true(mkv_vorbis_muxer_new(xiph, doctype="mov") is Err(_))
}

///|
test "remux: Ogg audio remux rejects unsupported input" {
  let wav = wav_muxer_new(8000, 1, 16).unwrap()
  wav.write_samples(Array::makei(80, i => i * 100)[:])
  assert_eq(
    av_ogg_to_webm(wav.finish()),
    Err("remux: Ogg input supports only Opus and Vorbis audio streams"),
  )
  assert_eq(
    av_remux_to(wav.finish(), output_format="webm"),
    Err("remux: WebM output supports only MP4, Matroska, Ogg or FLV input"),
  )
  assert_eq(
    av_remux_to(wav.finish(), output_format="mp4"),
    Err(
      "remux: MP4 output supports only MP4, Matroska, Ogg, FLV, MPEG-TS or AVI input",
    ),
  )
  let vorbis = ogg_mkv_test_vorbis_file()
  assert_eq(
    av_ogg_to_mp4(vorbis),
    Err("remux: MP4 output supports Ogg Opus input only"),
  )
  assert_eq(
    av_remux_to(vorbis, output_format="mp4"),
    Err("remux: MP4 output supports Ogg Opus input only"),
  )
}

///|
test "remux: Ogg Opus to MP4 keeps pre-skip, edit-list trim and PCM" {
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
  assert_eq(source.codec_id(), "opus")
  assert_eq(source.samples()[0].length(), 18000)
  for format in ["mp4", "m4v"] {
    let output = av_remux_to(ogg, output_format=format).unwrap()
    let movie = av_mov_open(output).unwrap()
    assert_eq(movie.tracks.length(), 1)
    let track = movie.tracks[0]
    assert_eq(track.codec, "Opus")
    assert_eq(track.sample_rate, 48000U)
    assert_eq(track.channels, 1U)
    assert_eq(track.skip_samples, 312)
    assert_eq(track.duration, 18000UL)
    assert_eq(track.samples.length(), 20)
    let head = @libavcodec.opus_parse_head(track.extradata.unwrap()).unwrap()
    assert_eq(head.pre_skip, 312)
    assert_eq(head.input_sample_rate, 44100U)
    let decoded = decode_audio_file(output)
    assert_eq(decoded.codec_id(), "opus")
    assert_eq(decoded.sample_rate(), 48000)
    assert_eq(decoded.channels(), 1)
    assert_eq(decoded.samples()[0].length(), 18000)
    ogg_mkv_test_audio_equal(source, decoded)
  }
  assert_true(
    mp4_opus_muxer_new(channels=1, pre_skip=312).unwrap().finish_trimmed(0L)
    is Err(_),
  )
}
///|
test "remux: Ogg Opus to MPEG-TS preserves pre-skip, trim and PCM" {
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
  let output = av_remux_to(ogg, output_format="ts").unwrap()
  assert_eq(av_remux_to(ogg, output_format="mpegts").unwrap(), output)
  let demux = av_mpegts_open(output).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "opus")
  assert_eq(demux.streams[0].stream_type, 0x06)
  assert_eq(demux.streams[0].registration, "Opus")
  assert_eq(demux.streams[0].opus_channel_config, Some(1))
  assert_eq(demux.packets.length(), 20)
  assert_eq(demux.packets[0].pts, 0L)
  assert_eq(demux.packets[1].pts, 1800L)
  let first = ts_opus_control(demux.packets[0].payload[:]).unwrap()
  assert_eq(first.trim_start, 312)
  assert_eq(first.trim_end, 0)
  let last = ts_opus_control(demux.packets[19].payload[:]).unwrap()
  assert_eq(last.trim_start, 0)
  assert_eq(last.trim_end, 888)
  let media = MediaFile::open(output)
  assert_eq(media.streams().length(), 1)
  assert_eq(media.streams()[0].codec_id, "opus")
  assert_eq(media.streams()[0].sample_rate, 48000)
  assert_eq(media.streams()[0].channels, 1)
  let decoded = decode_audio_file(output)
  assert_eq(decoded.codec_id(), "opus")
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)
  assert_eq(
    av_ogg_to_mpegts(ogg_mkv_test_vorbis_file()),
    Err("remux: MPEG-TS output supports Ogg Opus input only"),
  )
  assert_eq(
    av_ogg_to_mpegts(b"not ogg"),
    Err("remux: Ogg input supports only Opus and Vorbis audio streams"),
  )
}