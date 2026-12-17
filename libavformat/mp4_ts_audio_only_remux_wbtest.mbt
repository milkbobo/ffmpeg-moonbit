///|
/// Audio-only AAC/AC-3/E-AC-3 MP4 to MPEG-TS stream-copy remux tests.

///|
test "remux: audio-only AAC MP4 to MPEG-TS keeps ADTS frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4 = source.to_mp4_aac()
  let movie = av_mov_open(mp4).unwrap()
  assert_eq(movie.tracks.length(), 1)
  let track = movie.tracks[0]
  let samples = mp4_ts_samples(track)
  assert_true(samples.length() > 0)
  let ts = av_remux_to(mp4, output_format="mpegts").unwrap()
  assert_eq(av_mp4_to_mpegts(mp4).unwrap(), ts)
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "aac")
  assert_eq(demux.streams[0].stream_type, 0x0F)
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), samples.length())
  let mut origin = mp4_ts_time(samples[0].dts, track.timescale)
  for sample in samples {
    let p = mp4_ts_time(sample.pts, track.timescale)
    if p < origin {
      origin = p
    }
  }
  for i, p in packets {
    assert_eq(
      p.pts,
      mp4_ts_time(samples[i].pts, track.timescale) - origin,
      msg="aac ts pts \{i}",
    )
    let units = remux_ts_aac_units(p.payload).unwrap()
    assert_eq(units.length(), 1, msg="aac ts units \{i}")
    assert_eq(
      units[0],
      mp4_remux_sample(mp4, samples[i]).unwrap(),
      msg="aac ts unit \{i}",
    )
  }
  let decoded = decode_audio_file(ts)
  assert_eq(decoded.codec_id(), "aac")
  assert_eq(decoded.sample_rate(), 44100)
  assert_eq(decoded.channels(), 1)
  assert_eq(decoded.samples()[0].length(), samples.length() * 1024)
  assert_true(av_mp4_to_mpegts(b"not mp4") is Err(_))
}

///|
test "remux: audio-only AC-3 and E-AC-3 MP4 to MPEG-TS keeps frames and PCM" {
  let ac3 = @libavutil.av_base64_decode(ac3_cont_b64, 100000).unwrap()
  let eac3 = @libavutil.av_base64_decode(eac3_cont_b64, 100000).unwrap()
  let ac3_frames = ac3_cont_split(ac3)
  let eac3_frames = ac3_cont_split(eac3)
  let ac3_mux = mp4_ac3_muxer_new(ac3_frames[0]).unwrap()
  for f in ac3_frames {
    ac3_mux.write_packet(f, duration=1536).unwrap()
  }
  let ac3_mp4 = ac3_mux.finish()
  let eac3_mux = mp4_eac3_muxer_new(eac3_frames[0]).unwrap()
  for f in eac3_frames {
    eac3_mux.write_packet(f, duration=1536).unwrap()
  }
  let eac3_mp4 = eac3_mux.finish()
  for (label, mp4, frames, stream_type) in [
    ("ac3", ac3_mp4, ac3_frames, 0x81),
    ("eac3", eac3_mp4, eac3_frames, 0x87),
  ] {
    let ts = av_remux_to(mp4, output_format="ts").unwrap()
    assert_eq(av_mp4_to_mpegts(mp4).unwrap(), ts)
    let demux = av_mpegts_open(ts).unwrap()
    assert_eq(demux.streams.length(), 1, msg=label)
    assert_eq(demux.streams[0].codec, label, msg=label)
    assert_eq(demux.streams[0].stream_type, stream_type, msg=label)
    let packets = demux.packets.filter(p => p.stream_index == 0)
    assert_eq(packets.length(), frames.length(), msg=label)
    for i, p in packets {
      assert_eq(p.payload, frames[i], msg="\{label} ts frame \{i}")
      assert_eq(p.pts, (i * 2880).to_int64(), msg="\{label} ts pts \{i}")
    }
    let decoded = decode_audio_file(ts)
    assert_eq(decoded.codec_id(), label, msg=label)
    mkv_mp4_test_pcm_equal(decode_audio_file(mp4), decoded)
  }
}
