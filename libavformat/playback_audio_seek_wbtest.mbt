///|
/// Audio packet seek regressions for MKV and MPEG-TS.

///|
test "audio seek: MKV selects an audio packet at or before the target" {
  let bytes = @libavutil.av_base64_decode(mkv_av_b64, 1000000).unwrap()
  let media = MediaFile::open(bytes)
  assert_true(media.seek_audio(0.5))
  let packet = media.next_packet().unwrap()
  assert_eq(packet.stream_index, 1)
  assert_true(packet.pts <= 500L)
  let full = decode_audio_file(bytes)
  let tail = decode_audio_file(bytes, seek_seconds=Some(0.5))
  assert_true(tail.samples()[0].length() > 0)
  assert_true(tail.samples()[0].length() < full.samples()[0].length())
}

///|
test "audio seek: TS applies its 1.4 second start offset" {
  let bytes = @libavutil.av_base64_decode(hevc_ts_b64, 100000).unwrap()
  let media = MediaFile::open(bytes)
  assert_eq(media.start_time_seconds(), Some(1.4))
  assert_true(media.seek_audio(1.7))
  let packet = media.next_packet().unwrap()
  assert_eq(packet.stream_index, 1)
  assert_true(packet.pts <= 153000L)
}
///|
test "audio seek: Ogg Vorbis selects a packet at or before the target" {
  let wav = wav_muxer_new(8000, 2, 16).unwrap()
  wav.write_samples(Array::makei(8000 * 2, i => (i % 73 - 36) * 400)[:])
  let file = decode_audio_file(wav.finish()).to_ogg_vorbis()
  let media = MediaFile::open(file)
  assert_eq(media.format_name(), "ogg")
  assert_true(media.seek_audio(0.5))
  let packet = media.next_packet().unwrap()
  assert_true(packet.pts > 0L)
  assert_true(packet.pts <= 4000L)
  let full = decode_audio_file(file)
  let tail = decode_audio_file(file, seek_seconds=Some(0.5))
  assert_true(tail.samples()[0].length() > 0)
  assert_true(tail.samples()[0].length() < full.samples()[0].length())
  assert_true(!media.seek_audio(-1.0))
}

///|
test "audio seek: Ogg Opus uses 48 kHz packet timestamps" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=48000,
    serial=0x12345678,
  ).unwrap()
  for _ in 0..<10 {
    mux.write_packet(packet).unwrap()
  }
  let file = mux.finish()
  let media = MediaFile::open(file)
  assert_eq(media.format_name(), "ogg")
  assert_true(media.seek_audio(0.05))
  let selected = media.next_packet().unwrap()
  // Packet timestamps are 48 kHz samples minus pre-skip: 1608 is the last
  // packet start not after 0.05 s (2400 samples).
  assert_eq(selected.pts, 1608L)
  assert_eq(media.next_packet().unwrap().pts, 2568L)
  assert_true(!media.seek_audio(-1.0))
}
