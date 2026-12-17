///|
/// Enhanced FLV Opus stream-copy remux tests into MP4, Matroska and MPEG-TS.

///|
/// H.264 + Opus Enhanced FLV produced from the shared Matroska fixture.
fn flv_opus_test_source_flv() -> Bytes {
  let mkv = ts_opus_test_mkv(312, 0)
  av_remux_to(mkv, output_format="flv").unwrap()
}

///|
test "remux: Enhanced FLV H.264+Opus to MP4 and Matroska keeps OpusHead and PCM" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let flv = flv_opus_test_source_flv()
  let flv_file = av_flv_open(flv).unwrap()
  let src_pcm = decode_audio_file(flv)
  assert_eq(src_pcm.samples()[0].length(), 9288)
  let src_audio_packets = flv_file.packets.filter(p => p.stream == 1)
  assert_eq(src_audio_packets.length(), 10)
  let src_video_packets = flv_file.packets.filter(p => p.stream == 0)
  assert_eq(src_video_packets.length(), 1)

  // MP4 output.
  let mp4 = av_remux_to(flv, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 2)
  assert_eq(movie.tracks[0].codec, "avc1")
  assert_eq(movie.tracks[1].codec, "Opus")
  assert_eq(movie.tracks[1].samples.length(), 10)
  let mhead = @libavcodec.opus_parse_head(
    movie.tracks[1].extradata.unwrap(),
  ).unwrap()
  assert_eq(mhead.pre_skip, 312)
  assert_eq(mhead.channels, 1)
  assert_eq(movie.tracks[1].skip_samples, 312)
  assert_eq(
    mp4_remux_sample(mp4, movie.tracks[0].samples[0]).unwrap(),
    src_video_packets[0].data,
  )
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(mp4))

  // Matroska output.
  let mkv = av_remux_to(flv, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 2)
  assert_eq(mh.tracks[0].codec_id, Some("V_MPEG4/ISO/AVC"))
  assert_eq(mh.tracks[1].codec_id, Some("A_OPUS"))
  let khead = @libavcodec.opus_parse_head(mh.tracks[1].codec_priv.unwrap()).unwrap()
  assert_eq(khead.pre_skip, 312)
  assert_eq(khead.channels, 1)
  assert_eq(
    mh.tracks[1].codec_delay.reinterpret_as_int64(),
    @libavutil.av_rescale(312L, 1000000000L, 48000L),
  )
  let mkv_audio = mh.packets.filter(p => p.stream_index == 1)
  assert_eq(mkv_audio.length(), 10)
  for i, p in mkv_audio {
    assert_eq(p.data, opus_packet, msg="flv mkv opus \{i}")
  }
  assert_eq(mh.packets.filter(p => p.stream_index == 0).length(), 1)
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(mkv))
}

///|
test "remux: Enhanced FLV H.264+Opus to MPEG-TS writes DVB Opus access units" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let flv = flv_opus_test_source_flv()
  let src_pcm = decode_audio_file(flv)
  let ts = av_remux_to(flv, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "h264")
  assert_eq(demux.streams[1].codec, "opus")
  assert_eq(demux.streams[1].stream_type, 0x06)
  assert_eq(demux.streams[1].registration, "Opus")
  assert_eq(demux.streams[1].opus_channel_config, Some(1))
  let oaudio = demux.packets.filter(p => p.stream_index == 1)
  assert_eq(oaudio.length(), 10)
  let first = ts_opus_control(oaudio[0].payload[:]).unwrap()
  assert_eq(first.trim_start, 312)
  assert_eq(first.trim_end, 0)
  for i in 1..<10 {
    let control = ts_opus_control(oaudio[i].payload[:]).unwrap()
    assert_eq(control.trim_start, 0, msg="flv ts start \{i}")
    assert_eq(control.trim_end, 0, msg="flv ts end \{i}")
  }
  for i, p in oaudio {
    let control = ts_opus_control(p.payload[:]).unwrap()
    assert_eq(
      p.payload[control.payload_start:control.payload_end].to_owned(),
      opus_packet,
      msg="flv ts opus \{i}",
    )
  }
  let ts_pcm = decode_audio_file(ts)
  assert_eq(ts_pcm.samples()[0].length(), 9288)
  ogg_mkv_test_audio_equal(src_pcm, ts_pcm)
}
