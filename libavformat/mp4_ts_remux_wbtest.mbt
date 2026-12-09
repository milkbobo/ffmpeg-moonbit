///|
test "MP4 to TS keeps AAC access units and the video DTS/PTS relationship" {
  for fixture in [mp4_av_bframes_src_b64, mp4_av_hevc_src_b64] {
    let data = @libavutil.av_base64_decode(fixture, 100000).unwrap()
    let movie = av_mov_open(data).unwrap()
    let video = movie.tracks[mp4_av_bframes_find(movie, "vide")]
    let audio = movie.tracks[mp4_av_bframes_find(movie, "soun")]
    let ts = av_mpegts_open(av_mp4_to_mpegts(data).unwrap()).unwrap()
    assert_eq(ts.streams[0].codec, mp4_remux_video_codec(video))
    assert_eq(ts.streams[1].codec, "aac")
    let video_packets = ts.packets.filter(packet => packet.stream_index == 0)
    let audio_packets = ts.packets.filter(packet => packet.stream_index == 1)
    assert_eq(video_packets.length(), video.samples.length())
    assert_eq(audio_packets.length(), audio.samples.length())
    let offset = video_packets[0].dts -
      mp4_ts_time(video.samples[0].dts, video.timescale)
    for i, packet in video_packets {
      let sample = video.samples[i]
      assert_eq(packet.pts, mp4_ts_time(sample.pts, video.timescale) + offset)
      assert_eq(packet.dts, mp4_ts_time(sample.dts, video.timescale) + offset)
    }
    for i, packet in audio_packets {
      let sample = audio.samples[i]
      assert_eq(packet.pts, mp4_ts_time(sample.pts, audio.timescale) + offset)
      let payload = mp4_remux_sample(data, sample).unwrap()
      assert_eq(remux_ts_aac_units(packet.payload).unwrap(), [payload])
    }
  }
}

///|
test "MP4 to TS preserves AC-3 and E-AC-3 frames" {
  for eac3 in [false, true] {
    let data = hls_ac3_test_source("h264", eac3)
    let movie = av_mov_open(data).unwrap()
    let audio = movie.tracks[mp4_av_bframes_find(movie, "soun")]
    let ts = av_mpegts_open(av_mp4_to_mpegts(data).unwrap()).unwrap()
    assert_eq(ts.streams[1].stream_type, if eac3 { 0x87 } else { 0x81 })
    let payloads = ts.packets
      .filter(packet => packet.stream_index == 1)
      .map(packet => packet.payload)
    assert_eq(
      payloads,
      audio.samples.map(sample => mp4_remux_sample(data, sample).unwrap()),
    )
  }
}

///|
test "MP4 to TS accepts video-only files and rejects a truncated NAL" {
  let source = @libavutil.av_base64_decode(mp4_av_bframes_src_b64, 100000).unwrap()
  let movie = av_mov_open(source).unwrap()
  let video = movie.tracks[mp4_av_bframes_find(movie, "vide")]
  let mux = mp4_h264_muxer_new(
    video.width,
    video.height,
    video.extradata.unwrap(),
  ).unwrap()
  mux
  .write_packet(
    mp4_remux_sample(source, video.samples[0]).unwrap(),
    duration=3000,
    keyframe=true,
  )
  .unwrap()
  let ts = av_mpegts_open(av_mp4_to_mpegts(mux.finish()).unwrap()).unwrap()
  assert_eq(ts.streams.length(), 1)
  assert_eq(ts.packets.length(), 1)
  let config = @patented_format_encode.mp4_ts_video_config(
    mp4_remux_video_codec(video),
    video.extradata,
  ).unwrap()
  assert_true(config.annexb(b"\xff\xff\xff\xff\x65", true) is Err(_))
}
