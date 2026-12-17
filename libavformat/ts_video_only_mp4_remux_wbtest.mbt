///|
/// Video-only MPEG-TS to MP4 stream-copy remux tests.

///|
fn ts_video_only_for_test(
  source : Bytes,
  video_stream_type : Int32,
) -> Bytes raise {
  let demux = av_mpegts_open(source).unwrap()
  let mux = ts_muxer_new(video_stream_type~, audio=false)
  for packet in demux.packets {
    if packet.stream_index == 0 {
      mux.write_video(packet.pts, packet.payload, dts=packet.dts)
    }
  }
  mux.finish()
}

///|
test "remux: video-only MPEG-TS H.264 and HEVC to MP4 keeps frames" {
  let h264_ts = ts_video_only_for_test(
    @libavutil.av_base64_decode(ts1_b64, 200000).unwrap(),
    0x1B,
  )
  let h264_source = av_mpegts_open(h264_ts).unwrap()
  assert_eq(h264_source.streams.length(), 1)
  assert_eq(h264_source.streams[0].codec, "h264")
  let h264_mp4 = av_mpegts_to_mp4(h264_ts).unwrap()
  assert_eq(av_remux_to(h264_ts, output_format="mp4").unwrap(), h264_mp4)
  let h264_movie = av_mov_open(h264_mp4).unwrap()
  assert_eq(h264_movie.tracks.length(), 1)
  let h264_track = h264_movie.tracks[0]
  assert_eq(h264_track.codec, "avc1")
  assert_true(h264_movie.compatible_brands.contains("avc1"))
  assert_true(h264_track.width > 0)
  assert_true(h264_track.height > 0)
  assert_true(h264_track.extradata.unwrap().length() > 0)
  assert_true(h264_track.samples.length() > 0)
  let h264_src_frames = mp4_mkv_test_video_frames(h264_ts)
  let h264_out_frames = mp4_mkv_test_video_frames(h264_mp4)
  assert_eq(h264_out_frames.length(), h264_src_frames.length())
  for i, frame in h264_src_frames {
    assert_eq(h264_out_frames[i], frame, msg="h264 frame \{i}")
  }

  let hevc_ts = ts_video_only_for_test(
    @libavutil.av_base64_decode(hevc_ts_b64, 100000).unwrap(),
    0x24,
  )
  let hevc_source = av_mpegts_open(hevc_ts).unwrap()
  assert_eq(hevc_source.streams.length(), 1)
  assert_eq(hevc_source.streams[0].codec, "hevc")
  let hevc_mp4 = av_mpegts_to_mp4(hevc_ts).unwrap()
  assert_eq(av_remux_to(hevc_ts, output_format="mp4").unwrap(), hevc_mp4)
  let hevc_movie = av_mov_open(hevc_mp4).unwrap()
  assert_eq(hevc_movie.tracks.length(), 1)
  let hevc_track = hevc_movie.tracks[0]
  assert_eq(hevc_track.codec, "hvc1")
  assert_true(hevc_movie.compatible_brands.contains("hvc1"))
  assert_true(hevc_track.width > 0)
  assert_true(hevc_track.height > 0)
  assert_true(hevc_track.extradata.unwrap().length() > 0)
  assert_true(hevc_track.samples.length() > 0)
  let hevc_src_frames = mp4_mkv_test_video_frames(hevc_ts)
  let hevc_out_frames = mp4_mkv_test_video_frames(hevc_mp4)
  assert_eq(hevc_out_frames.length(), hevc_src_frames.length())
  for i, frame in hevc_src_frames {
    assert_eq(hevc_out_frames[i], frame, msg="hevc frame \{i}")
  }
  assert_true(av_mpegts_to_mp4(b"not ts") is Err(_))
}
