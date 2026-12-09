///|
/// WebM/Opus muxer tests: emitted files are parsed back by `av_matroska_open`.

///|
let webm_opus_packet_b64 : Bytes = b"+HJJRycQ5MhbeCeLhxdBOBKisePsNuYR8hAn2iaItTjKzvL0UULTvai7BFd39LwPHpVZOp8K2vCPACzadnLmqEqWlxlYe/1UguYnlg7XyEXXTvhpugsRLt0XENExu+Gf5j43FD/LoZj64uV354ZoWDQ5sULsHDT3qhl972vet88MoW20S3NkOBq5YGMkuTLjPM13UWAz0n5W695v5QGkX2bDnvFXiO85idfXibiZbXD9mz2tUgA/Zble337ycKIhz6S1bjohz6Us3ZAKXV3qkSp7WF7vTKsfgyOpUNcKxDj/bX4Y+5Ccak5+GYJzAGWQdlVf6+B9QgrXlfoG/7LdJWKTCpaN1u64isvLPkpE7rRaLIuSVNbz6BDOIREzM5pPkdIyFtKTjTrOc4Sr8KDGTyQyJQ=="

///|
test "webm muxer: Opus track and SimpleBlocks round-trip" {
  let packet = @libavutil.av_base64_decode(webm_opus_packet_b64, 10000).unwrap()
  let mux = webm_opus_muxer_new(channels=1, pre_skip=312).unwrap()
  mux.write_packet(packet).unwrap()
  mux.write_packet(packet).unwrap()
  mux.write_packet(packet).unwrap()
  let bytes = mux.finish()
  let mkv = match av_matroska_open(bytes) {
    Ok(v) => v
    Err(e) => fail("open failed: \{e}")
  }
  assert_true(mkv.is_webm)
  assert_eq(mkv.tracks.length(), 1)
  let track = mkv.tracks[0]
  assert_eq(track.codec_id.unwrap(), "A_OPUS")
  assert_eq(track.codec_priv.unwrap().length(), 19)
  assert_eq(track.audio.channels, 1UL)
  assert_eq(mkv.packets.length(), 3)
  let pts : Array[Int64] = [0L, 20L, 40L]
  for i in 0..<3 {
    assert_eq(mkv.packets[i].data, packet)
    assert_eq(mkv.packets[i].pts, pts[i])
    assert_true(mkv.packets[i].is_keyframe)
  }
}

///|
test "webm muxer: empty packets are rejected" {
  let mux = webm_opus_muxer_new(channels=1).unwrap()
  match mux.write_packet(Bytes::make(0, b'\x00')) {
    Ok(_) => fail("empty Opus packet must fail")
    Err(_) => ()
  }
}

///|
test "webm muxer: Opus with matroska DocType round-trips" {
  let packet = @libavutil.av_base64_decode(webm_opus_packet_b64, 10000).unwrap()
  let mux = webm_opus_muxer_new(channels=2, pre_skip=312, doctype="matroska").unwrap()
  mux.write_packet(packet).unwrap()
  mux.write_packet(packet).unwrap()
  let bytes = mux.finish()
  let mkv = match av_matroska_open(bytes) {
    Ok(v) => v
    Err(e) => fail("open failed: \{e}")
  }
  assert_false(mkv.is_webm)
  assert_eq(mkv.tracks.length(), 1)
  let track = mkv.tracks[0]
  assert_eq(track.codec_id.unwrap(), "A_OPUS")
  assert_eq(ff_mkv_codec_id(track.codec_id.unwrap()), "opus")
  // CodecPrivate stays an OpusHead with the pre-skip round-tripped.
  let priv_ = track.codec_priv.unwrap()
  assert_eq(priv_.length(), 19)
  assert_eq(priv_[0], b'O')
  assert_eq(priv_[8], 0x01) // version
  assert_eq(priv_[9], 0x02) // channels
  assert_eq(priv_[10], (312 & 0xFF).to_byte())
  assert_eq(priv_[11], (312 >> 8).to_byte())
  // CodecDelay carries the same pre-skip in ns at 48 kHz (6.5 ms).
  assert_eq(track.codec_delay, 6500000UL)
  assert_eq(track.seek_preroll, 80000000UL)
  assert_eq(mkv.packets.length(), 2)
  assert_eq(mkv.packets[1].pts, 20L)
}

