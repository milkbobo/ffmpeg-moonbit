///|
/// Video-only MP4/Matroska/MPEG-TS to AVI stream-copy remux tests.

///|
test "remux: video-only MP4/Matroska/MPEG-TS H.264 to AVI keeps frames" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 200000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let vi = mp4_av_bframes_find(movie, "vide")
  let video = movie.tracks[vi]
  let avcc = video.extradata.unwrap()
  let samples = mp4_ts_samples(video)
  let pmux = mp4_h264_muxer_new(
    video.width,
    video.height,
    avcc,
    timescale=90000,
  ).unwrap()
  for sample in samples {
    let duration = @libavutil.av_rescale(
      sample.duration.to_int64(),
      90000L,
      video.timescale.to_int64(),
    ).to_int()
    let cts = @libavutil.av_rescale(
      sample.pts - sample.dts,
      90000L,
      video.timescale.to_int64(),
    ).to_int()
    pmux.write_packet(
      mp4_remux_sample(source, sample).unwrap(),
      duration=if duration > 0 { duration } else { 1 },
      keyframe=sample.keyframe,
      cts~,
    )
      .unwrap()
  }
  let video_mp4 = pmux.finish()
  let avi_mp4 = av_mp4_to_avi(video_mp4).unwrap()
  assert_eq(av_remux_to(video_mp4, output_format="avi").unwrap(), avi_mp4)
  let mf = MediaFile::open(avi_mp4)
  assert_eq(mf.format_name(), "avi")
  assert_eq(mf.streams().length(), 1)
  assert_eq(mf.streams()[0].codec_id, "h264")
  assert_eq(
    avi_remux_test_frame_md5s(avi_mp4),
    avi_remux_test_frame_md5s(source),
  )

  let kmux = mkv_video_muxer_new(video.width, video.height, avcc).unwrap()
  for sample in samples {
    let pts_ms = @libavutil.av_rescale(
      sample.pts,
      1000L,
      video.timescale.to_int64(),
    )
    let dur_ms = @libavutil.av_rescale(
      sample.duration.to_int64(),
      1000L,
      video.timescale.to_int64(),
    )
    kmux.write_video(
      mp4_remux_sample(source, sample).unwrap(),
      pts_ms,
      if dur_ms > 0L { dur_ms.to_int() } else { 40 },
      keyframe=sample.keyframe,
    )
      .unwrap()
  }
  let video_mkv = kmux.finish()
  let avi_mkv = av_matroska_to_avi(video_mkv).unwrap()
  assert_eq(av_remux_to(video_mkv, output_format="avi").unwrap(), avi_mkv)
  let mf2 = MediaFile::open(avi_mkv)
  assert_eq(mf2.format_name(), "avi")
  assert_eq(mf2.streams().length(), 1)
  assert_eq(mf2.streams()[0].codec_id, "h264")
  assert_eq(
    avi_remux_test_frame_md5s(avi_mkv),
    avi_remux_test_frame_md5s(source),
  )

  let ts = av_mp4_to_mpegts(source).unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  let tmux = ts_muxer_new(audio=false)
  for packet in demux.packets {
    if packet.stream_index == 0 {
      tmux.write_video(packet.pts, packet.payload, dts=packet.dts)
    }
  }
  let video_ts = tmux.finish()
  let avi_ts = av_mpegts_to_avi(video_ts).unwrap()
  assert_eq(av_remux_to(video_ts, output_format="avi").unwrap(), avi_ts)
  let mf3 = MediaFile::open(avi_ts)
  assert_eq(mf3.format_name(), "avi")
  assert_eq(mf3.streams().length(), 1)
  assert_eq(mf3.streams()[0].codec_id, "h264")
  assert_eq(
    avi_remux_test_frame_md5s(avi_ts),
    avi_remux_test_frame_md5s(source),
  )
}
