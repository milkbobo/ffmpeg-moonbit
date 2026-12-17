///|
/// Audio-only AAC/MP3/Opus/AC-3/E-AC-3 MPEG-TS in-place remux tests.

///|
test "remux: audio-only AAC and MP3 MPEG-TS to MPEG-TS keeps frames and PCM" {
  let wav = wav_muxer_new(44100, 1, 16).unwrap()
  wav.write_samples(Array::makei(4096, i => (i % 73 - 36) * 400)[:])
  let source = decode_audio_file(wav.finish())
  let mp4 = source.to_mp4_aac()
  let ts = av_remux_to(mp4, output_format="mpegts").unwrap()
  let demux = av_mpegts_open(ts).unwrap()
  let packets = demux.packets.filter(p => p.stream_index == 0)
  let out = av_mpegts_remux(ts).unwrap()
  assert_eq(av_remux_to(ts, output_format="mpegts").unwrap(), out)
  let oh = av_mpegts_open(out).unwrap()
  assert_eq(oh.streams.length(), 1)
  assert_eq(oh.streams[0].codec, "aac")
  assert_eq(oh.streams[0].stream_type, 0x0F)
  let opackets = oh.packets.filter(p => p.stream_index == 0)
  assert_eq(opackets.length(), packets.length())
  assert_eq(opackets[0].pts, 0L)
  for i, p in opackets {
    let units = remux_ts_aac_units(packets[i].payload).unwrap()
    assert_eq(units.length(), 1, msg="aac self units \{i}")
    let out_units = remux_ts_aac_units(p.payload).unwrap()
    assert_eq(out_units.length(), 1, msg="aac self out units \{i}")
    assert_eq(out_units[0], units[0], msg="aac self frame \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(ts), decode_audio_file(out))

  let wav2 = wav_muxer_new(44100, 2, 16).unwrap()
  wav2.write_samples(Array::makei(4096 * 2, i => (i % 73 - 36) * 400)[:])
  let mp3 = decode_audio_file(wav2.finish()).to_mp3()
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
  let ts3 = av_remux_to(mkv_mp3, output_format="mpegts").unwrap()
  let demux3 = av_mpegts_open(ts3).unwrap()
  let packets3 = demux3.packets.filter(p => p.stream_index == 0)
  let out3 = av_mpegts_remux(ts3).unwrap()
  assert_eq(av_remux_to(ts3, output_format="mpegts").unwrap(), out3)
  let oh3 = av_mpegts_open(out3).unwrap()
  assert_eq(oh3.streams.length(), 1)
  assert_eq(oh3.streams[0].codec, "mp3")
  assert_eq(oh3.streams[0].stream_type, 0x03)
  let op3 = oh3.packets.filter(p => p.stream_index == 0)
  assert_eq(op3.length(), packets3.length())
  for i, p in op3 {
    assert_eq(p.payload, packets3[i].payload, msg="mp3 self frame \{i}")
  }
  ogg_mkv_test_audio_equal(decode_audio_file(ts3), decode_audio_file(out3))
}

///|
test "remux: audio-only Opus MPEG-TS to MPEG-TS keeps trims and PCM" {
  let packet = @libavutil.av_base64_decode(ogg_mux_packet_b64, 10000).unwrap()
  let ogg_mux = ogg_opus_muxer_new(
    channels=1,
    pre_skip=312,
    input_sample_rate=44100,
    serial=0x1357,
  ).unwrap()
  for _ in 0..<20 {
    ogg_mux.write_packet(packet).unwrap()
  }
  let ogg = ogg_mux.finish_trimmed(18000L).unwrap()
  let source = decode_audio_file(ogg)
  assert_eq(source.samples()[0].length(), 18000)
  let ts = av_remux_to(ogg, output_format="mpegts").unwrap()
  let out = av_mpegts_remux(ts).unwrap()
  assert_eq(av_remux_to(ts, output_format="mpegts").unwrap(), out)
  let demux = av_mpegts_open(out).unwrap()
  assert_eq(demux.streams.length(), 1)
  assert_eq(demux.streams[0].codec, "opus")
  assert_eq(demux.streams[0].stream_type, 0x06)
  assert_eq(demux.streams[0].registration, "Opus")
  assert_eq(demux.streams[0].opus_channel_config, Some(1))
  let packets = demux.packets.filter(p => p.stream_index == 0)
  assert_eq(packets.length(), 20)
  assert_eq(packets[0].pts, 0L)
  assert_eq(packets[1].pts, 1800L)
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
      msg="opus self \{i}",
    )
  }
  let decoded = decode_audio_file(out)
  assert_eq(decoded.samples()[0].length(), 18000)
  ogg_mkv_test_audio_equal(source, decoded)
}

///|
test "remux: audio-only AC-3 and E-AC-3 MPEG-TS to MPEG-TS keeps frames and PCM" {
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
    let out = av_mpegts_remux(ts).unwrap()
    assert_eq(av_remux_to(ts, output_format="mpegts").unwrap(), out)
    let demux = av_mpegts_open(out).unwrap()
    assert_eq(demux.streams.length(), 1, msg=label)
    assert_eq(demux.streams[0].codec, label, msg=label)
    assert_eq(demux.streams[0].stream_type, stream_type, msg=label)
    let packets = demux.packets.filter(p => p.stream_index == 0)
    assert_eq(packets.length(), frames.length(), msg=label)
    for i, p in packets {
      assert_eq(p.payload, frames[i], msg="\{label} self frame \{i}")
    }
    ogg_mkv_test_audio_equal(decode_audio_file(mp4), decode_audio_file(out))
  }
  assert_true(av_mpegts_remux(b"not ts") is Err(_))
}