///|
test "webm muxer: invalid DocType is rejected (Opus)" {
  match webm_opus_muxer_new(doctype="mov") {
    Ok(_) => fail("mov DocType must fail")
    Err(_) => ()
  }
}

///|
test "webm muxer: Opus track language" {
  let packet = @libavutil.av_base64_decode(webm_opus_packet_b64, 10000).unwrap()
  let mux = webm_opus_muxer_new(channels=1, language="deu").unwrap()
  mux.write_packet(packet).unwrap()
  let mkv = av_matroska_open(mux.finish()).unwrap()
  assert_eq(mkv.tracks[0].language, "deu")
}

///|
test "WebM and Matroska Opus remux with exact packet trimming" {
  let packet = @libavutil.av_base64_decode(webm_opus_packet_b64, 10000).unwrap()
  let packets = [packet, packet, packet]
  for doctype in ["webm", "matroska"] {
    let bytes = av_webm_mux_opus(
      packets, channels=1, pre_skip=312, doctype~, valid_frames=1000L,
    ).unwrap()
    let mkv = av_matroska_open(bytes).unwrap()
    assert_eq(mkv.is_webm, doctype == "webm")
    assert_eq(mkv.packets.length(), 2)
    assert_eq(mkv.packets[0].data, packet)
    assert_eq(mkv.packets[1].data, packet)
    assert_eq(decode_audio_file(bytes).samples()[0].length(), 1000)

    let single = av_webm_mux_opus(
      [packet], channels=1, pre_skip=312, doctype~, valid_frames=500L,
    ).unwrap()
    assert_eq(decode_audio_file(single).samples()[0].length(), 500)
  }
  assert_true(av_webm_mux_opus([], channels=1) is Err(_))
  assert_true(av_webm_mux_opus([packet], channels=1, valid_frames=961L) is Err(_))
}

///|
test "WebM and Matroska Opus preserve the presentation length" {
  for
    (channels, rate, count) in [
      (1, 48000, 1),
      (1, 48000, 840),
      (2, 32000, 5203),
    ] {
    let wav = wav_muxer_new(rate, channels, 16).unwrap()
    wav.write_samples(
      Array::makei(count * channels, i => (i % 73 - 36) * 400)[:],
    )
    let source = decode_audio_file(wav.finish())
    let reference = decode_audio_file(source.to_ogg_opus())
    for doctype in ["webm", "matroska"] {
      let encoded = source.to_webm_opus(doctype~)
      let mkv = av_matroska_open(encoded).unwrap()
      assert_eq(mkv.is_webm, doctype == "webm")
      let head = @libavcodec.opus_parse_head(mkv.tracks[0].codec_priv.unwrap()).unwrap()
      let priming = if count == 1 { 1080 } else { 120 }
      assert_eq(head.pre_skip, priming)
      assert_eq(mkv.packets[0].pts, if count == 1 { -23L } else { -3L })
      assert_eq(mkv.packets[0].discard_padding, 0L)
      let last = mkv.packets[mkv.packets.length() - 1]
      assert_eq(last.discard_padding > 0L, count != 840)
      if count == 1 {
        assert_eq(mkv.packets.length(), 2)
      }
      let audio = decode_audio_file(encoded)
      assert_eq(audio.sample_rate(), 48000)
      assert_eq(audio.channels(), channels)
      assert_eq(
        audio.samples()[0].length(),
        source.resample_to(48000).samples()[0].length(),
      )
      if count > 1 {
        assert_true(audio.samples() == reference.samples())
      }
    }
  }
}

///|
test "WebM Opus packet timestamps cross the signed cluster offset limit" {
  let packet = @libavutil.av_base64_decode(webm_opus_packet_b64, 10000).unwrap()
  let mux = webm_opus_muxer_new(channels=1, pre_skip=312).unwrap()
  for _ in 0..<1641 {
    mux.write_packet(packet).unwrap()
  }
  let mkv = av_matroska_open(mux.finish()).unwrap()
  assert_eq(mkv.packets.length(), 1641)
  for i, packet in mkv.packets {
    assert_eq(packet.pts, i.to_int64() * 20L)
  }
}
