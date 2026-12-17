///|
/// Ogg Opus to audio-only Enhanced FLV stream-copy remux test.

///|
test "remux: Ogg Opus to audio-only Enhanced FLV preserves pre-skip and PCM" {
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
  let src = decode_audio_file(ogg)
  assert_eq(src.samples()[0].length(), 18000)
  let flv = av_remux_to(ogg, output_format="flv").unwrap()
  assert_true(av_flv_open(flv) is Err("flv: no video track"))
  let demux = av_flv_audio_open(flv).unwrap()
  assert_eq(demux.codec, "opus")
  assert_eq(demux.sample_rate, 48000)
  assert_eq(demux.channels, 1)
  assert_eq(demux.priming, 312)
  assert_eq(demux.extradata.unwrap().length(), 19)
  assert_eq(demux.packets.length(), 20)
  for i, p in demux.packets {
    assert_eq(
      flv[p.pos:p.pos + p.size].to_owned(),
      packet,
      msg="flv opus \{i}",
    )
    assert_eq(p.pts, i.to_int64() * 20L, msg="flv opus pts \{i}")
  }
  let decoded = decode_audio_file(flv)
  assert_eq(decoded.codec_id(), "opus")
  assert_eq(decoded.sample_rate(), 48000)
  assert_eq(decoded.channels(), 1)
  // FLV has no trailing discard, so the 888 end-trim samples stay.
  assert_eq(decoded.samples()[0].length(), 18000 + 888)
  for i in 0..<src.samples()[0].length() {
    assert_true(
      (src.samples()[0][i] - decoded.samples()[0][i]).abs() < 1.0e-9,
      msg="pcm \{i}",
    )
  }
  assert_eq(
    av_ogg_to_flv(ogg_mkv_test_vorbis_file()),
    Err("remux: FLV output supports Ogg Opus input only"),
  )
  assert_eq(
    av_ogg_to_flv(b"not ogg"),
    Err("remux: Ogg input supports only Opus and Vorbis audio streams"),
  )
}
