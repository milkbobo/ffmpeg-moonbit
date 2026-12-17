///|
/// Audio-only AAC/MP3/AC-3/E-AC-3 MPEG-TS to MP4 and Matroska stream-copy
/// remux tests.

///|
test "remux: audio-only AAC MPEG-TS to MP4 and Matroska keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4 = source.to_mp4_aac()
  let ts = av_remux_to(mp4, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "aac")
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_true(packets.length() > 0)
  let out = av_remux_to(ts, output_format="mp4").unwrap()
  assert_eq(av_mpegts_to_mp4(ts).unwrap(), out)
  let oh = av_mov_open(out).unwrap()
  assert_eq(oh.tracks.length(), 1)
  assert_eq(oh.tracks[0].codec_id, "aac")
  assert_eq(oh.tracks[0].sample_rate, 44100U)
  assert_eq(oh.tracks[0].channels, 1U)
  assert_eq(oh.tracks[0].samples.length(), packets.length())
  for i, sample in oh.tracks[0].samples {
    let units = remux_ts_aac_units(packets[i].payload).unwrap()
    assert_eq(units.length(), 1, msg="aac ts units \{i}")
    assert_eq(
      mp4_remux_sample(out, sample).unwrap(),
      units[0],
      msg="aac ts to mp4 \{i}",
    )
  }
  ogg_mkv_test_audio_equal(decode_audio_file(ts), decode_audio_file(out))
  let mkv = av_remux_to(ts, output_format="matroska").unwrap()
  assert_eq(av_mpegts_to_matroska(ts).unwrap(), mkv)
  let mh = av_matroska_open(mkv).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_AAC"))
  let mpackets = mh.packets.filter(p => p.stream_index == 0)
  assert_eq(mpackets.length(), packets.length())
  for i, p in mpackets {
    let units = remux_ts_aac_units(packets[i].payload).unwrap()
    assert_eq(p.data, units[0], msg="aac ts to mkv \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(ts), decode_audio_file(mkv))
  assert_true(av_mpegts_to_mp4(b"not ts") is Err(_))
  assert_true(av_mpegts_to_matroska(b"not ts") is Err(_))
}

///|
test "remux: audio-only MP3 MPEG-TS to MP4 and Matroska keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 2, 16).unwrap()
  wav.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let mp3 = decode_audio_file(wav.finish()).to_mp3()
  let parsed = av_mp3_open(mp3).unwrap()
  let kmux = mkv_mp3_muxer_new(
    parsed.sample_rate,
    parsed.channels,
    language="und",
  ).unwrap()
  let mut samples_seen = 0L
  for frame in parsed.frames {
    let start = frame.pos.to_int()
    let data = mp3[start:start + frame.size].to_owned()
    let pts_ms = @libavutil.av_rescale(
      samples_seen,
      1000L,
      parsed.sample_rate.to_int64(),
    )
    let duration = @libavutil.av_rescale(
      frame.duration.to_int64(),
      1000L,
      parsed.sample_rate.to_int64(),
    )
    let duration_ms = if duration > 0L { duration.to_int() } else { 1 }
    kmux.write_packet(data, pts_ms, duration_ms).unwrap()
    samples_seen += frame.duration.to_int64()
  }
  let mkv_mp3 = kmux.finish()
  let ts = av_remux_to(mkv_mp3, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "mp3")
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), parsed.frames.length())
  let out = av_mpegts_to_mp4(ts).unwrap()
  assert_eq(av_remux_to(ts, output_format="mp4").unwrap(), out)
  let oh = av_mov_open(out).unwrap()
  assert_eq(oh.tracks.length(), 1)
  assert_eq(oh.tracks[0].codec_id, "mp3")
  assert_eq(oh.tracks[0].samples.length(), packets.length())
  for i, sample in oh.tracks[0].samples {
    assert_eq(
      mp4_remux_sample(out, sample).unwrap(),
      packets[i].payload,
      msg="mp3 ts to mp4 \{i}",
    )
  }
  ogg_mkv_test_audio_equal(decode_audio_file(ts), decode_audio_file(out))
  let mkv_out = av_mpegts_to_matroska(ts).unwrap()
  assert_eq(av_remux_to(ts, output_format="matroska").unwrap(), mkv_out)
  let mh = av_matroska_open(mkv_out).unwrap()
  assert_eq(mh.tracks.length(), 1)
  assert_eq(mh.tracks[0].codec_id, Some("A_MPEG/L3"))
  let mpackets = mh.packets.filter(p => p.stream_index == 0)
  assert_eq(mpackets.length(), packets.length())
  for i, p in mpackets {
    assert_eq(p.data, packets[i].payload, msg="mp3 ts to mkv \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(ts), decode_audio_file(mkv_out))
}

///|
test "remux: audio-only AC-3 and E-AC-3 MPEG-TS to MP4 and Matroska keeps frames and PCM" {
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
  for (label, mp4, frames, codec_id) in [
    ("ac3", ac3_mp4, ac3_frames, "A_AC3"),
    ("eac3", eac3_mp4, eac3_frames, "A_EAC3"),
  ] {
    let ts = av_remux_to(mp4, output_format="ts").unwrap()
    let demux = av_mpegts_open(ts).unwrap()
    assert_eq(demux.streams.length(), 1, msg=label)
    assert_eq(demux.streams[0].codec, label, msg=label)
    let packets = demux.packets.filter(p => p.stream_index == 0)
    assert_eq(packets.length(), frames.length(), msg=label)
    let out = av_mpegts_to_mp4(ts).unwrap()
    assert_eq(av_remux_to(ts, output_format="mp4").unwrap(), out)
    let oh = av_mov_open(out).unwrap()
    assert_eq(oh.tracks.length(), 1, msg=label)
    assert_eq(mp4_remux_audio_codec(oh.tracks[0]), label, msg=label)
    assert_eq(oh.tracks[0].samples.length(), frames.length(), msg=label)
    for i, sample in oh.tracks[0].samples {
      assert_eq(
        mp4_remux_sample(out, sample).unwrap(),
        frames[i],
        msg="\{label} ts to mp4 \{i}",
      )
    }
    ogg_mkv_test_audio_equal(decode_audio_file(mp4), decode_audio_file(out))
    let mkv_out = av_mpegts_to_matroska(ts).unwrap()
    assert_eq(av_remux_to(ts, output_format="matroska").unwrap(), mkv_out)
    let mh = av_matroska_open(mkv_out).unwrap()
    assert_eq(mh.tracks.length(), 1, msg=label)
    assert_eq(mh.tracks[0].codec_id, Some(codec_id), msg=label)
    let mpackets = mh.packets.filter(p => p.stream_index == 0)
    assert_eq(mpackets.length(), frames.length(), msg=label)
    for i, p in mpackets {
      assert_eq(p.data, frames[i], msg="\{label} ts to mkv \{i}")
    }
    ogg_mkv_test_audio_equal(decode_audio_file(mp4), decode_audio_file(mkv_out))
  }
}
