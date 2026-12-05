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
