///|
/// MP4 Opus to MPEG-TS stream-copy remux tests.

///|
test "remux: MP4 H.264+Opus to MPEG-TS keeps DVB trims and PCM" {
  let opus_packet = @libavutil.av_base64_decode(mp4_opus_packet_b64, 10000).unwrap()
  let mkv = ts_opus_test_mkv(312, 216)
  let mp4 = av_matroska_to_mp4(mkv).unwrap()
  let src_pcm = decode_audio_file(mp4)
  assert_eq(src_pcm.samples()[0].length(), 9072)
  let ts = av_remux_to(mp4, output_format="mpegts").unwrap()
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
  let last = ts_opus_control(oaudio[9].payload[:]).unwrap()
  assert_eq(last.trim_start, 0)
  assert_eq(last.trim_end, 216)
  for i in 1..<9 {
    let control = ts_opus_control(oaudio[i].payload[:]).unwrap()
    assert_eq(control.trim_start, 0, msg="mp4 ts start \{i}")
    assert_eq(control.trim_end, 0, msg="mp4 ts end \{i}")
  }
  for i, p in oaudio {
    let control = ts_opus_control(p.payload[:]).unwrap()
    assert_eq(
      p.payload[control.payload_start:control.payload_end].to_owned(),
      opus_packet,
      msg="mp4 ts opus \{i}",
    )
  }
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(ts))
  // Round-trip through the existing MPEG-TS Opus remuxer.
  let back = av_remux_to(ts, output_format="mp4").unwrap()
  let movie = av_mov_open(back).unwrap()
  assert_eq(movie.tracks.length(), 2)
  assert_eq(movie.tracks[0].codec, "avc1")
  assert_eq(movie.tracks[1].codec, "Opus")
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(back))
}

///|
test "remux: audio-only Opus MP4 to MPEG-TS preserves trims and PCM" {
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
  let mp4 = av_remux_to(ogg, output_format="mp4").unwrap()
  let ts = av_remux_to(mp4, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "opus")
  assert_eq(demux.streams[0].stream_type, 0x06)
  assert_eq(demux.streams[0].registration, "Opus")
  assert_eq(demux.streams[0].opus_channel_config, Some(1))
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), 20)
  let first = ts_opus_control(packets[0].payload[:]).unwrap()
  assert_eq(first.trim_start, 312)
  assert_eq(first.trim_end, 0)
  let last = ts_opus_control(packets[19].payload[:]).unwrap()
  assert_eq(last.trim_start, 0)
  assert_eq(last.trim_end, 888)
  for i, p in packets {
    let control = ts_opus_control(p.payload[:]).unwrap()
    assert_eq(
      p.payload[control.payload_start:control.payload_end].to_owned(),
      packet,
      msg="mp4 audio-only ts opus \{i}",
    )
  }
  ogg_mkv_test_audio_equal(src, decode_audio_file(ts))
}
