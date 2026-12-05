///|
/// MKV/MPEG-TS video playback metadata and keyframe seeking regressions.

///|
test "mkv video: display dimensions and keyframe seek use the packet index" {
  let avcc = @libavutil.av_base64_decode(mkv_av_avcc_b64, 1024).unwrap()
  let mux = mkv_av_muxer_new(64, 48, avcc, 48000).unwrap()
  mux.write_video(b"I", 0L, 100, keyframe=true).unwrap()
  mux.write_video(b"P", 100L, 100).unwrap()
  mux.write_video(b"I", 200L, 100, keyframe=true).unwrap()
  let media = MediaFile::open(mux.finish())
  assert_eq(media.streams()[0].width, 64)
  assert_eq(media.streams()[0].height, 48)
  assert_eq(media.streams()[0].codec_id, "h264")
  assert_eq(media.start_time_seconds(), Some(0.0))
  assert_true(media.seek(0.25))
  assert_eq(media.next_packet().unwrap().pts, 200L)
}

///|
test "ts H.264: facade exposes SPS dimensions, Annex B extradata and keyframes" {
  let avcc = @libavutil.av_base64_decode(fmp4_h264_avcc_b64, 1024).unwrap()
  let joined = @libavutil.av_base64_decode(fmp4_h264_samples_b64, 8192).unwrap()
  let mux = ts_muxer_new(video=true, audio=false, video_stream_type=0x1B)
  let mut offset = 0
  for i, size in fmp4_h264_sample_sizes {
    let sample = joined[offset:offset + size].to_owned()
    let au = fmp4_h264_annexb(avcc, [fmp4_h264_avcc_params(avcc), sample])
    mux.write_video(i.to_int64() * 9000L, au)
    offset += size
  }
  let media = MediaFile::open(mux.finish())
  assert_eq(media.format_name(), "mpegts")
  assert_eq(media.streams()[0].width, 64)
  assert_eq(media.streams()[0].height, 48)
  assert_true(media.streams()[0].extradata is Some(_))
  let first = media.next_packet().unwrap()
  assert_true(first.keyframe)
  assert_eq(first.pts, 0L)
}

///|
test "ts HEVC: real stream exposes dimensions and seeks by IRAP PES" {
  let bytes = @libavutil.av_base64_decode(hevc_ts_b64, 100000).unwrap()
  let media = MediaFile::open(bytes)
  assert_eq(media.streams()[0].codec_id, "hevc")
  assert_eq(media.streams()[0].width, 64)
  assert_eq(media.streams()[0].height, 48)
  assert_eq(media.start_time_seconds(), Some(1.4))
  assert_true(media.seek(1.7))
  let mut packet = media.next_packet().unwrap()
  while packet.stream_index != 0 {
    packet = media.next_packet().unwrap()
  }
  assert_eq(packet.stream_index, 0)
  assert_eq(packet.pts, 128090L)
  assert_true(packet.keyframe)
}
