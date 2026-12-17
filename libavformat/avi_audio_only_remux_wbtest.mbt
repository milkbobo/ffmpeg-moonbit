///|
/// Audio-only MP4/Matroska/MPEG-TS to AVI stream-copy remux tests.

///|
test "remux: audio-only AAC MP4/Matroska/MPEG-TS to AVI keeps ASC and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4 = source.to_mp4_aac()
  let movie = av_mov_open(mp4).unwrap()
  let track = movie.tracks[0]
  let aac_frames = track.samples.length()
  let mkv = av_remux_to(mp4, output_format="matroska").unwrap()
  let ts = source.to_ts_aac()
  let mp4_decoded = decode_audio_file(mp4)
  let inputs : Array[(String, Bytes, Bytes)] = [
    ("mp4", mp4, av_mp4_to_avi(mp4).unwrap()),
    ("matroska", mkv, av_matroska_to_avi(mkv).unwrap()),
    ("mpegts", ts, av_mpegts_to_avi(ts).unwrap()),
  ]
  for (label, input, direct) in inputs {
    let output = av_remux_to(input, output_format="avi").unwrap()
    assert_eq(output, direct, msg=label)
    let mf = MediaFile::open(output)
    assert_eq(mf.format_name(), "avi", msg=label)
    let streams = mf.streams()
    assert_eq(streams.length(), 1, msg=label)
    assert_eq(streams[0].codec_id, "aac", msg=label)
    assert_eq(streams[0].sample_rate, 44100, msg=label)
    assert_eq(streams[0].channels, 1, msg=label)
    let demux = av_avi_open(output).unwrap()
    assert_eq(demux.tracks.length(), 1, msg=label)
    assert_true(demux.tracks[0].stream_type == Audio, msg=label)
    assert_eq(demux.tracks[0].codec, "aac", msg=label)
    assert_eq(
      demux.packets.filter(p => p.stream_index == 0).length(),
      aac_frames,
      msg=label,
    )
    let decoded = decode_audio_file(output)
    assert_eq(decoded.codec_id(), "aac", msg=label)
    assert_eq(decoded.sample_rate(), 44100, msg=label)
    assert_eq(decoded.channels(), 1, msg=label)
    assert_eq(decoded.samples()[0].length(), aac_frames * 1024, msg=label)
    // AVI carries no edit list: the encoder priming stays in the copied
    // samples, so compare the PCM after the priming offset.
    let tail = aac_frames * 1024 -
      track.skip_samples -
      source.samples()[0].length()
    assert_eq(tail, 0, msg=label)
    flv_mux_test_pcm_slice(
      mp4_decoded,
      decoded,
      track.skip_samples,
      tail,
    )
  }
}

///|
test "remux: audio-only MP3 MP4/Matroska/MPEG-TS to AVI keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp3 = source.to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let pmux = mp4_mp3_muxer_new(
    parsed.sample_rate,
    channels=parsed.channels,
    language="und",
  ).unwrap()
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    pmux.write_packet(
      mp3[start:start + frame.size].to_owned(),
      duration=frame.duration,
    )
      .unwrap()
  }
  let mp4 = pmux.finish()
  let mkv = av_remux_to(mp4, output_format="matroska").unwrap()
  let tmux = ts_muxer_new(video=false, audio_stream_type=0x03)
  let mut samples = 0L
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    let data = mp3[start:start + frame.size].to_owned()
    let pts = @libavutil.av_rescale(
      samples,
      90000L,
      parsed.sample_rate.to_int64(),
    )
    tmux.write_audio(pts, data)
    samples += frame.duration.to_int64()
  }
  let ts = tmux.finish()
  let mp4_decoded = decode_audio_file(mp4)
  let inputs : Array[(String, Bytes, Bytes)] = [
    ("mp4", mp4, av_mp4_to_avi(mp4).unwrap()),
    ("matroska", mkv, av_matroska_to_avi(mkv).unwrap()),
    ("mpegts", ts, av_mpegts_to_avi(ts).unwrap()),
  ]
  for (label, input, direct) in inputs {
    let output = av_remux_to(input, output_format="avi").unwrap()
    assert_eq(output, direct, msg=label)
    let mf = MediaFile::open(output)
    assert_eq(mf.format_name(), "avi", msg=label)
    let streams = mf.streams()
    assert_eq(streams.length(), 1, msg=label)
    assert_eq(streams[0].codec_id, "mp3", msg=label)
    assert_eq(streams[0].sample_rate, parsed.sample_rate, msg=label)
    assert_eq(streams[0].channels, parsed.channels, msg=label)
    let demux = av_avi_open(output).unwrap()
    assert_eq(demux.tracks.length(), 1, msg=label)
    assert_true(demux.tracks[0].stream_type == Audio, msg=label)
    assert_eq(demux.tracks[0].codec, "mp3", msg=label)
    assert_eq(
      demux.packets.filter(p => p.stream_index == 0).length(),
      parsed.frames.length(),
      msg=label,
    )
    mkv_mp4_test_pcm_equal(mp4_decoded, decode_audio_file(output))
  }
}
