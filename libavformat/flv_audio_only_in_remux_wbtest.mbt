///|
/// Audio-only FLV (AAC/MP3/Opus) stream-copy remux tests into MP4,
/// Matroska and MPEG-TS.

///|
test "remux: audio-only Enhanced FLV Opus to MP4, Matroska and MPEG-TS preserves PCM" {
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
  let flv = av_remux_to(ogg, output_format="flv").unwrap()
  let src = decode_audio_file(flv)
  assert_eq(src.samples()[0].length(), 18000 + 888)

  // MP4 output.
  let mp4 = av_remux_to(flv, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(movie.tracks[0].codec, "Opus")
  assert_eq(movie.tracks[0].skip_samples, 312)
  assert_eq(movie.tracks[0].samples.length(), 20)
  let mhead = @libavcodec.opus_parse_head(
    movie.tracks[0].extradata.unwrap(),
  ).unwrap()
  assert_eq(mhead.pre_skip, 312)
  assert_eq(mhead.channels, 1)
  ogg_mkv_test_audio_equal(src, decode_audio_file(mp4))

  // Matroska output.
  let mkv = av_remux_to(flv, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_OPUS"))
  let khead = @libavcodec.opus_parse_head(mh.tracks[0].codec_priv.unwrap()).unwrap()
  assert_eq(khead.pre_skip, 312)
  assert_eq(mh.packets.length(), 20)
  ogg_mkv_test_audio_equal(src, decode_audio_file(mkv))

  // MPEG-TS output.
  let ts = av_remux_to(flv, output_format="mpegts").unwrap()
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
  for i, p in packets {
    let control = ts_opus_control(p.payload[:]).unwrap()
    assert_eq(
      p.payload[control.payload_start:control.payload_end].to_owned(),
      packet,
      msg="flv audio-only ts opus \{i}",
    )
  }
  ogg_mkv_test_audio_equal(src, decode_audio_file(ts))
}

///|
test "remux: audio-only FLV AAC to MP4, Matroska and MPEG-TS preserves frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let flv = source.to_flv_aac()
  let flv_audio = av_flv_audio_open(flv).unwrap()
  assert_eq(flv_audio.codec, "aac")
  assert_eq(flv_audio.packets.length() > 0, true)
  let src_pcm = decode_audio_file(flv)
  assert_eq(src_pcm.codec_id(), "aac")
  assert_eq(src_pcm.sample_rate(), 44100)
  assert_eq(src_pcm.channels(), 1)

  // MP4 output.
  let mp4 = av_remux_to(flv, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(movie.tracks[0].codec_id, "aac")
  assert_eq(movie.tracks[0].sample_rate, 44100U)
  assert_eq(movie.tracks[0].channels, 1U)
  assert_eq(movie.tracks[0].samples.length(), flv_audio.packets.length())
  assert_eq(
    movie.tracks[0].extradata.unwrap(),
    flv_audio.extradata.unwrap(),
  )
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(mp4))

  // Matroska output.
  let mkv = av_remux_to(flv, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_AAC"))
  assert_eq(mh.packets.length(), flv_audio.packets.length())
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(mkv))

  // MPEG-TS output.
  let ts = av_remux_to(flv, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "aac")
  assert_eq(demux.streams[0].stream_type, 0x0F)
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), flv_audio.packets.length())
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(ts))
}

///|
test "remux: audio-only FLV MP3 to MP4, Matroska and MPEG-TS preserves frames and PCM" {
  let wav = wav_muxer_new(44100, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp3 = source.to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let mux = ts_muxer_new(video=false, audio_stream_type=0x03)
  let mut samples = 0L
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    let data = mp3[start:start + frame.size].to_owned()
    let pts = @libavutil.av_rescale(
      samples,
      90000L,
      parsed.sample_rate.to_int64(),
    )
    mux.write_audio(pts, data)
    samples += frame.duration.to_int64()
  }
  let flv = av_remux_to(mux.finish(), output_format="flv").unwrap()
  assert_true(av_flv_open(flv) is Err("flv: no video track"))
  let flv_audio = av_flv_audio_open(flv).unwrap()
  assert_eq(flv_audio.codec, "mp3")
  assert_eq(flv_audio.packets.length() > 0, true)
  let src_pcm = decode_audio_file(flv)
  assert_eq(src_pcm.codec_id(), "mp3")
  assert_eq(src_pcm.sample_rate(), 44100)
  assert_eq(src_pcm.channels(), 2)

  // MP4 output.
  let mp4 = av_remux_to(flv, output_format="mp4").unwrap()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 1)
  assert_eq(movie.tracks[0].codec_id, "mp3")
  assert_eq(movie.tracks[0].samples.length(), flv_audio.packets.length())
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(mp4))

  // Matroska output.
  let mkv = av_remux_to(flv, output_format="matroska").unwrap()
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_MPEG/L3"))
  assert_eq(mh.packets.length(), flv_audio.packets.length())
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(mkv))

  // MPEG-TS output.
  let ts = av_remux_to(flv, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "mp3")
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), flv_audio.packets.length())
  ogg_mkv_test_audio_equal(src_pcm, decode_audio_file(ts))
}
